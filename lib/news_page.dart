import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'services/football_api.dart';

const _purple = Color(0xFF9B6DFF);

// Mostra só título, fonte e data. Ao tocar, abre a notícia no site de origem.
class NewsPage extends StatefulWidget {
  const NewsPage({super.key});

  @override
  State<NewsPage> createState() => _NewsPageState();
}

class _NewsPageState extends State<NewsPage> {
  String source = 'trivela';
  late Future<NewsFeed> future;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    future = FootballApi.configured
        ? FootballApi.news(source)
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
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'trivela', label: Text('Trivela')),
              ButtonSegment(value: 'uol', label: Text('UOL Esporte')),
            ],
            selected: {source},
            onSelectionChanged: (s) => setState(() {
              source = s.first;
              _load();
            }),
          ),
        ),
        Expanded(
          child: FutureBuilder<NewsFeed>(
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
                children: [
                  for (final n in feed.items)
                    ListTile(
                      title: Text(n.title, maxLines: 3, overflow: TextOverflow.ellipsis),
                      subtitle: Text(
                        [feed.source, _day(n.date)].where((e) => e.isNotEmpty).join(' • '),
                        style: const TextStyle(fontSize: 12),
                      ),
                      trailing: const Icon(Icons.open_in_new, size: 18, color: _purple),
                      onTap: () => _open(n.link),
                    ),
                  const Padding(
                    padding: EdgeInsets.all(16),
                    child: Text(
                      'As notícias abrem no site de origem.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 12),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}
