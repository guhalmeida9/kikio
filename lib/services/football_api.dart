import 'dart:convert';
import 'package:http/http.dart' as http;

// URL do Cloudflare Worker, definida na compilação (--dart-define).
const String _baseUrl = String.fromEnvironment('KIKIO_API_BASE_URL');

// Por enquanto o Kikio cobre só o Brasileirão Série A.
const String competitionCode = 'BSA';
const String competitionName = 'Brasileirão Série A';

String _teamName(Map? t) => (t?['shortName'] ?? t?['name'] ?? '?').toString();

String statusPt(String s) {
  switch (s) {
    case 'SCHEDULED':
    case 'TIMED':
      return 'Agendada';
    case 'IN_PLAY':
      return 'Em andamento';
    case 'PAUSED':
      return 'Intervalo';
    case 'FINISHED':
      return 'Encerrada';
    case 'POSTPONED':
      return 'Adiada';
    case 'SUSPENDED':
      return 'Suspensa';
    case 'CANCELLED':
      return 'Cancelada';
    default:
      return s;
  }
}

// A API manda nomes em inglês; traduz os mais comuns.
const _countries = {
  'Brazil': 'Brasil',
  'Argentina': 'Argentina',
  'Uruguay': 'Uruguai',
  'Paraguay': 'Paraguai',
  'Colombia': 'Colômbia',
  'Chile': 'Chile',
  'Ecuador': 'Equador',
  'Peru': 'Peru',
  'Venezuela': 'Venezuela',
  'Bolivia': 'Bolívia',
  'Portugal': 'Portugal',
  'Spain': 'Espanha',
  'Italy': 'Itália',
  'France': 'França',
  'Germany': 'Alemanha',
  'England': 'Inglaterra',
  'Netherlands': 'Holanda',
  'Belgium': 'Bélgica',
  'United States': 'Estados Unidos',
  'USA': 'Estados Unidos',
  'Mexico': 'México',
  'Japan': 'Japão',
  'Angola': 'Angola',
  'Nigeria': 'Nigéria',
  'Ghana': 'Gana',
  'Cameroon': 'Camarões',
  'Croatia': 'Croácia',
  'Serbia': 'Sérvia',
  'Switzerland': 'Suíça',
  'Poland': 'Polônia',
  'Greece': 'Grécia',
  'Canada': 'Canadá',
  'Costa Rica': 'Costa Rica',
  'Panama': 'Panamá',
  'Haiti': 'Haiti',
};

String countryPt(String c) => _countries[c] ?? c;

const _colors = {
  'black': 'preto',
  'white': 'branco',
  'red': 'vermelho',
  'blue': 'azul',
  'royal blue': 'azul royal',
  'navy blue': 'azul-marinho',
  'sky blue': 'azul-celeste',
  'green': 'verde',
  'yellow': 'amarelo',
  'gold': 'dourado',
  'orange': 'laranja',
  'maroon': 'grená',
  'claret': 'grená',
  'burgundy': 'bordô',
  'grey': 'cinza',
  'gray': 'cinza',
  'silver': 'prata',
  'purple': 'roxo',
};

String? colorsPt(String? s) {
  if (s == null || s.isEmpty) return s;
  return s.split('/').map((p) {
    final t = p.trim();
    final pt = _colors[t.toLowerCase()];
    if (pt == null) return t;
    return pt[0].toUpperCase() + pt.substring(1);
  }).join(' e ');
}

String initialsOf(String name) {
  final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
  if (parts.isEmpty) return '?';
  if (parts.length == 1) return parts.first[0].toUpperCase();
  return (parts.first[0] + parts.last[0]).toUpperCase();
}

class FootballMatch {
  final int id, homeId, awayId;
  final String home, away, status;
  final DateTime time;
  final int? homeGoals, awayGoals, halfHome, halfAway, matchday;
  final String? venue;
  final List<String> referees;
  final String? homeCrest, awayCrest;

  FootballMatch({
    required this.id,
    required this.homeId,
    required this.awayId,
    required this.home,
    required this.away,
    required this.status,
    required this.time,
    this.homeGoals,
    this.awayGoals,
    this.halfHome,
    this.halfAway,
    this.matchday,
    this.venue,
    this.referees = const [],
    this.homeCrest,
    this.awayCrest,
  });

  bool get isLive => status == 'IN_PLAY' || status == 'PAUSED';

  factory FootballMatch.fromJson(Map<String, dynamic> j) {
    final ft = (j['score']?['fullTime'] as Map?) ?? {};
    final ht = (j['score']?['halfTime'] as Map?) ?? {};
    return FootballMatch(
      id: (j['id'] ?? 0) as int,
      homeId: (j['homeTeam']?['id'] ?? 0) as int,
      awayId: (j['awayTeam']?['id'] ?? 0) as int,
      home: _teamName(j['homeTeam'] as Map?),
      away: _teamName(j['awayTeam'] as Map?),
      status: (j['status'] ?? '').toString(),
      time: DateTime.tryParse((j['utcDate'] ?? '').toString())?.toLocal() ??
          DateTime.now(),
      homeGoals: ft['home'] as int?,
      awayGoals: ft['away'] as int?,
      halfHome: ht['home'] as int?,
      halfAway: ht['away'] as int?,
      matchday: j['matchday'] as int?,
      homeCrest: j['homeTeam']?['crest']?.toString(),
      awayCrest: j['awayTeam']?['crest']?.toString(),
      venue: j['venue']?.toString(),
      referees: (j['referees'] as List? ?? [])
          .whereType<Map>()
          .map((r) => (r['name'] ?? '').toString())
          .where((n) => n.isNotEmpty)
          .toList(),
    );
  }
}

class RateLimitException implements Exception {
  const RateLimitException();
}

class StandingRow {
  final int teamId, position, played, goalDiff, points;
  final int won, draw, lost, goalsFor, goalsAgainst;
  final String team;
  final String? crest;
  // Últimos resultados, do mais recente ao mais antigo: 'W', 'D' ou 'L'
  // (a API gratuita nem sempre envia).
  final List<String> form;

  StandingRow({
    required this.teamId,
    required this.position,
    required this.team,
    required this.played,
    required this.goalDiff,
    required this.points,
    required this.won,
    required this.draw,
    required this.lost,
    required this.goalsFor,
    required this.goalsAgainst,
    this.crest,
    this.form = const [],
  });

  factory StandingRow.fromJson(Map<String, dynamic> j) {
    int n(String k) => (j[k] ?? 0) as int;
    final form = (j['form'] ?? '')
        .toString()
        .split(',')
        .map((s) => s.trim().toUpperCase())
        .where((s) => s == 'W' || s == 'D' || s == 'L')
        .toList();
    return StandingRow(
      teamId: (j['team']?['id'] ?? 0) as int,
      position: n('position'),
      team: _teamName(j['team'] as Map?),
      played: n('playedGames'),
      goalDiff: n('goalDifference'),
      points: n('points'),
      won: n('won'),
      draw: n('draw'),
      lost: n('lost'),
      goalsFor: n('goalsFor'),
      goalsAgainst: n('goalsAgainst'),
      crest: j['team']?['crest']?.toString(),
      form: form,
    );
  }
}

class ScorerRow {
  final String name, team;
  final int teamId, played, goals;
  final int? assists, penalties;
  final String? crest;

  ScorerRow(this.name, this.team, this.teamId, this.played, this.goals,
      this.assists, this.penalties, this.crest);

  factory ScorerRow.fromJson(Map<String, dynamic> j) => ScorerRow(
        (j['player']?['name'] ?? '?').toString(),
        _teamName(j['team'] as Map?),
        (j['team']?['id'] ?? 0) as int,
        (j['playedMatches'] ?? 0) as int,
        (j['goals'] ?? 0) as int,
        j['assists'] as int?,
        j['penalties'] as int?,
        j['team']?['crest']?.toString(),
      );
}

class Player {
  final String name, position, nationality, birth;
  Player(this.name, this.position, this.nationality, this.birth);

  factory Player.fromJson(Map<String, dynamic> j) => Player(
        (j['name'] ?? '?').toString(),
        (j['position'] ?? '').toString(),
        (j['nationality'] ?? '').toString(),
        (j['dateOfBirth'] ?? '').toString(),
      );

  String get group {
    final p = position.toLowerCase();
    if (p.contains('keeper') || p.contains('goleiro')) return 'Goleiros';
    if (p.contains('midfield') || p.contains('meio')) return 'Meio-campistas';
    if (p.contains('defen') || p.contains('back') || p.contains('defes')) {
      return 'Defensores';
    }
    return 'Atacantes';
  }

  int? get age {
    final d = DateTime.tryParse(birth);
    if (d == null) return null;
    final n = DateTime.now();
    var a = n.year - d.year;
    if (n.month < d.month || (n.month == d.month && n.day < d.day)) a--;
    return a;
  }

  String get subtitle {
    final parts = <String>[
      if (nationality.isNotEmpty) countryPt(nationality),
      if (age != null) '$age anos',
    ];
    return parts.join(' · ');
  }
}

class TeamInfo {
  final String name;
  final String? venue, colors, coach, crest;
  final int? founded;
  final List<Player> squad;

  TeamInfo({
    required this.name,
    this.venue,
    this.colors,
    this.coach,
    this.crest,
    this.founded,
    required this.squad,
  });

  factory TeamInfo.fromJson(Map<String, dynamic> j) => TeamInfo(
        name: (j['shortName'] ?? j['name'] ?? '').toString(),
        venue: j['venue']?.toString(),
        colors: j['clubColors']?.toString(),
        coach: j['coach']?['name']?.toString(),
        crest: j['crest']?.toString(),
        founded: j['founded'] as int?,
        squad: (j['squad'] as List? ?? [])
            .map((e) => Player.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}

class NewsItem {
  final String title, link, source;
  final DateTime? date;
  final String? image;
  NewsItem(this.title, this.link, this.date, {this.image, this.source = ''});

  factory NewsItem.fromJson(Map<String, dynamic> j, {String source = ''}) => NewsItem(
        (j['title'] ?? '').toString(),
        (j['link'] ?? '').toString(),
        DateTime.tryParse((j['date'] ?? '').toString())?.toLocal(),
        image: (j['image'] as String?)?.isNotEmpty == true ? j['image'] as String : null,
        source: source,
      );
}

class NewsFeed {
  final String source;
  final List<NewsItem> items;
  NewsFeed(this.source, this.items);
}

class FootballApi {
  static bool get configured => _baseUrl.isNotEmpty;

  // Endereço do escudo pelo Worker (que libera o acesso e guarda em cache).
  static String crestUrl(String? url) {
    if (url == null || url.isEmpty || _baseUrl.isEmpty) return '';
    return '$_baseUrl/api/crest?url=${Uri.encodeComponent(url)}';
  }

  // Guarda respostas por pouco tempo, para não repetir o mesmo pedido
  // (a API gratuita aceita poucos pedidos por minuto).
  static final Map<String, (DateTime, Map<String, dynamic>)> _cache = {};
  static const Duration _cacheTtl = Duration(seconds: 30);

  static Future<Map<String, dynamic>> _get(String path, {bool fresh = false}) async {
    final hit = _cache[path];
    if (!fresh && hit != null && DateTime.now().difference(hit.$1) < _cacheTtl) {
      return hit.$2;
    }
    final r = await http
        .get(Uri.parse('$_baseUrl$path'))
        .timeout(const Duration(seconds: 15));
    if (r.statusCode == 429) throw const RateLimitException();
    if (r.statusCode != 200) throw Exception('HTTP ${r.statusCode}');
    final j = jsonDecode(r.body) as Map<String, dynamic>;
    _cache[path] = (DateTime.now(), j);
    return j;
  }

  static String _date(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  static List<FootballMatch> _matches(Map<String, dynamic> j) =>
      (j['matches'] as List? ?? [])
          .map((e) => FootballMatch.fromJson(e as Map<String, dynamic>))
          .toList();

  // A API filtra a data em UTC. Um jogo às 21h30 em Brasília já é o dia
  // seguinte em UTC, então busca os dois dias e filtra pelo horário local.
  static Future<List<FootballMatch>> matches(DateTime day, {bool fresh = false}) async {
    final next = DateTime(day.year, day.month, day.day + 1);
    final both = await Future.wait([
      _get('/api/matches?date=${_date(day)}', fresh: fresh),
      _get('/api/matches?date=${_date(next)}', fresh: fresh),
    ]);
    final seen = <int>{};
    final list = [..._matches(both[0]), ..._matches(both[1])]
        .where((m) =>
            m.time.year == day.year &&
            m.time.month == day.month &&
            m.time.day == day.day &&
            seen.add(m.id))
        .toList()
      ..sort((a, b) => a.time.compareTo(b.time));
    return list;
  }

  static Future<int> currentMatchday() async {
    final j = await _get('/api/standings');
    return (j['season']?['currentMatchday'] ?? 1) as int;
  }

  static Future<List<FootballMatch>> round(int n, {bool fresh = false}) async =>
      _matches(await _get('/api/round?matchday=$n', fresh: fresh));

  static Future<List<StandingRow>> standings({bool fresh = false}) async {
    final j = await _get('/api/standings', fresh: fresh);
    final all = (j['standings'] as List? ?? []).cast<Map<String, dynamic>>();
    if (all.isEmpty) return [];
    final total = all.firstWhere((s) => s['type'] == 'TOTAL', orElse: () => all.first);
    return (total['table'] as List? ?? [])
        .map((e) => StandingRow.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  static Future<List<ScorerRow>> scorers() async {
    final j = await _get('/api/scorers');
    return (j['scorers'] as List? ?? [])
        .map((e) => ScorerRow.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  static Future<TeamInfo> team(int id) async =>
      TeamInfo.fromJson(await _get('/api/team?id=$id'));

  static Future<List<FootballMatch>> teamMatches(int id) async =>
      _matches(await _get('/api/team-matches?id=$id'));

  static Future<NewsFeed> news(String source, {bool fresh = false}) async {
    final j = await _get('/api/news?source=$source', fresh: fresh);
    final name = (j['source'] ?? '').toString();
    return NewsFeed(
      name,
      (j['items'] as List? ?? [])
          .map((e) => NewsItem.fromJson(e as Map<String, dynamic>, source: name))
          .toList(),
    );
  }

  // Junta as notícias de todas as fontes, mais novas primeiro. Se uma fonte
  // falhar, mostra as outras; só dá erro se todas falharem.
  static Future<List<NewsItem>> allNews({bool fresh = false}) async {
    const sources = ['trivela', 'uol'];
    final results = await Future.wait(sources.map(
        (s) => news(s, fresh: fresh).then<NewsFeed?>((f) => f).catchError((_) => null)));
    final ok = results.whereType<NewsFeed>().toList();
    if (ok.isEmpty) throw Exception('sem notícias');
    final seen = <String>{};
    final all = [for (final f in ok) ...f.items].where((n) => seen.add(n.link)).toList()
      ..sort((a, b) => (b.date ?? DateTime(2000)).compareTo(a.date ?? DateTime(2000)));
    return all;
  }

  // Foto de notícia pelo Worker (o site de origem não libera direto no navegador).
  static String imageUrl(String? url) {
    if (url == null || url.isEmpty || _baseUrl.isEmpty) return '';
    return '$_baseUrl/api/img?url=${Uri.encodeComponent(url)}';
  }

  static Future<FootballMatch> match(int id) async {
    final j = await _get('/api/match?id=$id');
    return FootballMatch.fromJson((j['match'] as Map<String, dynamic>?) ?? j);
  }
}
