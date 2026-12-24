#!/usr/bin/env python3
"""Separa um lote de questões do banco para comentar no claude.ai (kit em comentarios/).

Uso:
  SUPABASE_TOKEN=... python3 ferramentas/comentarios_lote.py --responsavel Frederico [--n 10] [--banca "INEP Revalida"] [--ano 2026]

Gera comentarios/lotes/<lote>.md (para colar no chat) e reserva as questões no Supabase
(tabela comentario_lotes), para que outra pessoa não pegue as mesmas.
Sem --banca, segue a ordem de prioridade abaixo. Questões com imagem ficam de fora (por ora).
ATENÇÃO: o lote contém questões licenciadas; não publique nem envie a terceiros (a pasta não vai ao GitHub).
"""
import sys, os, json, argparse, datetime
sys.path.insert(0, os.path.dirname(__file__))
from enviar_supabase import executar

PRIORIDADE = ['INEP Revalida', 'ENAMED', 'ENARE', 'SUS SP', 'USP HC', 'USP RP HC', 'Unicamp HC', 'UNIFESP', 'HCPA RS',
              'UFRJ HUCFF', 'UERJ HUPE', 'PSU MG', 'SES PE', 'AMRIGS RS', 'IAMSPE SP', 'HIAE SP', 'HSL SP', 'Santa Casa SP']
ANOS = [2027, 2026, 2025]
lit = lambda s: "'" + str(s).replace("'", "''") + "'"

ap = argparse.ArgumentParser()
ap.add_argument('--responsavel', required=True); ap.add_argument('--n', type=int, default=10)
ap.add_argument('--banca'); ap.add_argument('--ano', type=int)
a = ap.parse_args()

bancas = [a.banca] if a.banca else PRIORIDADE
anos = [a.ano] if a.ano else ANOS
ordem = 'case ' + ' '.join(f'when instituicao={lit(b)} then {i}' for i, b in enumerate(bancas)) + ' end'
q = f"""select id, instituicao, ano, prova, area, especialidade, assunto, enunciado, alternativas, gabarito, tipo
  from banco_questoes q
 where comentario is null and coalesce(cardinality(imagens),0)=0 and tipo='mc'
   and instituicao in ({','.join(map(lit, bancas))}) and ano in ({','.join(map(str, anos))})
   and not exists (select 1 from comentario_lotes l where l.questao_id=q.id)
 order by ano desc, {ordem}, prova, id limit {a.n}"""
qs = json.loads(executar(q))
if not qs: sys.exit('Nenhuma questão disponível com esses filtros.')

lote = datetime.datetime.now().strftime('%Y%m%d-%H%M') + '-' + a.responsavel.lower()[:12]
executar('insert into comentario_lotes (lote, questao_id, responsavel) values ' +
         ','.join(f'({lit(lote)},{lit(x["id"])},{lit(a.responsavel)})' for x in qs))

os.makedirs('comentarios/lotes', exist_ok=True)
arq = f'comentarios/lotes/lote-{lote}.md'
with open(arq, 'w') as f:
    f.write(f'Lote {lote} — {len(qs)} questões. Escreva os comentários conforme as instruções do projeto e responda só com o JSON.\n\n')
    for i, x in enumerate(qs, 1):
        f.write(f'---\n### Questão {i}\n- id: {x["id"]}\n- Prova: {x["prova"] or x["instituicao"]} ({x["ano"]})\n- Área: {x["especialidade"] or x["area"] or ""} — {x["assunto"] or ""}\n\n')
        f.write(x['enunciado'].strip() + '\n\n')
        for j, alt in enumerate(x['alternativas'] or []):
            f.write(f'{chr(65 + j)}) {alt}\n')
        f.write(f'\nGabarito oficial: {x["gabarito"]}\n\n')
print(f'{len(qs)} questões reservadas para {a.responsavel}.\nArquivo: {arq}')
