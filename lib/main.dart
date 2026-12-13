import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'services/football_api.dart';

const kBg = Color(0xFF09090F);
const kCard = Color(0xFF171522);
const kPurple = Color(0xFF9B6DFF);

// Times favoritos, salvos no próprio aparelho (sem conta, sem custo).
class Favorites extends ChangeNotifier {
  final Set<String> teams = {};

  Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    teams.addAll(p.getStringList('fav') ?? []);
    notifyListeners();
  }

  Future<void> toggle(String team) async {
    teams.contains(team) ? teams.remove(team) : teams.add(team);
    notifyListeners();
    final p = await SharedPreferences.getInstance();
    await p.setStringList('fav', teams.toList());
  }
}

final favorites = Favorites();

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  favorites.load();
  runApp(const KikioApp());
}

class KikioApp extends StatelessWidget {
  const KikioApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Kikio',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          useMaterial3: true,
          brightness: Brightness.dark,
          scaffoldBackgroundColor: kBg,
          colorScheme: const ColorScheme.dark(primary: kPurple, surface: kCard),
          cardColor: kCard,
          appBarTheme: const AppBarTheme(backgroundColor: kBg),
          navigationBarTheme: NavigationBarThemeData(
            backgroundColor: kCard,
            indicatorColor: kPurple.withAlpha(80),
          ),
        ),
        home: const Shell(),
      );
}

class Shell extends StatefulWidget {
  const Shell({super.key});

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int tab = 0;

  @override
  Widget build(BuildContext context) {
    final pages = <Widget>[
      const MatchesPage(selectable: false),
      const MatchesPage(selectable: true),
      const StandingsPage(),
      const Center(child: Msg('Notícias ainda não foram desenvolvidas. Em breve.')),
      const FavoritesPage(),
    ];
    return Scaffold(
      appBar: AppBar(
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Kikio', style: TextStyle(fontWeight: FontWeight.bold, color: kPurple)),
            Text('O futebol em todos os detalhes.', style: TextStyle(fontSize: 12)),
          ],
        ),
      ),
      body: IndexedStack(index: tab, children: pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: (i) => setState(() => tab = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_outlined), label: 'Início'),
          NavigationDestination(icon: Icon(Icons.sports_soccer), label: 'Jogos'),
          NavigationDestination(icon: Icon(Icons.leaderboard_outlined), label: 'Tabela'),
          NavigationDestination(icon: Icon(Icons.newspaper), label: 'Notícias'),
          NavigationDestination(icon: Icon(Icons.star_outline), label: 'Favoritos'),
        ],
      ),
    );
  }
}

class Msg extends StatelessWidget {
  final String text;
  const Msg(this.text, {super.key});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(24),
        child: Text(text, textAlign: TextAlign.center),
      );
}

// Mostra carregando / erro / conteúdo. Nunca inventa dados.
class LoadView<T> extends StatelessWidget {
  final Future<T> future;
  final Widget Function(T) builder;
  const LoadView({super.key, required this.future, required this.builder});

  @override
  Widget build(BuildContext context) {
    if (!FootballApi.configured) {
      return const Center(
        child: Msg('Dados ainda não conectados. Falta configurar KIKIO_API_BASE_URL (veja o README).'),
      );
    }
    return FutureBuilder<T>(
      future: future,
      builder: (c, s) {
        if (s.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (s.hasError) {
          return const Center(child: Msg('Não foi possível carregar os dados agora. Tente novamente mais tarde.'));
        }
        return builder(s.data as T);
      },
    );
  }
}

String _hm(DateTime t) =>
    '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

String _dm(DateTime t) =>
    '${t.day.toString().padLeft(2, '0')}/${t.month.toString().padLeft(2, '0')}';

class MatchesPage extends StatefulWidget {
  final bool selectable;
  const MatchesPage({super.key, required this.selectable});

  @override
  State<MatchesPage> createState() => _MatchesPageState();
}

class _MatchesPageState extends State<MatchesPage> {
  DateTime day = DateTime.now();
  late Future<List<FootballMatch>> future;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    future = FootballApi.configured ? FootballApi.matches(day) : Future.value([]);
  }

  void _move(int n) => setState(() {
        day = day.add(Duration(days: n));
        _load();
      });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        if (widget.selectable)
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton(onPressed: () => _move(-1), icon: const Icon(Icons.chevron_left)),
              Text(_dm(day), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              IconButton(onPressed: () => _move(1), icon: const Icon(Icons.chevron_right)),
            ],
          )
        else
          const Padding(
            padding: EdgeInsets.all(12),
            child: Text('Jogos de hoje - $competitionName',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          ),
        Expanded(
          child: LoadView<List<FootballMatch>>(
            future: future,
            builder: (list) => list.isEmpty
                ? const Msg('Nenhuma partida do Brasileirão nesta data.')
                : ListView(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    children: list.map((m) => MatchTile(m)).toList(),
                  ),
          ),
        ),
      ],
    );
  }
}

class MatchTile extends StatelessWidget {
  final FootballMatch m;
  const MatchTile(this.m, {super.key});

  @override
  Widget build(BuildContext context) {
    final hasScore = m.homeGoals != null && m.awayGoals != null;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Expanded(child: Text(m.home, textAlign: TextAlign.end)),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Text(
                hasScore ? '${m.homeGoals} - ${m.awayGoals}' : _hm(m.time),
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
            Expanded(child: Text(m.away)),
          ],
        ),
      ),
    );
  }
}

class StandingsPage extends StatefulWidget {
  const StandingsPage({super.key});

  @override
  State<StandingsPage> createState() => _StandingsPageState();
}

class _StandingsPageState extends State<StandingsPage> {
  late Future<List<StandingRow>> future;

  @override
  void initState() {
    super.initState();
    future = FootballApi.configured ? FootballApi.standings() : Future.value([]);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        const Padding(
          padding: EdgeInsets.all(12),
          child: Text(competitionName,
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        ),
        Expanded(
          child: LoadView<List<StandingRow>>(
            future: future,
            builder: (rows) => rows.isEmpty
                ? const Msg('Sem classificação disponível agora.')
                : AnimatedBuilder(
                    animation: favorites,
                    builder: (c, _) => ListView(
                      children: [
                        const Padding(
                          padding: EdgeInsets.fromLTRB(16, 4, 16, 4),
                          child: Row(children: [
                            SizedBox(width: 28, child: Text('#')),
                            Expanded(child: Text('Time')),
                            SizedBox(width: 32, child: Text('J')),
                            SizedBox(width: 36, child: Text('SG')),
                            SizedBox(width: 36, child: Text('Pts')),
                            SizedBox(width: 40),
                          ]),
                        ),
                        ...rows.map((r) {
                          final fav = favorites.teams.contains(r.team);
                          return Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            child: Row(children: [
                              SizedBox(width: 28, child: Text('${r.position}')),
                              Expanded(child: Text(r.team, overflow: TextOverflow.ellipsis)),
                              SizedBox(width: 32, child: Text('${r.played}')),
                              SizedBox(width: 36, child: Text('${r.goalDiff}')),
                              SizedBox(
                                width: 36,
                                child: Text('${r.points}',
                                    style: const TextStyle(fontWeight: FontWeight.bold)),
                              ),
                              IconButton(
                                icon: Icon(fav ? Icons.star : Icons.star_outline,
                                    color: fav ? kPurple : null),
                                onPressed: () => favorites.toggle(r.team),
                              ),
                            ]),
                          );
                        }),
                      ],
                    ),
                  ),
          ),
        ),
      ],
    );
  }
}

class FavoritesPage extends StatelessWidget {
  const FavoritesPage({super.key});

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: favorites,
        builder: (c, _) {
          final list = favorites.teams.toList()..sort();
          if (list.isEmpty) {
            return const Center(child: Msg('Toque na estrela de um time na aba Tabela para favoritar.'));
          }
          return ListView(
            children: list
                .map((t) => ListTile(
                      title: Text(t),
                      trailing: IconButton(
                        icon: const Icon(Icons.star, color: kPurple),
                        onPressed: () => favorites.toggle(t),
                      ),
                    ))
                .toList(),
          );
        },
      );
}
