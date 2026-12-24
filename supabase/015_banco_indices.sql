-- Índices de cobertura: o sorteio do banco (banco_bloco/banco_resumo) passa a ler só o índice (7,8 s -> ~40 ms).
create index if not exists banco_q_area_cob on public.banco_questoes (area) include (id, especialidade, instituicao, ano, exame, focos, topicos);
create index if not exists banco_q_esp_cob on public.banco_questoes (especialidade) include (id, area, instituicao, ano, exame, focos, topicos);
vacuum analyze public.banco_questoes;
