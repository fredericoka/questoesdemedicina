#!/usr/bin/env python3
"""Gera supabase/002_planos.sql a partir de PLANOS e MENUS do index.html.

Assinaturas (PLANOS) e cursos avulsos (cada curso da Educação Continuada) viram linhas
de public.planos; as especialidades de cada um vão para public.plano_especialidades.

Uso: python3 ferramentas/gerar_planos_sql.py && SUPABASE_TOKEN=... python3 ferramentas/enviar_supabase.py
"""
import json, os, re

RAIZ = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
html = open(os.path.join(RAIZ, 'index.html'), encoding='utf-8').read()

menus = json.loads(re.search(r'const MENUS = (\{.*?\});\n', html).group(1))
planos = re.findall(r"\{ sigla: '([^']+)',[^\n]*?\bnome: '([^']+)'", html)
CURSOS = 'Educação Continuada'


def q(s):
    return 'null' if s is None else "'" + str(s).replace("'", "''") + "'"


linhas_p, linhas_e = [], []
for sigla, nome in planos:
    if sigla == CURSOS:
        continue
    if sigla not in menus:
        raise SystemExit(f'Plano sem menu: {sigla}')
    linhas_p.append(f"  ({q(sigla)}, {q(nome)}, 'assinatura', null, null)")
    esp = []
    for g in menus[sigla]:
        for item in g['i']:
            e = item[2] if len(item) > 2 else item[0]
            if e not in esp:
                esp.append(e)
    linhas_e += [f'  ({q(sigla)}, {q(e)})' for e in esp]

for g in menus[CURSOS]:
    for item in g['i']:
        curso = item[0]
        horas = int(re.search(r'(\d+)h', item[1]).group(1))
        esp = item[2] if len(item) > 2 else item[0]
        linhas_p.append(f"  ({q(curso)}, {q(curso)}, 'curso', {q(g['g'])}, {horas})")
        linhas_e.append(f'  ({q(curso)}, {q(esp)})')

sql = ('-- Gerado por ferramentas/gerar_planos_sql.py a partir do index.html. Não editar à mão.\n'
       'begin;\ndelete from public.plano_especialidades;\n'
       'insert into public.planos (sigla, nome, tipo, bloco, carga_horaria) values\n' + ',\n'.join(linhas_p) +
       '\non conflict (sigla) do update set nome = excluded.nome, tipo = excluded.tipo, bloco = excluded.bloco, carga_horaria = excluded.carga_horaria;\n'
       'insert into public.plano_especialidades (plano, especialidade) values\n' + ',\n'.join(linhas_e) + ';\ncommit;\n')
open(os.path.join(RAIZ, 'supabase', '002_planos.sql'), 'w', encoding='utf-8').write(sql)
print(f'{len(linhas_p)} produtos, {len(linhas_e)} ligações produto-especialidade.')
