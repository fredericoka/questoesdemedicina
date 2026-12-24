-- Classificação por condição (ex.: Dengue, Asma, Pré-eclâmpsia) e tema (Diagnóstico, Tratamento...).
-- Não apaga focos/topicos: as colunas novas são derivadas deles (e do enunciado, quando não há tópico específico).
alter table public.banco_questoes add column if not exists condicoes text[] not null default '{}';
alter table public.banco_questoes add column if not exists temas text[] not null default '{}';

-- Mapa tópico/assunto -> condição (fonte da classificação; reaplicável a questões novas).
create table if not exists public.banco_mapa_condicao (
  tipo text not null check (tipo in ('topico', 'foco')),
  valor text not null,
  condicao text not null,
  primary key (tipo, valor));
alter table public.banco_mapa_condicao enable row level security;
revoke all on public.banco_mapa_condicao from anon, authenticated;

-- Classifica as questões ainda sem condição a partir do mapa (tópicos primeiro; se nenhum for específico, assuntos).
create or replace function public.banco_classificar() returns int
language plpgsql security definer set search_path = public as $$
declare n int;
begin
  with c as (
    select q.id, coalesce(
      (select array_agg(distinct m.condicao) from unnest(q.topicos) t join banco_mapa_condicao m on m.tipo = 'topico' and m.valor = t),
      (select array_agg(distinct m.condicao) from unnest(q.focos) f join banco_mapa_condicao m on m.tipo = 'foco' and m.valor = f)) cs
    from banco_questoes q where q.condicoes = '{}')
  update banco_questoes q set condicoes = c.cs from c where c.id = q.id and c.cs is not null;
  get diagnostics n = row_count;
  return n;
end $$;
revoke all on function public.banco_classificar() from public, anon, authenticated;

drop index if exists public.banco_q_area_cob;
drop index if exists public.banco_q_esp_cob;
create index if not exists banco_q_area_cob on public.banco_questoes (area) include (id, especialidade, instituicao, ano, exame, focos, topicos, condicoes, temas);
create index if not exists banco_q_esp_cob on public.banco_questoes (especialidade) include (id, area, instituicao, ano, exame, focos, topicos, condicoes, temas);

create or replace function public.banco_resumo(p_esp text)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare r jsonb;
begin
  if not public.banco_acesso(p_esp) then return jsonb_build_object('total', 0); end if;
  with b as (select especialidade, focos, condicoes, instituicao, ano, exame from public.banco_questoes where p_esp in (especialidade, area))
  select jsonb_build_object(
    'total', (select count(*) from b),
    'especialidades', coalesce((select jsonb_agg(jsonb_build_array(especialidade, n) order by especialidade) from (select especialidade, count(*) n from b where especialidade <> p_esp group by 1) x), '[]'),
    'assuntos', coalesce((select jsonb_agg(jsonb_build_array(f, n) order by f) from (select f, count(*) n from b, unnest(b.focos) f group by 1 having count(*) >= 3) x), '[]'),
    'condicoes', coalesce((select jsonb_agg(jsonb_build_array(c, n) order by c) from (select c, count(*) n from b, unnest(b.condicoes) c group by 1 having count(*) >= 3) x), '[]'),
    'sem_condicao', (select count(*) from b where b.condicoes = '{}'),
    'instituicoes', coalesce((select jsonb_agg(jsonb_build_array(instituicao, n) order by instituicao) from (select instituicao, count(*) n from b where instituicao is not null group by 1) x), '[]'),
    'anos', coalesce((select jsonb_agg(jsonb_build_array(ano, n) order by ano desc) from (select ano, count(*) n from b where ano is not null group by 1) x), '[]'),
    'exames', coalesce((select jsonb_agg(jsonb_build_array(exame, n) order by exame) from (select exame, count(*) n from b where exame is not null group by 1) x), '[]'))
  into r;
  return r;
end $$;

-- Temas de uma condição (ex.: Dengue -> Diagnóstico, Tratamento, Complicações...).
create or replace function public.banco_temas(p_esp text, p_condicao text)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare r jsonb;
begin
  if not public.banco_acesso(p_esp) then return '[]'; end if;
  select coalesce(jsonb_agg(jsonb_build_array(t, n) order by n desc), '[]') into r from (
    select t, count(*) n from public.banco_questoes q, unnest(q.temas) t
    where p_esp in (q.especialidade, q.area) and p_condicao = any (q.condicoes)
    group by 1 having count(*) >= 3) x;
  return r;
end $$;
revoke all on function public.banco_temas(text, text) from public, anon;
grant execute on function public.banco_temas(text, text) to authenticated;

drop function if exists public.banco_bloco(text, text, text, text, text, int[], text, int, text[]);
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
      and (p_sub is null or b.especialidade = p_sub)
      and (p_assunto is null or p_assunto = any (b.focos))
      and (p_topico is null or p_topico = any (b.topicos))
      and (p_condicao is null or (p_condicao = '-' and b.condicoes = '{}') or p_condicao = any (b.condicoes))
      and (p_tema is null or p_tema = any (b.temas))
      and (p_instituicao is null or b.instituicao = p_instituicao)
      and (p_anos is null or cardinality(p_anos) = 0 or b.ano = any (p_anos))
      and (p_exame is null or b.exame = p_exame)
      and not (b.id = any (p_excluir))
    order by random()
    limit least(greatest(p_n, 1), 50))
  select q.id, q.especialidade, coalesce(nullif(p_condicao, '-'), p_topico, p_assunto, q.condicoes[1], q.assunto), q.subassunto, q.exame, q.instituicao, q.ano, q.tipo, q.enunciado,
         q.alternativas, q.gabarito, q.imagens, q.comentario, q.fonte, q.revisor, q.data_revisao
  from public.banco_questoes q join ids using (id);
end $$;
revoke all on function public.banco_bloco(text, text, text, text, text, int[], text, int, text[], text, text) from public, anon;
grant execute on function public.banco_bloco(text, text, text, text, text, int[], text, int, text[], text, text) to authenticated;
