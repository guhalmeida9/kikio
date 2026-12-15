import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'services/football_api.dart';
import 'news_page.dart';
import 'welcome_page.dart';
import 'auth.dart';
import 'crest.dart';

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

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AuthService.init();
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
        home: const Root(),
      );
}

// Sem login: boas-vindas. Com login (site): mostra o app. No Android o login
// ainda não existe, então "Começar" e "Logar >" entram direto.
class Root extends StatefulWidget {
  const Root({super.key});

  @override
  State<Root> createState() => _RootState();
}

class _RootState extends State<Root> {
  bool entered = false;

  void _enter() => setState(() => entered = true);

  void _open(BuildContext context, bool signup) => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => AuthPage(signup: signup)),
      );

  @override
  Widget build(BuildContext context) {
    if (!AuthService.available) {
      return entered
          ? const Shell()
          : WelcomePage(onStart: _enter, onLogin: _enter);
    }
    return StreamBuilder<bool>(
      stream: AuthService.signedIn,
      builder: (c, s) {
        if (!s.hasData && !s.hasError) {
          return const Scaffold(body: Center(child: CircularProgressIndicator()));
        }
        if (s.data == true) return const Shell();
        return WelcomePage(
          onStart: () => _open(c, true),
          onLogin: () => _open(c, false),
        );
      },
    );
  }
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
      const NewsPage(),
      const FavoritesPage(),
    ];
    return Scaffold(
      appBar: AppBar(
        actions: [
          if (AuthService.available) const AccountMenu(),
        ],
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

void openTeam(BuildContext context, int id, String name) {
  if (id == 0) return;
  Navigator.push(context, MaterialPageRoute(builder: (_) => TeamPage(id: id, name: name)));
}

// ---------------------------------------------------------------- Jogos

class MatchesPage extends StatefulWidget {
  final bool selectable;
  const MatchesPage({super.key, required this.selectable});

  @override
  State<MatchesPage> createState() => _MatchesPageState();
}

class _MatchesPageState extends State<MatchesPage> {
  DateTime day = DateTime.now();
  bool byRound = false;
  late Future<List<FootballMatch>> future;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    future = FootballApi.configured
        ? FootballApi.matches(day)
        : Future.value(<FootballMatch>[]);
  }

  void _move(int n) => setState(() {
        day = day.add(Duration(days: n));
        _load();
      });

  @override
  Widget build(BuildContext context) {
    if (!widget.selectable) return _dayView();
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
          child: SegmentedButton<bool>(
            segments: const [
              ButtonSegment(value: false, label: Text('Por data')),
              ButtonSegment(value: true, label: Text('Por rodada')),
            ],
            selected: {byRound},
            onSelectionChanged: (s) => setState(() => byRound = s.first),
          ),
        ),
        Expanded(child: byRound ? const RoundView(selectable: true) : _dayView()),
      ],
    );
  }

  Widget _dayView() {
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
                ? (widget.selectable
                    ? const Msg('Nenhuma partida do Brasileirão nesta data.')
                    : const RoundView(selectable: false))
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
  final bool showDate;
  const MatchTile(this.m, {super.key, this.showDate = false});

  @override
  Widget build(BuildContext context) {
    final hasScore = m.homeGoals != null && m.awayGoals != null;
    return Card(
      child: InkWell(
        onTap: () => Navigator.push(
            context, MaterialPageRoute(builder: (_) => MatchPage(m))),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Expanded(child: Text(m.home, textAlign: TextAlign.end)),
              const SizedBox(width: 8),
              Crest(url: m.homeCrest, size: 26),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (showDate)
                      Text(_dm(m.time), style: const TextStyle(fontSize: 10)),
                    Text(
                      hasScore ? '${m.homeGoals} - ${m.awayGoals}' : _hm(m.time),
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
              ),
              Crest(url: m.awayCrest, size: 26),
              const SizedBox(width: 8),
              Expanded(child: Text(m.away)),
            ],
          ),
        ),
      ),
    );
  }
}

// ------------------------------------------------------------- Rodadas

// Mostra uma rodada do campeonato (começa na rodada atual, de 1 a 38).
class RoundView extends StatefulWidget {
  final bool selectable;
  const RoundView({super.key, required this.selectable});

  @override
  State<RoundView> createState() => _RoundViewState();
}

class _RoundViewState extends State<RoundView> {
  late final Future<int> start =
      FootballApi.configured ? FootballApi.currentMatchday() : Future.value(1);

  @override
  Widget build(BuildContext context) => LoadView<int>(
        future: start,
        builder: (r) => _RoundBody(initial: r, selectable: widget.selectable),
      );
}

class _RoundBody extends StatefulWidget {
  final int initial;
  final bool selectable;
  const _RoundBody({required this.initial, required this.selectable});

  @override
  State<_RoundBody> createState() => _RoundBodyState();
}

class _RoundBodyState extends State<_RoundBody> {
  late int round = widget.initial;
  late Future<List<FootballMatch>> future = FootballApi.round(round);

  void _go(int n) {
    if (n < 1 || n > 38) return;
    setState(() {
      round = n;
      future = FootballApi.round(n);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (widget.selectable)
              IconButton(onPressed: () => _go(round - 1), icon: const Icon(Icons.chevron_left)),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Text(
                widget.selectable ? 'Rodada $round' : 'Sem jogos hoje - Rodada $round',
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
            ),
            if (widget.selectable)
              IconButton(onPressed: () => _go(round + 1), icon: const Icon(Icons.chevron_right)),
          ],
        ),
        Expanded(
          child: LoadView<List<FootballMatch>>(
            future: future,
            builder: (list) => list.isEmpty
                ? const Msg('Sem partidas nesta rodada.')
                : ListView(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    children: list.map((m) => MatchTile(m, showDate: true)).toList(),
                  ),
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------- Detalhes da partida

class MatchPage extends StatefulWidget {
  final FootballMatch m;
  const MatchPage(this.m, {super.key});

  @override
  State<MatchPage> createState() => _MatchPageState();
}

class _MatchPageState extends State<MatchPage> {
  late Future<FootballMatch> future;

  @override
  void initState() {
    super.initState();
    future = (FootballApi.configured && widget.m.id != 0)
        ? FootballApi.match(widget.m.id)
        : Future<FootballMatch>.error('sem dados');
  }

  Widget _info(String label, String? value) {
    if (value == null || value.isEmpty) return const SizedBox.shrink();
    return ListTile(
      dense: true,
      title: Text(label, style: const TextStyle(fontSize: 12)),
      subtitle: Text(value, style: const TextStyle(fontSize: 15)),
    );
  }

  Widget _teamName(BuildContext context, String name, int id, String? crest) =>
      Expanded(
        child: InkWell(
          onTap: () => openTeam(context, id, name),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(
              children: [
                Crest(url: crest, size: 56),
                const SizedBox(height: 6),
                Text(name,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              ],
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Partida')),
      body: FutureBuilder<FootballMatch>(
        future: future,
        builder: (c, s) {
          final m = s.data ?? widget.m;
          final loading = s.connectionState != ConnectionState.done;
          final hasScore = m.homeGoals != null && m.awayGoals != null;
          final half = (m.halfHome != null && m.halfAway != null)
              ? '${m.halfHome} - ${m.halfAway}'
              : null;
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (loading) const LinearProgressIndicator(),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      _teamName(context, m.home, m.homeId, m.homeCrest),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: Text(
                          hasScore ? '${m.homeGoals} - ${m.awayGoals}' : _hm(m.time),
                          style: const TextStyle(fontSize: 26, fontWeight: FontWeight.bold),
                        ),
                      ),
                      _teamName(context, m.away, m.awayId, m.awayCrest),
                    ],
                  ),
                ),
              ),
              _info('Situação', statusPt(m.status)),
              _info('Rodada', m.matchday?.toString()),
              _info('Data e hora', '${_dm(m.time)}/${m.time.year} às ${_hm(m.time)}'),
              _info('Estádio', m.venue),
              _info('Placar do intervalo', half),
              _info(m.referees.length > 1 ? 'Árbitros' : 'Árbitro',
                  m.referees.isEmpty ? null : m.referees.join(', ')),
              if (s.hasError)
                const Padding(
                  padding: EdgeInsets.all(16),
                  child: Text('Detalhes extras indisponíveis agora.',
                      textAlign: TextAlign.center, style: TextStyle(fontSize: 12)),
                ),
            ],
          );
        },
      ),
    );
  }
}

// ---------------------------------------------------- Tabela e artilheiros

class StandingsPage extends StatefulWidget {
  const StandingsPage({super.key});

  @override
  State<StandingsPage> createState() => _StandingsPageState();
}

class _StandingsPageState extends State<StandingsPage> {
  int view = 0;
  late Future<List<StandingRow>> table;
  Future<List<ScorerRow>>? scorers;

  @override
  void initState() {
    super.initState();
    table = FootballApi.configured
        ? FootballApi.standings()
        : Future.value(<StandingRow>[]);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: SegmentedButton<int>(
            segments: const [
              ButtonSegment(value: 0, label: Text('Classificação')),
              ButtonSegment(value: 1, label: Text('Artilheiros')),
            ],
            selected: {view},
            onSelectionChanged: (s) => setState(() => view = s.first),
          ),
        ),
        Expanded(child: view == 0 ? _table() : _scorers()),
      ],
    );
  }

  Widget _table() => LoadView<List<StandingRow>>(
        future: table,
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
                        SizedBox(width: 30),
                        Expanded(child: Text('Time')),
                        SizedBox(width: 32, child: Text('J')),
                        SizedBox(width: 36, child: Text('SG')),
                        SizedBox(width: 36, child: Text('Pts')),
                        SizedBox(width: 48),
                      ]),
                    ),
                    ...rows.map((r) {
                      final fav = favorites.teams.contains(r.team);
                      return InkWell(
                        onTap: () => openTeam(context, r.teamId, r.team),
                        child: Padding(
                          padding: const EdgeInsets.only(left: 16),
                          child: Row(children: [
                            SizedBox(width: 28, child: Text('${r.position}')),
                            Crest(url: r.crest, size: 22),
                            const SizedBox(width: 8),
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
                        ),
                      );
                    }),
                  ],
                ),
              ),
      );

  Widget _scorers() {
    scorers ??= FootballApi.configured
        ? FootballApi.scorers()
        : Future.value(<ScorerRow>[]);
    return LoadView<List<ScorerRow>>(
      future: scorers!,
      builder: (list) => list.isEmpty
          ? const Msg('Sem artilheiros disponíveis agora.')
          : ListView(
              children: [
                for (var i = 0; i < list.length; i++) _scorerTile(i, list[i]),
              ],
            ),
    );
  }

  Widget _scorerTile(int i, ScorerRow s) {
    final extra = <String>[
      '${s.played} jogos',
      if (s.assists != null) '${s.assists} assist.',
      if (s.penalties != null) '${s.penalties} pên.',
    ].join(' • ');
    return InkWell(
      onTap: () => openTeam(context, s.teamId, s.team),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(children: [
          SizedBox(width: 28, child: Text('${i + 1}')),
          Crest(url: s.crest, size: 26),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(s.name, style: const TextStyle(fontWeight: FontWeight.bold)),
                Text('${s.team} • $extra', style: const TextStyle(fontSize: 12)),
              ],
            ),
          ),
          Text('${s.goals}',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: kPurple)),
        ]),
      ),
    );
  }
}

// ------------------------------------------------------------ Tela do time

class TeamPage extends StatefulWidget {
  final int id;
  final String name;
  const TeamPage({super.key, required this.id, required this.name});

  @override
  State<TeamPage> createState() => _TeamPageState();
}

class _TeamPageState extends State<TeamPage> {
  late Future<TeamInfo> info;
  late Future<List<FootballMatch>> next;

  @override
  void initState() {
    super.initState();
    info = FootballApi.team(widget.id);
    next = FootballApi.teamMatches(widget.id);
  }

  Widget _title(String text) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
        child: Text(text, style: const TextStyle(fontWeight: FontWeight.bold, color: kPurple)),
      );

  List<Widget> _squad(List<Player> squad) {
    final groups = <String, List<Player>>{
      'Goleiros': [],
      'Defensores': [],
      'Meio-campistas': [],
      'Atacantes': [],
    };
    for (final p in squad) {
      groups[p.group]!.add(p);
    }
    final out = <Widget>[];
    groups.forEach((title, list) {
      if (list.isEmpty) return;
      out.add(_title(title));
      for (final p in list) {
        out.add(ListTile(
          dense: true,
          leading: PlayerAvatar(name: p.name, size: 36),
          title: Text(p.name),
          subtitle: Text(p.subtitle),
        ));
      }
    });
    return out;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.name),
        actions: [
          AnimatedBuilder(
            animation: favorites,
            builder: (c, _) {
              final fav = favorites.teams.contains(widget.name);
              return IconButton(
                icon: Icon(fav ? Icons.star : Icons.star_outline, color: fav ? kPurple : null),
                onPressed: () => favorites.toggle(widget.name),
              );
            },
          ),
        ],
      ),
      body: LoadView<TeamInfo>(
        future: info,
        builder: (t) => ListView(
          children: [
            Card(
              margin: const EdgeInsets.all(12),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (t.crest != null)
                      Center(
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Crest(url: t.crest, size: 72),
                        ),
                      ),
                    if (t.venue != null) Text('Estádio: ${t.venue}'),
                    if (t.founded != null) Text('Fundação: ${t.founded}'),
                    if (t.colors != null) Text('Cores: ${t.colors}'),
                    if (t.coach != null) Text('Técnico: ${t.coach}'),
                  ],
                ),
              ),
            ),
            _title('Próximos jogos'),
            FutureBuilder<List<FootballMatch>>(
              future: next,
              builder: (c, s) {
                if (s.connectionState != ConnectionState.done) {
                  return const Padding(
                    padding: EdgeInsets.all(16),
                    child: Center(child: CircularProgressIndicator()),
                  );
                }
                final list = s.data ?? [];
                if (s.hasError || list.isEmpty) {
                  return const Padding(
                    padding: EdgeInsets.all(16),
                    child: Text('Nenhum jogo agendado no momento.'),
                  );
                }
                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Column(children: list.map((m) => MatchTile(m)).toList()),
                );
              },
            ),
            if (t.squad.isEmpty)
              const Padding(
                padding: EdgeInsets.all(16),
                child: Text('Elenco indisponível no momento.'),
              )
            else
              ..._squad(t.squad),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}

// -------------------------------------------------------------- Favoritos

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
