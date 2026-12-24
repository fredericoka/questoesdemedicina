#!/usr/bin/env python3
"""Importa a planilha semanal de concursos (ferramentas/modelo-concursos.xlsx) para a tabela `concursos`.

Uso:  python3 ferramentas/concursos_planilha.py planilha.xlsx --verificar
      SUPABASE_TOKEN=... python3 ferramentas/concursos_planilha.py planilha.xlsx

Cada linha é identificada por Órgão + Cargo (chave "pl:..."): reenviar a planilha atualiza, não duplica.
Concursos que saírem da planilha não são apagados; marque a situação "Encerrado" para tirá-los do site.
"""
import sys, re, json, unicodedata, datetime
from openpyxl import load_workbook

COLS = ['Órgão', 'Cargo', 'Esfera', 'UF', 'Município', 'Situação', 'Banca', 'Vagas', 'Salário (R$)',
        'Inscrições de', 'Inscrições até', 'Data da prova', 'Link do edital', 'Fonte oficial', 'Link da fonte', 'Data da publicação']
SIT = {'previsto': 'previsto', 'autorizado': 'autorizado', 'edital publicado': 'edital', 'inscricoes abertas': 'inscricoes',
       'prova marcada': 'prova', 'resultado': 'resultado', 'encerrado': 'encerrado'}
ESF = {'municipal', 'estadual', 'federal', 'militar'}

def sem_acento(t): return ''.join(c for c in unicodedata.normalize('NFD', str(t or '')) if unicodedata.category(c) != 'Mn').lower().strip()
def data(v):
    if v in (None, ''): return None
    if isinstance(v, (datetime.date, datetime.datetime)): return v.strftime('%Y-%m-%d')
    m = re.match(r'(\d{1,2})/(\d{1,2})/(\d{4})$', str(v).strip())
    if not m: raise ValueError(f'data inválida: {v} (use dd/mm/aaaa)')
    return f'{m[3]}-{int(m[2]):02d}-{int(m[1]):02d}'
def num(v):
    if v in (None, ''): return None
    return float(str(v).replace('R$', '').replace('.', '').replace(',', '.').strip()) if isinstance(v, str) else float(v)

def ler(arq):
    ws = load_workbook(arq, data_only=True).worksheets[0]
    cab = [str(c.value or '').strip() for c in ws[1]]
    falta = [c for c in COLS if c not in cab]
    if falta: sys.exit('Colunas que faltam: ' + ', '.join(falta))
    linhas, erros = [], []
    for n, row in enumerate(ws.iter_rows(min_row=2, values_only=True), start=2):
        r = dict(zip(cab, row))
        if not any(r.get(c) for c in COLS): continue
        try:
            org = str(r['Órgão'] or '').strip()
            if not org: raise ValueError('Órgão vazio')
            sit = SIT.get(sem_acento(r['Situação'] or 'previsto'))
            if not sit: raise ValueError(f"situação inválida: {r['Situação']} (use: {', '.join(k.capitalize() for k in SIT)})")
            esf = sem_acento(r['Esfera']) or None
            if esf and esf not in ESF: raise ValueError(f"esfera inválida: {r['Esfera']}")
            if not r['Fonte oficial'] or not r['Link da fonte']: raise ValueError('falta a fonte oficial e o link dela')
            cargo = str(r['Cargo'] or '').strip() or None
            linhas.append({
                'chave': 'pl:' + re.sub(r'[^a-z0-9]+', '-', sem_acento(org + ' ' + (cargo or ''))).strip('-'),
                'orgao': org, 'cargo': cargo, 'esfera': esf, 'uf': (str(r['UF'] or '').strip().upper() or None),
                'municipio': (str(r['Município'] or '').strip() or None), 'status': sit, 'banca': (str(r['Banca'] or '').strip() or None),
                'vagas': int(num(r['Vagas'])) if num(r['Vagas']) is not None else None, 'salario': num(r['Salário (R$)']),
                'inscricoes_ini': data(r['Inscrições de']), 'inscricoes_fim': data(r['Inscrições até']), 'data_prova': data(r['Data da prova']),
                'link_edital': (str(r['Link do edital'] or '').strip() or None), 'fonte_nome': str(r['Fonte oficial']).strip(),
                'fonte_url': str(r['Link da fonte']).strip(), 'fonte_data': data(r['Data da publicação']), 'situacao': 'publicado'})
        except Exception as e:
            erros.append(f'Linha {n}: {e}')
    return linhas, erros

if __name__ == '__main__':
    if len(sys.argv) < 2: sys.exit(__doc__)
    linhas, erros = ler(sys.argv[1])
    for l in linhas: print(f"  {l['status']:<11} {l['orgao']} – {l['cargo'] or ''}")
    if erros: print('\n'.join(erros)); sys.exit(1)
    print(f'{len(linhas)} concurso(s) válidos.')
    if '--verificar' in sys.argv: sys.exit(0)
    sys.path.insert(0, 'ferramentas'); from enviar_supabase import executar
    lit = lambda v: 'null' if v is None else (str(v) if isinstance(v, (int, float)) else "'" + str(v).replace("'", "''") + "'")
    cols = list(linhas[0].keys())
    vals = ',\n'.join('(' + ','.join(lit(l[c]) for c in cols) + ')' for l in linhas)
    upd = ','.join(f'{c}=excluded.{c}' for c in cols if c != 'chave')
    executar(f"insert into public.concursos ({','.join(cols)}) values {vals} on conflict (chave) do update set {upd}, atualizado_em=now()")
    print('Enviado.')
