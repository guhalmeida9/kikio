// Kikio - intermediário gratuito (só Brasileirão Série A + notícias por RSS).
// A chave da football-data.org fica no segredo FOOTBALL_DATA_KEY.
const ROOT = 'https://api.football-data.org/v4';
const COMP = `${ROOT}/competitions/BSA`;
const CORS = { 'Access-Control-Allow-Origin': 'https://guhalmeida9.github.io' };

const FEEDS = {
  trivela: { name: 'Trivela', url: 'https://trivela.com.br/feed/' },
  uol: { name: 'UOL Esporte', url: 'https://rss.uol.com.br/feed/esporte.xml' },
};

const json = (obj, status = 200, extra = {}) =>
  new Response(JSON.stringify(obj), {
    status,
    headers: { 'Content-Type': 'application/json', ...CORS, ...extra },
  });

const isId = (v) => /^\d{1,8}$/.test(v || '');

// ---------- RSS: guarda só título, link, data e foto (nunca o texto da matéria) ----------

// Lê o feed na codificação que o site informa (o UOL usa ISO-8859-1).
async function readText(res) {
  const m = (res.headers.get("Content-Type") || "").match(/charset=([\w-]+)/i);
  const buf = await res.arrayBuffer();
  try {
    return new TextDecoder(m ? m[1] : "utf-8").decode(buf);
  } catch (e) {
    return new TextDecoder("utf-8").decode(buf);
  }
}
const decode = (s) =>
  s
    .replace(/<!\[CDATA\[([\s\S]*?)\]\]>/g, '$1')
    .replace(/<[^>]+>/g, '')
    .replace(/&#x([0-9a-f]+);/gi, (_, h) => String.fromCharCode(parseInt(h, 16)))
    .replace(/&#(\d+);/g, (_, n) => String.fromCharCode(Number(n)))
    .replace(/&quot;/g, '"')
    .replace(/&apos;/g, "'")
    .replace(/&lt;/g, '<')
    .replace(/&gt;/g, '>')
    .replace(/&amp;/g, '&')
    .trim();

const tag = (item, name) => {
  const m = item.match(new RegExp(`<${name}(?:\\s[^>]*)?>([\\s\\S]*?)</${name}>`));
  return m ? decode(m[1]) : '';
};

const PT_MONTHS = { Fev: 'Feb', Abr: 'Apr', Mai: 'May', Ago: 'Aug', Set: 'Sep', Out: 'Oct', Dez: 'Dec' };

function parseDate(s) {
  const t = s
    .replace(/^[^,]*,\s*/, '')
    .replace(/\b(Fev|Abr|Mai|Ago|Set|Out|Dez)\b/, (m) => PT_MONTHS[m]);
  const ms = Date.parse(t);
  return Number.isNaN(ms) ? null : new Date(ms).toISOString();
}

// Sites de onde aceitamos repassar fotos de notícias.
const IMG_HOSTS = ['trivela.com.br', 'media.trivela.com.br', 'conteudo.imguol.com.br', 'imguol.com.br'];
const imgHostOk = (h) => IMG_HOSTS.some((d) => h === d || h.endsWith(`.${d}`));

// Acha a foto da notícia: media:content, enclosure ou o primeiro <img> do texto.
function findImage(item) {
  const raw = item.replace(/<!\[CDATA\[([\s\S]*?)\]\]>/g, '$1');
  const m =
    raw.match(/<media:(?:content|thumbnail)[^>]*\burl=["']([^"']+)["']/i) ||
    raw.match(/<enclosure[^>]*\burl=["']([^"']+)["'][^>]*type=["']image/i) ||
    raw.match(/<img[^>]*\bsrc=["']([^"']+)["']/i);
  if (!m) return null;
  let url = m[1].replace(/&amp;/g, '&');
  // O UOL manda miniatura 142x100; pede uma versão maior.
  url = url.replace(/_v2_\d+x\d+\.(jpe?g|png|webp)$/i, '_v2_900x506.$1');
  try {
    const u = new URL(url);
    return u.protocol === 'https:' && imgHostOk(u.hostname) ? u.toString() : null;
  } catch (e) {
    return null;
  }
}

function parseRss(xml) {
  const items = [];
  for (const m of xml.matchAll(/<item[\s>][\s\S]*?<\/item>/g)) {
    const it = m[0];
    const title = tag(it, 'title');
    const link = tag(it, 'link');
    if (!title || !/^https?:\/\//.test(link)) continue;
    items.push({ title, link, date: parseDate(tag(it, 'pubDate')), image: findImage(it) });
  }
  items.sort((a, b) => (b.date || '').localeCompare(a.date || ''));
  return items.slice(0, 20);
}

// ---------- Rotas da football-data.org ----------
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
  if (p === '/api/round') {
    const n = Number(q.get('matchday'));
    if (!Number.isInteger(n) || n < 1 || n > 38) return { error: 'rodada inválida' };
    return { target: `${COMP}/matches?matchday=${n}`, ttl: 300 };
  }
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
    const cache = caches.default;
    const key = new Request(url.toString(), { method: 'GET' });

    if (url.pathname === '/api/news') {
      const feed = FEEDS[url.searchParams.get('source') || ''];
      if (!feed) return json({ error: 'fonte inválida' }, 400);
      const hit = await cache.match(key);
      if (hit) return hit;
      const up = await fetch(feed.url, {
        headers: { 'User-Agent': 'KikioApp/1.0 (app de fãs, sem fins lucrativos)' },
      });
      if (!up.ok) return json({ error: 'fonte indisponível' }, 502);
      const res = json({ source: feed.name, items: parseRss(await readText(up)) }, 200, {
        'Cache-Control': 'public, max-age=600',
      });
      ctx.waitUntil(cache.put(key, res.clone()));
      return res;
    }

    // Foto de notícia: só de sites da lista, só imagem, até 3 MB.
    if (url.pathname === '/api/img') {
      let target;
      try {
        target = new URL(url.searchParams.get('url') || '');
      } catch (e) {
        return json({ error: 'url inválida' }, 400);
      }
      if (target.protocol !== 'https:' || !imgHostOk(target.hostname)) {
        return json({ error: 'imagem não permitida' }, 400);
      }
      const hit = await cache.match(key);
      if (hit) return hit;
      // No UOL, se o tamanho grande falhar, tenta tamanhos menores.
      const tries = [target.toString()];
      if (/_v2_\d+x\d+\.(jpe?g|png|webp)$/i.test(target.pathname)) {
        for (const s of ['615x300', '450x450', '300x200', '142x100']) {
          tries.push(target.toString().replace(/_v2_\d+x\d+\./i, `_v2_${s}.`));
        }
      }
      let up;
      for (const t of tries) {
        up = await fetch(t, { headers: { 'User-Agent': 'KikioApp/1.0' } });
        if (up.ok && (up.headers.get('Content-Type') || '').startsWith('image/')) break;
      }
      const type = up.headers.get('Content-Type') || '';
      const size = Number(up.headers.get('Content-Length') || 0);
      if (!up.ok || !type.startsWith('image/') || size > 3_000_000) {
        return json({ error: 'imagem indisponível' }, 404);
      }
      const res = new Response(up.body, {
        status: 200,
        headers: { 'Content-Type': type, 'Cache-Control': 'public, max-age=86400', ...CORS },
      });
      ctx.waitUntil(cache.put(key, res.clone()));
      return res;
    }

    if (url.pathname === '/api/crest') {
      let target;
      try {
        target = new URL(url.searchParams.get('url') || '');
      } catch (e) {
        return json({ error: 'url inválida' }, 400);
      }
      const okPath = /^\/[A-Za-z0-9_\-\/]+\.(png|jpg|jpeg|webp)$/.test(target.pathname);
      if (target.protocol !== 'https:' || target.hostname !== 'crests.football-data.org' || !okPath) {
        return json({ error: 'imagem não permitida' }, 400);
      }
      const hit = await cache.match(key);
      if (hit) return hit;
      const up = await fetch(target.toString());
      if (!up.ok) return json({ error: 'imagem indisponível' }, 404);
      const res = new Response(up.body, {
        status: 200,
        headers: {
          'Content-Type': up.headers.get('Content-Type') || 'image/png',
          'Cache-Control': 'public, max-age=604800',
          ...CORS,
        },
      });
      ctx.waitUntil(cache.put(key, res.clone()));
      return res;
    }

    const r = route(url);
    if (!r) return json({ error: 'rota não permitida' }, 404);
    if (r.error) return json({ error: r.error }, 400);
    if (!env.FOOTBALL_DATA_KEY) return json({ error: 'chave não configurada' }, 500);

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
