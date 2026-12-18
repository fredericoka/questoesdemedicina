-- QdM: estrutura inicial (login, planos, progresso e questões protegidas).
-- Aplicado no projeto Supabase "qdm" (região São Paulo).

-- Planos à venda e especialidades (disciplinas) incluídas em cada um.
create table if not exists public.planos (
  sigla text primary key,
  nome text not null
);
create table if not exists public.plano_especialidades (
  plano text not null references public.planos(sigla) on delete cascade,
  especialidade text not null,
  primary key (plano, especialidade)
);

-- Perfil de cada aluno. O plano é liberado pela equipe no painel do Supabase
-- (por enquanto à mão; depois, automaticamente pelo pagamento).
create table if not exists public.perfis (
  id uuid primary key references auth.users(id) on delete cascade,
  nome text not null default '',
  plano text references public.planos(sigla),
  criado_em timestamptz not null default now()
);

-- Progresso do aluno (questões, flashcards, simulados), guardado como JSON.
create table if not exists public.progresso (
  user_id uuid primary key references auth.users(id) on delete cascade,
  dados jsonb not null default '{}'::jsonb,
  atualizado_em timestamptz not null default now()
);

-- Banco de questões. Só o aluno com plano que inclui a especialidade consegue ler.
create table if not exists public.questoes (
  id text primary key,
  especialidade text not null,
  dados jsonb not null,
  atualizado_em timestamptz not null default now()
);
create index if not exists questoes_especialidade on public.questoes(especialidade);

alter table public.planos enable row level security;
alter table public.plano_especialidades enable row level security;
alter table public.perfis enable row level security;
alter table public.progresso enable row level security;
alter table public.questoes enable row level security;

-- Cria o perfil automaticamente no cadastro, com o nome informado.
create or replace function public.novo_perfil() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  insert into public.perfis (id, nome) values (new.id, coalesce(new.raw_user_meta_data->>'nome', ''));
  return new;
end $$;
drop trigger if exists ao_criar_usuario on auth.users;
create trigger ao_criar_usuario after insert on auth.users for each row execute function public.novo_perfil();

-- O aluno não pode trocar o próprio plano: só o nome.
create or replace function public.protege_plano() returns trigger
language plpgsql set search_path = '' as $$
begin
  if new.plano is distinct from old.plano and coalesce(auth.role(), '') = 'authenticated' then
    raise exception 'O plano só pode ser alterado pela equipe QdM.';
  end if;
  return new;
end $$;
drop trigger if exists protege_plano on public.perfis;
create trigger protege_plano before update on public.perfis for each row execute function public.protege_plano();

-- Políticas de acesso (RLS).
drop policy if exists "planos visiveis" on public.planos;
create policy "planos visiveis" on public.planos for select to anon, authenticated using (true);
drop policy if exists "especialidades visiveis" on public.plano_especialidades;
create policy "especialidades visiveis" on public.plano_especialidades for select to anon, authenticated using (true);

drop policy if exists "le proprio perfil" on public.perfis;
create policy "le proprio perfil" on public.perfis for select to authenticated using (id = (select auth.uid()));
drop policy if exists "edita proprio perfil" on public.perfis;
create policy "edita proprio perfil" on public.perfis for update to authenticated using (id = (select auth.uid())) with check (id = (select auth.uid()));

drop policy if exists "le proprio progresso" on public.progresso;
create policy "le proprio progresso" on public.progresso for select to authenticated using (user_id = (select auth.uid()));
drop policy if exists "cria proprio progresso" on public.progresso;
create policy "cria proprio progresso" on public.progresso for insert to authenticated with check (user_id = (select auth.uid()));
drop policy if exists "edita proprio progresso" on public.progresso;
create policy "edita proprio progresso" on public.progresso for update to authenticated using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));

drop policy if exists "questoes do plano" on public.questoes;
create policy "questoes do plano" on public.questoes for select to authenticated using (
  exists (
    select 1 from public.perfis p
    join public.plano_especialidades pe on pe.plano = p.plano
    where p.id = (select auth.uid()) and pe.especialidade = questoes.especialidade
  )
);

-- Acesso pela API (a criação automática está desligada no projeto).
grant select on public.planos, public.plano_especialidades to anon, authenticated;
grant select, update (nome) on public.perfis to authenticated;
grant select, insert, update on public.progresso to authenticated;
grant select on public.questoes to authenticated;
