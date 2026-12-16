import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'links.dart';
import 'ui.dart';

// Versão dos termos. Ao mudar os termos, troque para 'termos_v2' e todos
// precisarão aceitar de novo.
const _termsKey = 'termos_v1';

class Terms {
  static bool accepted = false;

  static Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    accepted = p.getBool(_termsKey) ?? false;
  }

  static Future<void> accept() async {
    accepted = true;
    final p = await SharedPreferences.getInstance();
    await p.setBool(_termsKey, true);
  }
}

// Mostrada só no primeiro acesso: pede para aceitar os termos e a privacidade.
class TermsPage extends StatefulWidget {
  final VoidCallback onAccepted;
  const TermsPage({super.key, required this.onAccepted});

  @override
  State<TermsPage> createState() => _TermsPageState();
}

class _TermsPageState extends State<TermsPage> {
  late final TapGestureRecognizer _terms = TapGestureRecognizer()
    ..onTap = () => openSitePage(termsPath);
  late final TapGestureRecognizer _privacy = TapGestureRecognizer()
    ..onTap = () => openSitePage(privacyPath);

  @override
  void dispose() {
    _terms.dispose();
    _privacy.dispose();
    super.dispose();
  }

  Widget _point(IconData icon, String title, String text) => Padding(
        padding: const EdgeInsets.only(bottom: 18),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: K.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: K.line),
            ),
            child: Icon(icon, size: 20, color: K.text),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
              const SizedBox(height: 2),
              Text(text, style: const TextStyle(fontSize: 13, color: K.muted, height: 1.4)),
            ]),
          ),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    const link = TextStyle(color: K.text, fontWeight: FontWeight.w600, decoration: TextDecoration.underline);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 32, 24, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Kikio',
                      style: TextStyle(fontSize: 34, fontWeight: FontWeight.w800, letterSpacing: -1)),
                  const SizedBox(height: 6),
                  const Text('Antes de começar, confira como o app funciona.',
                      style: TextStyle(fontSize: 15, color: K.muted)),
                  const SizedBox(height: 32),
                  Expanded(
                    child: ListView(children: [
                      _point(Icons.sports_soccer_outlined, 'Dados de futebol',
                          'Jogos, tabela e elencos vêm de fontes externas e podem ter atrasos.'),
                      _point(Icons.lock_outline_rounded, 'Sua conta',
                          'Usamos seu e-mail só para criar a conta e permitir o login.'),
                      _point(Icons.star_outline_rounded, 'Favoritos',
                          'Seus times favoritos ficam salvos no seu aparelho.'),
                      _point(Icons.article_outlined, 'Notícias',
                          'As matérias abrem no site de origem, com as regras de cada site.'),
                    ]),
                  ),
                  Text.rich(
                    TextSpan(
                      style: const TextStyle(fontSize: 13, color: K.muted, height: 1.5),
                      children: [
                        const TextSpan(text: 'Ao tocar em "Aceitar e continuar", você concorda com os '),
                        TextSpan(text: 'Termos de uso', style: link, recognizer: _terms),
                        const TextSpan(text: ' e com a '),
                        TextSpan(text: 'Política de privacidade', style: link, recognizer: _privacy),
                        const TextSpan(text: ' do Kikio.'),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    height: 54,
                    child: FilledButton(
                      onPressed: () async {
                        await Terms.accept();
                        widget.onAccepted();
                      },
                      style: FilledButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: Colors.black,
                        shape: const StadiumBorder(),
                      ),
                      child: const Text('Aceitar e continuar',
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
