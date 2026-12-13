import 'dart:convert';
import 'package:http/http.dart' as http;

// URL do Cloudflare Worker, definida na compilação (--dart-define).
const String _baseUrl = String.fromEnvironment('KIKIO_API_BASE_URL');

// As 12 competições do plano gratuito da football-data.org.
const Map<String, String> competitions = {
  'BSA': 'Brasileirão Série A',
  'PL': 'Premier League',
  'PD': 'La Liga',
  'SA': 'Serie A',
  'BL1': 'Bundesliga',
  'FL1': 'Ligue 1',
  'CL': 'Champions League',
  'PPL': 'Primeira Liga',
  'DED': 'Eredivisie',
  'ELC': 'Championship',
  'EC': 'Eurocopa',
  'WC': 'Copa do Mundo',
};

String _teamName(Map? t) => (t?['shortName'] ?? t?['name'] ?? '?').toString();

class FootballMatch {
  final String competition, home, away, status;
  final DateTime time;
  final int? homeGoals, awayGoals;

  FootballMatch({
    required this.competition,
    required this.home,
    required this.away,
    required this.status,
    required this.time,
    this.homeGoals,
    this.awayGoals,
  });

  factory FootballMatch.fromJson(Map<String, dynamic> j) {
    final ft = (j['score']?['fullTime'] as Map?) ?? {};
    return FootballMatch(
      competition: (j['competition']?['name'] ?? '').toString(),
      home: _teamName(j['homeTeam'] as Map?),
      away: _teamName(j['awayTeam'] as Map?),
      status: (j['status'] ?? '').toString(),
      time: DateTime.tryParse((j['utcDate'] ?? '').toString())?.toLocal() ??
          DateTime.now(),
      homeGoals: ft['home'] as int?,
      awayGoals: ft['away'] as int?,
    );
  }
}

class StandingRow {
  final int position, played, goalDiff, points;
  final String team;

  StandingRow(this.position, this.team, this.played, this.goalDiff, this.points);

  factory StandingRow.fromJson(Map<String, dynamic> j) => StandingRow(
        (j['position'] ?? 0) as int,
        _teamName(j['team'] as Map?),
        (j['playedGames'] ?? 0) as int,
        (j['goalDifference'] ?? 0) as int,
        (j['points'] ?? 0) as int,
      );
}

class FootballApi {
  static bool get configured => _baseUrl.isNotEmpty;

  static Future<Map<String, dynamic>> _get(String path) async {
    final r = await http
        .get(Uri.parse('$_baseUrl$path'))
        .timeout(const Duration(seconds: 15));
    if (r.statusCode != 200) throw Exception('HTTP ${r.statusCode}');
    return jsonDecode(r.body) as Map<String, dynamic>;
  }

  static String _date(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  static Future<List<FootballMatch>> matches(DateTime day) async {
    final j = await _get('/api/matches?date=${_date(day)}');
    return (j['matches'] as List? ?? [])
        .map((e) => FootballMatch.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  static Future<List<StandingRow>> standings(String code) async {
    final j = await _get('/api/standings?competition=$code');
    final all = (j['standings'] as List? ?? []).cast<Map<String, dynamic>>();
    if (all.isEmpty) return [];
    final total = all.firstWhere((s) => s['type'] == 'TOTAL', orElse: () => all.first);
    return (total['table'] as List? ?? [])
        .map((e) => StandingRow.fromJson(e as Map<String, dynamic>))
        .toList();
  }
}
