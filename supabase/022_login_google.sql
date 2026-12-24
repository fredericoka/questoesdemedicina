-- 24/12/2026: entrar com Google. O Google manda o nome em full_name/name (não em "nome").
-- Quem entra pelo Google completa o cadastro (perfil, celular, aceite dos termos) na primeira entrada.
create or replace function public.novo_perfil() returns trigger
language plpgsql security definer set search_path = '' as $$
declare m jsonb := coalesce(new.raw_user_meta_data, '{}'::jsonb);
begin
  insert into public.perfis (id, nome, celular, perfil_profissional, termos_versao, termos_aceitos_em, aceita_novidades, novidades_atualizado_em)
  values (
    new.id,
    coalesce(nullif(m->>'nome', ''), nullif(m->>'full_name', ''), nullif(m->>'name', ''), ''),
    nullif(regexp_replace(coalesce(m->>'celular', ''), '[^0-9]', '', 'g'), ''),
    case when m->>'perfil_profissional' in ('estudante', 'medico', 'outro') then m->>'perfil_profissional' end,
    m->>'termos_versao',
    case when m->>'termos_versao' is not null then now() end,
    coalesce((m->>'aceita_novidades')::boolean, false),
    now()
  );
  return new;
end $$;

create or replace function public.completar_cadastro(p_nome text, p_perfil text, p_celular text, p_termos text, p_novidades boolean)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if auth.uid() is null then raise exception 'sem login'; end if;
  if p_perfil not in ('estudante', 'medico', 'outro') then raise exception 'perfil inválido'; end if;
  if coalesce(p_termos, '') = '' then raise exception 'aceite dos termos obrigatório'; end if;
  update public.perfis set
    nome = coalesce(nullif(trim(p_nome), ''), nome),
    perfil_profissional = p_perfil,
    celular = nullif(regexp_replace(coalesce(p_celular, ''), '[^0-9]', '', 'g'), ''),
    termos_versao = p_termos, termos_aceitos_em = now(),
    aceita_novidades = coalesce(p_novidades, false), novidades_atualizado_em = now()
  where id = auth.uid();
end $$;
revoke all on function public.completar_cadastro(text, text, text, text, boolean) from public, anon;
grant execute on function public.completar_cadastro(text, text, text, text, boolean) to authenticated;
