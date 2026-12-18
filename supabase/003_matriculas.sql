-- Matrículas: um aluno pode ter vários produtos (assinaturas de 1 ou 2 anos e cursos avulsos),
-- cada um com validade própria. Substitui a coluna perfis.plano.

alter table public.planos add column if not exists tipo text not null default 'assinatura'
  check (tipo in ('assinatura', 'curso'));
alter table public.planos add column if not exists bloco text;
alter table public.planos add column if not exists carga_horaria int;

create table if not exists public.matriculas (
  id bigint generated always as identity primary key,
  user_id uuid not null references auth.users(id) on delete cascade,
  produto text not null references public.planos(sigla) on update cascade,
  inicio date not null default current_date,
  fim date not null,
  origem text not null default 'manual',
  criado_em timestamptz not null default now(),
  check (fim >= inicio)
);
create index if not exists matriculas_user on public.matriculas(user_id);
alter table public.matriculas enable row level security;

drop policy if exists "le proprias matriculas" on public.matriculas;
create policy "le proprias matriculas" on public.matriculas for select to authenticated using (user_id = (select auth.uid()));
grant select on public.matriculas to authenticated;

-- Leva os planos já liberados em perfis.plano para matrículas de 1 ano.
insert into public.matriculas (user_id, produto, fim)
select id, plano, current_date + interval '1 year' from public.perfis
where plano is not null
  and not exists (select 1 from public.matriculas m where m.user_id = perfis.id and m.produto = perfis.plano);

-- Questões: liberadas se alguma matrícula vigente do aluno inclui a especialidade.
drop policy if exists "questoes do plano" on public.questoes;
create policy "questoes do plano" on public.questoes for select to authenticated using (
  exists (
    select 1 from public.matriculas m
    join public.plano_especialidades pe on pe.plano = m.produto
    where m.user_id = (select auth.uid()) and current_date between m.inicio and m.fim
      and pe.especialidade = questoes.especialidade
  )
);

drop trigger if exists protege_plano on public.perfis;
drop function if exists public.protege_plano();
alter table public.perfis drop column if exists plano;

-- Atalho para a equipe liberar acesso pelo SQL Editor:
--   select public.liberar('email@aluno.com', 'TEMI', 12);          -- assinatura de 12 meses
--   select public.liberar('email@aluno.com', 'Nefrologia para o Clínico', 12);  -- curso
create or replace function public.liberar(email text, produto text, meses int default 12)
returns text language plpgsql security definer set search_path = '' as $$
declare uid uuid;
begin
  select id into uid from auth.users u where lower(u.email) = lower(liberar.email);
  if uid is null then raise exception 'Nenhuma conta com o e-mail %', email; end if;
  if not exists (select 1 from public.planos p where p.sigla = liberar.produto) then
    raise exception 'Produto inexistente: %', produto;
  end if;
  insert into public.matriculas (user_id, produto, fim) values (uid, produto, current_date + make_interval(months => meses));
  return 'Liberado ' || produto || ' para ' || email || ' até ' || to_char(current_date + make_interval(months => meses), 'DD/MM/YYYY');
end $$;
revoke all on function public.liberar(text, text, int) from public, anon, authenticated;
