#!/usr/bin/env python3
"""Envia ao Supabase os planos (supabase/002_planos.sql) e as questões (questoes/*.json).

Uso:
  SUPABASE_TOKEN=... python3 ferramentas/enviar_supabase.py            # planos + questões
  SUPABASE_TOKEN=... python3 ferramentas/enviar_supabase.py --questoes # só questões
  python3 ferramentas/enviar_supabase.py --verificar                   # só confere, não envia

SUPABASE_TOKEN é um token de acesso pessoal (supabase.com/dashboard/account/tokens).
As questões são gravadas por "id": reenviar atualiza a questão sem duplicar.
"""
import json, os, sys, glob, urllib.request, urllib.error

PROJETO = 'xpxwigkpbypavytxrvxl'
RAIZ = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def sql_txt(s):
    return "'" + str(s).replace("'", "''") + "'"


def executar(sql):
    token = os.environ.get('SUPABASE_TOKEN')
    if not token:
        sys.exit('Defina SUPABASE_TOKEN com um token de acesso do Supabase.')
    req = urllib.request.Request(
        f'https://api.supabase.com/v1/projects/{PROJETO}/database/query',
        data=json.dumps({'query': sql}).encode(),
        headers={'Content-Type': 'application/json', 'Authorization': 'Bearer ' + token},
        method='POST')
    try:
        return urllib.request.urlopen(req).read().decode()
    except urllib.error.HTTPError as e:
        sys.exit(f'Erro {e.code}: {e.read().decode()[:500]}')


def questoes_sql():
    ind = json.load(open(os.path.join(RAIZ, 'questoes', 'indice.json'), encoding='utf-8'))
    linhas, ids = [], set()
    for arq in ind['arquivos']:
        f = json.load(open(os.path.join(RAIZ, 'questoes', arq), encoding='utf-8'))
        for q in f['questoes']:
            if q['id'] in ids:
                sys.exit(f'id repetido: {q["id"]}')
            ids.add(q['id'])
            dados = json.dumps(q, ensure_ascii=False)
            linhas.append(f"({sql_txt(q['id'])}, {sql_txt(f['especialidade'])}, {sql_txt(dados)}::jsonb)")
    print(f'{len(linhas)} questões em {len(ind["arquivos"])} arquivos.')
    if not linhas:
        return ''
    return ('insert into public.questoes (id, especialidade, dados) values\n' + ',\n'.join(linhas) +
            '\non conflict (id) do update set especialidade = excluded.especialidade, dados = excluded.dados, atualizado_em = now();')


if __name__ == '__main__':
    args = sys.argv[1:]
    sql_q = questoes_sql()
    if '--verificar' in args:
        sys.exit(0)
    if '--questoes' not in args:
        executar(open(os.path.join(RAIZ, 'supabase', '002_planos.sql'), encoding='utf-8').read())
        print('Planos enviados.')
    if sql_q:
        executar(sql_q)
        print('Questões enviadas.')
