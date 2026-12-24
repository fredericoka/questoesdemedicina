-- Pedidos de revisão de comentários feitos pelos alunos.
create table if not exists public.pedidos_revisao (
  id bigint generated always as identity primary key,
  questao_id text not null,
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  motivo text not null check (length(motivo) between 3 and 2000),
  situacao text not null default 'aberto' check (situacao in ('aberto','corrigido','mantido')),
  resposta text,
  criado_em timestamptz not null default now(),
  resolvido_em timestamptz
);
create index if not exists pedidos_revisao_q on public.pedidos_revisao (questao_id);
alter table public.pedidos_revisao enable row level security;
drop policy if exists pr_incluir on public.pedidos_revisao;
create policy pr_incluir on public.pedidos_revisao for insert to authenticated with check (user_id = auth.uid());
drop policy if exists pr_ler on public.pedidos_revisao;
create policy pr_ler on public.pedidos_revisao for select to authenticated
  using (user_id = auth.uid() or public.meu_papel() in ('editor','revisor_medico','admin'));
drop policy if exists pr_editar on public.pedidos_revisao;
create policy pr_editar on public.pedidos_revisao for update to authenticated
  using (public.meu_papel() in ('editor','revisor_medico','admin')) with check (public.meu_papel() in ('editor','revisor_medico','admin'));
grant select, insert on public.pedidos_revisao to authenticated;
grant update (situacao, resposta, resolvido_em) on public.pedidos_revisao to authenticated;
