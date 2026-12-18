-- Cadastro conforme a LGPD: dados mínimos no cadastro; CPF só na primeira compra.
alter table public.perfis add column if not exists celular text;
alter table public.perfis add column if not exists perfil_profissional text
  check (perfil_profissional in ('estudante', 'medico', 'outro'));
alter table public.perfis add column if not exists termos_versao text;
alter table public.perfis add column if not exists termos_aceitos_em timestamptz;
alter table public.perfis add column if not exists aceita_novidades boolean not null default false;
alter table public.perfis add column if not exists novidades_atualizado_em timestamptz;
alter table public.perfis add column if not exists cpf text check (cpf ~ '^[0-9]{11}$');
create unique index if not exists perfis_cpf_unico on public.perfis(cpf) where cpf is not null;

create or replace function public.novo_perfil() returns trigger
language plpgsql security definer set search_path = '' as $$
declare m jsonb := coalesce(new.raw_user_meta_data, '{}'::jsonb);
begin
  insert into public.perfis (id, nome, celular, perfil_profissional, termos_versao, termos_aceitos_em, aceita_novidades, novidades_atualizado_em)
  values (
    new.id,
    coalesce(m->>'nome', ''),
    nullif(regexp_replace(coalesce(m->>'celular', ''), '[^0-9]', '', 'g'), ''),
    case when m->>'perfil_profissional' in ('estudante', 'medico', 'outro') then m->>'perfil_profissional' end,
    m->>'termos_versao',
    case when m->>'termos_versao' is not null then now() end,
    coalesce((m->>'aceita_novidades')::boolean, false),
    now()
  );
  return new;
end $$;

-- O aluno pode corrigir nome, celular e a autorização de novidades. CPF e aceite dos termos
-- são gravados por funções próprias (compra e novo aceite), não por edição livre.
revoke update on public.perfis from authenticated;
grant update (nome, celular, aceita_novidades, novidades_atualizado_em) on public.perfis to authenticated;
