-- Agenda diária do coletor de concursos (07:20 de Brasília = 10:20 UTC).
-- O segredo fica no Vault (nome 'coletor_segredo') e na função (COLETOR_SEGREDO).
create extension if not exists pg_cron;
create extension if not exists pg_net;
select cron.unschedule('coletar-concursos') where exists (select 1 from cron.job where jobname = 'coletar-concursos');
select cron.schedule('coletar-concursos', '20 10 * * *', $$
  select net.http_post(
    url := 'https://xpxwigkpbypavytxrvxl.supabase.co/functions/v1/coletar-concursos',
    headers := jsonb_build_object('content-type', 'application/json',
      'x-coletor', (select decrypted_secret from vault.decrypted_secrets where name = 'coletor_segredo')),
    body := '{}'::jsonb, timeout_milliseconds := 120000);
$$);
