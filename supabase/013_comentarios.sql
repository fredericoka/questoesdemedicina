-- Geração de comentários próprios (kit em comentarios/): controle de lotes, para duas pessoas não comentarem a mesma questão.
create table if not exists public.comentario_lotes (
  lote text not null,
  questao_id text not null references public.banco_questoes(id) on delete cascade,
  responsavel text not null,
  criado_em timestamptz not null default now(),
  importado_em timestamptz,
  divergencia text,           -- quando o comentário discorda do gabarito oficial
  primary key (lote, questao_id)
);
create index if not exists comentario_lotes_q on public.comentario_lotes (questao_id);
alter table public.comentario_lotes enable row level security;   -- só as ferramentas (service role / SQL) usam
alter table public.banco_questoes add column if not exists comentario_gerado_por text;
alter table public.banco_questoes add column if not exists comentario_em timestamptz;
