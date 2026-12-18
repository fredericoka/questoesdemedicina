#!/usr/bin/env python3
"""Envia ao Supabase os cursos de cursos/*/curso.json: aulas, questões e arquivos dos materiais.

Uso:
  SUPABASE_TOKEN=... python3 ferramentas/enviar_cursos.py            # todos os cursos
  SUPABASE_TOKEN=... python3 ferramentas/enviar_cursos.py medicina-do-trabalho
  python3 ferramentas/enviar_cursos.py --verificar                   # só confere

curso.json: produto (igual ao catálogo), prazo_minimo_dias, questoes_final, nota_minima,
pre_avaliacao e avaliacao_final (arquivos opcionais) e aulas [{titulo, resumo, fixacao, materiais}].
Arquivos de questões: {"questoes": [{id, enunciado, alternativas, correta (0 = A), comentario, fonte}]}.
Os arquivos citados em "arquivo" vão para o armazenamento privado "cursos", no mesmo caminho.
"""
import json, os, sys, glob, urllib.request, urllib.error, urllib.parse
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from enviar_supabase import executar, sql_txt, PROJETO, RAIZ

def jtxt(o):
    return sql_txt(json.dumps(o, ensure_ascii=False)) + '::jsonb'

def ler_questoes(pasta, arq, tipo, aula=None):
    if not arq: return []
    qs = json.load(open(os.path.join(pasta, arq), encoding='utf-8'))['questoes']
    for q in qs:
        for c in ('id', 'enunciado', 'alternativas', 'correta', 'fonte'):
            if q.get(c) in (None, '', []): sys.exit(f'{arq}: questão {q.get("id")} sem "{c}"')
        if not 0 <= q['correta'] < len(q['alternativas']): sys.exit(f'{arq}: {q["id"]} com "correta" fora das alternativas')
        q['tipo'], q['aula'] = tipo, aula
    return qs

def chave_servico():
    req = urllib.request.Request(f'https://api.supabase.com/v1/projects/{PROJETO}/api-keys?reveal=true',
                                 headers={'Authorization': 'Bearer ' + os.environ['SUPABASE_TOKEN']})
    return next(k['api_key'] for k in json.loads(urllib.request.urlopen(req).read()) if k['name'] == 'service_role')

def subir(arquivo, local, chave):
    url = f'https://{PROJETO}.supabase.co/storage/v1/object/cursos/' + urllib.parse.quote(arquivo)
    req = urllib.request.Request(url, data=open(local, 'rb').read(), method='POST', headers={
        'Authorization': 'Bearer ' + chave, 'apikey': chave, 'x-upsert': 'true',
        'Content-Type': 'application/pdf' if local.endswith('.pdf') else 'application/octet-stream'})
    try: urllib.request.urlopen(req)
    except urllib.error.HTTPError as e: sys.exit(f'Erro ao enviar {arquivo}: {e.code} {e.read()[:300]}')

def main():
    verificar = '--verificar' in sys.argv
    filtro = [a for a in sys.argv[1:] if not a.startswith('--')]
    for cj in sorted(glob.glob(os.path.join(RAIZ, 'cursos', '*', 'curso.json'))):
        pasta = os.path.dirname(cj)
        if filtro and os.path.basename(pasta) not in filtro: continue
        c = json.load(open(cj, encoding='utf-8'))
        p = c['produto']
        qs = ler_questoes(pasta, c.get('pre_avaliacao') if os.path.exists(os.path.join(pasta, c.get('pre_avaliacao') or '-')) else None, 'pre')
        qs += ler_questoes(pasta, c.get('avaliacao_final') if os.path.exists(os.path.join(pasta, c.get('avaliacao_final') or '-')) else None, 'final')
        arquivos = []
        for n, a in enumerate(c['aulas'], 1):
            qs += ler_questoes(pasta, a.get('fixacao'), 'fixacao', n)
            for m in a.get('materiais', []):
                if m.get('arquivo'):
                    local = os.path.join(RAIZ, 'cursos', m['arquivo'])
                    if not os.path.exists(local): sys.exit(f'Arquivo não encontrado: cursos/{m["arquivo"]}')
                    arquivos.append((m['arquivo'], local))
        ids = [q['id'] for q in qs]
        if len(ids) != len(set(ids)): sys.exit(f'{p}: há ids de questão repetidos')
        tipos = {t: sum(q['tipo'] == t for q in qs) for t in ('pre', 'fixacao', 'final')}
        print(f'{p}: {len(c["aulas"])} aulas, {len(arquivos)} arquivos, questões {tipos}')
        if verificar: continue
        sql = [f"update public.planos set prazo_minimo_dias = {int(c.get('prazo_minimo_dias') or 0)}, "
               f"questoes_final = {int(c['questoes_final']) if c.get('questoes_final') else 'null'}, "
               f"nota_minima = {int(c.get('nota_minima', 70))} where sigla = {sql_txt(p)};",
               f"delete from public.curso_aulas where produto = {sql_txt(p)} and ordem > {len(c['aulas'])};"]
        for n, a in enumerate(c['aulas'], 1):
            sql.append(f"insert into public.curso_aulas (produto, ordem, titulo, resumo, materiais) values ({sql_txt(p)}, {n}, "
                       f"{sql_txt(a['titulo'])}, {sql_txt(a['resumo']) if a.get('resumo') else 'null'}, {jtxt(a.get('materiais', []))}) "
                       "on conflict (produto, ordem) do update set titulo = excluded.titulo, resumo = excluded.resumo, materiais = excluded.materiais;")
        for q in qs:
            sql.append("insert into public.curso_questoes (id, produto, tipo, aula, enunciado, alternativas, correta, comentario, fonte) values ("
                       f"{sql_txt(q['id'])}, {sql_txt(p)}, '{q['tipo']}', {q['aula'] or 'null'}, {sql_txt(q['enunciado'])}, "
                       f"{jtxt(q['alternativas'])}, {int(q['correta'])}, {sql_txt(q.get('comentario', ''))}, {sql_txt(q['fonte'])}) "
                       "on conflict (id) do update set produto = excluded.produto, tipo = excluded.tipo, aula = excluded.aula, enunciado = excluded.enunciado, "
                       "alternativas = excluded.alternativas, correta = excluded.correta, comentario = excluded.comentario, fonte = excluded.fonte, atualizado_em = now();")
        executar('\n'.join(sql))
        if arquivos:
            chave = chave_servico()
            for arq, local in arquivos: subir(arq, local, chave)
        print('  enviado.')

if __name__ == '__main__':
    main()
