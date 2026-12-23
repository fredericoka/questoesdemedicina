-- QdM QBank — Fase 1 (fundação).
-- QBank: questões AUTORAIS em inglês, separadas do acervo de provas (português, licenciado).
-- Respostas, sessões, marcações e relatos de erro servem aos dois (questao_id é o id da questão em qualquer tabela).

-- Papéis
alter table public.perfis add column if not exists papel text not null default 'aluno'
  check (papel in ('aluno', 'editor', 'revisor_medico', 'admin'));
create or replace function public.meu_papel() returns text language sql stable security definer set search_path = public as $$
  select coalesce((select papel from public.perfis where id = auth.uid()), 'aluno');
$$;
grant execute on function public.meu_papel() to authenticated;
-- O aluno não troca o próprio papel.
create or replace function public.protege_papel() returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.papel is distinct from old.papel and coalesce(current_setting('request.jwt.claim.role', true), '') = 'authenticated'
     and public.meu_papel() <> 'admin' then
    raise exception 'Sem permissão para alterar o papel.';
  end if;
  return new;
end $$;
drop trigger if exists protege_papel on public.perfis;
create trigger protege_papel before update on public.perfis for each row execute function public.protege_papel();

-- Produto QBank (acesso por matrícula, como os demais).
insert into public.planos (sigla, nome, tipo, bloco, carga_horaria)
values ('QBank', 'QdM QBank', 'assinatura', null, null)
on conflict (sigla) do nothing;
create or replace function public.qbank_acesso() returns boolean language sql stable security definer set search_path = public as $$
  select public.meu_papel() in ('editor', 'revisor_medico', 'admin') or exists (
    select 1 from public.matriculas m where m.user_id = auth.uid() and m.produto = 'QBank' and current_date between m.inicio and m.fim);
$$;
grant execute on function public.qbank_acesso() to authenticated;

-- Questões do QBank (inglês)
create table if not exists public.qb_questoes (
  id text primary key,                      -- QA-<especialidade>-<nnnn>
  idioma text not null default 'en',
  area text not null,                       -- ex.: Internal Medicine
  especialidade text not null,              -- ex.: Cardiology
  topico text,                              -- ex.: Acute coronary syndrome
  subtopico text,
  enunciado text not null,                  -- caso clínico + pergunta (vignette)
  alternativas jsonb not null,              -- [{"letra":"A","texto":"…","explicacao":"…"}]
  gabarito text not null check (gabarito ~ '^[A-H]$'),
  explicacao text not null,                 -- explicação da correta (Markdown restrito)
  objetivo_educacional text,
  pontos_chave text[] not null default '{}',
  diferenciais text[] not null default '{}',
  midias jsonb not null default '[]',       -- [{tipo, caminho, legenda, momento}]
  referencias jsonb not null default '[]',  -- [{citacao, doi_ou_url, ano}] — fontes primárias
  dificuldade smallint check (dificuldade between 1 and 5),
  competencia text,                         -- diagnosis, management, mechanism, prevention, ethics…
  status text not null default 'rascunho'
    check (status in ('rascunho', 'revisao_tecnica', 'revisao_medica', 'aprovada', 'publicada', 'despublicada')),
  teste boolean not null default false,     -- conteúdo de demonstração, não validado
  versao int not null default 1,
  autor text,
  revisor text,
  data_revisao date,
  ultima_revisao_cientifica date,
  criado_em timestamptz not null default now(),
  atualizado_em timestamptz not null default now()
);
create index if not exists qb_questoes_esp on public.qb_questoes (especialidade, topico);
create index if not exists qb_questoes_status on public.qb_questoes (status);
alter table public.qb_questoes enable row level security;
drop policy if exists "qbank aluno" on public.qb_questoes;
create policy "qbank aluno" on public.qb_questoes for select to authenticated
  using (public.qbank_acesso() and (status = 'publicada' or public.meu_papel() in ('editor', 'revisor_medico', 'admin')));
drop policy if exists "qbank editorial" on public.qb_questoes;
create policy "qbank editorial" on public.qb_questoes for all to authenticated
  using (public.meu_papel() in ('editor', 'revisor_medico', 'admin'))
  with check (public.meu_papel() in ('editor', 'revisor_medico', 'admin')
              and (status not in ('aprovada', 'publicada') or public.meu_papel() in ('revisor_medico', 'admin')));
grant select, insert, update on public.qb_questoes to authenticated;

create table if not exists public.qb_versoes (
  questao_id text not null references public.qb_questoes(id) on delete cascade,
  versao int not null,
  dados jsonb not null,
  autor uuid default auth.uid(),
  motivo text,
  criado_em timestamptz not null default now(),
  primary key (questao_id, versao)
);
create table if not exists public.qb_revisoes (
  id bigserial primary key,
  questao_id text not null references public.qb_questoes(id) on delete cascade,
  etapa text not null,
  parecer text,
  revisor uuid default auth.uid(),
  criado_em timestamptz not null default now()
);
alter table public.qb_versoes enable row level security;
alter table public.qb_revisoes enable row level security;
drop policy if exists "versoes editorial" on public.qb_versoes;
create policy "versoes editorial" on public.qb_versoes for all to authenticated
  using (public.meu_papel() in ('editor', 'revisor_medico', 'admin')) with check (public.meu_papel() in ('editor', 'revisor_medico', 'admin'));
drop policy if exists "revisoes editorial" on public.qb_revisoes;
create policy "revisoes editorial" on public.qb_revisoes for all to authenticated
  using (public.meu_papel() in ('editor', 'revisor_medico', 'admin')) with check (public.meu_papel() in ('editor', 'revisor_medico', 'admin'));
grant select, insert on public.qb_versoes, public.qb_revisoes to authenticated;
grant usage on sequence public.qb_revisoes_id_seq to authenticated;

-- Versão guardada a cada aprovação/publicação (antes: numera; depois: grava a cópia).
create or replace function public.qb_numera_versao() returns trigger language plpgsql set search_path = public as $$
begin
  if tg_op = 'UPDATE' and old.status in ('aprovada', 'publicada')
     and (old.enunciado is distinct from new.enunciado or old.alternativas is distinct from new.alternativas
          or old.explicacao is distinct from new.explicacao or old.gabarito is distinct from new.gabarito) then
    new.versao := old.versao + 1;
  end if;
  new.atualizado_em := now();
  return new;
end $$;
create or replace function public.qb_guarda_versao() returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.status in ('aprovada', 'publicada') and (tg_op = 'INSERT' or old.status is distinct from new.status or old.versao is distinct from new.versao) then
    insert into public.qb_versoes (questao_id, versao, dados, motivo) values (new.id, new.versao, to_jsonb(new), new.status)
    on conflict (questao_id, versao) do update set dados = excluded.dados, motivo = excluded.motivo, criado_em = now();
  end if;
  return null;
end $$;
drop trigger if exists qb_guarda_versao on public.qb_questoes;
drop trigger if exists qb_numera_versao on public.qb_questoes;
create trigger qb_numera_versao before insert or update on public.qb_questoes for each row execute function public.qb_numera_versao();
create trigger qb_guarda_versao after insert or update on public.qb_questoes for each row execute function public.qb_guarda_versao();

-- Estudo do aluno (QBank e banco de provas)
create table if not exists public.sessoes (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  produto text not null,                    -- 'QBank' ou sigla do plano
  modo text not null check (modo in ('tutor', 'prova', 'revisao', 'personalizado', 'lista')),
  filtros jsonb not null default '{}',
  questoes text[] not null default '{}',
  tempo_limite_s int,
  iniciada_em timestamptz not null default now(),
  finalizada_em timestamptz
);
create table if not exists public.respostas (
  id bigserial primary key,
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  sessao_id uuid references public.sessoes(id) on delete set null,
  questao_id text not null,
  alternativa text,                         -- letra (A–H) ou C/E
  correta boolean not null,
  tempo_ms int,
  eliminadas text[] not null default '{}',
  modo text,
  primeira boolean not null default true,   -- primeira tentativa do aluno nesta questão
  criado_em timestamptz not null default now()
);
create index if not exists respostas_user on public.respostas (user_id, criado_em desc);
create index if not exists respostas_questao on public.respostas (questao_id) where primeira;
create table if not exists public.marcacoes (
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  questao_id text not null,
  marcada boolean not null default false,
  nota text,
  destaques jsonb not null default '[]',
  eliminadas text[] not null default '{}',
  atualizado_em timestamptz not null default now(),
  primary key (user_id, questao_id)
);
create table if not exists public.relatos_erro (
  id bigserial primary key,
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  questao_id text not null,
  tipo text not null,
  texto text,
  status text not null default 'aberto' check (status in ('aberto', 'em_analise', 'resolvido', 'descartado')),
  criado_em timestamptz not null default now()
);
alter table public.sessoes enable row level security;
alter table public.respostas enable row level security;
alter table public.marcacoes enable row level security;
alter table public.relatos_erro enable row level security;

drop policy if exists "sessoes proprias" on public.sessoes;
create policy "sessoes proprias" on public.sessoes for all to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
-- Respostas: só inclusão e leitura das próprias.
drop policy if exists "respostas ler" on public.respostas;
create policy "respostas ler" on public.respostas for select to authenticated using (user_id = (select auth.uid()));
drop policy if exists "respostas incluir" on public.respostas;
create policy "respostas incluir" on public.respostas for insert to authenticated with check (user_id = (select auth.uid()));
drop policy if exists "marcacoes proprias" on public.marcacoes;
create policy "marcacoes proprias" on public.marcacoes for all to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
drop policy if exists "relatos incluir" on public.relatos_erro;
create policy "relatos incluir" on public.relatos_erro for insert to authenticated with check (user_id = (select auth.uid()));
drop policy if exists "relatos ler" on public.relatos_erro;
create policy "relatos ler" on public.relatos_erro for select to authenticated
  using (user_id = (select auth.uid()) or public.meu_papel() in ('editor', 'revisor_medico', 'admin'));
drop policy if exists "relatos tratar" on public.relatos_erro;
create policy "relatos tratar" on public.relatos_erro for update to authenticated
  using (public.meu_papel() in ('editor', 'revisor_medico', 'admin'));

grant select, insert, update on public.sessoes to authenticated;
grant select, insert on public.respostas to authenticated;
grant select, insert, update, delete on public.marcacoes to authenticated;
grant select, insert, update on public.relatos_erro to authenticated;
grant usage on sequence public.respostas_id_seq, public.relatos_erro_id_seq to authenticated;
revoke all on public.sessoes, public.respostas, public.marcacoes, public.relatos_erro, public.qb_questoes, public.qb_versoes, public.qb_revisoes from anon;

-- Ao incluir uma resposta, marca se é a primeira tentativa (o navegador não decide isso).
create or replace function public.resposta_primeira() returns trigger language plpgsql security definer set search_path = public as $$
begin
  new.primeira := not exists (select 1 from public.respostas r where r.user_id = new.user_id and r.questao_id = new.questao_id);
  return new;
end $$;
drop trigger if exists resposta_primeira on public.respostas;
create trigger resposta_primeira before insert on public.respostas for each row execute function public.resposta_primeira();

-- Cópia única do progresso antigo (JSON) para respostas.
insert into public.respostas (user_id, questao_id, alternativa, correta, modo, criado_em)
select p.user_id, d.key, null, coalesce((d.value->>'ok')::boolean, false), 'lista', coalesce(to_timestamp((d.value->>'t')::bigint / 1000.0), p.atualizado_em, now())
from public.progresso p, jsonb_each(coalesce(p.dados->'done', '{}'::jsonb)) d
where jsonb_typeof(d.value) = 'object'
  and not exists (select 1 from public.respostas r where r.user_id = p.user_id and r.questao_id = d.key);
