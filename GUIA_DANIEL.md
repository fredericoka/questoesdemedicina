# Guia do Daniel: como começar no QdM

Atualizado em 23/12/2026. Este arquivo fica só no repositório e não é publicado no site.

## 1. Aceitar os convites (uma vez só)

| Ferramenta | Para que serve | O que fazer |
|---|---|---|
| **GitHub** | Onde fica o código do site | Abrir o e-mail do GitHub › **View invitation** › **Accept invitation** (vale por 7 dias). Se ainda não tiver conta, crie com o mesmo e-mail do convite. |
| **Resend** | Envio dos e-mails do site (confirmação de conta, senha) | Abrir o e-mail do Resend e aceitar o convite. |
| **Vercel** | Publica o site sozinha a cada mudança | **Não precisa de conta.** O plano gratuito não aceita outro membro, e as prévias já abrem para quem tem o link. |

## 2. Verificação em duas etapas (GitHub e Resend)

1. Instale no celular o **Google Authenticator** ou o **Microsoft Authenticator**.
2. Quando o site pedir, escolha **"Authenticator app"** e leia o QR code com o aplicativo.
3. Digite o código de 6 números que aparece no aplicativo.
4. **Guarde os códigos de recuperação** (lista que aparece no fim) num lugar seguro, fora do celular. São eles que salvam se o celular for perdido.

## 3. Como o site funciona (resumo)

- **Site oficial:** www.questoesdemedicina.com.br (ramo `main` do GitHub). Tudo que entra em `main` vai ao ar em cerca de 1 minuto.
- **Prévia:** cada mudança em outro ramo gera um link de teste na Vercel (algo como `questoes-de-medicina-qdm-1-xxxx-qd-m.vercel.app`). O ramo de trabalho atual é `claude/eloquent-bell-6ho6ba`.
- **Dados e login:** Supabase (projeto `qdm`, em São Paulo). Questões, alunos, matrículas e respostas ficam lá, protegidos por regras de acesso.
- **Regra de ouro:** mudança grande vai primeiro para a prévia; só entra no site oficial depois que o Frederico aprova.

## 4. Como trabalhar com o Claude

O jeito mais simples é usar o **Claude Code na web** (claude.ai/code) com o repositório `fredericoka/questoesdemedicina`:

1. Abra claude.ai/code, escolha o repositório e descreva o que quer, em português.
2. O Claude trabalha num ramo próprio e manda o link da prévia.
3. Teste a prévia (no celular e no computador, nos modos claro e escuro).
4. Só peça para publicar depois de combinar com o Frederico.

As regras do projeto ficam no arquivo `CLAUDE.md`, que o Claude lê sozinho. Pontos que valem para todos:

- Textos do site em português do Brasil (a área **Evolve & Rise / QdMD** é em inglês).
- **Conteúdo médico:** toda questão tem fonte primária (diretriz, artigo, documento oficial). Nunca usar material de cursinho (Medgrupo, Medcel, Medcof, Afya, Estratégia etc.) como fonte. Sem revisão médica, a questão aparece como "pendente de revisão médica".
- O acervo de provas comprado da Mediciner **não pode ser revendido nem distribuído**: ele não fica no GitHub, só no Supabase. O nome "Mediciner" não aparece no site.
- Nunca cole senhas ou chaves no chat. Quando o Claude precisar de uma chave, ele abre um formulário seguro.

## 5. Para liberar acesso a um aluno de teste

Até existir pagamento, o acesso é liberado no Supabase (SQL Editor) ou pedindo ao Claude:

```sql
select public.liberar('email@aluno.com', 'Revalida', 12);
```

(o segundo valor é o plano: `Revalida`, `R1 Acesso Direto`, `TECM` etc.; o terceiro, os meses de acesso).

## 6. Onde está cada coisa no repositório

| Pasta ou arquivo | Conteúdo |
|---|---|
| `index.html` | O site inteiro (uma página só, sem etapa de compilação) |
| `CLAUDE.md` | Regras do projeto e próximos passos |
| `supabase/` | Estrutura do banco de dados (tabelas e regras de acesso) |
| `ferramentas/` | Programas para importar questões e enviar conteúdo ao Supabase |
| `questoes/` | Questões autorais (fonte) |
| `cursos/` | Cursos de Educação Continuada |
| `qbank/` e `QDM_QBANK_SPEC.md` | Evolve & Rise (QdMD): questões autorais em inglês e o plano do produto |
| `marca/` | Logos do QdMD |

## 7. Situação atual e próximos passos

Veja a lista de pendências combinada no roadmap v1 e a seção "Próximos passos combinados" do `CLAUDE.md`. Em resumo:

1. Teste fechado com Guilherme, Renato e outros conhecidos (liberar planos para eles).
2. Página "Minha conta" (dados e pagamentos).
3. Lote-piloto de comentários próprios (prova do Revalida 2026) para medir qualidade, custo e tempo de revisão.
4. Definir portfólio, preços, mentores e curadores; depois, pagamentos.
5. Evolve & Rise: tela de questões em inglês (Fase 2).

Dúvidas: falar com o Frederico.
