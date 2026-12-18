-- Troca de plano/curso pelo próprio aluno: até 7 dias após a compra, uma única vez,
-- para produto do mesmo tipo (assinatura por assinatura, curso por curso).
-- A validade original é mantida. Com preços definidos, acrescentar a regra de valor igual ou menor.
alter table public.matriculas add column if not exists trocado_de text;
alter table public.matriculas add column if not exists trocado_em timestamptz;

create or replace function public.trocar_produto(de text, para text)
returns text language plpgsql security definer set search_path = '' as $$
declare m public.matriculas; t_de text; t_para text;
begin
  select * into m from public.matriculas
   where user_id = auth.uid() and produto = de and current_date <= fim
   order by criado_em desc limit 1;
  if m.id is null then raise exception 'Você não tem esse produto ativo.'; end if;
  if m.trocado_de is not null then raise exception 'Este produto já foi trocado uma vez.'; end if;
  if m.criado_em < now() - interval '7 days' then raise exception 'O prazo de troca (7 dias após a compra) terminou.'; end if;
  select tipo into t_de from public.planos where sigla = de;
  select tipo into t_para from public.planos where sigla = para;
  if t_para is null then raise exception 'Produto inexistente.'; end if;
  if t_de is distinct from t_para then raise exception 'A troca precisa ser entre produtos do mesmo tipo.'; end if;
  if exists (select 1 from public.matriculas x where x.user_id = auth.uid() and x.produto = para and current_date <= x.fim) then
    raise exception 'Você já tem esse produto.';
  end if;
  update public.matriculas set produto = para, trocado_de = de, trocado_em = now() where id = m.id;
  return 'Troca feita: ' || de || ' → ' || para;
end $$;
revoke all on function public.trocar_produto(text, text) from public, anon;
grant execute on function public.trocar_produto(text, text) to authenticated;
