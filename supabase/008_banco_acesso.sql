-- Nomes alinhados às especialidades dos planos (plano_especialidades).
update public.banco_questoes set area = 'Cirurgia' where area = 'Cirurgia Geral';
update public.banco_questoes set area = 'Preventiva' where area = 'Saúde Coletiva / Preventiva';
update public.banco_questoes set especialidade = case especialidade
  when 'Cirurgia Geral' then 'Cirurgia'
  when 'Saúde Coletiva / Preventiva' then 'Preventiva'
  when 'Endocrinologia e metabologia' then 'Endocrinologia e Metabologia'
  when 'Hematologia e hemoterapia' then 'Hematologia'
  when 'Oncologia clínica' then 'Oncologia Clínica'
  when 'Neurologia clínica' then 'Neurologia'
  when 'Geriatria e paliativos' then 'Geriatria'
  else especialidade end;

-- Leitura: matrícula vigente cujo plano inclui a subespecialidade ou a grande área da questão.
drop policy if exists "banco do plano" on public.banco_questoes;
create policy "banco do plano" on public.banco_questoes for select to authenticated using (
  exists (
    select 1 from public.matriculas m
    join public.plano_especialidades pe on pe.plano = m.produto
    where m.user_id = (select auth.uid()) and current_date between m.inicio and m.fim
      and pe.especialidade in (banco_questoes.especialidade, banco_questoes.area)
  )
);

-- Checagem única: o aluno tem matrícula vigente com esse item do menu?
create or replace function public.banco_acesso(p_esp text)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.matriculas m join public.plano_especialidades pe on pe.plano = m.produto
                 where m.user_id = auth.uid() and current_date between m.inicio and m.fim and pe.especialidade = p_esp);
$$;
revoke all on function public.banco_acesso(text) from public, anon;
grant execute on function public.banco_acesso(text) to authenticated;

-- Imagens: só de questões que o aluno pode ler (checagem sem passar pela RLS linha a linha).
create or replace function public.banco_img_ok(p_nome text)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.banco_questoes q
                 join public.plano_especialidades pe on pe.especialidade in (q.especialidade, q.area)
                 join public.matriculas m on m.produto = pe.plano
                 where q.id = split_part(p_nome, '/', 1) and m.user_id = auth.uid() and current_date between m.inicio and m.fim);
$$;
revoke all on function public.banco_img_ok(text) from public, anon;
grant execute on function public.banco_img_ok(text) to authenticated;
drop policy if exists "imagens do banco" on storage.objects;
create policy "imagens do banco" on storage.objects for select to authenticated
  using (bucket_id = 'questoes-img' and public.banco_img_ok(name));

-- Resumo de um item do menu (contagens para os filtros).
drop function if exists public.banco_resumo(text);
create or replace function public.banco_resumo(p_esp text)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare r jsonb;
begin
  if not public.banco_acesso(p_esp) then return jsonb_build_object('total', 0); end if;
  with b as (select especialidade, assunto, instituicao, ano, exame from public.banco_questoes where p_esp in (especialidade, area))
  select jsonb_build_object(
    'total', (select count(*) from b),
    'especialidades', coalesce((select jsonb_agg(jsonb_build_array(especialidade, n) order by especialidade) from (select especialidade, count(*) n from b where especialidade <> p_esp group by 1) x), '[]'),
    'assuntos', coalesce((select jsonb_agg(jsonb_build_array(assunto, n) order by assunto) from (select assunto, count(*) n from b where assunto is not null group by 1) x), '[]'),
    'instituicoes', coalesce((select jsonb_agg(jsonb_build_array(instituicao, n) order by instituicao) from (select instituicao, count(*) n from b where instituicao is not null group by 1) x), '[]'),
    'anos', coalesce((select jsonb_agg(jsonb_build_array(ano, n) order by ano desc) from (select ano, count(*) n from b where ano is not null group by 1) x), '[]'),
    'exames', coalesce((select jsonb_agg(jsonb_build_array(exame, n) order by exame) from (select exame, count(*) n from b where exame is not null group by 1) x), '[]'))
  into r;
  return r;
end $$;

-- Bloco sorteado de questões com filtros, sem repetir as já vistas.
drop function if exists public.banco_bloco(text, text, text, int, text, int, text[]);
create or replace function public.banco_bloco(p_esp text, p_sub text default null, p_assunto text default null, p_instituicao text default null,
  p_ano int default null, p_exame text default null, p_n int default 20, p_excluir text[] default '{}')
returns table (id text, especialidade text, assunto text, subassunto text, exame text, instituicao text, ano int, tipo text,
  enunciado text, alternativas jsonb, gabarito text, imagens text[], comentario text, fonte text, revisor text, data_revisao date)
language plpgsql volatile security definer set search_path = public as $$
begin
  if not public.banco_acesso(p_esp) then return; end if;
  return query
  with ids as (
    select b.id from public.banco_questoes b
    where p_esp in (b.especialidade, b.area)
      and (p_sub is null or b.especialidade = p_sub)
      and (p_assunto is null or b.assunto = p_assunto)
      and (p_instituicao is null or b.instituicao = p_instituicao)
      and (p_ano is null or b.ano = p_ano)
      and (p_exame is null or b.exame = p_exame)
      and not (b.id = any (p_excluir))
    order by random()
    limit least(greatest(p_n, 1), 50))
  select q.id, q.especialidade, q.assunto, q.subassunto, q.exame, q.instituicao, q.ano, q.tipo, q.enunciado, q.alternativas, q.gabarito,
         q.imagens, q.comentario, q.fonte, q.revisor, q.data_revisao
  from public.banco_questoes q join ids using (id);
end $$;
revoke all on function public.banco_resumo(text) from public, anon;
revoke all on function public.banco_bloco(text, text, text, text, int, text, int, text[]) from public, anon;
grant execute on function public.banco_resumo(text) to authenticated;
grant execute on function public.banco_bloco(text, text, text, text, int, text, int, text[]) to authenticated;

-- Privilégio de leitura (a RLS acima limita às questões do plano).
grant select on public.banco_questoes to authenticated;
revoke all on public.banco_questoes from anon;
revoke all on public.banco_origem from anon, authenticated;
