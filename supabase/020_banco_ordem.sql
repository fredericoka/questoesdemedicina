-- Ordem do bloco de questões: 'recentes' (ano mais novo primeiro) ou 'aleatoria' (padrão, para o cliente antigo).
drop function if exists public.banco_bloco(text, text, text, text, text, int[], text, int, text[], text, text);
drop function if exists public.banco_bloco(text, text, text, text, text, int[], text, int, text[], text, text, text);
create or replace function public.banco_bloco(p_esp text, p_sub text default null, p_assunto text default null, p_topico text default null,
  p_instituicao text default null, p_anos int[] default null, p_exame text default null, p_n int default 20, p_excluir text[] default '{}',
  p_condicao text default null, p_tema text default null, p_ordem text default 'aleatoria')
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
    order by case when p_ordem = 'recentes' then b.ano end desc nulls last, case when p_ordem = 'recentes' then b.id end, random()
    limit least(greatest(p_n, 1), 50))
  select q.id, q.especialidade, coalesce(case when p_condicao in ('-', '+') then null else p_condicao end, p_topico, p_assunto, q.condicoes[1], q.assunto), q.subassunto, q.exame, q.instituicao, q.ano, q.tipo, q.enunciado,
         q.alternativas, q.gabarito, q.imagens, q.comentario, q.fonte, q.revisor, q.data_revisao
  from public.banco_questoes q join ids using (id)
  order by case when p_ordem = 'recentes' then q.ano end desc nulls last, q.id;
end $$;
revoke all on function public.banco_bloco(text, text, text, text, text, int[], text, int, text[], text, text, text) from public, anon;
grant execute on function public.banco_bloco(text, text, text, text, text, int[], text, int, text[], text, text, text) to authenticated;
