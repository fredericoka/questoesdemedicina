-- Todos os assuntos (focos) e tópicos (subfocos) de cada questão, para filtros finos
-- (ex.: só Dengue, só Artrite Reumatoide) e vários anos de uma vez.
alter table public.banco_questoes add column if not exists focos text[] not null default '{}';
alter table public.banco_questoes add column if not exists topicos text[] not null default '{}';
update public.banco_questoes q set
  focos = coalesce((select array_agg(x) from jsonb_array_elements_text(o.dados->'focos') x), '{}'),
  topicos = coalesce((select array_agg(x) from jsonb_array_elements_text(o.dados->'subfocos') x), '{}')
from public.banco_origem o where o.id = q.id and q.focos = '{}';
-- Questões sem sub-especialidade usam o tema como assunto: incluir no filtro.
update public.banco_questoes set focos = array_prepend(assunto, focos)
where assunto is not null and not (assunto = any (focos));
create index if not exists banco_questoes_focos on public.banco_questoes using gin (focos);
create index if not exists banco_questoes_topicos on public.banco_questoes using gin (topicos);

create or replace function public.banco_resumo(p_esp text)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare r jsonb;
begin
  if not public.banco_acesso(p_esp) then return jsonb_build_object('total', 0); end if;
  with b as (select especialidade, focos, instituicao, ano, exame from public.banco_questoes where p_esp in (especialidade, area))
  select jsonb_build_object(
    'total', (select count(*) from b),
    'especialidades', coalesce((select jsonb_agg(jsonb_build_array(especialidade, n) order by especialidade) from (select especialidade, count(*) n from b where especialidade <> p_esp group by 1) x), '[]'),
    'assuntos', coalesce((select jsonb_agg(jsonb_build_array(f, n) order by f) from (select f, count(*) n from b, unnest(b.focos) f group by 1 having count(*) >= 3) x), '[]'),
    'instituicoes', coalesce((select jsonb_agg(jsonb_build_array(instituicao, n) order by instituicao) from (select instituicao, count(*) n from b where instituicao is not null group by 1) x), '[]'),
    'anos', coalesce((select jsonb_agg(jsonb_build_array(ano, n) order by ano desc) from (select ano, count(*) n from b where ano is not null group by 1) x), '[]'),
    'exames', coalesce((select jsonb_agg(jsonb_build_array(exame, n) order by exame) from (select exame, count(*) n from b where exame is not null group by 1) x), '[]'))
  into r;
  return r;
end $$;

-- Tópicos de um assunto (ex.: Arboviroses -> Dengue, Chikungunya e Zika, Febre Amarela...).
create or replace function public.banco_topicos(p_esp text, p_assunto text)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare r jsonb;
begin
  if not public.banco_acesso(p_esp) then return '[]'; end if;
  select coalesce(jsonb_agg(jsonb_build_array(t, n) order by n desc), '[]') into r from (
    select t, count(*) n from public.banco_questoes q, unnest(q.topicos) t
    where p_esp in (q.especialidade, q.area) and p_assunto = any (q.focos)
    group by 1 having count(*) >= 3) x;
  return r;
end $$;
revoke all on function public.banco_topicos(text, text) from public, anon;
grant execute on function public.banco_topicos(text, text) to authenticated;

drop function if exists public.banco_bloco(text, text, text, text, int, text, int, text[]);
create or replace function public.banco_bloco(p_esp text, p_sub text default null, p_assunto text default null, p_topico text default null,
  p_instituicao text default null, p_anos int[] default null, p_exame text default null, p_n int default 20, p_excluir text[] default '{}')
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
      and (p_instituicao is null or b.instituicao = p_instituicao)
      and (p_anos is null or cardinality(p_anos) = 0 or b.ano = any (p_anos))
      and (p_exame is null or b.exame = p_exame)
      and not (b.id = any (p_excluir))
    order by random()
    limit least(greatest(p_n, 1), 50))
  select q.id, q.especialidade, coalesce(p_topico, p_assunto, q.assunto), q.subassunto, q.exame, q.instituicao, q.ano, q.tipo, q.enunciado,
         q.alternativas, q.gabarito, q.imagens, q.comentario, q.fonte, q.revisor, q.data_revisao
  from public.banco_questoes q join ids using (id);
end $$;
revoke all on function public.banco_bloco(text, text, text, text, text, int[], text, int, text[]) from public, anon;
grant execute on function public.banco_bloco(text, text, text, text, text, int[], text, int, text[]) to authenticated;
