// Kikio - intermediário gratuito para a football-data.org (só Brasileirão Série A).
// A chave fica no segredo FOOTBALL_DATA_KEY (nunca no app nem no GitHub).
const ROOT = 'https://api.football-data.org/v4';
const COMP = `${ROOT}/competitions/BSA`;
const CORS = { 'Access-Control-Allow-Origin': 'https://guhalmeida9.github.io' };

const json = (obj, status = 200) =>
  new Response(JSON.stringify(obj), {
    status,
    headers: { 'Content-Type': 'application/json', ...CORS },
  });

const isId = (v) => /^\d{1,8}$/.test(v || '');

function route(url) {
  const p = url.pathname;
  const q = url.searchParams;
  const id = q.get('id');

  if (p === '/api/matches') {
    const d = q.get('date') || '';
    if (!/^\d{4}-\d{2}-\d{2}$/.test(d)) return { error: 'data inválida' };
    return { target: `${COMP}/matches?dateFrom=${d}&dateTo=${d}`, ttl: 60 };
  }
  if (p === '/api/standings') return { target: `${COMP}/standings`, ttl: 600 };
  if (p === '/api/scorers') return { target: `${COMP}/scorers?limit=20`, ttl: 600 };
  if (p === '/api/team') {
    if (!isId(id)) return { error: 'id inválido' };
    return { target: `${ROOT}/teams/${id}`, ttl: 3600 };
  }
  if (p === '/api/team-matches') {
    if (!isId(id)) return { error: 'id inválido' };
    return {
      target: `${ROOT}/teams/${id}/matches?competitions=BSA&status=SCHEDULED&limit=5`,
      ttl: 300,
    };
  }
  if (p === '/api/match') {
    if (!isId(id)) return { error: 'id inválido' };
    return { target: `${ROOT}/matches/${id}`, ttl: 60 };
  }
  return null;
}

export default {
  async fetch(request, env, ctx) {
    const url = new URL(request.url);
    const r = route(url);
    if (!r) return json({ error: 'rota não permitida' }, 404);
    if (r.error) return json({ error: r.error }, 400);
    if (!env.FOOTBALL_DATA_KEY) return json({ error: 'chave não configurada' }, 500);

    const cache = caches.default;
    const key = new Request(url.toString(), { method: 'GET' });
    const hit = await cache.match(key);
    if (hit) return hit;

    const up = await fetch(r.target, { headers: { 'X-Auth-Token': env.FOOTBALL_DATA_KEY } });
    const res = new Response(up.body, {
      status: up.status,
      headers: {
        'Content-Type': 'application/json',
        'Cache-Control': `public, max-age=${r.ttl}`,
        ...CORS,
      },
    });
    if (up.ok) ctx.waitUntil(cache.put(key, res.clone()));
    return res;
  },
};
