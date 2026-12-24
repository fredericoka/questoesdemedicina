#!/usr/bin/env python3
"""Importa os comentários que o Claude devolveu (o JSON da resposta, salvo em .txt/.md/.json).

Uso:  python3 ferramentas/comentarios_importar.py resposta.txt --verificar
      SUPABASE_TOKEN=... python3 ferramentas/comentarios_importar.py resposta.txt --autor Frederico

Confere: id reservado em algum lote, gabarito igual ao oficial, comentário com tamanho razoável,
pelo menos uma fonte, e nenhuma fonte proibida (cursinhos e similares).
Grava em banco_questoes (comentario, fonte), sem revisor: aparece como "pendente de revisão médica".
Divergências de gabarito ficam registradas em comentario_lotes.divergencia para o revisor.
"""
import sys, os, re, json
sys.path.insert(0, os.path.dirname(__file__))
from enviar_supabase import executar

PROIBIDAS = re.compile(r'medgrupo|medcurso|medcel|afya|estrat[ée]gia ?(med|concursos|educacional)|estrategia\.com|sanar|medcof|aristo|eu m[ée]dico residente|j\.?j\.? ?medicina|'
                       r'wikip[ée]dia|blog|resumo|passei direto|brainly|qconcursos|mediciner|uworld|amboss', re.I)
PROIBIDAS_TEXTO = re.compile(r'medgrupo|medcurso|medcel|afya|estrat[ée]gia med|sanar|medcof|aristo|mediciner|uworld|amboss', re.I)
lit = lambda s: 'null' if s is None else "'" + str(s).replace("'", "''") + "'"

def extrair(texto):
    m = re.search(r'```(?:json)?\s*(\[.*?\])\s*```', texto, re.S) or re.search(r'(\[\s*\{.*\}\s*\])', texto, re.S)
    if not m: sys.exit('Não encontrei a lista JSON na resposta.')
    return json.loads(m.group(1))

def fonte_txt(fs):
    out = []
    for f in fs:
        t = f.get('titulo', '').strip()
        if f.get('ano'): t += f' ({f["ano"]})'
        if f.get('url'): t += f' — {f["url"]}'
        if f.get('verificar'): t += ' [verificar]'
        out.append(t)
    return '; '.join(out)

if __name__ == '__main__':
    if len(sys.argv) < 2: sys.exit(__doc__)
    itens = extrair(open(sys.argv[1], encoding='utf-8').read())
    ids = [i.get('id', '') for i in itens]
    ofi = {r['id']: r for r in json.loads(executar(
        'select q.id, q.gabarito, q.comentario, exists(select 1 from comentario_lotes l where l.questao_id=q.id) reservada '
        f'from banco_questoes q where q.id in ({",".join(map(lit, ids))})'))}
    ok, erros = [], []
    for i in itens:
        qid = i.get('id', ''); r = ofi.get(qid)
        txt = (i.get('comentario') or '').strip(); fs = i.get('fontes') or []
        palavras = len(txt.split())
        if not r: erros.append(f'{qid}: id não existe no banco'); continue
        if not r['reservada']: erros.append(f'{qid}: questão não foi reservada em nenhum lote'); continue
        if (i.get('gabarito') or '').upper() != (r['gabarito'] or '').upper(): erros.append(f'{qid}: gabarito do comentário ({i.get("gabarito")}) diferente do oficial ({r["gabarito"]})'); continue
        if palavras < 80: erros.append(f'{qid}: comentário curto demais ({palavras} palavras)'); continue
        if not fs: erros.append(f'{qid}: sem fontes'); continue
        bad = [f.get('titulo', '') for f in fs if PROIBIDAS.search(json.dumps(f, ensure_ascii=False))]
        if bad or PROIBIDAS_TEXTO.search(txt): erros.append(f'{qid}: cita fonte proibida: {bad or "no texto"}'); continue
        ok.append((qid, txt, fonte_txt(fs), (i.get('divergencia') or '').strip(), r['comentario'] is not None, palavras))
    for qid, _, f, d, ja, p in ok:
        print(f'  OK  {qid}  {p} palavras{"  (substitui comentário existente)" if ja else ""}{"  DIVERGÊNCIA: " + d[:80] if d else ""}')
    for e in erros: print('  ERRO', e)
    print(f'{len(ok)} válidos, {len(erros)} com erro.')
    if '--verificar' in sys.argv or not ok: sys.exit(1 if erros else 0)
    autor = sys.argv[sys.argv.index('--autor') + 1] if '--autor' in sys.argv else 'equipe'
    for qid, txt, f, d, _, _ in ok:
        executar(f"update banco_questoes set comentario={lit(txt)}, fonte={lit(f)}, revisor=null, data_revisao=null, "
                 f"comentario_gerado_por={lit('Claude (' + autor + ')')}, comentario_em=now(), atualizado_em=now() where id={lit(qid)}")
        executar(f"update comentario_lotes set importado_em=now(), divergencia={lit(d or None)} where questao_id={lit(qid)}")
    print(f'{len(ok)} comentários gravados (pendentes de revisão médica).')
