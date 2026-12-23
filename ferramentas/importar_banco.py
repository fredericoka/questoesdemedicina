#!/usr/bin/env python3
"""Importa o acervo licenciado (JSON) para public.banco_questoes e as imagens para o armazenamento
privado questoes-img. O arquivo NÃO fica no repositório: passe o caminho como argumento.

Uso:
  SUPABASE_TOKEN=... python3 ferramentas/importar_banco.py acervo.json PASTA_IMAGENS [--verificar] [--sem-imagens]

Ficam de fora: duplicadas exatas, anuladas e questões sem gabarito. Comentários de origem vão para
public.banco_origem (uso interno, nunca exibidos).
"""
import hashlib, json, mimetypes, os, sys, urllib.parse, urllib.request
from concurrent.futures import ThreadPoolExecutor

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from enviar_supabase import executar, sql_txt  # noqa: E402

REF = 'xpxwigkpbypavytxrvxl'

AREA = {'Clínica Médica': 'Clínica Médica', 'Cirurgia': 'Cirurgia', 'Pediatria': 'Pediatria',
        'Ginecologia e Obstetrícia': 'Ginecologia e Obstetrícia',
        'Medicina Preventiva e Social': 'Preventiva'}

SUB = {
    # Clínica Médica
    'Cardiologia': 'Cardiologia', 'Pneumologia': 'Pneumologia', 'Gastroenterologia': 'Gastroenterologia',
    'Nefrologia': 'Nefrologia', 'Infectologia': 'Infectologia', 'Reumatologia': 'Reumatologia',
    'Neurologia': 'Neurologia', 'Hematologia': 'Hematologia',
    'Oncologia Clínica': 'Oncologia Clínica', 'Endocrinologia': 'Endocrinologia e Metabologia',
    'Alergia e Imunologia': 'Alergia e imunologia', 'Geriatria': 'Geriatria',
    'Cuidados Paliativos': 'Geriatria', 'Terapia Intensiva': 'Medicina intensiva e emergência',
    'Medicina de Emergência': 'Medicina intensiva e emergência', 'Toxicologia Clínica': 'Medicina intensiva e emergência',
    'Dermatologia': 'Dermatologia, oftalmologia e otorrinolaringologia',
    'Oftalmologia': 'Dermatologia, oftalmologia e otorrinolaringologia',
    'Otorrinolaringologia': 'Dermatologia, oftalmologia e otorrinolaringologia',
    'Psiquiatria': 'Psiquiatria', 'Nutrologia': 'Clínica geral e medicina hospitalar',
    'Medicina Esportiva': 'Clínica geral e medicina hospitalar',
    'Propedêutica e Raciocínio Clínico': 'Clínica geral e medicina hospitalar',
    'Ética e Bioética': 'Clínica geral e medicina hospitalar',
    # Cirurgia
    'Princípios Fundamentais em Cirurgia': 'Cirurgia geral e técnica operatória',
    'Anestesiologia': 'Avaliação perioperatória', 'Trauma e Emergência': 'Trauma e cirurgia de emergência',
    'Cirurgia Geral e Digestiva': 'Cirurgia do aparelho digestivo',
    'Cirurgia Bariátrica e Metabólica': 'Cirurgia do aparelho digestivo',
    'Coloproctologia': 'Coloproctologia', 'Ostomias Intestinais': 'Coloproctologia',
    'Cirurgia Vascular': 'Cirurgia vascular', 'Urologia': 'Urologia', 'Cirurgia Torácica': 'Cirurgia torácica',
    'Cirurgia de Cabeça e Pescoço': 'Cirurgia de cabeça e pescoço',
    'Cirurgia Plástica e Reparadora': 'Cirurgia plástica e reconstrutiva',
    'Oncologia Cirúrgica': 'Cirurgia oncológica', 'Hérnias da Parede Abdominal': 'Hérnias e parede abdominal',
    'Antibioticoprofilaxia e Infecção': 'Infecção e cuidados pós-operatórios',
    'Procedimentos Endoscópicos': 'Minimamente invasiva e tecnologia',
    'Cirurgia Cardíaca': 'Cirurgia geral e técnica operatória', 'Neurocirurgia': 'Cirurgia geral e técnica operatória',
    'Transplantes': 'Cirurgia geral e técnica operatória', 'Ortopedia e Traumatologia': 'Cirurgia geral e técnica operatória',
    # Pediatria
    'Puericultura e Crescimento': 'Puericultura e desenvolvimento', 'Neonatologia': 'Neonatologia',
    'Adolescência': 'Medicina do adolescente', 'Doenças Infecciosas Pediátricas': 'Infectologia e imunizações',
    'Hematologia Pediátrica': 'Hematologia e oncologia pediátricas', 'Oncologia Pediátrica': 'Hematologia e oncologia pediátricas',
    'Urgências Pediátricas': 'Emergência e terapia intensiva pediátrica',
    'Terapia Intensiva Pediátrica': 'Emergência e terapia intensiva pediátrica',
    'Distúrbios Genéticos e Metabólicos': 'Nutrologia e genética', 'Maus Tratos à Criança e Adolescente': 'Proteção da criança',
    'Cardiologia Pediátrica': 'Cardiologia pediátrica', 'Pneumologia Pediátrica': 'Pneumologia pediátrica',
    'Gastroenterologia Pediátrica': 'Gastroenterologia e hepatologia pediátricas',
    'Nefrologia Pediátrica': 'Nefrologia pediátrica', 'Endocrinologia Pediátrica': 'Endocrinologia pediátrica',
    'Imunologia e Alergia Pediátrica': 'Alergia e imunologia pediátricas',
    'Reumatologia Pediátrica': 'Reumatologia pediátrica', 'Neurologia Pediátrica': 'Neurologia pediátrica',
    # Preventiva
    'Saúde do Trabalhador': 'Medicina do Trabalho', 'Ética Médica e Bioética': 'Ética e Resoluções do CFM',
}
# Temas que ficam só na grande área (Cirurgia Pediátrica depende da área de origem).
SUB_POR_AREA = {('Cirurgia', 'Cirurgia Pediátrica'): 'Cirurgia pediátrica'}


def converter(d):
    vistos, saida, fora = set(), [], {'duplicada': 0, 'anulada': 0, 'sem gabarito': 0, 'sem área': 0}
    for q in d:
        alts = q['alternativas']
        chave = hashlib.md5((q['enunciado'].strip().lower() + '|' + '|'.join(a['texto'] for a in alts)).encode()).hexdigest()
        if chave in vistos:
            fora['duplicada'] += 1; continue
        vistos.add(chave)
        if q.get('anulada'):
            fora['anulada'] += 1; continue
        corretas = [i for i, a in enumerate(alts) if a.get('correta')]
        if len(corretas) != 1:
            fora['sem gabarito'] += 1; continue
        esp0 = (q.get('especialidades') or [None])[0]
        if esp0 not in AREA:
            fora['sem área'] += 1; continue
        area = AREA[esp0]
        tema = (q.get('temas') or [None])[0]
        sub = SUB_POR_AREA.get((esp0, tema)) or (SUB.get(tema) if not (esp0 == 'Pediatria' and tema in ('Cirurgia Pediátrica',)) else None)
        if esp0 == 'Ginecologia e Obstetrícia' or (esp0 == 'Medicina Preventiva e Social' and tema not in SUB):
            sub = None
        ce = [a['texto'].strip().upper() for a in alts] == ['CERTO', 'ERRADO']
        qid = 'QB-' + q['id'].replace('-', '')[:12]
        imgs = []
        for n, im in enumerate(q.get('imagens') or []):
            ext = os.path.splitext(im['arquivo'])[1].lower() or '.jpg'
            imgs.append({'origem': im['arquivo'].split('imagens/', 1)[-1], 'destino': f'{qid}/{n + 1}{ext}'})
        foco = (q.get('focos') or [None])[0]
        subfoco = (q.get('subfocos') or [None])[0]
        fonte = ' · '.join(str(x) for x in [q.get('instituicao'), q.get('exame'), q.get('ano')] if x)
        saida.append({
            'id': qid, 'area': area, 'especialidade': sub or area, 'assunto': tema if sub is None else (foco or tema),
            'subassunto': subfoco, 'exame': q.get('exame'), 'instituicao': q.get('instituicao'), 'ano': q.get('ano'),
            'prova': q.get('caderno'), 'focos': list(dict.fromkeys(([tema] if sub is None and tema else []) + (q.get('focos') or []))),
            'topicos': q.get('subfocos') or [], 'tipo': 'ce' if ce else 'mc', 'enunciado': q['enunciado'],
            'alternativas': None if ce else [a['texto'] for a in alts],
            'gabarito': ('C' if corretas[0] == 0 else 'E') if ce else 'ABCDE'[corretas[0]],
            'imagens': imgs, 'fonte': 'Prova: ' + fonte,
            'ref': q['id'], 'origem': {'comentario_ia': q.get('comentario_ia'),
                                       'alternativas': [a.get('comentario') for a in alts],
                                       'focos': q.get('focos'), 'subfocos': q.get('subfocos'), 'temas': q.get('temas')},
        })
    return saida, fora


def arr(xs):
    return "array[" + ','.join(sql_txt(x) for x in xs) + "]::text[]" if xs else "'{}'::text[]"


def enviar_lote(lote):
    v1, v2 = [], []
    for q in lote:
        alts = sql_txt(json.dumps(q['alternativas'], ensure_ascii=False)) + '::jsonb' if q['alternativas'] else 'null'
        ano = str(int(q['ano'])) if q['ano'] else 'null'
        v1.append('(' + ','.join([sql_txt(q['id']), sql_txt(q['area']), sql_txt(q['especialidade']), sql_txt(q['assunto']),
                                  sql_txt(q['subassunto']), sql_txt(q['exame']), sql_txt(q['instituicao']), ano,
                                  sql_txt(q['prova']), sql_txt(q['tipo']), sql_txt(q['enunciado']), alts,
                                  sql_txt(q['gabarito']), arr([i['destino'] for i in q['imagens']]), sql_txt(q['fonte']), arr(q['focos']), arr(q['topicos'])]) + ')')
        v2.append(f"({sql_txt(q['id'])},{sql_txt(q['ref'])},{sql_txt(json.dumps(q['origem'], ensure_ascii=False))}::jsonb)")
    executar('insert into public.banco_questoes (id,area,especialidade,assunto,subassunto,exame,instituicao,ano,prova,tipo,'
             'enunciado,alternativas,gabarito,imagens,fonte,focos,topicos) values ' + ','.join(v1) +
             ' on conflict (id) do update set area=excluded.area, especialidade=excluded.especialidade, assunto=excluded.assunto,'
             ' subassunto=excluded.subassunto, exame=excluded.exame, instituicao=excluded.instituicao, ano=excluded.ano,'
             ' prova=excluded.prova, tipo=excluded.tipo, enunciado=excluded.enunciado, alternativas=excluded.alternativas,'
             ' gabarito=excluded.gabarito, imagens=excluded.imagens, fonte=excluded.fonte, focos=excluded.focos, topicos=excluded.topicos, atualizado_em=now();'
             'insert into public.banco_origem (id,ref,dados) values ' + ','.join(v2) +
             ' on conflict (id) do update set ref=excluded.ref, dados=excluded.dados;')


def chave_servico():
    r = urllib.request.Request(f'https://api.supabase.com/v1/projects/{REF}/api-keys?reveal=true',
                               headers={'Authorization': 'Bearer ' + os.environ['SUPABASE_TOKEN']})
    return [x['api_key'] for x in json.load(urllib.request.urlopen(r)) if x.get('name') == 'service_role'][0]


def enviar_imagens(qs, pasta):
    k = chave_servico()
    nomes = {}
    for raiz, _, fs in os.walk(pasta):
        for f in fs:
            nomes.setdefault(f, os.path.join(raiz, f))
            nomes[os.path.relpath(os.path.join(raiz, f), pasta)] = os.path.join(raiz, f)
    tarefas = [(i['destino'], nomes.get(i['origem']) or nomes.get(os.path.basename(i['origem']))) for q in qs for i in q['imagens']]
    faltam = [d for d, p in tarefas if not p]

    def um(t):
        destino, caminho = t
        tipo = mimetypes.guess_type(caminho)[0] or 'image/jpeg'
        req = urllib.request.Request(f'https://{REF}.supabase.co/storage/v1/object/questoes-img/{urllib.parse.quote(destino)}',
                                     data=open(caminho, 'rb').read(), method='POST',
                                     headers={'Authorization': 'Bearer ' + k, 'apikey': k, 'Content-Type': tipo, 'x-upsert': 'true'})
        for tentativa in range(4):
            try:
                urllib.request.urlopen(req, timeout=120).read(); return True
            except Exception:
                if tentativa == 3: return False
    with ThreadPoolExecutor(8) as ex:
        ok = list(ex.map(um, [t for t in tarefas if t[1]]))
    print(f'Imagens: {sum(ok)} enviadas, {ok.count(False)} com erro, {len(faltam)} sem arquivo.')


def main():
    args = [a for a in sys.argv[1:] if not a.startswith('--')]
    d = json.load(open(args[0], encoding='utf-8'))
    qs, fora = converter(d)
    from collections import Counter
    print(f'{len(d)} no arquivo; {len(qs)} a importar; fora: {fora}')
    for (a, e), n in sorted(Counter((q['area'], q['especialidade']) for q in qs).items()):
        print(f'  {a} > {e}: {n}')
    if '--verificar' in sys.argv:
        return
    for i in range(0, len(qs), 500):
        enviar_lote(qs[i:i + 500])
        print(f'  {min(i + 500, len(qs))}/{len(qs)}', flush=True)
    if '--sem-imagens' not in sys.argv:
        enviar_imagens(qs, args[1])


if __name__ == '__main__':
    main()
