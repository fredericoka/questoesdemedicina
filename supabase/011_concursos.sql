-- Painel de concursos médicos: coleta automática (fontes oficiais) + conferência humana.
create table if not exists public.concursos (
  id uuid primary key default gen_random_uuid(),
  chave text unique not null,                 -- evita duplicar (fonte + identificador)
  orgao text not null,
  cargo text,
  esfera text check (esfera in ('municipal','estadual','federal','militar')),
  uf text, municipio text, banca text,
  vagas int, salario numeric,
  status text not null default 'previsto'
    check (status in ('previsto','autorizado','edital','inscricoes','prova','resultado','encerrado')),
  inscricoes_ini date, inscricoes_fim date, data_prova date,
  link_edital text,
  fonte_nome text not null, fonte_url text not null, fonte_data date, trecho text,
  situacao text not null default 'pendente' check (situacao in ('pendente','publicado','descartado')),
  conferido_por uuid references auth.users(id), conferido_em timestamptz,
  criado_em timestamptz not null default now(), atualizado_em timestamptz not null default now()
);
create index if not exists concursos_pub on public.concursos (situacao, status);
alter table public.concursos enable row level security;
drop policy if exists conc_ler_pub on public.concursos;
create policy conc_ler_pub on public.concursos for select to anon, authenticated using (situacao = 'publicado');
drop policy if exists conc_ler_eq on public.concursos;
create policy conc_ler_eq on public.concursos for select to authenticated using (public.meu_papel() in ('editor','admin'));
drop policy if exists conc_conferir on public.concursos;
create policy conc_conferir on public.concursos for update to authenticated
  using (public.meu_papel() in ('editor','admin')) with check (public.meu_papel() in ('editor','admin'));
grant select on public.concursos to anon, authenticated;
grant update (orgao,cargo,esfera,uf,municipio,banca,vagas,salario,status,inscricoes_ini,inscricoes_fim,data_prova,link_edital,situacao,conferido_por,conferido_em,atualizado_em)
  on public.concursos to authenticated;
-- inclusão só pelo coletor (service_role)
-- Cadastro manual pela equipe (a partir do edital oficial)
drop policy if exists conc_incluir_eq on public.concursos;
create policy conc_incluir_eq on public.concursos for insert to authenticated with check (public.meu_papel() in ('editor','admin'));
grant insert on public.concursos to authenticated;
grant select, insert, update on public.concursos to service_role;
