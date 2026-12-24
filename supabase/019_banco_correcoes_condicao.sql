-- Correções de 24/12/2026: tópicos genéricos que tinham virado a condição errada
-- (ex.: "Adrenalina: Via e Dose" na reanimação neonatal virou Anafilaxia; "CCR" = carcinoma de células renais).
create or replace function pg_temp.troca(p_esp text, p_de text, p_para text) returns void language sql as $$
  update public.banco_questoes
     set condicoes = (select coalesce(array_agg(distinct x), '{}') from unnest(array_replace(condicoes, p_de, p_para)) x where x is not null)
   where especialidade = p_esp and p_de = any (condicoes);
$$;
select pg_temp.troca('Neonatologia', 'Anafilaxia', 'Reanimação neonatal');
select pg_temp.troca('Neonatologia', 'Via aérea', 'Reanimação neonatal');
select pg_temp.troca('Endocrinologia pediátrica', 'Vertigem', 'Puberdade precoce');
select pg_temp.troca('Nefrologia pediátrica', 'Pneumonia adquirida na comunidade', 'Infecção do trato urinário');
select pg_temp.troca('Nefrologia pediátrica', 'Febre reumática', 'Glomerulonefrite pós-estreptocócica');
select pg_temp.troca('Urologia', 'Câncer colorretal', 'Câncer de rim');
select pg_temp.troca('Infecção e cuidados pós-operatórios', 'Calendário vacinal', 'Antibioticoprofilaxia cirúrgica');
select pg_temp.troca('Geriatria', 'Economia da saúde', null);
select pg_temp.troca('Emergência e terapia intensiva pediátrica', 'Exames laboratoriais', 'Febre sem sinais localizatórios');
select pg_temp.troca('Emergência e terapia intensiva pediátrica', 'Febre', 'Febre sem sinais localizatórios');
insert into public.banco_cond_oculta values
('Cardiologia', 'Complicações crônicas do diabetes'), ('Cardiologia', 'Doença renal crônica'),
('Oncologia Clínica', 'Cirrose hepática'), ('Medicina intensiva e emergência', 'Declaração de óbito'),
('Cardiologia', 'Feocromocitoma'), ('Cirurgia de cabeça e pescoço', 'Nódulos mamários')
on conflict do nothing;
vacuum analyze public.banco_questoes;
