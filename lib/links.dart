import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:url_launcher/url_launcher.dart';

// Endereço do site do Kikio. No navegador usa o próprio endereço da página,
// então nada fica preso a um domínio. No app Android, vem da compilação
// (--dart-define=KIKIO_SITE_URL=...), por exemplo quando houver domínio próprio.
const String _siteFromBuild = String.fromEnvironment('KIKIO_SITE_URL');

Uri siteUrl(String path) {
  if (kIsWeb) return Uri.base.resolve(path);
  return Uri.parse(_siteFromBuild.endsWith('/') ? _siteFromBuild : '$_siteFromBuild/')
      .resolve(path);
}

const privacyPath = 'privacidade.html';
const termsPath = 'termos.html';
const videoPaths = ['fundo1.mp4', 'fundo2.mp4'];

Future<void> openSitePage(String path) async {
  try {
    await launchUrl(siteUrl(path), mode: LaunchMode.externalApplication);
  } catch (_) {}
}
