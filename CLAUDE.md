# QdM — Questões de Medicina

Site estático (um `index.html`, sem build) publicado na Vercel a partir do ramo `main`.
Domínio: www.questoesdemedicina.com.br (DNS na Vercel). Todo push em `main` publica.

## Regras do projeto
- Textos do site e mensagens ao responsável em português do Brasil, com acentuação.
- Mudanças visuais grandes vão primeiro para um ramo separado (prévia na Vercel) e só entram em `main` após aprovação.
- A lista de especialidades (`DATA.specs` em `index.html`) só cresce no fim.
- Conteúdo médico: toda questão tem fonte. Sem `revisor`, aparece como "pendente de revisão médica".
  No lançamento, mudar `MOSTRAR_PENDENTES` para `false`.
- Visual: seguir a skill `.claude/skills/frontend-design` e a identidade atual (Lexend; azul #0B3C5D e dourado #D9A21B da logo; trajetória em degraus na página inicial).

## Banco de questões
- `questoes/indice.json` lista os arquivos; um JSON por especialidade, com `id` estável por questão.
- O progresso do aluno é guardado por `id` no navegador (chave `qdm_v2`).
- Planilha-modelo: `ferramentas/modelo-questoes.xlsx`. Para importar:
  `python3 ferramentas/planilha_para_json.py planilha.xlsx --verificar` e depois sem `--verificar`.
- Os arquivos de `questoes/` são públicos. Antes de cobrar, migrar para banco com login (plano: Supabase).

## Próximos passos combinados
Login real e banco de dados, depois pagamentos (assinatura recorrente).
