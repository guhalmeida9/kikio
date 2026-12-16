import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';

import 'auth.dart';
import 'crest.dart';
import 'ui.dart';

// Matérias escritas pela equipe do Kikio, guardadas no Firestore.
//
// noticias/{id}: titulo, resumo, texto, autor, criadoEm, publicada, miniatura
//                (JPEG pequeno em base64, para a lista)
// imagens/{id}:  dados (JPEG maior em base64, para a matéria aberta)
// admins/{uid}:  quem pode escrever. Só se cria pelo console do Firebase.
//
// As fotos ficam no próprio Firestore para não precisar de outro serviço
// (o Firebase Storage exige plano pago).

// Categorias das matérias (a equipe escolhe uma ao escrever).
const kCategories = ['Jogos', 'Mercado', 'Bastidores', 'Seleção', 'Outros'];

// Categoria de uma manchete de outro site, pelas palavras do título.
String headlineCategory(String title) {
  final t = title.toLowerCase();
  bool has(List<String> w) => w.any(t.contains);
  if (has(['seleção', 'selecao', 'ancelotti', 'eliminatórias', 'copa do mundo'])) return 'Seleção';
  if (has(['contrat', 'reforço', 'reforco', 'acerta', 'negocia', 'transfer',
      'empréstimo', 'emprestimo', 'proposta', 'renova', 'vendido', 'venda de',
      'oferta', 'mercado', 'anuncia', 'assina', 'saída', 'deixa o'])) return 'Mercado';
  if (has([' x ', 'vence', 'empata', 'goleia', 'derrota', 'rodada', 'placar',
      'escalação', 'gol'])) return 'Jogos';
  if (has(['técnico', 'treinador', 'presidente', 'diretoria', 'lesão', 'lesionado',
      'demit', 'bastidor', 'eleição', 'salário'])) return 'Bastidores';
  return 'Outros';
}

class Article {
  final String id, title, summary, body, author;
  final DateTime? createdAt;
  final bool published;
  final Uint8List? thumb;
  final Map<String, dynamic>? match; // matérias automáticas de jogo
  final int? round; // resumo automático de rodada
  final String category;

  Article({
    required this.id,
    required this.title,
    required this.summary,
    required this.body,
    required this.author,
    required this.createdAt,
    required this.published,
    this.thumb,
    this.match,
    this.round,
    this.category = 'Outros',
  });

  factory Article.fromDoc(DocumentSnapshot<Map<String, dynamic>> d) {
    final j = d.data() ?? {};
    final t = j['miniatura'] as String?;
    return Article(
      id: d.id,
      title: (j['titulo'] ?? '').toString(),
      summary: (j['resumo'] ?? '').toString(),
      body: (j['texto'] ?? '').toString(),
      author: (j['autor'] ?? 'Redação Kikio').toString(),
      createdAt: (j['criadoEm'] as Timestamp?)?.toDate(),
      published: j['publicada'] == true,
      thumb: (t == null || t.isEmpty) ? null : base64Decode(t),
      match: j['jogo'] is Map ? Map<String, dynamic>.from(j['jogo'] as Map) : null,
      round: (j['rodada'] as num?)?.toInt(),
      category: kCategories.contains(j['categoria'])
          ? j['categoria'] as String
          : (j['jogo'] != null || j['rodada'] != null ? 'Jogos' : 'Outros'),
    );
  }
}

class Articles {
  static FirebaseFirestore get _db => FirebaseFirestore.instance;

  // Se quem está logado faz parte da equipe (pode escrever).
  static final isEditor = ValueNotifier<bool>(false);

  static Future<void> checkEditor() async {
    if (!AuthService.available) return;
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) {
      isEditor.value = false;
      return;
    }
    try {
      final d = await _db.collection('admins').doc(uid).get();
      isEditor.value = d.exists;
    } catch (_) {
      isEditor.value = false;
    }
  }

  // Matérias publicadas, mais novas primeiro. (Ordena aqui para não precisar
  // criar índice composto no Firestore.)
  static Stream<List<Article>> published() {
    if (!AuthService.available) return Stream.value(const []);
    return _db
        .collection('noticias')
        .where('publicada', isEqualTo: true)
        .snapshots()
        .map((s) {
      final list = s.docs.map(Article.fromDoc).toList()
        ..sort((a, b) => (b.createdAt ?? DateTime.now()).compareTo(a.createdAt ?? DateTime.now()));
      return list.take(30).toList();
    });
  }

  // Todas (inclusive rascunhos), para a equipe.
  static Stream<List<Article>> all() => _db
      .collection('noticias')
      .orderBy('criadoEm', descending: true)
      .limit(100)
      .snapshots()
      .map((s) => s.docs.map(Article.fromDoc).toList());

  static Future<Uint8List?> image(String id) async {
    try {
      final d = await _db.collection('imagens').doc(id).get();
      final s = d.data()?['dados'] as String?;
      return (s == null || s.isEmpty) ? null : base64Decode(s);
    } catch (_) {
      return null;
    }
  }

  static Future<void> save({
    String? id,
    required String title,
    required String summary,
    required String body,
    required String author,
    required bool published,
    required String category,
    Uint8List? photo, // já reduzida
    Uint8List? thumb,
  }) async {
    final ref = id == null ? _db.collection('noticias').doc() : _db.collection('noticias').doc(id);
    final data = <String, dynamic>{
      'titulo': title,
      'resumo': summary,
      'texto': body,
      'autor': author,
      'publicada': published,
      'categoria': category,
      'editadoPor': FirebaseAuth.instance.currentUser?.uid,
    };
    if (id == null) data['criadoEm'] = FieldValue.serverTimestamp();
    if (thumb != null) data['miniatura'] = base64Encode(thumb);
    await ref.set(data, SetOptions(merge: true));
    if (photo != null) {
      await _db.collection('imagens').doc(ref.id).set({'dados': base64Encode(photo)});
    }
  }

  static Future<void> delete(String id) async {
    await _db.collection('imagens').doc(id).delete();
    await _db.collection('noticias').doc(id).delete();
  }
}

// Reduz a foto escolhida: uma versão para a matéria (até 1200 px, ~200 KB) e
// uma miniatura para a lista (até 400 px). Roda fora da tela para não travar.
Future<(Uint8List, Uint8List)?> prepareImage(Uint8List raw) => compute(_prepare, raw);

(Uint8List, Uint8List)? _prepare(Uint8List raw) {
  final src = img.decodeImage(raw);
  if (src == null) return null;
  img.Image fit(int max) => src.width >= src.height
      ? (src.width > max ? img.copyResize(src, width: max) : src)
      : (src.height > max ? img.copyResize(src, height: max) : src);
  var q = 80;
  var big = Uint8List.fromList(img.encodeJpg(fit(1200), quality: q));
  while (big.length > 600 * 1024 && q > 40) {
    q -= 10;
    big = Uint8List.fromList(img.encodeJpg(fit(1200), quality: q));
  }
  final small = Uint8List.fromList(img.encodeJpg(fit(400), quality: 70));
  return (big, small);
}

String agoPt(DateTime? d) {
  if (d == null) return '';
  final diff = DateTime.now().difference(d);
  if (diff.inMinutes < 1) return 'Agora';
  if (diff.inMinutes < 60) return 'Há ${diff.inMinutes} min';
  if (diff.inHours < 24) return 'Há ${diff.inHours} h';
  if (diff.inDays == 1) return 'Ontem';
  return '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
}

// Foto em memória, com cantos arredondados e fundo neutro enquanto carrega.
class MemoryPhoto extends StatelessWidget {
  final Uint8List? bytes;
  final double aspect, radius;
  const MemoryPhoto({super.key, required this.bytes, this.aspect = 16 / 10, this.radius = 12});

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: AspectRatio(
          aspectRatio: aspect,
          child: bytes == null
              ? const ColoredBox(
                  color: K.surface,
                  child: Center(child: Icon(Icons.sports_soccer_outlined, color: K.line, size: 32)),
                )
              : Image.memory(bytes!, fit: BoxFit.cover, gaplessPlayback: true),
        ),
      );
}

// ------------------------------------------------------------ Leitura

class ArticlePage extends StatelessWidget {
  final Article a;
  const ArticlePage(this.a, {super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        actions: [
          ValueListenableBuilder<bool>(
            valueListenable: Articles.isEditor,
            builder: (c, editor, _) => editor
                ? IconButton(
                    tooltip: 'Editar',
                    icon: const Icon(Icons.edit_outlined),
                    onPressed: () => Navigator.push(
                        context, MaterialPageRoute(builder: (_) => EditorPage(article: a))),
                  )
                : const SizedBox.shrink(),
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 40),
            children: [
              Text(a.title,
                  style: const TextStyle(
                      fontSize: 28, fontWeight: FontWeight.w800, height: 1.2, letterSpacing: -0.5)),
              if (a.summary.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(a.summary,
                    style: const TextStyle(fontSize: 17, color: K.muted, height: 1.45)),
              ],
              const SizedBox(height: 14),
              Text([a.author, agoPt(a.createdAt)].where((s) => s.isNotEmpty).join(' · '),
                  style: const TextStyle(fontSize: 13, color: K.muted)),
              const SizedBox(height: 18),
              FutureBuilder<Uint8List?>(
                future: Articles.image(a.id),
                builder: (c, s) => ArticleCover(a, bytes: s.data, radius: 16),
              ),
              const SizedBox(height: 22),
              for (final p in a.body.split(RegExp(r'\n\s*\n')))
                if (p.trim().isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: SelectableText(p.trim(),
                        style: const TextStyle(fontSize: 17, height: 1.6, color: K.text)),
                  ),
            ],
          ),
        ),
      ),
    );
  }
}

// ------------------------------------------------------------ Equipe

// Lista de matérias da equipe (publicadas e rascunhos), com botão de nova.
class NewsroomPage extends StatelessWidget {
  const NewsroomPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Redação')),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: Colors.white,
        foregroundColor: Colors.black,
        onPressed: () =>
            Navigator.push(context, MaterialPageRoute(builder: (_) => const EditorPage())),
        icon: const Icon(Icons.add),
        label: const Text('Nova matéria'),
      ),
      body: StreamBuilder<List<Article>>(
        stream: Articles.all(),
        builder: (c, s) {
          if (s.hasError) {
            return const Center(
                child: Text('Sem acesso à redação.', style: TextStyle(color: K.muted)));
          }
          if (!s.hasData) return const Center(child: CircularProgressIndicator());
          final list = s.data!;
          if (list.isEmpty) {
            return const Center(
                child: Text('Nenhuma matéria ainda.', style: TextStyle(color: K.muted)));
          }
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
            children: [
              for (final a in list)
                Card(
                  child: ListTile(
                    leading: SizedBox(
                        width: 64, child: ArticleCover(a, aspect: 4 / 3, radius: 8, compact: true)),
                    title: Text(a.title.isEmpty ? '(sem título)' : a.title,
                        maxLines: 2, overflow: TextOverflow.ellipsis),
                    subtitle: Text(
                      '${a.published ? 'Publicada' : 'Rascunho'} · ${agoPt(a.createdAt)}',
                      style: TextStyle(
                          fontSize: 12, color: a.published ? K.muted : const Color(0xFFFFA23D)),
                    ),
                    onTap: () => Navigator.push(
                        context, MaterialPageRoute(builder: (_) => EditorPage(article: a))),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class EditorPage extends StatefulWidget {
  final Article? article;
  const EditorPage({super.key, this.article});

  @override
  State<EditorPage> createState() => _EditorPageState();
}

class _EditorPageState extends State<EditorPage> {
  late final title = TextEditingController(text: widget.article?.title);
  late final summary = TextEditingController(text: widget.article?.summary);
  late final body = TextEditingController(text: widget.article?.body);
  late final author = TextEditingController(text: widget.article?.author ?? 'Redação Kikio');
  Uint8List? photo, thumb;
  late String category = widget.article?.category ?? 'Mercado';
  bool busy = false;

  @override
  void initState() {
    super.initState();
    thumb = widget.article?.thumb;
  }

  @override
  void dispose() {
    for (final c in [title, summary, body, author]) {
      c.dispose();
    }
    super.dispose();
  }

  void _say(String m) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  Future<void> _pick() async {
    final f = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (f == null) return;
    setState(() => busy = true);
    final out = await prepareImage(await f.readAsBytes());
    if (!mounted) return;
    setState(() {
      busy = false;
      if (out != null) {
        photo = out.$1;
        thumb = out.$2;
      }
    });
    if (out == null) _say('Não consegui ler essa imagem. Tente JPG ou PNG.');
  }

  Future<void> _save(bool publish) async {
    if (title.text.trim().isEmpty || body.text.trim().isEmpty) {
      _say('Preencha pelo menos o título e o texto.');
      return;
    }
    setState(() => busy = true);
    try {
      await Articles.save(
        id: widget.article?.id,
        title: title.text.trim(),
        summary: summary.text.trim(),
        body: body.text.trim(),
        author: author.text.trim().isEmpty ? 'Redação Kikio' : author.text.trim(),
        published: publish,
        category: category,
        photo: photo,
        thumb: photo != null ? thumb : null,
      );
      if (!mounted) return;
      _say(publish ? 'Matéria publicada.' : 'Rascunho salvo.');
      Navigator.pop(context);
    } catch (e) {
      if (mounted) _say('Não foi possível salvar. Verifique se sua conta é da equipe.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Apagar esta matéria?'),
        content: const Text('Ela some do app e não dá para desfazer.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
          TextButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Apagar', style: TextStyle(color: Colors.redAccent))),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => busy = true);
    try {
      await Articles.delete(widget.article!.id);
      if (mounted) Navigator.pop(context);
    } catch (_) {
      if (mounted) _say('Não foi possível apagar.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  InputDecoration _dec(String label, {String? hint}) => InputDecoration(
        labelText: label,
        hintText: hint,
        alignLabelWithHint: true,
        filled: true,
        fillColor: K.surface,
        border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: K.line)),
        enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: K.line)),
      );

  @override
  Widget build(BuildContext context) {
    final editing = widget.article != null;
    return Scaffold(
      appBar: AppBar(
        title: Text(editing ? 'Editar matéria' : 'Nova matéria'),
        actions: [
          if (editing)
            IconButton(
                tooltip: 'Apagar',
                onPressed: busy ? null : _delete,
                icon: const Icon(Icons.delete_outline)),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
            children: [
              if (busy) const LinearProgressIndicator(minHeight: 2),
              InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: busy ? null : _pick,
                child: Stack(alignment: Alignment.center, children: [
                  MemoryPhoto(bytes: photo ?? thumb, radius: 16),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    decoration: BoxDecoration(
                        color: const Color(0xCC000000), borderRadius: BorderRadius.circular(20)),
                    child: Text((photo ?? thumb) == null ? 'Escolher foto' : 'Trocar foto',
                        style: const TextStyle(fontWeight: FontWeight.w600)),
                  ),
                ]),
              ),
              const Padding(
                padding: EdgeInsets.fromLTRB(4, 8, 4, 16),
                child: Text('Use só fotos que o Kikio tem direito de usar (próprias ou licenciadas).',
                    style: TextStyle(fontSize: 12, color: K.muted)),
              ),
              const SectionLabel('Categoria', padding: EdgeInsets.fromLTRB(4, 0, 4, 0)),
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final c in kCategories)
                  ChoiceChip(
                    label: Text(c, style: TextStyle(color: category == c ? Colors.black : K.text)),
                    selected: category == c,
                    onSelected: (_) => setState(() => category = c),
                  ),
              ]),
              const SizedBox(height: 16),
              TextField(controller: title, maxLines: 2, decoration: _dec('Título')),
              const SizedBox(height: 12),
              TextField(
                  controller: summary,
                  maxLines: 3,
                  decoration: _dec('Resumo', hint: 'Uma ou duas frases que aparecem abaixo do título')),
              const SizedBox(height: 12),
              TextField(
                  controller: body,
                  minLines: 10,
                  maxLines: null,
                  decoration: _dec('Texto', hint: 'Deixe uma linha em branco entre os parágrafos')),
              const SizedBox(height: 12),
              TextField(controller: author, decoration: _dec('Assinatura')),
              const SizedBox(height: 20),
              Row(children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: busy ? null : () => _save(false),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: K.text,
                      side: const BorderSide(color: K.line),
                      minimumSize: const Size.fromHeight(50),
                      shape: const StadiumBorder(),
                    ),
                    child: const Text('Salvar rascunho'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    onPressed: busy ? null : () => _save(true),
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: Colors.black,
                      minimumSize: const Size.fromHeight(50),
                      shape: const StadiumBorder(),
                    ),
                    child: const Text('Publicar', style: TextStyle(fontWeight: FontWeight.w600)),
                  ),
                ),
              ]),
            ],
          ),
        ),
      ),
    );
  }
}

// Capa da matéria: a foto, se houver; senão, nas automáticas, o placar com
// escudos (jogo) ou o número da rodada (resumo).
class ArticleCover extends StatelessWidget {
  final Article a;
  final Uint8List? bytes;
  final double aspect, radius;
  final bool compact;
  const ArticleCover(this.a,
      {super.key, this.bytes, this.aspect = 16 / 10, this.radius = 12, this.compact = false});

  @override
  Widget build(BuildContext context) {
    final photo = bytes ?? a.thumb;
    final m = a.match;
    if (photo != null || (m == null && a.round == null)) {
      return MemoryPhoto(bytes: photo, aspect: aspect, radius: radius);
    }
    final big = compact ? 0.45 : 1.0;
    Widget child;
    if (m != null) {
      Widget side(String crestKey, String nameKey) {
        final col = Column(mainAxisSize: MainAxisSize.min, children: [
              Crest(url: m[crestKey]?.toString(), size: 56 * big),
              if (!compact) ...[
                const SizedBox(height: 10),
                Text('${m[nameKey] ?? ''}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
              ],
            ]);
        return compact ? Padding(padding: const EdgeInsets.symmetric(horizontal: 4), child: col) : Expanded(child: col);
      }

      child = Row(mainAxisSize: compact ? MainAxisSize.min : MainAxisSize.max, children: [
        side('escudoMandante', 'mandante'),
        Text('${m['golsMandante'] ?? ''} – ${m['golsVisitante'] ?? ''}',
            style: TextStyle(
                fontSize: 40 * big, fontWeight: FontWeight.w800, letterSpacing: -1)),
        side('escudoVisitante', 'visitante'),
      ]);
    } else {
      child = Column(mainAxisSize: MainAxisSize.min, children: [
        if (!compact)
          const Text('RODADA',
              style: TextStyle(fontSize: 12, letterSpacing: 2, color: K.muted, fontWeight: FontWeight.w600)),
        Text('${a.round}',
            style: TextStyle(fontSize: 56 * big, fontWeight: FontWeight.w800, height: 1.1)),
      ]);
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: AspectRatio(
        aspectRatio: aspect,
        child: DecoratedBox(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [K.surfaceHi, K.surface],
            ),
          ),
          child: Padding(
            padding: EdgeInsets.all(compact ? 6 : 16),
            child: Center(child: compact ? FittedBox(fit: BoxFit.scaleDown, child: child) : child),
          ),
        ),
      ),
    );
  }
}
