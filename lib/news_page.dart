import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'services/football_api.dart';


// Mostra só título e data. Ao tocar, abre a notícia no site de origem.
class NewsPage extends StatefulWidget {
  const NewsPage({super.key});

  @override
  State<NewsPage> createState() => _NewsPageState();
}

class _NewsPageState extends State<NewsPage> {
  late Future<NewsFeed> future;

  @override
  void initState() {
    super.initState();
    future = FootballApi.configured
        ? FootballApi.news('trivela')
        : Future.value(NewsFeed('', <NewsItem>[]));
  }

  Future<void> _open(String link) async {
    final uri = Uri.tryParse(link);
    if (uri == null) return;
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {}
  }

  String _day(DateTime? d) => d == null
      ? ''
      : '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}';

  Widget _msg(String text) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(text, textAlign: TextAlign.center),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<NewsFeed>(
      future: future,
      builder: (c, s) {
        if (!FootballApi.configured) {
          return _msg('Dados ainda não conectados. Falta configurar KIKIO_API_BASE_URL.');
        }
        if (s.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (s.hasError) {
          return _msg('Não foi possível carregar as notícias agora. Tente novamente mais tarde.');
        }
        final feed = s.data!;
        if (feed.items.isEmpty) return _msg('Nenhuma notícia disponível agora.');
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
          children: [
            Card(
              child: Column(children: [
                for (var i = 0; i < feed.items.length; i++) ...[
                  if (i > 0) const Divider(height: 1, indent: 16, endIndent: 16),
                  InkWell(
                    onTap: () => _open(feed.items[i].link),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(feed.items[i].title,
                                    maxLines: 3,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                        fontSize: 15, fontWeight: FontWeight.w600, height: 1.3)),
                                const SizedBox(height: 6),
                                Text(
                                  [feed.source, _day(feed.items[i].date)]
                                      .where((s) => s.isNotEmpty)
                                      .join(' · '),
                                  style: const TextStyle(fontSize: 12, color: Color(0xFF8A8B91)),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 12),
                          const Icon(Icons.north_east_rounded, size: 16, color: Color(0xFF8A8B91)),
                        ],
                      ),
                    ),
                  ),
                ],
              ]),
            ),
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                'As notícias abrem no site de origem.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, color: Color(0xFF8A8B91)),
              ),
            ),
          ],
        );
      },
    );
  }
}
