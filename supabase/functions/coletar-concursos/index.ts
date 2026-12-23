// Coletor diário do painel de concursos médicos.
// Fonte: Querido Diário (Open Knowledge Brasil), base aberta dos diários oficiais municipais.
// Tudo entra como 'pendente': só aparece no site depois de conferido por editor/admin.
import { createClient } from 'npm:@supabase/supabase-js@2';

const API = 'https://api.queridodiario.ok.org.br/gazettes';
const BUSCAS = ['"concurso público" médico', '"processo seletivo" médico'];

function statusPorTexto(t: string): string {
  const s = t.toLowerCase();
  if (/inscriç(ão|ões)\s+(estar(ão)?|abertas|no período)/.test(s)) return 'inscricoes';
  if (/edital\s+(de abertura|n[º°o.])/.test(s)) return 'edital';
  if (/autoriza(ção|da|do)?\s.*concurso/.test(s)) return 'autorizado';
  return 'previsto';
}

Deno.serve(async (req) => {
  if (req.headers.get('authorization') !== `Bearer ${Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')}`) return new Response('não autorizado', { status: 401 });
  const sb = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!);
  const desde = new Date(Date.now() - 3 * 864e5).toISOString().slice(0, 10);
  let novos = 0;
  for (const q of BUSCAS) {
    const u = `${API}?querystring=${encodeURIComponent(q)}&published_since=${desde}&size=100&excerpt_size=500&number_of_excerpts=1`;
    const r = await fetch(u, { headers: { 'User-Agent': 'QdM-painel-concursos/1.0' } });
    if (!r.ok) continue;
    const { gazettes = [] } = await r.json();
    const linhas = gazettes.map((g: any) => {
      const trecho = (g.excerpts?.[0] || '').replace(/\s+/g, ' ').trim();
      return {
        chave: 'qd:' + (g.url || g.txt_url),
        orgao: 'Prefeitura de ' + g.territory_name,
        esfera: 'municipal', uf: g.state_code, municipio: g.territory_name,
        status: statusPorTexto(trecho),
        fonte_nome: 'Diário Oficial do Município', fonte_url: g.url, fonte_data: g.date,
        trecho: trecho.slice(0, 600), situacao: 'pendente'
      };
    }).filter((l: any) => l.fonte_url && /m[ée]dic/i.test(l.trecho));
    if (linhas.length) {
      const { data } = await sb.from('concursos').upsert(linhas, { onConflict: 'chave', ignoreDuplicates: true }).select('id');
      novos += data?.length || 0;
    }
  }
  return new Response(JSON.stringify({ novos }), { headers: { 'content-type': 'application/json' } });
});
