#!/usr/bin/env python3
"""Envia materiais/materiais.json (aba Resumos) para a tabela public.materiais do Supabase.
Uso: SUPABASE_TOKEN=... python3 ferramentas/enviar_materiais.py
Atualiza por id; materiais que saíram do arquivo são apagados da tabela."""
import json, os, sys
sys.path.insert(0, os.path.dirname(__file__))
from enviar_supabase import executar, sql_txt

RAIZ = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CAMPOS = ('id', 'tipo', 'area', 'titulo', 'ano', 'escopo', 'esps')

def main():
    lista = json.load(open(os.path.join(RAIZ, 'materiais', 'materiais.json'), encoding='utf-8'))
    ids = set()
    for m in lista:
        for c in ('id', 'tipo', 'area', 'titulo'):
            if not m.get(c): sys.exit(f'Material sem "{c}": {m.get("titulo") or m}')
        if m['id'] in ids: sys.exit(f'id repetido: {m["id"]}')
        if not m.get('esps'): sys.exit(f'{m["id"]} sem etiquetas de especialidade (esps)')
        ids.add(m['id'])
    vals = []
    for i, m in enumerate(lista):
        dados = {k: v for k, v in m.items() if k not in CAMPOS}
        esps = 'array[' + ','.join(sql_txt(e) for e in m['esps']) + ']::text[]'
        vals.append(f"({sql_txt(m['id'])},{sql_txt(m['tipo'])},{sql_txt(m['area'])},{sql_txt(m['titulo'])},"
                    f"{sql_txt(m.get('ano') or '')},{sql_txt(m.get('escopo') or '')},{sql_txt(json.dumps(dados, ensure_ascii=False))}::jsonb,{esps},{i})")
    executar('insert into public.materiais (id,tipo,area,titulo,ano,escopo,dados,esps,ordem) values ' + ','.join(vals) +
             ' on conflict (id) do update set tipo=excluded.tipo, area=excluded.area, titulo=excluded.titulo, ano=excluded.ano,'
             ' escopo=excluded.escopo, dados=excluded.dados, esps=excluded.esps, ordem=excluded.ordem, atualizado=now();'
             ' delete from public.materiais where not (id = any(array[' + ','.join(sql_txt(x) for x in ids) + ']));')
    print(f'{len(lista)} materiais enviados.')

if __name__ == '__main__':
    main()
