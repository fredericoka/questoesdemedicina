# Kit de geração de comentários: como usar

Para Frederico e Daniel. Cada um gera os comentários na própria conta do Claude (plano Pro), no claude.ai, sem custo extra.

## Uma vez só (5 minutos)
1. **Desligue o uso dos seus dados para treinar o Claude:** claude.ai › Configurações › Privacidade › "Ajudar a melhorar o Claude" **desligado**. As questões são licenciadas e os comentários são do QdM.
2. **Crie um Projeto:** claude.ai › Projetos › Criar projeto › nome **"QdM – Comentários"**.
3. **Instruções do projeto:** cole todo o conteúdo de `comentarios/INSTRUCOES_CLAUDE.md`, a partir da linha "Você é professor de medicina...".
4. **Escolha o modelo mais capaz** disponível no seu plano.

## A cada lote (10 questões)
1. **Pegue um lote.** Peça numa sessão do Claude Code ("separe um lote de comentários para o Daniel") ou rode:
   `SUPABASE_TOKEN=... python3 ferramentas/comentarios_lote.py --responsavel Daniel`
   As questões ficam reservadas no seu nome, então ninguém pega as mesmas.
2. **No projeto, abra uma conversa nova** e cole o conteúdo do arquivo do lote (`comentarios/lotes/lote-....md`).
3. **Salve a resposta:** copie o bloco JSON que o Claude devolver num arquivo `.txt`. Se ele parar no meio, escreva "continue" e junte as partes.
4. **Envie o arquivo numa sessão do Claude Code** ("importe estes comentários"). O importador confere cada questão: o gabarito, o tamanho, as fontes e se há citação de cursinho. Depois grava no banco como **"pendente de revisão médica"**.
5. **Divergências:** quando o Claude discordar do gabarito oficial, isso fica registrado para o revisor.

## Medir o consumo (teste inicial)
Depois do primeiro lote, veja em claude.ai › Configurações › Uso quanto da cota foi gasto. Com isso, definimos quantos lotes por semana cada conta aguenta. A meta inicial é de cerca de 500 comentários por mês por conta.

## Regras
- O arquivo do lote tem questões licenciadas: não compartilhe com outras pessoas. As pastas `comentarios/lotes/` e `comentarios/respostas/` não vão para o GitHub nem para o site.
- Nada é publicado como revisado sem um médico revisor. A revisão é registrada no campo `revisor` da questão.
- Não peça ao Claude para usar nem "melhorar" comentários de cursinhos ou de outros bancos.
