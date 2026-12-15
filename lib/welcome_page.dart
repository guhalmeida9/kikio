import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

const _purple = Color(0xFF9B6DFF);

// Vídeo de fundo, hospedado no próprio site (arquivo web/fundo.mp4 no GitHub).
const _videoUrl = 'https://guhalmeida9.github.io/kikio/fundo.mp4';

// Tela inicial: vídeo em loop ao fundo, botão "Começar" e link "Logar >".
class WelcomePage extends StatefulWidget {
  final VoidCallback onStart;
  final VoidCallback onLogin;
  const WelcomePage({super.key, required this.onStart, required this.onLogin});

  @override
  State<WelcomePage> createState() => _WelcomePageState();
}

class _WelcomePageState extends State<WelcomePage> {
  VideoPlayerController? _video;

  @override
  void initState() {
    super.initState();
    _startVideo();
  }

  // Tenta duas vezes (internet instável). Se falhar, fica o fundo escuro.
  Future<void> _startVideo() async {
    for (var attempt = 0; attempt < 2; attempt++) {
      final c = VideoPlayerController.networkUrl(
        Uri.parse(_videoUrl),
        videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
      );
      try {
        await c.initialize();
        await c.setVolume(0);
        await c.setLooping(true);
      } catch (_) {
        await c.dispose();
        if (!mounted) return;
        await Future.delayed(const Duration(seconds: 2));
        if (!mounted) return;
        continue;
      }
      try {
        await c.play();
      } catch (_) {}
      if (!mounted) {
        await c.dispose();
        return;
      }
      setState(() => _video = c);
      return;
    }
  }

  @override
  void dispose() {
    _video?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final v = _video;
    return Listener(
      // Se o navegador bloquear o autoplay, o primeiro toque inicia o vídeo.
      onPointerDown: (_) {
        final c = _video;
        if (c != null && !c.value.isPlaying) c.play();
      },
      child: Scaffold(
        backgroundColor: const Color(0xFF09090F),
        body: Stack(
          fit: StackFit.expand,
          children: [
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xFF1E1236), Color(0xFF09090F)],
                ),
              ),
            ),
            if (v != null && v.value.isInitialized)
              TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: 1),
                duration: const Duration(milliseconds: 700),
                builder: (c, o, child) => Opacity(opacity: o, child: child),
                child: FittedBox(
                  fit: BoxFit.cover,
                  clipBehavior: Clip.hardEdge,
                  child: SizedBox(
                    width: v.value.size.width,
                    height: v.value.size.height,
                    child: VideoPlayer(v),
                  ),
                ),
              ),
            // Degradê escuro para o texto ficar legível sobre o vídeo.
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0x55000000), Color(0x33000000), Color(0xDD09090F)],
                ),
              ),
            ),
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 32),
                child: Column(
                  children: [
                    const Spacer(),
                    const Text('Kikio',
                        style: TextStyle(
                            fontSize: 52, fontWeight: FontWeight.bold, color: Colors.white)),
                    const SizedBox(height: 8),
                    const Text('O futebol em todos os detalhes.',
                        style: TextStyle(fontSize: 16, color: Colors.white70)),
                    const Spacer(),
                    SizedBox(
                      width: double.infinity,
                      height: 54,
                      child: FilledButton(
                        onPressed: widget.onStart,
                        style: FilledButton.styleFrom(
                          backgroundColor: _purple,
                          foregroundColor: Colors.white,
                          shape: const StadiumBorder(),
                        ),
                        child: const Text('Começar',
                            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Text('Já tem uma conta? ',
                            style: TextStyle(color: Colors.white70)),
                        InkWell(
                          onTap: widget.onLogin,
                          child: const Padding(
                            padding: EdgeInsets.symmetric(vertical: 8),
                            child: Text('Logar >',
                                style: TextStyle(
                                    color: _purple, fontWeight: FontWeight.bold)),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
