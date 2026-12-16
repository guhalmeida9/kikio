import 'dart:async';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'services/football_api.dart';
import 'news_page.dart';
import 'welcome_page.dart';
import 'auth.dart';
import 'crest.dart';
import 'ui.dart';
import 'terms_page.dart';
import 'articles.dart';

const kPurple = K.accent;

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
  await Terms.load();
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
        theme: K.theme(),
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
    // Primeiro acesso: aceitar os termos antes de tudo.
    if (!Terms.accepted) {
      return TermsPage(onAccepted: () => setState(() {}));
    }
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
  void initState() {
    super.initState();
    // Descobre se quem entrou é da equipe (mostra a Redação no menu da conta).
    Articles.checkEditor();
  }

  @override
  Widget build(BuildContext context) {
    final pages = <Widget>[
      const MatchesPage(selectable: false),
      const MatchesPage(selectable: true),
      const StandingsPage(),
      const NewsPage(),
      const FavoritesPage(),
    ];
    const titles = ['Hoje', 'Jogos', 'Tabela', 'Notícias', 'Favoritos'];
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 64,
        titleSpacing: 20,
        actions: [
          if (AuthService.available) const AccountMenu(),
          const SizedBox(width: 8),
        ],
        title: Text(titles[tab],
            style: const TextStyle(
                fontSize: 26, fontWeight: FontWeight.w700, letterSpacing: -0.5)),
      ),
      // Em telas largas (computador), mantém o conteúdo numa coluna central.
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: IndexedStack(index: tab, children: pages),
        ),
      ),
      bottomNavigationBar: FloatingNav(
        index: tab,
        onTap: (i) => setState(() => tab = i),
        items: const [
          (Icons.home_outlined, Icons.home_rounded, 'Início'),
          (Icons.sports_soccer_outlined, Icons.sports_soccer, 'Jogos'),
          (Icons.leaderboard_outlined, Icons.leaderboard_rounded, 'Tabela'),
          (Icons.article_outlined, Icons.article_rounded, 'Notícias'),
          (Icons.star_outline_rounded, Icons.star_rounded, 'Favoritos'),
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
        child: Text(text,
            textAlign: TextAlign.center,
            style: const TextStyle(color: K.muted, fontSize: 14, height: 1.4)),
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
                  style: OutlinedButton.styleFrom(
                    foregroundColor: K.text,
                    side: const BorderSide(color: K.line),
                    backgroundColor: K.surface,
                    shape: const StadiumBorder(),
                  ),
                  icon: const Icon(Icons.refresh_rounded, size: 18),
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
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 3),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 6,
            height: 6,
            decoration: const BoxDecoration(color: K.live, shape: BoxShape.circle),
          ),
          const SizedBox(width: 4),
          Text(status == 'PAUSED' ? 'INTERVALO' : 'AO VIVO',
              style: const TextStyle(
                  fontSize: 9, letterSpacing: 0.8, fontWeight: FontWeight.w700, color: K.live)),
        ]),
      );
}

bool isFav(String team) => favorites.teams.contains(team);

String _hm(DateTime t) =>
    '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

String _dm(DateTime t) =>
    '${t.day.toString().padLeft(2, '0')}/${t.month.toString().padLeft(2, '0')}';


const _weekdays = ['SEGUNDA', 'TERÇA', 'QUARTA', 'QUINTA', 'SEXTA', 'SÁBADO', 'DOMINGO'];

String _weekday(DateTime d) {
  final now = DateTime.now();
  final diff = DateTime(d.year, d.month, d.day).difference(DateTime(now.year, now.month, now.day)).inDays;
  if (diff == 0) return 'HOJE';
  if (diff == -1) return 'ONTEM';
  if (diff == 1) return 'AMANHÃ';
  return _weekdays[d.weekday - 1];
}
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
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
          child: PillTabs(
            labels: const ['Por data', 'Por rodada'],
            selected: byRound ? 1 : 0,
            onChanged: (i) => setState(() => byRound = i == 1),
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
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
            child: Row(
              children: [
                RoundIconButton(Icons.chevron_left_rounded, onTap: () => _move(-1)),
                Expanded(
                  child: Column(children: [
                    Text(_weekday(day),
                        style: const TextStyle(fontSize: 11, color: K.muted, letterSpacing: 0.6)),
                    Text(_dm(day),
                        style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                  ]),
                ),
                RoundIconButton(Icons.chevron_right_rounded, onTap: () => _move(1)),
              ],
            ),
          )
        else
          const SectionLabel(competitionName, padding: EdgeInsets.fromLTRB(20, 4, 20, 8)),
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
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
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

  Widget _team(String name, String? crest, int? goals, bool winner, bool dim) => Row(children: [
        Crest(url: crest, size: 22),
        const SizedBox(width: 10),
        Expanded(
          child: Text(name,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 15,
                fontWeight: winner ? FontWeight.w700 : FontWeight.w500,
                color: dim ? K.muted : K.text,
              )),
        ),
        if (goals != null)
          Text('$goals',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                fontFeatures: const [FontFeature.tabularFigures()],
                color: m.isLive ? K.live : (dim ? K.muted : K.text),
              )),
      ]);

  @override
  Widget build(BuildContext context) {
    final hg = m.homeGoals, ag = m.awayGoals;
    final done = m.status == 'FINISHED' && hg != null && ag != null;
    final homeWin = done && hg > ag, awayWin = done && ag > hg;
    final fav = isFav(m.home) || isFav(m.away);
    final status = m.isLive
        ? LiveBadge(m.status)
        : Text(
            m.status == 'FINISHED' ? 'Fim' : _hm(m.time),
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: K.muted),
          );
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => MatchPage(m))),
        child: IntrinsicHeight(
          child: Row(children: [
            // Faixa fina roxa marca jogo de time favorito.
            Container(width: 3, color: fav ? kPurple : Colors.transparent),
            SizedBox(
              width: 64,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  status,
                  if (showDate)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(_dm(m.time),
                          style: const TextStyle(fontSize: 11, color: K.muted)),
                    ),
                ],
              ),
            ),
            Container(width: 1, margin: const EdgeInsets.symmetric(vertical: 12), color: K.line),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 16, 12),
                child: Column(children: [
                  _team(m.home, m.homeCrest, hg, homeWin, awayWin),
                  const SizedBox(height: 8),
                  _team(m.away, m.awayCrest, ag, awayWin, homeWin),
                ]),
              ),
            ),
          ]),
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
        if (widget.selectable)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
            child: Row(children: [
              RoundIconButton(Icons.chevron_left_rounded, onTap: () => _go(round - 1)),
              Expanded(
                child: Column(children: [
                  const Text('RODADA',
                      style: TextStyle(fontSize: 11, color: K.muted, letterSpacing: 0.6)),
                  Text('$round de 38',
                      style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                ]),
              ),
              RoundIconButton(Icons.chevron_right_rounded, onTap: () => _go(round + 1)),
            ]),
          )
        else
          SectionLabel('Sem jogos hoje · Rodada $round',
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8)),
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
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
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
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 120,
            child: Text(label, style: const TextStyle(fontSize: 13, color: K.muted)),
          ),
          Expanded(
            child: Text(value,
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500)),
          ),
        ],
      ),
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
              if (loading) const LinearProgressIndicator(minHeight: 2),
              Card(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 20, 12, 20),
                  child: Row(
                    children: [
                      _teamName(context, m.home, m.homeId, m.homeCrest),
                      Column(children: [
                        if (m.isLive) LiveBadge(m.status),
                        Text(
                          hasScore ? '${m.homeGoals} – ${m.awayGoals}' : _hm(m.time),
                          style: TextStyle(
                            fontSize: 34,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -1,
                            color: m.isLive ? K.live : K.text,
                          ),
                        ),
                        Text(statusPt(m.status),
                            style: const TextStyle(fontSize: 12, color: K.muted)),
                      ]),
                      _teamName(context, m.away, m.awayId, m.awayCrest),
                    ],
                  ),
                ),
              ),
              const SectionLabel('Detalhes', padding: EdgeInsets.fromLTRB(4, 20, 4, 4)),
              Card(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  child: Column(children: [
                    _info('Rodada', m.matchday?.toString()),
                    _info('Data e hora', '${_dm(m.time)}/${m.time.year} às ${_hm(m.time)}'),
                    _info('Estádio', m.venue),
                    _info('Intervalo', half),
                    _info(m.referees.length > 1 ? 'Árbitros' : 'Árbitro',
                        m.referees.isEmpty ? null : m.referees.join(', ')),
                  ]),
                ),
              ),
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
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: PillTabs(
            labels: const ['Classificação', 'Artilheiros'],
            selected: view,
            onChanged: (i) => setState(() => view = i),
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
                      color: fav ? const Color(0x0DFFFFFF) : null,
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
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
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

  Widget _title(String text) => SectionLabel(text, padding: const EdgeInsets.fromLTRB(20, 20, 20, 6));

  Widget _row(String label, String? value) {
    if (value == null || value.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(width: 96, child: Text(label, style: const TextStyle(fontSize: 13, color: K.muted))),
        Expanded(
          child: Text(value, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500)),
        ),
      ]),
    );
  }

  Widget _box(List<Widget> children) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Card(child: Column(children: children)),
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
      out.add(_title('$title · ${list.length}'));
      out.add(_box([
        for (var i = 0; i < list.length; i++) ...[
          if (i > 0) const Divider(height: 1, indent: 64, endIndent: 16),
          ListTile(
            leading: PlayerAvatar(name: list[i].name, size: 36),
            title: Text(list[i].name, style: const TextStyle(fontWeight: FontWeight.w600)),
            subtitle: Text(list[i].subtitle,
                style: const TextStyle(fontSize: 12, color: K.muted)),
          ),
        ],
      ]));
    });
    return out;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        actions: [
          AnimatedBuilder(
            animation: favorites,
            builder: (c, _) {
              final fav = favorites.teams.contains(widget.name);
              return IconButton(
                tooltip: fav ? 'Remover dos favoritos' : 'Favoritar',
                icon: Icon(fav ? Icons.star_rounded : Icons.star_outline_rounded,
                    color: fav ? kPurple : null),
                onPressed: () => favorites.toggle(widget.name),
              );
            },
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: LoadView<TeamInfo>(
        future: info,
        builder: (t) => ListView(
          padding: const EdgeInsets.only(bottom: 24),
          children: [
            // Escudo e nome em destaque.
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Column(children: [
                Crest(url: t.crest, size: 84),
                const SizedBox(height: 12),
                Text(t.name.isEmpty ? widget.name : t.name,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                        fontSize: 26, fontWeight: FontWeight.w800, letterSpacing: -0.5)),
                if (t.founded != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text('Fundado em ${t.founded}',
                        style: const TextStyle(fontSize: 13, color: K.muted)),
                  ),
              ]),
            ),
            if (t.venue != null || t.coach != null || t.colors != null) ...[
              _title('Clube'),
              _box([
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                  child: Column(children: [
                    _row('Técnico', t.coach),
                    _row('Estádio', t.venue),
                    _row('Cores', colorsPt(t.colors)),
                  ]),
                ),
              ]),
            ],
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
                  return const Msg('Nenhum jogo agendado no momento.');
                }
                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Column(children: list.map((m) => MatchTile(m, showDate: true)).toList()),
                );
              },
            ),
            if (t.squad.isEmpty)
              const Msg('Elenco indisponível no momento.')
            else
              ..._squad(t.squad),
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
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
            children: [
              Card(
                child: Column(children: [
                  for (var i = 0; i < list.length; i++) ...[
                    if (i > 0) const Divider(height: 1, indent: 16, endIndent: 16),
                    ListTile(
                      title: Text(list[i], style: const TextStyle(fontWeight: FontWeight.w600)),
                      trailing: IconButton(
                        tooltip: 'Remover dos favoritos',
                        icon: const Icon(Icons.star_rounded, color: kPurple),
                        onPressed: () => favorites.toggle(list[i]),
                      ),
                    ),
                  ],
                ]),
              ),
            ],
          );
        },
      );
}
