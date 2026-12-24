// Coletor diário do painel de concursos médicos (fontes oficiais).
// Publica direto (filtro só aceita cargo de médico); o site mostra só os últimos 90 dias.
// Chamado 1x/dia pelo pg_cron com o cabeçalho x-coletor = segredo COLETOR_SEGREDO.
import { createClient } from 'npm:@supabase/supabase-js@2';

const diag: string[] = [];
const limpa = (t: string) => (t || '').replace(/<[^>]+>/g, '').replace(/\s+/g, ' ').trim();
function statusPorTexto(t: string): string {
  const s = t.toLowerCase();
  if (/homologa|resultado final|classifica[çc][ãa]o final/.test(s)) return 'resultado';
  if (/inscri[çc](ão|ões)/.test(s) && /abertura|estar[ãa]o abertas|per[íi]odo de inscri/.test(s)) return 'inscricoes';
  if (/edital/.test(s) && /abertura|torna p[úu]blica a realiza/.test(s)) return 'edital';
  if (/autoriza/.test(s)) return 'autorizado';
  return 'edital';
}
// Só cargos de MÉDICO (não professor de medicina, não veterinário, não a "junta médica" da posse).
const CARGO_MEDICO = /(cargo|emprego|fun[çc][ãa]o)\s+(p[úu]blico\s+)?de\s+m[ée]dic|m[ée]dic[oa]s?\s*[-–(/:]\s*[a-zçãéêíóú]|m[ée]dic[oa]s?\s+(legista|perit|especialista|cl[íi]nic|plantonista|do trabalho|da fam[íi]lia|psiquiatra|pediatra|cirurgi|anestesi|ginecolog|intensivista|radiolog|ortoped|cardiolog|generalista|auditor|regulador)|perit[oa]s?\s+m[ée]dic|m[ée]dic[oa]\s+legista/i;
const NAO = /veterin|docente|magist[ée]rio|professor|m[ée]dic[oa]\s+oficial|junta\s+m[ée]dica|inspe[çc][ãa]o\s+m[ée]dica|atestado\s+m[ée]dico|per[íi]cia\s+m[ée]dica\s+oficial/i;
const ehMedico = (t: string) => /concurso|processo seletivo/i.test(t) && CARGO_MEDICO.test(t.replace(NAO, ' ')) && !/docente|magist[ée]rio|professor/i.test(t.slice(0, 250));

// Diário Oficial da União, seção 3 (editais), busca pública da Imprensa Nacional.
async function dou(): Promise<any[]> {
  const out: any[] = [];
  for (const q of ['"cargo de médico"', 'edital concurso médico', 'processo seletivo médico', '"médico legista"', '"perito médico"', '"médico especialista" concurso']) {
    const u = `https://www.in.gov.br/consulta/-/buscar/dou?q=${encodeURIComponent(q)}&s=do3&exactDate=semana&sortType=0&delta=50`;
    const r = await fetch(u, { headers: { 'User-Agent': 'Mozilla/5.0 (QdM painel de concursos)' } });
    diag.push('dou ' + r.status);
    if (!r.ok) continue;
    const html = await r.text();
    const m = html.match(/BuscaDouPortlet_params"[^>]*>([\s\S]*?)<\/script>/);
    if (!m) { diag.push('sem json ' + html.length); continue; }
    const arr = JSON.parse(m[1]).jsonArray || []; diag.push('itens ' + arr.length);
    for (const x of arr) {
      const trecho = limpa(x.content), tit = limpa(x.title);
      if (!ehMedico(tit + ' ' + trecho)) continue;
      const [d, mm, a] = (x.pubDate || '').split('/');
      const org = (x.hierarchyStr || '').split('/');
      out.push({
        chave: 'dou:' + x.urlTitle, orgao: org[1] || org[0] || 'Órgão federal', cargo: null, esfera: 'federal',
        status: statusPorTexto(tit + ' ' + trecho), fonte_nome: 'Diário Oficial da União – ' + tit,
        fonte_url: 'https://www.in.gov.br/web/dou/-/' + x.urlTitle, fonte_data: a ? `${a}-${mm}-${d}` : null,
        trecho: trecho.slice(0, 600), situacao: 'publicado'
      });
    }
  }
  return out;
}

// Querido Diário (diários municipais). Em 12/2026 a API recusava a conexão; tenta e segue.
async function queridoDiario(): Promise<any[]> {
  const desde = new Date(Date.now() - 3 * 864e5).toISOString().slice(0, 10);
  const out: any[] = [];
  for (const q of ['"concurso público" médico', '"processo seletivo" médico']) {
    try {
      const r = await fetch(`https://api.queridodiario.ok.org.br/gazettes?querystring=${encodeURIComponent(q)}&published_since=${desde}&size=100&excerpt_size=500&number_of_excerpts=1`);
      if (!r.ok) continue;
      for (const g of (await r.json()).gazettes || []) {
        const trecho = limpa(g.excerpts?.[0] || '');
        if (!g.url || !ehMedico(trecho)) continue;
        out.push({ chave: 'qd:' + g.url, orgao: 'Prefeitura de ' + g.territory_name, esfera: 'municipal', uf: g.state_code, municipio: g.territory_name,
          status: statusPorTexto(trecho), fonte_nome: 'Diário Oficial do Município', fonte_url: g.url, fonte_data: g.date, trecho: trecho.slice(0, 600), situacao: 'publicado' });
      }
    } catch (_) { /* fonte indisponível */ }
  }
  return out;
}

Deno.serve(async (req) => {
  const seg = Deno.env.get('COLETOR_SEGREDO');
  if (!seg || req.headers.get('x-coletor') !== seg) return new Response('não autorizado', { status: 401 });
  const sb = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!);
  const res: Record<string, number> = {};
  for (const [nome, f] of [['dou', dou], ['querido_diario', queridoDiario]] as const) {
    let linhas: any[] = [];
    try { linhas = await f(); } catch (_) { /* segue */ }
    const unicas = [...new Map(linhas.map(l => [l.chave, l])).values()];
    diag.push(nome + ' filtradas ' + unicas.length);
    let n = 0;
    if (unicas.length) { const { data, error } = await sb.from('concursos').upsert(unicas, { onConflict: 'chave', ignoreDuplicates: true }).select('id'); n = data?.length || 0; if (error) diag.push(nome + ' erro ' + error.message); }
    res[nome] = n;
  }
  return new Response(JSON.stringify({ novos: res, diag }), { headers: { 'content-type': 'application/json' } });
});
