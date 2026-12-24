-- 24/12/2026: esfera "distrital" (DF) e fonte oficial/link opcionais no cadastro manual e na planilha.
alter table public.concursos drop constraint if exists concursos_esfera_check;
alter table public.concursos add constraint concursos_esfera_check check (esfera in ('municipal','estadual','distrital','federal','militar'));
alter table public.concursos alter column fonte_nome drop not null, alter column fonte_url drop not null;

-- Edição pela equipe também dos campos de fonte
grant update (fonte_nome, fonte_url, fonte_data) on public.concursos to authenticated;
