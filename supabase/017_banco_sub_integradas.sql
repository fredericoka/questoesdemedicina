-- Ginecologia e Obstetrícia separadas (coluna sub, derivada das condições) e "Questões integradas" (2+ condições).
alter table public.banco_questoes add column if not exists sub text;
drop index if exists public.banco_q_area_cob;
drop index if exists public.banco_q_esp_cob;
create index if not exists banco_q_area_cob on public.banco_questoes (area) include (id, especialidade, sub, instituicao, ano, exame, focos, topicos, condicoes, temas);
create index if not exists banco_q_esp_cob on public.banco_questoes (especialidade) include (id, area, sub, instituicao, ano, exame, focos, topicos, condicoes, temas);
drop function if exists public.banco_resumo(text);
create or replace function public.banco_resumo(p_esp text, p_v int default 1)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare r jsonb;
begin
  if not public.banco_acesso(p_esp) then return jsonb_build_object('total', 0); end if;
  with b as (select case when p_v >= 2 then coalesce(sub, especialidade) else especialidade end especialidade, focos, condicoes, instituicao, ano, exame from public.banco_questoes where p_esp in (especialidade, area))
  select jsonb_build_object(
    'total', (select count(*) from b),
    'especialidades', coalesce((select jsonb_agg(jsonb_build_array(especialidade, n) order by especialidade) from (select especialidade, count(*) n from b where especialidade <> p_esp group by 1) x), '[]'),
    'assuntos', coalesce((select jsonb_agg(jsonb_build_array(f, n) order by f) from (select f, count(*) n from b, unnest(b.focos) f group by 1 having count(*) >= 3) x), '[]'),
    'condicoes', coalesce((select jsonb_agg(jsonb_build_array(c, n) order by c) from (select c, count(*) n from b, unnest(b.condicoes) c group by 1 having count(*) >= 3) x), '[]'),
    'integradas', (select count(*) from b where cardinality(b.condicoes) >= 2),
    'sem_condicao', (select count(*) from b where b.condicoes = '{}'),
    'instituicoes', coalesce((select jsonb_agg(jsonb_build_array(instituicao, n) order by instituicao) from (select instituicao, count(*) n from b where instituicao is not null group by 1) x), '[]'),
    'anos', coalesce((select jsonb_agg(jsonb_build_array(ano, n) order by ano desc) from (select ano, count(*) n from b where ano is not null group by 1) x), '[]'),
    'exames', coalesce((select jsonb_agg(jsonb_build_array(exame, n) order by exame) from (select exame, count(*) n from b where exame is not null group by 1) x), '[]'))
  into r;
  return r;
end $$;

revoke all on function public.banco_resumo(text, int) from public, anon;
grant execute on function public.banco_resumo(text, int) to authenticated;

drop function if exists public.banco_bloco(text, text, text, text, text, int[], text, int, text[], text, text);
create or replace function public.banco_bloco(p_esp text, p_sub text default null, p_assunto text default null, p_topico text default null,
  p_instituicao text default null, p_anos int[] default null, p_exame text default null, p_n int default 20, p_excluir text[] default '{}',
  p_condicao text default null, p_tema text default null)
returns table (id text, especialidade text, assunto text, subassunto text, exame text, instituicao text, ano int, tipo text,
  enunciado text, alternativas jsonb, gabarito text, imagens text[], comentario text, fonte text, revisor text, data_revisao date)
language plpgsql volatile security definer set search_path = public as $$
begin
  if not public.banco_acesso(p_esp) then return; end if;
  return query
  with ids as (
    select b.id from public.banco_questoes b
    where p_esp in (b.especialidade, b.area)
      and (p_sub is null or b.especialidade = p_sub or b.sub = p_sub)
      and (p_assunto is null or p_assunto = any (b.focos))
      and (p_topico is null or p_topico = any (b.topicos))
      and (p_condicao is null or (p_condicao = '-' and b.condicoes = '{}') or (p_condicao = '+' and cardinality(b.condicoes) >= 2) or p_condicao = any (b.condicoes))
      and (p_tema is null or p_tema = any (b.temas))
      and (p_instituicao is null or b.instituicao = p_instituicao)
      and (p_anos is null or cardinality(p_anos) = 0 or b.ano = any (p_anos))
      and (p_exame is null or b.exame = p_exame)
      and not (b.id = any (p_excluir))
    order by random()
    limit least(greatest(p_n, 1), 50))
  select q.id, q.especialidade, coalesce(case when p_condicao in ('-', '+') then null else p_condicao end, p_topico, p_assunto, q.condicoes[1], q.assunto), q.subassunto, q.exame, q.instituicao, q.ano, q.tipo, q.enunciado,
         q.alternativas, q.gabarito, q.imagens, q.comentario, q.fonte, q.revisor, q.data_revisao
  from public.banco_questoes q join ids using (id);
end $$;
revoke all on function public.banco_bloco(text, text, text, text, text, int[], text, int, text[], text, text) from public, anon;
grant execute on function public.banco_bloco(text, text, text, text, text, int[], text, int, text[], text, text) to authenticated;
