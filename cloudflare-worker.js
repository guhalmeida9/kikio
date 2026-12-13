// Kikio - intermediário gratuito para a football-data.org.
// A chave fica no segredo FOOTBALL_DATA_KEY (nunca no app nem no GitHub).
const COMPETITIONS = ['WC','CL','BL1','DED','BSA','PD','FL1','ELC','PPL','EC','SA','PL'];
const API = 'https://api.football-data.org/v4';

const json = (obj, status = 200) =>
  new Response(JSON.stringify(obj), { status, headers: { 'Content-Type': 'application/json' } });

export default {
  async fetch(request, env, ctx) {
    const url = new URL(request.url);
    let target, ttl;

    if (url.pathname === '/api/matches') {
      const d = url.searchParams.get('date') || '';
      if (!/^\d{4}-\d{2}-\d{2}$/.test(d)) return json({ error: 'data inválida' }, 400);
      target = `${API}/matches?dateFrom=${d}&dateTo=${d}`;
      ttl = 60;
    } else if (url.pathname === '/api/standings') {
      const c = url.searchParams.get('competition') || '';
      if (!COMPETITIONS.includes(c)) return json({ error: 'competição inválida' }, 400);
      target = `${API}/competitions/${c}/standings`;
      ttl = 600;
    } else {
      return json({ error: 'rota não permitida' }, 404);
    }

    if (!env.FOOTBALL_DATA_KEY) return json({ error: 'chave não configurada' }, 500);

    const cache = caches.default;
    const key = new Request(url.toString(), { method: 'GET' });
    const hit = await cache.match(key);
    if (hit) return hit;

    const up = await fetch(target, { headers: { 'X-Auth-Token': env.FOOTBALL_DATA_KEY } });
    const res = new Response(up.body, {
      status: up.status,
      headers: { 'Content-Type': 'application/json', 'Cache-Control': `public, max-age=${ttl}` },
    });
    if (up.ok) ctx.waitUntil(cache.put(key, res.clone()));
    return res;
  },
};
