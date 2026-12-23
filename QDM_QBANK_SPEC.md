# QdM QBank — Especificação e plano de implementação

Versão 0.2 · 23/12/2026 · Plano aprovado em 23/12/2026. Fase 1 em andamento.

> **Nome público (23/12/2026): Evolve & Rise** — "Challenge your limits." O termo "QBank" não aparece para o aluno (é genérico e usado por concorrentes); continua só nos nomes internos (`qb_questoes`, `js/qbank/`).
>
> **Decisão de idioma (23/12/2026).** O QBank é um produto **em inglês**, com **questões e comentários autorais**.
> Público: médicos e estudantes brasileiros que vão fazer o USMLE e brasileiros que querem treinar a matéria das provas daqui em inglês.
> O acervo comprado de provas brasileiras **continua em português** e **não será traduzido**: ele fica na área de provas que já existe.
> O restante do site (página inicial, planos, painel geral) continua em português. Só a área do QBank (menus, botões, questões, comentários e resultados) fica em inglês.

O QBank é a evolução do banco de questões do QdM para uma plataforma de treino focada em raciocínio clínico.
A inspiração pedagógica vem dos grandes bancos internacionais, mas o produto é autoral, com identidade própria do QdM.
Este documento descreve primeiro o que já existe, para aproveitar o que funciona e só construir o que falta.

---

## 1. Diagnóstico da arquitetura atual

### 1.1 Tecnologia

| Camada | Hoje | Observação |
|---|---|---|
| Site | Um único `index.html` (≈1.740 linhas): HTML, CSS e JavaScript puro, sem framework e sem etapa de build | É simples de publicar, mas o arquivo já está no limite de manutenção confortável |
| Hospedagem | Vercel, arquivos estáticos. `main` publica no ar; o ramo de trabalho gera a prévia | Não há funções de servidor na Vercel |
| Backend | Supabase (projeto `qdm`, São Paulo): Postgres com RLS, login por e-mail, armazenamento privado e funções SQL (RPC) | Toda regra de acesso fica no banco |
| Biblioteca | `vendor/supabase-2.120.1.js`, com a versão fixada | Já atende à exigência do futuro login por passkey |
| Conteúdo | Questões autorais em `questoes/*.json`, enviadas por scripts Python em `ferramentas/` | Não existe painel editorial |
| Identidade | Lexend, azul #0B3C5D, dourado #D9A21B, modo claro e escuro | Deve ser mantida |

### 1.2 Dados existentes

| Tabela | Conteúdo | Situação |
|---|---|---|
| `planos`, `plano_especialidades`, `matriculas` | Assinaturas e cursos avulsos, com validade | Base do controle de acesso, a ser reaproveitada |
| `perfis` | Nome do aluno | Ainda não guarda o papel do usuário (aluno, editor, revisor) |
| `questoes` | 29 questões autorais com fonte e revisor | O site carrega todas de uma vez, o que só serve para poucas questões |
| `banco_questoes` (+ `banco_origem`) | 88.818 questões de provas, com acervo licenciado e imagens privadas | Carregamento sob demanda, filtros por área, assunto, tópico, instituição, ano e prova. **Ainda sem comentários próprios** |
| `progresso` | **Um único JSON por aluno**, com as questões feitas, flashcards e simulados | **Principal limitação**: não permite estatística por questão, psicometria nem histórico confiável |
| `curso_*` | Cursos da Educação Continuada, com prova final corrigida no servidor | O padrão de prova corrigida no servidor pode ser reaproveitado no Modo Prova |

### 1.3 Funcionalidades que já existem e serão aproveitadas

- Lista de questões por assunto, com gabarito e comentário logo após responder. É praticamente o **Modo Tutor**.
- Filtros do banco de provas, com blocos sorteados de 20 questões sem repetir as já vistas.
- **Eliminação de alternativas**, arrastando no celular ou com o botão direito no computador. Hoje ela não é salva.
- Cabeçalho com instituição, prova e ano.
- Simulados, flashcards, resumos e um painel com percentual de acertos por especialidade. Tudo isso é calculado no navegador a partir do JSON de progresso.
- Modo claro e escuro, menu lateral e controle de acesso por plano, tanto nas questões quanto nas imagens.

### 1.4 Restrições que não mudam

- Toda questão tem fonte. Comentários médicos citam **apenas fontes primárias**: diretrizes, artigos, legislação e documentos oficiais. Nunca cursinhos.
- Sem revisor, a questão aparece como "pendente de revisão médica". No lançamento, `MOSTRAR_PENDENTES = false`.
- **Acervo licenciado:**
  - O arquivo bruto nunca é redistribuído, publicado para download nem enviado ao repositório.
  - Os comentários gerados por IA do fornecedor ficam só em `banco_origem`, para uso interno, e **não servem de base para os nossos comentários**.
- A IA não publica conteúdo médico sem validação humana.
- Chaves de API ficam só no servidor.
- `DATA.specs` só cresce no fim.

---

## 2. Arquitetura proposta

### 2.1 Princípios

1. **Evoluir, não reescrever.** O site continua estático, sem build e na Vercel. O Supabase continua sendo o backend.
2. **Código novo em módulos.** Todo o QBank nasce em arquivos separados (`js/qbank/…`). A divisão do `index.html` atual em módulos fica para o início da Fase 2, sem mudar o visual. A divisão em módulos usa JavaScript nativo (`<script type="module">`), sem ferramenta de build:
   - `js/qbank/sessao.js`, `js/qbank/player.js`, `js/qbank/painel.js` e `js/admin/*.js`.
   - O CSS fica em `css/`.
   - Feito por etapas, sem mudar o visual.
3. **Tabela própria para o QBank** (`qb_questoes`, em inglês e autoral), separada do acervo de provas (`banco_questoes`, em português). As tabelas de estudo (`sessoes`, `respostas`, `marcacoes`, `relatos_erro`) servem às duas.
4. **Cada resposta vira uma linha** numa tabela própria, em vez de ficar no JSON de progresso. Isso viabiliza o painel, o caderno de erros, a psicometria e a IA.
5. **Regras de acesso no banco** (RLS e funções `security definer` com checagem única de matrícula), como já é feito hoje.
6. **O servidor fica no Supabase.** IA, correção do Modo Prova e tarefas de administração rodam em Edge Functions ou funções SQL. Não há servidor próprio.

### 2.2 Visão geral

```
Navegador (index.html + módulos JS)
   │  supabase-js (login, RPC, armazenamento)
   ▼
Supabase
   ├─ Postgres: questões, versões, sessões, respostas, marcações, notas, relatos de erro, papéis
   ├─ RPC: montar sessão, registrar resposta, corrigir prova, painel, estatísticas
   ├─ Armazenamento privado: imagens das questões e materiais
   └─ Edge Functions: tutor de IA (chave no servidor, limites e custo), importação em lote
Admin (admin.html, só para editores e revisores) → mesmo Supabase, com papéis
```

---

## 3. Modelo de dados

As questões do QBank ficam em `qb_questoes`, criada na Fase 1 (`supabase/010_qbank_fundacao.sql`). O acervo de provas continua em `banco_questoes`, sem mudanças. O acesso ao QBank vem de uma matrícula no produto `QBank`.

### 3.1 Questão

| Campo | Tipo | Observação |
|---|---|---|
| `id` | text | Estável. `QB-…` para provas, `QA-…` para autorais |
| `origem` | text | `prova` ou `autoral` |
| `area`, `especialidade`, `focos[]`, `topicos[]` | text / text[] | Já existem |
| `exame`, `instituicao`, `ano`, `prova` | | Já existem, só para questões de prova |
| `caso_clinico` | text | Opcional. O enunciado das provas já inclui o caso |
| `enunciado`, `tipo` (`mc` / `ce`) | | Já existem |
| `alternativas` | jsonb | `[{"letra":"A","texto":"…","explicacao":"…"}]`, com explicação individual |
| `gabarito` | text | Uma única melhor resposta |
| `explicacao` | text (Markdown restrito) | Explicação da correta. Permite tabelas e listas |
| `objetivo_educacional` | text | |
| `pontos_chave` | text[] | |
| `diferenciais` | text[] | Diagnósticos diferenciais |
| `midias` | jsonb | Imagens, tabelas e fluxogramas: `[{tipo, caminho, legenda, momento: "enunciado" \| "explicacao"}]` |
| `referencias` | jsonb | `[{citacao, doi_ou_url, ano}]`. Fontes primárias verificáveis |
| `dificuldade_editorial` | smallint 1–5 | Estimada pelo autor |
| `competencia` | text | Ex.: diagnóstico, conduta, fisiopatologia, prevenção, ética |
| `status` | text | `rascunho → revisao_tecnica → revisao_medica → aprovada → publicada` (ou `despublicada`) |
| `versao`, `ultima_revisao_cientifica`, `revisor`, `data_revisao` | | |

Tabelas de apoio:
- `questao_versoes (questao_id, versao, dados jsonb, autor, criado_em, motivo)`: guarda uma cópia a cada aprovação.
- `questao_revisoes (questao_id, etapa, revisor, parecer, criado_em)`: trilha do fluxo editorial.

**O aluno só lê questões `publicada`** (ou "pendente" enquanto `MOSTRAR_PENDENTES = true`, na fase de testes).

### 3.2 Estudo do aluno

| Tabela | Conteúdo |
|---|---|
| `sessoes (id, user_id, modo, filtros jsonb, questoes text[], tempo_limite, iniciada_em, finalizada_em)` | Modos Tutor, Prova, Revisão e Personalizado |
| `respostas (id, user_id, sessao_id, questao_id, alternativa, correta, tempo_ms, eliminadas text[], modo, criado_em)` | **Só inclusão.** É a base do painel e da psicometria |
| `marcacoes (user_id, questao_id, marcada bool, nota text, destaques jsonb, atualizado_em)` | Marcar para revisão, anotações pessoais e destaques no enunciado |
| `relatos_erro (id, user_id, questao_id, tipo, texto, status, criado_em)` | "Comunicar erro" |
| `metas (user_id, por_dia int, prova_alvo, data_prova)` | Metas de estudo |

O JSON `progresso` continua servindo flashcards e simulados antigos até a migração. As respostas antigas são copiadas para `respostas` uma única vez.

### 3.3 Papéis

`perfis.papel`: `aluno` (padrão), `editor`, `revisor_medico` ou `admin`.
- As regras de acesso do painel editorial usam esse campo.
- O papel só pode ser trocado por um `admin`, via SQL ou pelo painel.

### 3.4 Estatísticas por questão (psicometria)

Uma visão materializada `questao_estatisticas`, atualizada de hora em hora, com:
- n, % de acerto, distribuição por alternativa e tempo mediano;
- **índice de discriminação** (ponto-bisserial com a nota do aluno no mesmo assunto);
- **eficiência dos distratores** (alternativa escolhida por menos de 5% é sinal de distrator fraco);
- sinal de "possível problema": discriminação negativa, ou alternativa errada mais escolhida que a correta entre os melhores alunos.

**Amostragem mínima:**
- Só se mostra estatística com n ≥ 30 respostas na primeira tentativa.
- Discriminação, só com n ≥ 100.
- Percentil comparativo, só com ≥ 200 alunos ativos na mesma prova-alvo.

---

## 4. Páginas e componentes

### 4.1 Aluno

- **Montar sessão** (`#/qbank/nova`):
  - modo, área, especialidade, assunto, tópico, instituição, anos, prova, dificuldade;
  - só não respondidas, erradas ou marcadas;
  - quantidade e tempo.
  - Reaproveita os filtros atuais.
- **Player de questões** (`#/qbank/s/:id`), uma questão por tela:
  - navegação anterior/próxima e mapa das questões;
  - cronômetro e indicador de progresso;
  - eliminar alternativa (já existe, passa a ser salva);
  - marcar para revisão, destacar trecho do enunciado (selecionar texto → realce) e nota pessoal;
  - imagem ampliável (toque abre em tela cheia, com zoom de pinça);
  - "Comunicar erro".
  - **Teclado no computador:** A–E responde, setas navegam, M marca.
- **Comentário** depois de responder:
  - correta e "Sua resposta";
  - explicação, por que cada alternativa está certa ou errada, pontos-chave, objetivo educacional, tabela ou algoritmo e referências;
  - % dos alunos que acertaram (quando houver amostragem mínima).
- **Resultado da sessão**: nota, tempo, desempenho por assunto e revisão questão a questão.
- **Painel** (substitui o atual):
  - respondidas, % de acerto, evolução por semana e desempenho por especialidade e assunto;
  - tempo médio, pontos fortes e fracos (com intervalo de confiança, para não tirar conclusão de 3 questões);
  - histórico de sessões, metas e percentil (quando houver amostragem).
- **Caderno de erros:** criado automaticamente a partir de `respostas`. Um toque gera uma sessão de Revisão.

### 4.2 Modos

| Modo | Comportamento |
|---|---|
| Tutor | Comentário logo após cada resposta |
| Prova | Cronometrado, sem gabarito durante a sessão. Corrigido **no servidor** ao entregar (mesmo padrão da prova final dos cursos). Resultado e comentários só no final |
| Revisão | Refazer erradas, marcadas ou já respondidas, com filtros |
| Personalizado | É a própria tela "Montar sessão", com todos os filtros, tempo e quantidade |

No Modo Prova, o gabarito não vai para o navegador antes da entrega. Para isso, uma função `sessao_questoes` devolve as questões sem gabarito, e `entregar_sessao` corrige no servidor.

### 4.3 Painel editorial (`admin.html`, separado, só para editores e revisores)

- Lista de questões com filtros e busca, criação e edição em formulário com pré-visualização **exatamente como o aluno vê**.
- **Importação em lote** por JSON no formato `QDM_QUESTION_SCHEMA.json`:
  - validação automática (estrutura, gabarito, referências obrigatórias, imagens encontradas);
  - relatório linha a linha antes de gravar.
- **Duplicidade:** aviso de questões muito parecidas por similaridade de texto (extensão `pg_trgm`).
- Imagens: envio para o armazenamento privado, com legenda.
- Fluxo `Rascunho → Revisão técnica → Revisão médica → Aprovada → Publicada`, com parecer em cada etapa. Só `revisor_medico` aprova.
- Versões, com comparação entre duas versões, e despublicação.
- Estatísticas por questão (seção 3.4) e fila de "Comunicar erro".

---

## 5. Inteligência artificial (preparar agora, ligar depois)

- **Edge Function `tutor`** no Supabase.
  - A chave fica nos segredos do Supabase, nunca no navegador.
  - Recebe o id da questão, monta o contexto no servidor (enunciado, comentário aprovado, referências) e responde à dúvida do aluno.
- **Limites e custo:**
  - tabela `uso_ia (user_id, dia, chamadas, tokens)`;
  - limite diário por plano e teto mensal global, com corte automático ao atingir.
- **Sem conteúdo médico novo sem validação.**
  - O tutor responde a partir do comentário aprovado e o cita.
  - Respostas fora desse material levam o aviso "conteúdo gerado por IA, não revisado".
- **Usos posteriores:**
  - lacunas de conhecimento, recomendações e seleção adaptativa (a partir de `respostas`);
  - flashcards gerados dos pontos-chave, que entram como rascunho para revisão;
  - revisão espaçada;
  - assistência editorial: rascunho de comentário com fonte primária, que **sempre** entra como `rascunho`.
- **Licença:** o acervo do fornecedor e os comentários de IA dele não são usados para gerar conteúdo publicado.

---

## 6. Segurança, LGPD e qualidade

- **Acesso:**
  - RLS em todas as tabelas; o aluno só lê e escreve as próprias linhas;
  - `respostas` aceita só inclusão;
  - o editorial é controlado por `papel`.
- **Proteção do conteúdo:**
  - questões só via RPC, em blocos de até 50;
  - limite de requisições por usuário (ex.: 600 questões por hora);
  - registro de uso anormal;
  - imagens com link temporário (já é assim).
- **LGPD:**
  - dados mínimos;
  - exportar e excluir os dados do aluno pela área do aluno;
  - estatísticas agregadas e anônimas;
  - Termos e Política atualizados antes do lançamento.
- **Acessibilidade:** navegação por teclado, contraste AA, textos alternativos nas imagens e foco visível.
- **Desempenho:**
  - índices já criados (área, especialidade, ano, GIN em focos e tópicos);
  - sorteio pelos ids antes de buscar o conteúdo (já é assim: cerca de 1 s por bloco).
- **Testes:**
  - os testes Playwright usados hoje viram uma pasta `testes/`, cobrindo login, montar sessão, Tutor, Prova, painel e permissões;
  - cada usuário de teste é criado e apagado no próprio teste.
- **Migrações e backups:**
  - migrações numeradas em `supabase/0NN_*.sql`, aplicadas antes na prévia;
  - mudanças grandes de dados só após exportar a tabela;
  - backup diário do Supabase. O plano grátis tem limite, então ativar ponto de restauração no lançamento.

---

## 7. Riscos técnicos

| Risco | Mitigação |
|---|---|
| `index.html` grande demais para evoluir | Separar em módulos JS por etapas, sem build, antes da Fase 2 |
| Plano grátis do Supabase (500 MB de banco; o banco de provas já ocupa 233 MB) | Acompanhar o tamanho; `respostas` cresce rápido. Migrar para o plano Pro antes do lançamento |
| Migrar o progresso atual sem perder dados | Cópia única com conferência; o JSON fica como reserva por 3 meses |
| Gabarito exposto no Modo Prova | Correção no servidor (seção 4.2) |
| Classificação imperfeita do acervo (ex.: DHGNA sob "Hepatite Autoimune") | Correção durante a revisão médica; o "Comunicar erro" alimenta a fila |
| Comentários próprios para 88 mil questões | Produção por lotes priorizados (ENAMED, R1 de 2024–2027, temas mais cobrados), com IA assistente e revisão médica obrigatória |
| Custo de IA | Limites por usuário e teto global (seção 5) |
| Passkey ainda experimental no Supabase | Já combinado: fazer junto com o e-mail próprio, mantendo e-mail e senha |

---

## 8. Roadmap e critérios de aceitação

Cada fase vai para a prévia e só é publicada após aprovação.

### Fase 1 — Fundação (feita na prévia em 23/12/2026)
- [x] `qb_questoes` (inglês, autoral), com fluxo editorial, `qb_versoes` (versão automática a cada aprovação) e `qb_revisoes`.
- [x] Campo `perfis.papel` (o aluno não troca o próprio papel) e produto `QBank` com acesso por matrícula.
- [x] Tabelas `sessoes`, `respostas` (só inclusão; o servidor marca a primeira tentativa), `marcacoes` e `relatos_erro`, todas com RLS.
- [x] Cópia do progresso antigo para `respostas`. O site já grava cada resposta, com as alternativas eliminadas.
- [x] `QDM_QUESTION_SCHEMA.json` e `ferramentas/qbank_importar.py` (valida e importa; nunca aprova nem publica; recusa fontes de cursinho).
- [x] Questão de demonstração `QA-CARD-0001`, marcada como teste, em rascunho.
- [ ] `QDM_EDITORIAL_STANDARD.md`: a ser escrito com o responsável e o ChatGPT.
- [ ] Divisão do `index.html` em módulos: movida para o início da Fase 2.

**Aceite:**
- O site funciona igual a hoje. ✔
- Cada resposta grava uma linha em `respostas`. ✔
- O aluno A não lê dados do aluno B (teste automatizado). ✔
- Aluno não cria questão, não troca o papel e não altera nem apaga respostas. ✔
- O progresso antigo aparece no novo painel (verificado na Fase 3).

### Fase 2 — QBank: player e modos
- Montar sessão, player de uma questão por tela e comentário completo.
- Modos Tutor, Prova (corrigido no servidor) e Revisão.
- Eliminar (salvo), marcar, destacar, anotar, ampliar imagem e comunicar erro.

**Aceite:**
- Sessão de 40 questões no Modo Prova sem gabarito no navegador antes da entrega.
- Retomar uma sessão interrompida.
- Funciona no celular e no computador, nos modos claro e escuro.
- Atalhos de teclado.

### Fase 3 — Learning Analytics
- Novo painel, caderno de erros, histórico de sessões e metas.

**Aceite:**
- Os números do painel batem com a tabela `respostas`.
- O caderno de erros gera uma sessão de Revisão em um toque.
- O painel carrega em menos de 2 s com 5.000 respostas.

### Fase 4 — Editorial Studio
- `admin.html` com papéis, formulário, pré-visualização, importação validada, duplicidade, fluxo editorial, versões e despublicação.
- Estatísticas por questão e fila de relatos de erro.

**Aceite:**
- Importar 100 questões de exemplo com relatório de erros.
- Uma questão só chega ao aluno após aprovação de um `revisor_medico`.
- Cada aprovação gera uma versão.

### Fase 5 — QdM AI Tutor
- Edge Function com limites e custo controlados, tutor dentro da questão e assistência editorial.

**Aceite:**
- A chave nunca aparece no navegador.
- O limite diário bloqueia ao ser atingido.
- Todo conteúdo gerado entra como rascunho.

### Fase 6 — Aprendizado adaptativo
- Psicometria com amostragem mínima, revisão espaçada e seleção adaptativa de questões.

**Aceite:**
- As métricas só aparecem acima da amostragem mínima.
- A sessão adaptativa prioriza os assuntos com pior desempenho.

### Correspondência com o MVP pedido

| Item do MVP | Fase |
|---|---|
| Banco estruturado e importação estruturada | 1 e 4 |
| Interface de resolução (em inglês), Modo Tutor e Modo Prova | 2 |
| Filtros por especialidade e assunto | Já existem; entram na tela "Montar sessão" (2) |
| Comentários completos das alternativas | Estrutura na 1; exibição na 2; produção contínua (equipe médica) |
| Dashboard básico e caderno de erros | 3 |
| Painel administrativo | 4 |

**Questões de demonstração:** as 29 autorais atuais (com fonte primária) e um lote novo de exemplo, marcados como "conteúdo de teste não validado" até a revisão médica.

---

## 9. Decisões que preciso de você

1. **Ordem das fases.** Proponho 1 → 2 → 3 → 4. Se a produção de comentários pelos médicos precisar começar logo, a Fase 4 (Editorial) pode vir antes da 3.
2. **Plano do Supabase.** O plano Pro (cerca de US$ 25/mês) será necessário antes do lançamento, pelo tamanho do banco e pelos backups.
3. **Quem revisa.** Nomes e e-mails dos revisores médicos, para criar os papéis.
4. **Formato dos comentários.** O `QDM_EDITORIAL_STANDARD.md` pode ser escrito em conjunto com o que você definir com o ChatGPT. Eu garanto que o formato de importação (`QDM_QUESTION_SCHEMA.json`) bata com o banco.
