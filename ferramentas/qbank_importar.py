#!/usr/bin/env python3
"""Valida e importa questões autorais do QBank (inglês) no formato QDM_QUESTION_SCHEMA.json.

Uso:
  python3 ferramentas/qbank_importar.py qbank/lote.json --verificar     # só valida, não grava
  SUPABASE_TOKEN=... python3 ferramentas/qbank_importar.py qbank/lote.json

Importação nunca aprova nem publica: as questões entram no status do arquivo (padrão 'rascunho').
Questão já aprovada/publicada no banco não é sobrescrita (edite pelo fluxo editorial).
"""
import json, os, re, sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

COMPETENCIAS = {'diagnosis', 'management', 'mechanism', 'prevention', 'prognosis', 'ethics', 'interpretation'}
STATUS_IMPORT = {'rascunho', 'revisao_tecnica', 'revisao_medica'}
OBRIG = ['id', 'area', 'especialidade', 'topico', 'enunciado', 'alternativas', 'gabarito', 'explicacao',
         'objetivo_educacional', 'pontos_chave', 'referencias', 'dificuldade', 'competencia']
PERMITIDOS = set(OBRIG) | {'subtopico', 'diferenciais', 'midias', 'status', 'teste', 'autor'}
PROIBIDAS = re.compile(r'\b(medcurso|medcel|afya|estrat[eé]gia med|sanarflix|medway)\b', re.I)


def validar(lote, pasta):
    erros, ids = [], set()
    if not isinstance(lote, dict) or not isinstance(lote.get('questoes'), list) or not lote.get('lote'):
        return ['O arquivo precisa ter "lote" e a lista "questoes".']
    for n, q in enumerate(lote['questoes'], 1):
        p = f"Questão {n} ({q.get('id', 'sem id')})"
        for c in OBRIG:
            if c not in q or q[c] in (None, '', []):
                erros.append(f'{p}: falta "{c}".')
        for c in set(q) - PERMITIDOS:
            erros.append(f'{p}: campo desconhecido "{c}".')
        if not re.fullmatch(r'QA-[A-Z]{3,5}-\d{4}', str(q.get('id', ''))):
            erros.append(f'{p}: id fora do padrão QA-XXXX-0000.')
        if q.get('id') in ids:
            erros.append(f'{p}: id repetido no arquivo.')
        ids.add(q.get('id'))
        alts = q.get('alternativas') or []
        letras = [a.get('letra') for a in alts if isinstance(a, dict)]
        if not 4 <= len(alts) <= 8:
            erros.append(f'{p}: são necessárias de 4 a 8 alternativas.')
        if letras != [chr(65 + i) for i in range(len(letras))]:
            erros.append(f'{p}: letras das alternativas devem ser A, B, C… em ordem.')
        for a in alts:
            if not isinstance(a, dict) or not a.get('texto') or len(a.get('explicacao') or '') < 20:
                erros.append(f'{p}: alternativa {a.get("letra") if isinstance(a, dict) else "?"} sem texto ou sem explicação (mín. 20 caracteres).')
        if q.get('gabarito') not in letras:
            erros.append(f'{p}: gabarito não corresponde a nenhuma alternativa.')
        if len(set(a.get('texto', '').strip().lower() for a in alts if isinstance(a, dict))) != len(alts):
            erros.append(f'{p}: alternativas repetidas.')
        if len(q.get('enunciado') or '') < 80:
            erros.append(f'{p}: enunciado curto demais para um caso clínico (mín. 80 caracteres).')
        if len(q.get('explicacao') or '') < 150:
            erros.append(f'{p}: explicação curta demais (mín. 150 caracteres).')
        if not isinstance(q.get('dificuldade'), int) or not 1 <= q['dificuldade'] <= 5:
            erros.append(f'{p}: dificuldade deve ser inteiro de 1 a 5.')
        if q.get('competencia') not in COMPETENCIAS:
            erros.append(f'{p}: competência inválida ({q.get("competencia")}).')
        if q.get('status', 'rascunho') not in STATUS_IMPORT:
            erros.append(f'{p}: importação não pode entrar como "{q.get("status")}".')
        for r in q.get('referencias') or []:
            if not isinstance(r, dict) or not r.get('citacao') or not isinstance(r.get('ano'), int):
                erros.append(f'{p}: referência sem citação ou ano.')
            elif PROIBIDAS.search(r['citacao'] + ' ' + r.get('doi_ou_url', '')):
                erros.append(f'{p}: referência de cursinho não é aceita ({r["citacao"][:60]}…).')
        for m in q.get('midias') or []:
            if not os.path.isfile(os.path.join(pasta, 'midias', m.get('arquivo', ''))):
                erros.append(f'{p}: mídia não encontrada: midias/{m.get("arquivo")}.')
    return erros


def main():
    args = [a for a in sys.argv[1:] if not a.startswith('--')]
    if not args:
        sys.exit(__doc__)
    caminho = args[0]
    lote = json.load(open(caminho, encoding='utf-8'))
    erros = validar(lote, os.path.dirname(os.path.abspath(caminho)))
    if erros:
        print(f'{len(erros)} problema(s); nada foi gravado:')
        print('\n'.join('  - ' + e for e in erros))
        sys.exit(1)
    print(f'Lote "{lote["lote"]}": {len(lote["questoes"])} questão(ões) válidas.')
    if '--verificar' in sys.argv:
        return
    if lote and any(q.get('midias') for q in lote['questoes']):
        sys.exit('Envio de mídias do QBank entra na Fase 4 (Estúdio editorial). Retire as mídias ou aguarde.')
    from enviar_supabase import executar, sql_txt
    col = ['id', 'area', 'especialidade', 'topico', 'subtopico', 'enunciado', 'alternativas', 'gabarito', 'explicacao',
           'objetivo_educacional', 'pontos_chave', 'diferenciais', 'referencias', 'dificuldade', 'competencia', 'status', 'teste', 'autor']
    arr = lambda xs: ('array[' + ','.join(sql_txt(x) for x in xs) + ']::text[]') if xs else "'{}'::text[]"
    linhas = []
    for q in lote['questoes']:
        v = [sql_txt(q['id']), sql_txt(q['area']), sql_txt(q['especialidade']), sql_txt(q['topico']), sql_txt(q.get('subtopico')),
             sql_txt(q['enunciado']), sql_txt(json.dumps(q['alternativas'], ensure_ascii=False)) + '::jsonb', sql_txt(q['gabarito']),
             sql_txt(q['explicacao']), sql_txt(q['objetivo_educacional']), arr(q['pontos_chave']), arr(q.get('diferenciais') or []),
             sql_txt(json.dumps(q['referencias'], ensure_ascii=False)) + '::jsonb', str(q['dificuldade']), sql_txt(q['competencia']),
             sql_txt(q.get('status', 'rascunho')), 'true' if q.get('teste') else 'false', sql_txt(q.get('autor') or lote.get('autor'))]
        linhas.append('(' + ','.join(v) + ')')
    atual = ', '.join(f'{c} = excluded.{c}' for c in col[1:])
    r = executar(f'insert into public.qb_questoes ({",".join(col)}) values {",".join(linhas)} '
                 f'on conflict (id) do update set {atual} where public.qb_questoes.status not in (\'aprovada\', \'publicada\') '
                 'returning id;')
    r = json.loads(r)
    print(f'Gravadas {len(r)} de {len(lote["questoes"])}. As demais já estão aprovadas/publicadas e não foram alteradas.')


if __name__ == '__main__':
    main()
