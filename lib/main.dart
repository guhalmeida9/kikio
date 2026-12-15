import 'dart:async';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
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
        // No computador, deixa arrastar listas com o mouse (puxar para atualizar).
        scrollBehavior: const MaterialScrollBehavior().copyWith(
          dragDevices: {
            PointerDeviceKind.touch,
            PointerDeviceKind.mouse,
            PointerDeviceKind.trackpad,
            PointerDeviceKind.stylus,
          },
        ),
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
// Ao recarregar, mantém o conteúdo anterior na tela (sem piscar).
// Com onRefresh, dá para puxar a lista para baixo para atualizar.
class LoadView<T> extends StatelessWidget {
  final Future<T> future;
  final Widget Function(T) builder;
  final Future<void> Function()? onRefresh;
  const LoadView({super.key, required this.future, required this.builder, this.onRefresh});

  Widget _scrollable(Widget child) => onRefresh == null
      ? Center(child: child)
      : RefreshIndicator(
          onRefresh: onRefresh!,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            children: [
              const SizedBox(height: 80),
              child,
              Center(
                child: OutlinedButton.icon(
                  onPressed: onRefresh,
                  icon: const Icon(Icons.refresh),
                  label: const Text('Tentar de novo'),
                ),
              ),
            ],
          ),
        );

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
        if (s.hasData) {
          final body = builder(s.data as T);
          return onRefresh == null
              ? body
              : RefreshIndicator(onRefresh: onRefresh!, child: body);
        }
        if (s.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (s.error is RateLimitException) {
          return _scrollable(const Msg(
              'Muitos pedidos em pouco tempo. Aguarde um minuto e tente de novo.'));
        }
        return _scrollable(const Msg(
            'Não foi possível carregar os dados agora. Tente novamente mais tarde.'));
      },
    );
  }
}

// Lista que sempre pode ser puxada para atualizar, mesmo vazia.
Widget pullList(List<Widget> children, {EdgeInsets? padding}) => ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: padding,
      children: children,
    );

// Selo vermelho "AO VIVO" / "INTERVALO".
class LiveBadge extends StatelessWidget {
  final String status;
  const LiveBadge(this.status, {super.key});

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(bottom: 2),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
        decoration: BoxDecoration(
          color: Colors.redAccent,
          borderRadius: BorderRadius.circular(4),
        ),
        child: Text(status == 'PAUSED' ? 'INTERVALO' : 'AO VIVO',
            style: const TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: Colors.white)),
      );
}

bool isFav(String team) => favorites.teams.contains(team);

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
  Timer? _live;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _live?.cancel();
    _wait?.cancel();
    super.dispose();
  }

  void _load({bool fresh = false}) {
    future = FootballApi.configured
        ? FootballApi.matches(day, fresh: fresh)
        : Future.value(<FootballMatch>[]);
    // Com jogo em andamento, atualiza sozinho a cada minuto.
    future.then((list) {
      if (!mounted) return;
      final live = list.any((m) => m.isLive);
      if (live && _live == null) {
        _live = Timer.periodic(const Duration(seconds: 60), (_) {
          if (mounted) setState(() => _load(fresh: true));
        });
      } else if (!live) {
        _live?.cancel();
        _live = null;
      }
    }).catchError((_) {});
  }

  Future<void> _refresh() async {
    setState(() => _load(fresh: true));
    await future.catchError((_) => <FootballMatch>[]);
  }

  // Troca a data na hora, mas só busca os jogos quando a pessoa para de
  // clicar, para não gastar o limite de pedidos da API.
  Timer? _wait;

  void _move(int n) {
    _wait?.cancel();
    setState(() {
      day = DateTime(day.year, day.month, day.day + n);
      future = Completer<List<FootballMatch>>().future;
    });
    _wait = Timer(const Duration(milliseconds: 700), () {
      if (mounted) setState(_load);
    });
  }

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
            key: ValueKey(_dm(day)),
            future: future,
            onRefresh: _refresh,
            builder: (list) {
              if (list.isEmpty) {
                return widget.selectable
                    ? pullList(const [Msg('Nenhuma partida do Brasileirão nesta data.')])
                    : const RoundView(selectable: false);
              }
              return AnimatedBuilder(
                animation: favorites,
                builder: (c, _) => pullList(
                  sortFavFirst(list).map((m) => MatchTile(m)).toList(),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

// Jogos dos times favoritos primeiro, mantendo a ordem por horário.
List<FootballMatch> sortFavFirst(List<FootballMatch> list) {
  bool fav(FootballMatch m) => isFav(m.home) || isFav(m.away);
  return [...list.where(fav), ...list.where((m) => !fav(m))];
}

class MatchTile extends StatelessWidget {
  final FootballMatch m;
  final bool showDate;
  const MatchTile(this.m, {super.key, this.showDate = false});

  @override
  Widget build(BuildContext context) {
    final hasScore = m.homeGoals != null && m.awayGoals != null;
    final fav = isFav(m.home) || isFav(m.away);
    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: fav ? const BorderSide(color: kPurple, width: 1.5) : BorderSide.none,
      ),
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
                    if (m.isLive) LiveBadge(m.status),
                    if (showDate && !m.isLive)
                      Text(_dm(m.time), style: const TextStyle(fontSize: 10)),
                    Text(
                      hasScore ? '${m.homeGoals} - ${m.awayGoals}' : _hm(m.time),
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: m.isLive ? Colors.redAccent : null,
                      ),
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
  Timer? _live;

  @override
  void initState() {
    super.initState();
    // Se a rodada tiver jogo em andamento, atualiza a cada minuto.
    _live = Timer.periodic(const Duration(seconds: 60), (_) async {
      final list = await future.catchError((_) => <FootballMatch>[]);
      if (mounted && list.any((m) => m.isLive)) {
        setState(() => future = FootballApi.round(round, fresh: true));
      }
    });
  }

  @override
  void dispose() {
    _live?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    setState(() => future = FootballApi.round(round, fresh: true));
    await future.catchError((_) => <FootballMatch>[]);
  }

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
            key: ValueKey(round),
            future: future,
            onRefresh: _refresh,
            builder: (list) => list.isEmpty
                ? pullList(const [Msg('Sem partidas nesta rodada.')])
                : AnimatedBuilder(
                    animation: favorites,
                    builder: (c, _) => pullList(
                      list.map((m) => MatchTile(m, showDate: true)).toList(),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                    ),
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

  Future<void> _refresh() async {
    setState(() => table = FootballApi.standings(fresh: true));
    await table.catchError((_) => <StandingRow>[]);
  }

  // Faixas do Brasileirão: G6 (Libertadores), 7º-12º (Sul-Americana),
  // 4 últimos (rebaixamento). As vagas exatas podem mudar com a Copa do Brasil.
  static const _zLib = Color(0xFF3D8BFF);
  static const _zSul = Color(0xFFFFA23D);
  static const _zReb = Color(0xFFFF4D5E);

  Color? _zone(int pos, int total) {
    if (pos >= 1 && pos <= 6) return _zLib;
    if (pos >= 7 && pos <= 12) return _zSul;
    if (total >= 20 && pos > total - 4) return _zReb;
    return null;
  }

  Widget _num(String t, {double w = 24, bool bold = false}) => SizedBox(
        width: w,
        child: Text(t,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, fontWeight: bold ? FontWeight.bold : null)),
      );

  Widget _formDot(String r) {
    final c = r == 'W' ? const Color(0xFF3DDC84) : r == 'L' ? _zReb : Colors.grey;
    return Container(
      width: 8,
      height: 8,
      margin: const EdgeInsets.only(right: 3),
      decoration: BoxDecoration(color: c, shape: BoxShape.circle),
    );
  }

  Widget _legend(Color c, String t) => Padding(
        padding: const EdgeInsets.only(right: 12),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Container(width: 10, height: 10, color: c),
          const SizedBox(width: 4),
          Text(t, style: const TextStyle(fontSize: 11)),
        ]),
      );

  Widget _table() => LoadView<List<StandingRow>>(
        future: table,
        onRefresh: _refresh,
        builder: (rows) => rows.isEmpty
            ? pullList(const [Msg('Sem classificação disponível agora.')])
            : AnimatedBuilder(
                animation: favorites,
                builder: (c, _) => pullList([
                  const Padding(
                    padding: EdgeInsets.fromLTRB(10, 4, 0, 4),
                    child: Row(children: [
                      SizedBox(width: 26, child: Text('#')),
                      SizedBox(width: 28),
                      Expanded(child: Text('Time')),
                      SizedBox(width: 24, child: Text('J', textAlign: TextAlign.center)),
                      SizedBox(width: 24, child: Text('V', textAlign: TextAlign.center)),
                      SizedBox(width: 24, child: Text('E', textAlign: TextAlign.center)),
                      SizedBox(width: 24, child: Text('D', textAlign: TextAlign.center)),
                      SizedBox(width: 32, child: Text('SG', textAlign: TextAlign.center)),
                      SizedBox(width: 32, child: Text('Pts', textAlign: TextAlign.center)),
                      SizedBox(width: 36),
                    ]),
                  ),
                  ...rows.map((r) {
                    final fav = isFav(r.team);
                    final zone = _zone(r.position, rows.length);
                    return Container(
                      color: fav ? kPurple.withAlpha(40) : null,
                      child: InkWell(
                        onTap: () => openTeam(context, r.teamId, r.team),
                        child: IntrinsicHeight(
                          child: Row(children: [
                            Container(width: 4, color: zone ?? Colors.transparent),
                            const SizedBox(width: 6),
                            SizedBox(width: 26, child: Text('${r.position}')),
                            Crest(url: r.crest, size: 22),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Padding(
                                padding: const EdgeInsets.symmetric(vertical: 6),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Text(r.team,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                            fontWeight: fav ? FontWeight.bold : null)),
                                    Row(children: [
                                      Text('${r.goalsFor}:${r.goalsAgainst}  ',
                                          style: const TextStyle(
                                              fontSize: 10, color: Colors.white54)),
                                      ...r.form.take(5).toList().reversed.map(_formDot),
                                    ]),
                                  ],
                                ),
                              ),
                            ),
                            _num('${r.played}'),
                            _num('${r.won}'),
                            _num('${r.draw}'),
                            _num('${r.lost}'),
                            _num('${r.goalDiff}', w: 32),
                            _num('${r.points}', w: 32, bold: true),
                            SizedBox(
                              width: 36,
                              child: IconButton(
                                padding: EdgeInsets.zero,
                                iconSize: 20,
                                icon: Icon(fav ? Icons.star : Icons.star_outline,
                                    color: fav ? kPurple : null),
                                onPressed: () => favorites.toggle(r.team),
                              ),
                            ),
                          ]),
                        ),
                      ),
                    );
                  }),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
                    child: Wrap(runSpacing: 6, children: [
                      _legend(_zLib, 'Libertadores'),
                      _legend(_zSul, 'Sul-Americana'),
                      _legend(_zReb, 'Rebaixamento'),
                    ]),
                  ),
                ]),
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
