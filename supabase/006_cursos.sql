-- Cursos de atualização (Educação Continuada): aulas, materiais, questões, registro do percurso
-- do aluno e avaliação final corrigida no servidor.

alter table public.planos add column if not exists prazo_minimo_dias int;
alter table public.planos add column if not exists nota_minima int not null default 70;
alter table public.planos add column if not exists questoes_final int;

-- Matrícula vigente no produto (usada pelas políticas e funções abaixo).
create or replace function public.matriculado(p_produto text)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.matriculas m
    where m.user_id = auth.uid() and m.produto = p_produto and current_date between m.inicio and m.fim);
$$;
revoke all on function public.matriculado(text) from public;
grant execute on function public.matriculado(text) to authenticated;

-- Aulas. materiais: [{tipo, titulo, minutos, arquivo?, url?, pendente?}]
--   arquivo = caminho no armazenamento privado "cursos"; url = documento oficial público.
create table if not exists public.curso_aulas (
  produto text not null references public.planos(sigla) on update cascade on delete cascade,
  ordem int not null,
  titulo text not null,
  resumo text,
  materiais jsonb not null default '[]',
  primary key (produto, ordem)
);
alter table public.curso_aulas enable row level security;
drop policy if exists "aulas publicas" on public.curso_aulas;
create policy "aulas publicas" on public.curso_aulas for select to anon, authenticated using (true);
grant select on public.curso_aulas to anon, authenticated;

-- Questões: pré-avaliação, fixação (por aula) e banco da avaliação final.
create table if not exists public.curso_questoes (
  id text primary key,
  produto text not null references public.planos(sigla) on update cascade on delete cascade,
  tipo text not null check (tipo in ('pre', 'fixacao', 'final')),
  aula int,
  enunciado text not null,
  alternativas jsonb not null,
  correta int not null,
  comentario text,
  fonte text not null,
  atualizado_em timestamptz not null default now()
);
create index if not exists curso_questoes_prod on public.curso_questoes(produto, tipo);
alter table public.curso_questoes enable row level security;
-- O aluno lê pré-avaliação e fixação; o banco da prova final só é acessado pelas funções.
drop policy if exists "questoes do curso" on public.curso_questoes;
create policy "questoes do curso" on public.curso_questoes for select to authenticated
  using (tipo in ('pre', 'fixacao') and public.matriculado(produto));
grant select on public.curso_questoes to authenticated;

-- Registro do percurso (somente inclusão): acessos, pré-avaliação, aulas e fixação.
create table if not exists public.curso_eventos (
  id bigint generated always as identity primary key,
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  produto text not null references public.planos(sigla) on update cascade,
  tipo text not null check (tipo in ('acesso', 'pre', 'aula_inicio', 'fixacao', 'aula_concluida')),
  aula int,
  dados jsonb,
  criado_em timestamptz not null default now()
);
create index if not exists curso_eventos_user on public.curso_eventos(user_id, produto);
alter table public.curso_eventos enable row level security;
drop policy if exists "le proprios eventos" on public.curso_eventos;
create policy "le proprios eventos" on public.curso_eventos for select to authenticated using (user_id = (select auth.uid()));
drop policy if exists "registra proprios eventos" on public.curso_eventos;
create policy "registra proprios eventos" on public.curso_eventos for insert to authenticated
  with check (user_id = (select auth.uid()) and public.matriculado(produto));
grant select, insert on public.curso_eventos to authenticated;

-- Avaliação final: tentativas criadas e corrigidas apenas pelas funções.
create table if not exists public.curso_provas (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  produto text not null references public.planos(sigla) on update cascade,
  questoes jsonb not null,           -- [{id, ordem:[índices originais na ordem exibida]}]
  respostas jsonb,
  iniciada_em timestamptz not null default now(),
  entregue_em timestamptz,
  acertos int, total int, nota int, aprovado boolean
);
create index if not exists curso_provas_user on public.curso_provas(user_id, produto);
alter table public.curso_provas enable row level security;
drop policy if exists "le proprias provas" on public.curso_provas;
create policy "le proprias provas" on public.curso_provas for select to authenticated using (user_id = (select auth.uid()));
grant select (id, produto, iniciada_em, entregue_em, acertos, total, nota, aprovado) on public.curso_provas to authenticated;

-- Situação do aluno para a prova final.
create or replace function public.situacao_final(p_produto text)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare n_aulas int; n_ok int; ini date; prazo int; libera date; banco int; n int; pre_ok boolean; tem_pre boolean;
begin
  if not public.matriculado(p_produto) then raise exception 'Sem matrícula vigente neste curso.'; end if;
  select count(*) into n_aulas from public.curso_aulas where produto = p_produto;
  select count(distinct aula) into n_ok from public.curso_eventos
    where user_id = auth.uid() and produto = p_produto and tipo = 'aula_concluida';
  select min(inicio) into ini from public.matriculas
    where user_id = auth.uid() and produto = p_produto and current_date between inicio and fim;
  select coalesce(p.prazo_minimo_dias, 0), coalesce(p.questoes_final, p.carga_horaria / 2, 10)
    into prazo, n from public.planos p where p.sigla = p_produto;
  libera := ini + prazo;
  select count(*) into banco from public.curso_questoes where produto = p_produto and tipo = 'final';
  select exists (select 1 from public.curso_questoes where produto = p_produto and tipo = 'pre') into tem_pre;
  select exists (select 1 from public.curso_eventos where user_id = auth.uid() and produto = p_produto and tipo = 'pre') into pre_ok;
  return jsonb_build_object('aulas', n_aulas, 'concluidas', n_ok, 'libera_em', libera,
    'questoes', least(n, banco), 'banco_pronto', banco >= n, 'pre_ok', pre_ok or not tem_pre,
    'pode', n_aulas > 0 and n_ok >= n_aulas and current_date >= libera and banco >= n and (pre_ok or not tem_pre));
end $$;
revoke all on function public.situacao_final(text) from public;
grant execute on function public.situacao_final(text) to authenticated;

-- Inicia (ou retoma) uma tentativa: sorteia as questões e embaralha as alternativas.
create or replace function public.iniciar_prova(p_produto text)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare sit jsonb; pid uuid; qs jsonb;
begin
  sit := public.situacao_final(p_produto);
  if not (sit->>'pode')::boolean then raise exception 'A avaliação final ainda não está liberada.'; end if;
  select id, questoes into pid, qs from public.curso_provas
    where user_id = auth.uid() and produto = p_produto and entregue_em is null order by iniciada_em desc limit 1;
  if pid is null then
    select jsonb_agg(jsonb_build_object('id', q.id, 'ordem',
        (select jsonb_agg(i order by random()) from generate_series(0, jsonb_array_length(q.alternativas) - 1) i)))
      into qs
      from (select id, alternativas from public.curso_questoes
            where produto = p_produto and tipo = 'final' order by random() limit (sit->>'questoes')::int) q;
    insert into public.curso_provas (user_id, produto, questoes) values (auth.uid(), p_produto, qs) returning id into pid;
  end if;
  return jsonb_build_object('id', pid, 'questoes', (
    select jsonb_agg(jsonb_build_object('id', q.id, 'enunciado', q.enunciado,
      'alternativas', (select jsonb_agg(q.alternativas -> (o.v)::int order by o.n)
                       from jsonb_array_elements_text(x.item -> 'ordem') with ordinality o(v, n)))
      order by x.n)
    from jsonb_array_elements(qs) with ordinality x(item, n)
    join public.curso_questoes q on q.id = x.item ->> 'id'));
end $$;
revoke all on function public.iniciar_prova(text) from public;
grant execute on function public.iniciar_prova(text) to authenticated;

-- Entrega: p_respostas = [índice da alternativa marcada, na ordem exibida, ou null].
create or replace function public.entregar_prova(p_prova uuid, p_respostas jsonb)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare pr public.curso_provas; ac int := 0; tot int; mn int; nt int;
begin
  select * into pr from public.curso_provas where id = p_prova and user_id = auth.uid();
  if pr.id is null then raise exception 'Prova não encontrada.'; end if;
  if pr.entregue_em is not null then raise exception 'Esta tentativa já foi entregue.'; end if;
  tot := jsonb_array_length(pr.questoes);
  select count(*) into ac
    from jsonb_array_elements(pr.questoes) with ordinality x(item, n)
    join public.curso_questoes q on q.id = x.item ->> 'id'
    where jsonb_typeof(p_respostas -> (x.n - 1)::int) = 'number'
      and ((x.item -> 'ordem') -> ((p_respostas ->> (x.n - 1)::int)::int))::int = q.correta;
  select nota_minima into mn from public.planos where sigla = pr.produto;
  nt := round(ac * 100.0 / greatest(tot, 1));
  update public.curso_provas set respostas = p_respostas, entregue_em = now(), acertos = ac, total = tot,
    nota = nt, aprovado = nt >= mn where id = pr.id;
  return jsonb_build_object('acertos', ac, 'total', tot, 'nota', nt, 'aprovado', nt >= mn, 'minima', mn);
end $$;
revoke all on function public.entregar_prova(uuid, jsonb) from public;
grant execute on function public.entregar_prova(uuid, jsonb) to authenticated;

-- Armazenamento privado dos materiais: só lê quem tem matrícula vigente no curso do arquivo.
insert into storage.buckets (id, name, public) values ('cursos', 'cursos', false) on conflict (id) do nothing;
drop policy if exists "materiais do curso" on storage.objects;
create policy "materiais do curso" on storage.objects for select to authenticated using (
  bucket_id = 'cursos' and exists (
    select 1 from public.curso_aulas a
    where public.matriculado(a.produto)
      and a.materiais @> jsonb_build_array(jsonb_build_object('arquivo', storage.objects.name))));
