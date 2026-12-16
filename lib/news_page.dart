import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'services/football_api.dart';
import 'ui.dart';
import 'articles.dart';

// Notícias com foto: a primeira em destaque, as outras em lista com miniatura.
// Ao tocar, abre a matéria no site de origem.
class NewsPage extends StatefulWidget {
  const NewsPage({super.key});

  @override
  State<NewsPage> createState() => _NewsPageState();
}

class _NewsPageState extends State<NewsPage> {
  late Future<List<NewsItem>> future;
  final Stream<List<Article>> _own = Articles.published();
  String cat = 'Tudo';

  @override
  void initState() {
    super.initState();
    future = FootballApi.configured ? FootballApi.allNews() : Future.value(<NewsItem>[]);
  }

  Future<void> _refresh() async {
    setState(() => future = FootballApi.allNews(fresh: true));
    await future.catchError((_) => <NewsItem>[]);
  }

  Future<void> _open(String link) async {
    final uri = Uri.tryParse(link);
    if (uri == null) return;
    try {
      // No Android abre numa janela do navegador por cima do Kikio, sem sair do app.
      // No site, abre em outra aba.
      await launchUrl(uri, mode: LaunchMode.inAppBrowserView);
    } catch (_) {}
  }

  // "Há 5 min", "Há 2 h", "Ontem", "12/12".
  String _ago(DateTime? d) {
    if (d == null) return '';
    final diff = DateTime.now().difference(d);
    if (diff.inMinutes < 1) return 'Agora';
    if (diff.inMinutes < 60) return 'Há ${diff.inMinutes} min';
    if (diff.inHours < 24) return 'Há ${diff.inHours} h';
    if (diff.inDays == 1) return 'Ontem';
    return '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}';
  }

  String _meta(NewsItem n) =>
      [n.source, _ago(n.date)].where((s) => s.isNotEmpty).join(' · ');

  Widget _msg(String text) => RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            const SizedBox(height: 80),
            Padding(
              padding: const EdgeInsets.all(24),
              child: Text(text,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: K.muted, height: 1.4)),
            ),
          ],
        ),
      );

  Widget _hero(NewsItem n) => InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => _open(n.link),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          NewsImage(url: n.image, aspect: 16 / 10, radius: 18),
          const SizedBox(height: 14),
          Text(n.title,
              maxLines: 4,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                  fontSize: 22, fontWeight: FontWeight.w700, height: 1.25, letterSpacing: -0.3)),
          const SizedBox(height: 8),
          Text(_meta(n), style: const TextStyle(fontSize: 13, color: K.muted)),
        ]),
      );

  Widget _row(NewsItem n) => InkWell(
        onTap: () => _open(n.link),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 14),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(width: 120, child: NewsImage(url: n.image, aspect: 4 / 3, radius: 12)),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(n.title,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, height: 1.3)),
                const SizedBox(height: 6),
                Text(_meta(n), style: const TextStyle(fontSize: 12, color: K.muted)),
              ]),
            ),
          ]),
        ),
      );

  // Matéria do Kikio: abre dentro do app.
  void _read(Article a) =>
      Navigator.push(context, MaterialPageRoute(builder: (_) => ArticlePage(a)));

  Widget _ownHero(Article a) => InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => _read(a),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          ArticleCover(a, radius: 18),
          const SizedBox(height: 14),
          Text(a.title,
              maxLines: 4,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                  fontSize: 22, fontWeight: FontWeight.w700, height: 1.25, letterSpacing: -0.3)),
          const SizedBox(height: 8),
          Text('${a.category} · ${agoPt(a.createdAt)}', style: const TextStyle(fontSize: 13, color: K.muted)),
        ]),
      );

  Widget _ownRow(Article a) => InkWell(
        onTap: () => _read(a),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 14),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(width: 120, child: ArticleCover(a, aspect: 4 / 3, compact: true)),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(a.title,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, height: 1.3)),
                const SizedBox(height: 6),
                Text('${a.category} · ${agoPt(a.createdAt)}', style: const TextStyle(fontSize: 12, color: K.muted)),
              ]),
            ),
          ]),
        ),
      );

  // Filtro por categoria, no topo da lista.
  Widget _filters() => SizedBox(
        height: 48,
        child: ListView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.only(bottom: 12),
          children: [
            for (final c in ['Tudo', ...kCategories])
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: Text(c, style: TextStyle(color: cat == c ? Colors.black : K.text)),
                  selected: cat == c,
                  showCheckmark: false,
                  onSelected: (_) => setState(() => cat = c),
                ),
              ),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    // Primeiro as matérias da equipe Kikio; abaixo, manchetes de outros sites
    // (com a fonte e link para a matéria original).
    return StreamBuilder<List<Article>>(
      stream: _own,
      builder: (c, own) {
        final mine = (own.data ?? const <Article>[])
            .where((a) => cat == 'Tudo' || a.category == cat)
            .toList();
        return FutureBuilder<List<NewsItem>>(
          future: future,
          builder: (c, s) {
            final ext = (s.data ?? const <NewsItem>[])
                .where((n) => cat == 'Tudo' || headlineCategory(n.title) == cat)
                .toList();
            final loading = s.connectionState != ConnectionState.done && !s.hasData;
            if (mine.isEmpty && ext.isEmpty && cat == 'Tudo') {
              if (loading) return const Center(child: CircularProgressIndicator());
              return _msg(s.hasError
                  ? 'Não foi possível carregar as notícias agora. Puxe para tentar de novo.'
                  : 'Nenhuma notícia disponível agora.');
            }
            return RefreshIndicator(
              onRefresh: _refresh,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                children: [
                  _filters(),
                  if (mine.isEmpty && ext.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 48),
                      child: Text(loading ? 'Carregando…' : 'Nenhuma notícia de $cat agora.',
                          textAlign: TextAlign.center, style: const TextStyle(color: K.muted)),
                    ),
                  if (mine.isNotEmpty) ...[
                    _ownHero(mine.first),
                    const SizedBox(height: 8),
                    for (final a in mine.skip(1)) ...[
                      const Divider(height: 1),
                      _ownRow(a),
                    ],
                  ],
                  if (ext.isNotEmpty) ...[
                    if (mine.isNotEmpty)
                      const SectionLabel('Mais do futebol', padding: EdgeInsets.fromLTRB(0, 24, 0, 4))
                    else ...[
                      _hero(ext.first),
                      const SizedBox(height: 8),
                    ],
                    for (final n in (mine.isEmpty ? ext.skip(1) : ext)) ...[
                      const Divider(height: 1),
                      _row(n),
                    ],
                    const Padding(
                      padding: EdgeInsets.all(16),
                      child: Text('As manchetes de outros sites abrem na matéria original.',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 12, color: K.muted)),
                    ),
                  ],
                ],
              ),
            );
          },
        );
      },
    );
  }
}

// Foto da notícia com cantos arredondados. Sem foto, mostra um fundo neutro.
class NewsImage extends StatelessWidget {
  final String? url;
  final double aspect;
  final double radius;
  const NewsImage({super.key, required this.url, required this.aspect, this.radius = 12});

  @override
  Widget build(BuildContext context) {
    final src = FootballApi.imageUrl(url);
    const empty = ColoredBox(
      color: K.surface,
      child: Center(child: Icon(Icons.sports_soccer_outlined, color: K.line, size: 32)),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: AspectRatio(
        aspectRatio: aspect,
        child: src.isEmpty
            ? empty
            : Image.network(
                src,
                fit: BoxFit.cover,
                errorBuilder: (c, e, st) => empty,
                frameBuilder: (c, child, frame, sync) => sync || frame != null
                    ? child
                    : const ColoredBox(color: K.surface),
              ),
      ),
    );
  }
}
