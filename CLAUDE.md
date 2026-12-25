# QdM — Questões de Medicina

Site estático (um `index.html`, sem build) publicado na Vercel a partir do ramo `main`.
Domínio: www.questoesdemedicina.com.br (DNS na Vercel). Todo push em `main` publica.

## Regras do projeto
- Textos do site e mensagens ao responsável em português do Brasil, com acentuação.
- Mudanças visuais grandes vão primeiro para um ramo separado (prévia na Vercel) e só entram em `main` após aprovação.
- A lista de especialidades (`DATA.specs` em `index.html`) só cresce no fim.
- Conteúdo médico: toda questão tem fonte. Não se mostra mais "pendente de revisão médica" (decisão de 24/12/2026);
  o aluno pode pedir revisão do comentário.
- Visual: seguir a skill `.claude/skills/frontend-design` e a identidade atual (Lexend; azul #0B3C5D e dourado #D9A21B da logo; trajetória em degraus na página inicial).

## Banco de questões
- `questoes/indice.json` lista os arquivos; um JSON por especialidade, com `id` estável por questão.
  Esses arquivos são a fonte; o site lê as questões do Supabase. Depois de editar, enviar com
  `SUPABASE_TOKEN=... python3 ferramentas/enviar_supabase.py` (atualiza por `id`, sem duplicar).
- Classificação por condição (24/12/2026): colunas `condicoes` e `temas` em `banco_questoes` (filtro Especialidade → Condição → Tema),
  sem apagar `focos`/`topicos`. Mapa tópico/assunto → condição na tabela `banco_mapa_condicao`; questões novas:
  `select public.banco_classificar();` e depois `vacuum analyze public.banco_questoes;`. Estrutura em `supabase/016_banco_condicoes.sql`.
- 25/12/2026: a tabela `banco_origem` (dados brutos da compra, com `comentario_ia`) saiu do banco para liberar espaço (plano grátis, 500 MB).
  Cópia em `arquivo-interno/banco_origem-2026-12-25.jsonl.gz` (armazenamento privado do Supabase, 88.818 linhas, `dados` como texto JSON) e com o Frederico.
  Para reimportar, recriar a tabela (`supabase/007_banco.sql`) e carregar o arquivo.
- `.vercelignore` impede que `questoes/`, `ferramentas/` e `supabase/` sejam publicados.
- O progresso do aluno fica na tabela `progresso` do Supabase (cópia local na chave `qdm_v2`).
- Planilha-modelo: `ferramentas/modelo-questoes.xlsx`. Para importar:
  `python3 ferramentas/planilha_para_json.py planilha.xlsx --verificar` e depois sem `--verificar`.
- Supabase (projeto `qdm`, São Paulo): login por e-mail, tabelas `planos` (assinaturas e cursos
  avulsos), `plano_especialidades`, `perfis`, `matriculas`, `progresso` e `questoes`, todas com RLS.
  Estrutura em `supabase/*.sql`.
- Cada aluno pode ter várias matrículas (assinatura de 1 ou 2 anos, ou curso avulso de 12 meses),
  cada uma com validade. Até existir pagamento, liberar no SQL Editor:
  `select public.liberar('email@aluno.com', 'TEMI', 12);`
- Se mudar menus/planos no `index.html`: `python3 ferramentas/gerar_planos_sql.py` e depois
  `SUPABASE_TOKEN=... python3 ferramentas/enviar_supabase.py`.

## Questões e simulados (25/12/2026)
- Modo "uma por vez" é o padrão nas questões e nos simulados; "Ver em lista" fica salvo no aparelho (`qdm_qmodo`).
- Simulados montados com o banco de provas por pacote (siglas das matrículas) e especialidade, com filtro de anos; contagem em `banco_contagem` e reabertura por `banco_por_ids` (`supabase/023_simulados_banco.sql`).

## Resumos e acesso por pacote (25/12/2026)
- Aba Resumos = resumos, mapas mentais, tabelas/calendários e diretrizes (a aba Diretrizes saiu do menu). Fonte em `materiais/materiais.json`
  (fora do site), enviada com `SUPABASE_TOKEN=... python3 ferramentas/enviar_materiais.py` para a tabela `materiais` (`supabase/024_materiais.sql`).
- Cada material tem `esps`: nomes de itens de menu dos pacotes (os de `plano_especialidades`). O banco só entrega o que as matrículas ativas liberam
  (`banco_acesso`); a tela mostra só o do pacote escolhido no seletor.
- Sem pacote (logado sem matrícula ou só com cursos avulsos): Atualizações como vitrine; Questões e Resumos aparecem com aviso de acesso não liberado.

## Comentários próprios do banco (kit em `comentarios/`)
- Gerados no claude.ai (Projeto "QdM – Comentários", instruções em `comentarios/INSTRUCOES_CLAUDE.md`), passo a passo em `comentarios/COMO_USAR.md`.
- Lote: `SUPABASE_TOKEN=... python3 ferramentas/comentarios_lote.py --responsavel Nome` (reserva em `comentario_lotes`; prioridade 2025–2027, bancas principais, sem imagem).
- Importar: `python3 ferramentas/comentarios_importar.py resposta.txt --verificar` e depois `SUPABASE_TOKEN=... ... --autor Nome`.
- `comentarios/lotes/` e `comentarios/respostas/` têm texto licenciado: fora do git e do site. Comentário sem revisor não mostra aviso no comentário; o apoio de IA consta só nos Termos de Uso (decisão de 24/12/2026); o aluno pode "Pedir revisão deste comentário" (tabela `pedidos_revisao`, `supabase/014_pedidos_revisao.sql`).

## Cursos de atualização (Educação Continuada)
- Conteúdo em `cursos/<pasta>/curso.json` (aulas, materiais, prazo mínimo, nº de questões da prova final)
  e arquivos de questões (`pre_avaliacao.json`, `aulaNN_fixacao.json`, `avaliacao_final.json`; `correta` 0 = A).
  Enviar com `SUPABASE_TOKEN=... python3 ferramentas/enviar_cursos.py` (aulas, questões e PDFs no armazenamento
  privado `cursos`, liberado só a matriculados). Estrutura em `supabase/006_cursos.sql`.
- Percurso do aluno em `curso_eventos` (só inclusão); prova final sorteada e corrigida no servidor
  (`iniciar_prova`/`entregar_prova`); o banco da prova final não é legível pelo aluno.
- `cursos/` não é publicado (`.vercelignore`).

## QdM QBank (em inglês)
- Nome público: **Evolve & Rise** (assinatura "Challenge your limits."). Não usar "QBank" em textos do site
  (termo genérico, usado por concorrentes); "qbank"/`qb_` fica só nos nomes internos do código e do banco.
- Identidade Evolve & Rise (marca-mãe QdM): azul #002147, vermelho #BB133E, branco #FFFFFF; azul complementar
  #487DB5 no modo escuro. Logo: "QdMD" (Qd azul/branco + MD vermelho = QdM e MD) com três setas, em Lexend 800.
  Logos em `marca/evolve-rise-{full,compact}-{light,dark}.png` (geradas de `marca/fonte-logo.html`) (light = para fundo claro,
  dark = para fundo escuro; fundo transparente). No menu, símbolo compacto + o nome "Evolve & Rise" em HTML (não na imagem).
  Vermelho só como identidade, nunca para indicar resposta errada.
- Plano em `QDM_QBANK_SPEC.md` (aprovado; fases 1 a 6, cada uma vai à prévia antes de publicar).
- Produto em inglês, só com questões e comentários AUTORAIS (`qb_questoes`). O acervo de provas comprado
  continua em português (`banco_questoes`) e não é traduzido. Só a área do QBank fica em inglês; o resto do site, em português.
- Formato de importação: `QDM_QUESTION_SCHEMA.json`; lotes em `qbank/*.json`; importar com
  `python3 ferramentas/qbank_importar.py qbank/lote.json --verificar` e depois `SUPABASE_TOKEN=... python3 ferramentas/qbank_importar.py qbank/lote.json`.
  A importação nunca aprova nem publica; só `revisor_medico`/`admin` (campo `perfis.papel`) aprovam.
- Cada resposta do aluno vira uma linha em `respostas` (só inclusão). Estrutura em `supabase/010_qbank_fundacao.sql`.

## Concursos médicos (decidido em 23/12/2026)
- Pacotes por edital, montados com módulos reaproveitáveis (ex.: Legislação do SUS, Saúde pública, Português,
  Direito Administrativo/Constitucional, Informática, Raciocínio lógico, Medicina legal, Direito Penal) + o que é
  próprio do edital (legislação local, pesos, conteúdo programático como lista de conferência).
- Conteúdo não médico: no início, questões AUTORAIS geradas e comentadas com IA a partir das leis e normas
  (fontes primárias), sempre revisadas por pessoa antes de publicar (área jurídica revisada por quem for da área).
  Depois: acervo licenciado ou parceria com professores.
- Painel de concursos médicos (previsto → autorizado → edital → inscrições → prova → resultado) só com fontes
  oficiais e abertas (diários oficiais, DOU, sites das bancas); nunca copiar agregadores. Conferência humana
  antes de publicar cada concurso.
- Formato atual (24/12/2026): lista automática dos editais federais para médico (coletor `supabase/functions/coletar-concursos`,
  diário às 07:20 via pg_cron, some após 90 dias) + planilha semanal do Frederico (`ferramentas/modelo-concursos.xlsx`),
  importada com `python3 ferramentas/concursos_planilha.py planilha.xlsx --verificar` e depois `SUPABASE_TOKEN=... python3 ferramentas/concursos_planilha.py planilha.xlsx`.
- 24/12/2026: esfera "distrital" (DF) acrescentada; no cadastro manual e na planilha, fonte oficial e link passaram a ser opcionais (decisão do Frederico). Sem link, o cartão não mostra "Ver a publicação oficial".

## Próximos passos combinados
Impressão digital (passkey do Supabase, experimental) liberada para todos no domínio oficial em 24/12/2026 (antes só com `/?digital=1`). E-mail e senha continuam como alternativa. Entrar com Google (24/12/2026): projeto "QdM Site" no Google Cloud da conta admin.qdm@gmail.com; credenciais só no Supabase (Authentication → Providers → Google); quem entra pelo Google completa perfil/celular/termos na primeira entrada (`completar_cadastro`, `supabase/022_login_google.sql`). O site usa o botão oficial do Google (GIS + `signInWithIdToken`; a janela mostra questoesdemedicina.com.br); o redirecionamento pelo Supabase foi desligado no Google. Domínio verificado no Search Console (TXT na Vercel). Logo: duas recusas automáticas ("não identifica a marca"); em 24/12/2026, com só questoesdemedicina.com.br nos domínios autorizados, contestação enviada para análise humana. Se recusar de novo, tirar a logo (fica só o nome). E-mail do login já sai pelo Resend (SMTP no Supabase: smtp.resend.com, remetente nao-responda@questoesdemedicina.com.br, DNS na Vercel; conferido em 24/12/2026). Próximo: pagamentos: assinaturas de 1 ou 2 anos
nos preparatórios e cursos avulsos/combos na Educação Continuada.
Depois (combinado em 24/12/2026): app. 1) site instalável de verdade (manifest, ícones, tela de abertura, service worker);
2) Android na Play Store como TWA (Digital Asset Links em `/.well-known/assetlinks.json` para a digital funcionar; conta Google US$ 25);
3) iPhone/App Store só depois, com pagamentos e recursos próprios. Planejar as regras de pagamento das lojas junto.
Ideias em incubação (25/12/2026): caderno de revisão e erros personalizado (o aluno inclui a questão com um clique, sobretudo as erradas); simulado com cronômetro e filtro por instituição.
Obs.: no atalho instalado no Android a digital falhou em 24/12/2026 (no Chrome funciona); investigar com a mensagem de erro.
