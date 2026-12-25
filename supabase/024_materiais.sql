-- Materiais de estudo (aba Resumos): resumos, mapas mentais, tabelas e diretrizes (25/12/2026).
-- Cada material tem etiquetas de especialidade (nomes dos itens de menu dos pacotes, os mesmos de plano_especialidades).
-- O aluno só lê o que alguma matrícula ativa libera (banco_acesso); revisor_medico/admin leem tudo.
create table if not exists public.materiais (
  id text primary key,
  tipo text not null check (tipo in ('resumo', 'mapa', 'tabela', 'calendario', 'diretriz')),
  area text not null,
  titulo text not null,
  ano text,
  escopo text,
  dados jsonb not null default '{}',   -- texto, links, colunas/linhas/notas (tabelas)
  esps text[] not null default '{}',
  ordem int not null default 0,
  atualizado timestamptz not null default now()
);
alter table public.materiais enable row level security;
revoke all on public.materiais from anon, authenticated;
grant select on public.materiais to authenticated;
drop policy if exists "materiais do plano" on public.materiais;
create policy "materiais do plano" on public.materiais for select to authenticated using (
  exists (select 1 from unnest(esps) e where public.banco_acesso(e))
  or exists (select 1 from public.perfis p where p.id = auth.uid() and p.papel in ('revisor_medico', 'admin')));
