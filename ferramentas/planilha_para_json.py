#!/usr/bin/env python3
"""Converte a planilha de questões (modelo-questoes.xlsx) nos arquivos da pasta questoes/.

Uso: python3 ferramentas/planilha_para_json.py caminho/da/planilha.xlsx [--verificar]

- Valida todas as linhas antes de gravar; se houver erro, nada é gravado.
- Questões com o mesmo id são atualizadas; as novas são acrescentadas.
- Id em branco: o script cria um (prefixo da especialidade + número).
- --verificar: só confere a planilha, sem gravar.
"""
import json, re, sys, unicodedata, datetime
from pathlib import Path

RAIZ = Path(__file__).resolve().parent.parent
PASTA = RAIZ / 'questoes'
TIPOS = {'múltipla escolha': 'mc', 'multipla escolha': 'mc', 'mc': 'mc',
         'certo ou errado': 'ce', 'ce': 'ce', 'flashcard': 'fc', 'fc': 'fc'}
COLS = ['id', 'especialidade', 'assunto', 'tipo', 'texto', 'A', 'B', 'C', 'D', 'E',
        'gabarito', 'resposta', 'fonte', 'revisor', 'data_revisao']


def especialidades_do_site():
    html = (RAIZ / 'index.html').read_text(encoding='utf-8')
    bloco = html[html.index('specs: ['):html.index('updates: [')]
    return re.findall(r'\{ nome: "([^"]+)"', bloco)


def slug(t):
    t = unicodedata.normalize('NFD', t).encode('ascii', 'ignore').decode().lower()
    return re.sub(r'[^a-z0-9]+', '-', t).strip('-')


def texto(v):
    if v is None:
        return ''
    if isinstance(v, (datetime.date, datetime.datetime)):
        return v.strftime('%Y-%m-%d')
    return str(v).strip()


def ler_linhas(caminho):
    if caminho.suffix.lower() == '.csv':
        import csv
        with open(caminho, encoding='utf-8-sig', newline='') as f:
            linhas = list(csv.reader(f))
    else:
        import openpyxl
        wb = openpyxl.load_workbook(caminho, data_only=True)
        ws = wb['Questões'] if 'Questões' in wb.sheetnames else wb.worksheets[0]
        linhas = [list(r) for r in ws.iter_rows(values_only=True)]
    for n, r in enumerate(linhas[1:], start=2):
        r = [texto(v) for v in r] + [''] * len(COLS)
        d = dict(zip(COLS, r[:len(COLS)]))
        if any(d.values()):
            yield n, d


def main():
    args = [a for a in sys.argv[1:] if not a.startswith('--')]
    if not args:
        print(__doc__); sys.exit(2)
    so_verificar = '--verificar' in sys.argv
    validas = especialidades_do_site()
    erros, novas = [], []
    for n, d in ler_linhas(Path(args[0])):
        e = lambda m: erros.append(f'Linha {n}: {m}')
        tipo = TIPOS.get(d['tipo'].lower())
        if d['especialidade'] not in validas:
            e(f'especialidade "{d["especialidade"]}" não existe no menu do site')
        if not d['assunto']:
            e('assunto em branco')
        if not tipo:
            e(f'tipo "{d["tipo"]}" inválido (use Múltipla escolha, Certo ou errado ou Flashcard)')
            continue
        if not d['texto']:
            e('enunciado (ou frente do flashcard) em branco')
        if not d['resposta']:
            e('comentário (ou verso do flashcard) em branco')
        if not d['fonte']:
            e('fonte em branco')
        q = {'id': d['id'], 'assunto': d['assunto'], 'tipo': tipo}
        if tipo == 'fc':
            q.update(frente=d['texto'], verso=d['resposta'])
        else:
            q['enunciado'] = d['texto']
            g = d['gabarito'].upper()
            if tipo == 'mc':
                alts = [d[k] for k in 'ABCDE']
                while alts and not alts[-1]:
                    alts.pop()
                if len(alts) < 2 or '' in alts:
                    e('preencha as alternativas em sequência, a partir da A (mínimo de duas)')
                if len(g) != 1 or not ('A' <= g <= 'E') or ord(g) - 65 >= len(alts):
                    e(f'gabarito "{d["gabarito"]}" não corresponde a uma alternativa preenchida')
                q.update(alternativas=alts, gabarito=g)
            else:
                if g in ('CERTO',):
                    g = 'C'
                if g in ('ERRADO',):
                    g = 'E'
                if g not in ('C', 'E'):
                    e(f'gabarito "{d["gabarito"]}" inválido para certo ou errado (use C ou E)')
                q['gabarito'] = g
            q['comentario'] = d['resposta']
        q.update(fonte=d['fonte'], revisor=d['revisor'] or None, data_revisao=d['data_revisao'] or None)
        novas.append((n, d['especialidade'], q))

    vistos = {}
    for n, esp, q in novas:
        if q['id']:
            if q['id'] in vistos:
                erros.append(f'Linha {n}: id {q["id"]} repetido (também na linha {vistos[q["id"]]})')
            vistos[q['id']] = n
    if erros:
        print('A planilha tem problemas; nada foi gravado:\n  ' + '\n  '.join(erros)); sys.exit(1)

    indice_p = PASTA / 'indice.json'
    indice = json.loads(indice_p.read_text(encoding='utf-8'))
    arquivos, contagem = {}, {'novas': 0, 'atualizadas': 0}
    for n, esp, q in novas:
        nome = slug(esp) + '.json'
        if nome not in arquivos:
            p = PASTA / nome
            arquivos[nome] = json.loads(p.read_text(encoding='utf-8')) if p.exists() else {'especialidade': esp, 'questoes': []}
        lista = arquivos[nome]['questoes']
        if not q['id']:
            pref = slug(esp).split('-')[0][:6].upper()
            usados = {x['id'] for x in lista}
            k = 1
            while f'{pref}-{k:03d}' in usados:
                k += 1
            q['id'] = f'{pref}-{k:03d}'
        pos = next((i for i, x in enumerate(lista) if x['id'] == q['id']), None)
        if pos is None:
            lista.append(q); contagem['novas'] += 1
        else:
            lista[pos] = q; contagem['atualizadas'] += 1
    pend = sum(1 for _, _, q in novas if not q['revisor'])
    print(f'{len(novas)} linhas válidas: {contagem["novas"]} novas, {contagem["atualizadas"]} atualizadas, {pend} sem revisor.')
    if so_verificar:
        print('Modo verificação: nada foi gravado.'); return
    for nome, dados in arquivos.items():
        (PASTA / nome).write_text(json.dumps(dados, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
        if nome not in indice['arquivos']:
            indice['arquivos'].append(nome)
    indice_p.write_text(json.dumps(indice, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
    print('Gravado em questoes/: ' + ', '.join(sorted(arquivos)))


if __name__ == '__main__':
    main()
