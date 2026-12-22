-- Banco de questões de provas (acervo licenciado). Tabela fechada: sem política de leitura,
-- só a chave de serviço acessa até o novo carregamento do site ficar pronto.
create table if not exists public.banco_questoes (
  id text primary key,
  area text not null,             -- grande área (menus de R1, Revalida, ENAMED)
  especialidade text not null,    -- subespecialidade (menus R+) ou a própria área
  assunto text,
  subassunto text,
  exame text,                     -- R1, R3, ENARE/ENAMED, Revalida
  instituicao text,
  ano int,
  prova text,                     -- nome do caderno
  tipo text not null,             -- mc (múltipla escolha) ou ce (certo/errado)
  enunciado text not null,
  alternativas jsonb,             -- lista de textos (mc)
  gabarito text not null,         -- letra (mc) ou C/E (ce)
  imagens text[] not null default '{}',  -- caminhos no armazenamento privado questoes-img
  comentario text,                -- comentário próprio do QdM (com fonte primária)
  fonte text,
  revisor text,
  data_revisao date,
  atualizado_em timestamptz not null default now()
);
create index if not exists banco_questoes_area on public.banco_questoes (area);
create index if not exists banco_questoes_esp on public.banco_questoes (especialidade);
create index if not exists banco_questoes_ano on public.banco_questoes (ano);
alter table public.banco_questoes enable row level security;

-- Referência de origem (código e comentários originais), só para conferência interna. Nunca exibida.
create table if not exists public.banco_origem (
  id text primary key references public.banco_questoes(id) on delete cascade,
  ref text not null,
  dados jsonb
);
alter table public.banco_origem enable row level security;

insert into storage.buckets (id, name, public) values ('questoes-img', 'questoes-img', false)
on conflict (id) do nothing;
