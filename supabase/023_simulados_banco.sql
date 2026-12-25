-- 25/12/2026: simulados montados com o banco de provas, por pacote e especialidade.
-- Quantas questões há por especialidade (só as que o aluno pode ler, pelo plano).
create or replace function public.banco_contagem(p_esps text[], p_anos int[] default null)
returns table (esp text, total int) language sql stable security definer set search_path = public as $$
  with e as (select x from unnest(p_esps[1:60]) x where public.banco_acesso(x)),
  c as (select e.x, count(*)::int n from public.banco_questoes b join e on e.x in (b.especialidade, b.area)
        where p_anos is null or cardinality(p_anos) = 0 or b.ano = any (p_anos) group by e.x)
  select e.x, coalesce(c.n, 0) from e left join c using (x);
$$;
revoke all on function public.banco_contagem(text[], int[]) from public, anon;
grant execute on function public.banco_contagem(text[], int[]) to authenticated;

-- Reabrir um simulado: devolve as questões pelos ids, só as que o aluno pode ler.
create or replace function public.banco_por_ids(p_ids text[])
returns table (id text, especialidade text, assunto text, subassunto text, exame text, instituicao text, ano int, tipo text,
  enunciado text, alternativas jsonb, gabarito text, imagens text[], comentario text, fonte text, revisor text, data_revisao date)
language sql stable security definer set search_path = public as $$
  select q.id, q.especialidade, coalesce(q.condicoes[1], q.assunto), q.subassunto, q.exame, q.instituicao, q.ano, q.tipo, q.enunciado,
         q.alternativas, q.gabarito, q.imagens, q.comentario, q.fonte, q.revisor, q.data_revisao
  from public.banco_questoes q
  where q.id = any (p_ids[1:200]) and (public.banco_acesso(q.especialidade) or (q.area is not null and public.banco_acesso(q.area)));
$$;
revoke all on function public.banco_por_ids(text[]) from public, anon;
grant execute on function public.banco_por_ids(text[]) to authenticated;
