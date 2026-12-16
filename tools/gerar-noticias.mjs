// Robô de notícias do Kikio.
//
// Lê os jogos, a tabela e a artilharia do Brasileirão (pelo nosso Worker) e
// escreve matérias próprias com modelos de texto: uma por jogo encerrado e um
// resumo quando a rodada termina. Grava direto no Firestore, publicadas.
//
// Roda no GitHub Actions (gerar-noticias.yml). Variáveis:
//   KIKIO_API_BASE_URL         endereço do Worker
//   FIREBASE_SERVICE_ACCOUNT   JSON da conta de serviço do Firebase (secret)
//   DIAS                       só escreve sobre jogos dos últimos N dias (padrão 3)
//   TESTE=1                    só mostra as matérias na tela, sem gravar
//
// Cada matéria tem um id fixo (auto-jogo-<id>, auto-rodada-<n>), então rodar de
// novo nunca duplica nada, e uma matéria editada pela equipe não é sobrescrita.

import { createSign } from 'node:crypto';

const API = (process.env.KIKIO_API_BASE_URL || '').replace(/\/+$/, '');
const DIAS = Number(process.env.DIAS || 3);
const TESTE = process.env.TESTE === '1' || !process.env.FIREBASE_SERVICE_ACCOUNT;
const AUTOR = 'Redação Kikio';
const FUSO = 'America/Sao_Paulo';

if (!API) {
  console.error('Falta KIKIO_API_BASE_URL.');
  process.exit(1);
}

// ------------------------------------------------------------------ dados

async function get(path) {
  for (let tentativa = 1; ; tentativa++) {
    const r = await fetch(API + path);
    if (r.ok) return r.json();
    if (r.status === 429 && tentativa < 4) {
      await new Promise((ok) => setTimeout(ok, 20000)); // limite por minuto
      continue;
    }
    throw new Error(`${path}: HTTP ${r.status}`);
  }
}

const nome = (t) => t?.shortName || t?.name || '?';

// Escolha "aleatória" mas sempre igual para o mesmo jogo.
function escolha(semente, opcoes) {
  let h = 0;
  for (const c of String(semente)) h = (h * 31 + c.charCodeAt(0)) >>> 0;
  return opcoes[h % opcoes.length];
}

function dataPt(iso) {
  const d = new Date(iso);
  const dia = new Intl.DateTimeFormat('pt-BR', { timeZone: FUSO, weekday: 'long' }).format(d);
  const dm = new Intl.DateTimeFormat('pt-BR', { timeZone: FUSO, day: '2-digit', month: '2-digit' }).format(d);
  const prep = /sábado|domingo/.test(dia) ? 'no' : 'na';
  return `${prep} ${dia}, ${dm}`;
}

function zona(pos, total) {
  if (pos <= 6) return 'na zona de classificação para a Libertadores';
  if (pos <= 12) return 'na zona da Sul-Americana';
  if (pos > total - 4) return 'na zona de rebaixamento';
  return null;
}

const gols = (n) => (n === 1 ? '1 gol' : `${n} gols`);
const pontos = (n) => (n === 1 ? '1 ponto' : `${n} pontos`);

// ------------------------------------------------------------------ modelos

function materiaDoJogo(m, tabela) {
  const H = nome(m.homeTeam), A = nome(m.awayTeam);
  const gh = m.score.fullTime.home, ga = m.score.fullTime.away;
  const ih = m.score.halfTime?.home ?? null, ia = m.score.halfTime?.away ?? null;
  const s = m.id;
  const quando = dataPt(m.utcDate);
  const rodada = m.matchday;

  let titulo, frase;
  if (gh === ga) {
    titulo = gh === 0
      ? escolha(s, [`${H} e ${A} ficam no 0 a 0`, `Sem gols entre ${H} e ${A}`])
      : escolha(s, [`${H} e ${A} empatam em ${gh} a ${ga}`, `${H} e ${A} ficam no ${gh} a ${ga}`]);
    frase = gh === 0
      ? 'O jogo terminou sem gols.'
      : `O jogo terminou empatado em ${gh} a ${ga}.`;
  } else {
    const casa = gh > ga;
    const [V, P, gv, gp] = casa ? [H, A, gh, ga] : [A, H, ga, gh];
    const virada = ih != null && (casa ? ih < ia : ia < ih);
    const dif = gv - gp;
    const onde = casa ? 'em casa' : 'fora de casa';
    if (virada) {
      titulo = escolha(s, [`${V} vira sobre ${P} e vence por ${gv} a ${gp}`, `De virada, ${V} bate ${P} por ${gv} a ${gp}`]);
    } else if (dif >= 3) {
      titulo = escolha(s, [`${V} goleia ${P} por ${gv} a ${gp}`, `${V} atropela ${P}: ${gv} a ${gp}`]);
    } else {
      titulo = escolha(s, [`${V} vence ${P} por ${gv} a ${gp}`, `${V} bate ${P} ${onde} por ${gv} a ${gp}`]);
    }
    frase = `${V} venceu por ${gv} a ${gp}${virada ? ', de virada' : ''}, jogando ${onde}.`;
  }

  const p = [];
  p.push(`${H} e ${A} se enfrentaram ${quando}, pela ${rodada}ª rodada do Campeonato Brasileiro. ${frase}`);

  if (ih != null) {
    if (ih === 0 && ia === 0) p.push('O primeiro tempo terminou sem gols, e o placar só foi aberto na etapa final.');
    else if (ih === gh && ia === ga) p.push(`O placar foi definido ainda no primeiro tempo.`);
    else if (ih === ia) p.push(`No intervalo, o placar estava empatado em ${ih} a ${ia}.`);
    else {
      const lider = ih > ia ? H : A;
      p.push(`${lider} foi para o intervalo em vantagem, ${Math.max(ih, ia)} a ${Math.min(ih, ia)}.`);
    }
  }
  const total = gh + ga;
  if (total >= 4) p.push(`Foram ${gols(total)} na partida.`);

  const linhaTabela = (t) => {
    const l = tabela.find((r) => r.team.id === t.id);
    if (!l) return null;
    const z = zona(l.position, tabela.length);
    return `${nome(t)} ocupa a ${l.position}ª posição, com ${pontos(l.points)}${z ? `, ${z}` : ''}`;
  };
  const lt = [linhaTabela(m.homeTeam), linhaTabela(m.awayTeam)].filter(Boolean);
  if (lt.length) p.push(`Na classificação atual, ${lt.join('. Já ')}.`);

  const juiz = (m.referees || []).find((r) => r.type === 'REFEREE');
  if (juiz) p.push(`A arbitragem foi de ${juiz.name}.`);

  return {
    id: `auto-jogo-${m.id}`,
    titulo,
    resumo: `${H} ${gh} x ${ga} ${A}, pela ${rodada}ª rodada do Brasileirão.`,
    texto: p.join('\n\n'),
    categoria: 'Jogos',
    criadoEm: horaDaMateria(m.utcDate),
    jogo: {
      mandante: H, visitante: A,
      escudoMandante: m.homeTeam.crest || '', escudoVisitante: m.awayTeam.crest || '',
      golsMandante: gh, golsVisitante: ga,
    },
  };
}

function materiaDaRodada(n, jogos, tabela, artilheiros) {
  const fim = jogos.map((m) => m.utcDate).sort().at(-1);
  const total = jogos.reduce((t, m) => t + m.score.fullTime.home + m.score.fullTime.away, 0);
  const maior = [...jogos].sort((a, b) =>
    Math.abs(b.score.fullTime.home - b.score.fullTime.away) - Math.abs(a.score.fullTime.home - a.score.fullTime.away))[0];
  const vit = jogos.filter((m) => m.score.fullTime.home !== m.score.fullTime.away).length;
  const lider = tabela[0];

  const placar = (m) => `${nome(m.homeTeam)} ${m.score.fullTime.home} x ${m.score.fullTime.away} ${nome(m.awayTeam)}`;
  const p = [];
  p.push(`A ${n}ª rodada do Campeonato Brasileiro terminou com ${gols(total)} em ${jogos.length} jogos, média de ${(total / jogos.length).toFixed(1).replace('.', ',')} por partida. ${vit === 1 ? "Foi 1 vitória" : `Foram ${vit} vitórias`} e ${jogos.length - vit === 1 ? "1 empate" : `${jogos.length - vit} empates`}.`);
  if (maior && maior.score.fullTime.home !== maior.score.fullTime.away) {
    p.push(`O placar mais elástico foi ${placar(maior)}.`);
  }
  p.push('Os resultados:\n' + jogos.map(placar).join('\n'));
  const ultima = n === (tabela.length - 1) * 2;
  if (ultima && lider) p.push(`Com o fim da rodada, ${nome(lider.team)} termina o campeonato na liderança, com ${pontos(lider.points)}.`);
  else   if (lider) {
    const seg = tabela[1];
    const dist = seg ? lider.points - seg.points : 0;
    p.push(`${nome(lider.team)} lidera com ${pontos(lider.points)}` +
      (seg ? (dist > 0 ? `, ${pontos(dist)} à frente de ${nome(seg.team)}.` : `, empatado em pontos com ${nome(seg.team)}.`) : '.'));
  }
  const z = tabela.slice(-4).map((r) => nome(r.team));
  if (z.length === 4) p.push(`Na zona de rebaixamento estão ${z.slice(0, 3).join(', ')} e ${z[3]}.`);
  const art = artilheiros[0];
  if (art) p.push(`Na artilharia, ${art.player.name} (${nome(art.team)}) segue na frente, com ${gols(art.goals)}.`);

  return {
    id: `auto-rodada-${n}`,
    titulo: ultima && lider ? `${nome(lider.team)} termina o Brasileirão na liderança` : `Resumo da ${n}ª rodada: ${placar(maior)}`,
    resumo: `Todos os resultados, a liderança e a artilharia depois da ${n}ª rodada do Brasileirão.`,
    texto: p.join('\n\n'),
    categoria: 'Jogos',
    criadoEm: horaDaMateria(fim, 3),
    rodada: n,
  };
}

// A matéria "sai" cerca de 2 h depois do início do jogo (nunca no futuro).
function horaDaMateria(iso, horas = 2) {
  const t = new Date(iso).getTime() + horas * 3600e3;
  return new Date(Math.min(t, Date.now())).toISOString();
}

// ------------------------------------------------------------------ Firestore

async function tokenGoogle(conta) {
  const agora = Math.floor(Date.now() / 1000);
  const b64 = (o) => Buffer.from(JSON.stringify(o)).toString('base64url');
  const corpo = `${b64({ alg: 'RS256', typ: 'JWT' })}.${b64({
    iss: conta.client_email,
    scope: 'https://www.googleapis.com/auth/datastore',
    aud: 'https://oauth2.googleapis.com/token',
    iat: agora,
    exp: agora + 3600,
  })}`;
  const assinatura = createSign('RSA-SHA256').update(corpo).sign(conta.private_key, 'base64url');
  const r = await fetch('https://oauth2.googleapis.com/token', {
    method: 'POST',
    headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams({
      grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer',
      assertion: `${corpo}.${assinatura}`,
    }),
  });
  if (!r.ok) throw new Error(`Login no Google falhou: HTTP ${r.status}`);
  return (await r.json()).access_token;
}

function valor(v) {
  if (v === null || v === undefined) return { nullValue: null };
  if (typeof v === 'boolean') return { booleanValue: v };
  if (typeof v === 'number') return Number.isInteger(v) ? { integerValue: String(v) } : { doubleValue: v };
  if (v instanceof Date) return { timestampValue: v.toISOString() };
  if (typeof v === 'object') {
    return { mapValue: { fields: Object.fromEntries(Object.entries(v).map(([k, x]) => [k, valor(x)])) } };
  }
  return { stringValue: String(v) };
}

// Cria a matéria só se ela ainda não existir. Devolve true se criou.
async function criar(projeto, token, m) {
  const { id, criadoEm, ...resto } = m;
  const campos = {
    ...resto,
    autor: AUTOR,
    publicada: true,
    automatica: true,
    criadoEm: new Date(criadoEm),
  };
  const url = `https://firestore.googleapis.com/v1/projects/${projeto}/databases/(default)/documents/noticias?documentId=${encodeURIComponent(id)}`;
  const r = await fetch(url, {
    method: 'POST',
    headers: { Authorization: `Bearer ${token}`, 'Content-Type': 'application/json' },
    body: JSON.stringify({ fields: valor(campos).mapValue.fields }),
  });
  if (r.status === 409) return false; // já existe
  if (!r.ok) throw new Error(`Firestore: HTTP ${r.status} ${await r.text()}`);
  return true;
}

// ------------------------------------------------------------------ principal

const tab = await get('/api/standings');
const tabela = tab.standings?.find((s) => s.type === 'TOTAL')?.table || tab.standings?.[0]?.table || [];
const atual = tab.season?.currentMatchday || 1;
const artilheiros = (await get('/api/scorers')).scorers || [];

const limite = Date.now() - DIAS * 86400e3;
const materias = [];
for (const n of [atual - 1, atual].filter((n) => n >= 1)) {
  const jogos = (await get(`/api/round?matchday=${n}`)).matches || [];
  const encerrados = jogos.filter((m) => m.status === 'FINISHED' && m.score?.fullTime?.home != null);
  for (const m of encerrados) {
    if (new Date(m.utcDate).getTime() >= limite) materias.push(materiaDoJogo(m, tabela));
  }
  const fim = encerrados.map((m) => new Date(m.utcDate).getTime()).sort().at(-1) ?? 0;
  if (jogos.length && encerrados.length === jogos.length && fim >= limite) {
    materias.push(materiaDaRodada(n, encerrados, tabela, artilheiros));
  }
}

console.log(`${materias.length} matéria(s) sobre os últimos ${DIAS} dia(s).`);

if (TESTE) {
  for (const m of materias) {
    console.log(`\n=== ${m.id} (${m.criadoEm})\n# ${m.titulo}\n> ${m.resumo}\n\n${m.texto}`);
  }
} else {
  const conta = JSON.parse(process.env.FIREBASE_SERVICE_ACCOUNT);
  const token = await tokenGoogle(conta);
  let novas = 0;
  for (const m of materias) {
    if (await criar(conta.project_id, token, m)) {
      novas++;
      console.log(`Publicada: ${m.titulo}`);
    }
  }
  console.log(`${novas} nova(s), ${materias.length - novas} já existia(m).`);
}
