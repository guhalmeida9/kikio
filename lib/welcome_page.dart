import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';
import 'links.dart';


// Tela inicial: vídeos de fundo em ciclo, botão "Começar" e link "Entrar".
class WelcomePage extends StatefulWidget {
  final VoidCallback onStart;
  final VoidCallback onLogin;
  const WelcomePage({super.key, required this.onStart, required this.onLogin});

  @override
  State<WelcomePage> createState() => _WelcomePageState();
}

class _WelcomePageState extends State<WelcomePage> {
  VideoPlayerController? _video;
  int _clip = 0;
  bool _switching = false;

  @override
  void initState() {
    super.initState();
    _startVideo(0);
  }

  // Toca os vídeos de fundo um depois do outro, em ciclo. Tenta duas vezes
  // cada um (internet instável). Se falhar, fica o fundo escuro.
  Future<void> _startVideo(int clip) async {
    for (var attempt = 0; attempt < 2; attempt++) {
      final c = VideoPlayerController.networkUrl(
        siteUrl(videoPaths[clip]),
        videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
      );
      try {
        await c.initialize();
        await c.setVolume(0);
        await c.setLooping(videoPaths.length == 1);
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
      c.addListener(() => _onTick(c));
      final old = _video;
      setState(() {
        _video = c;
        _clip = clip;
      });
      _switching = false;
      await old?.dispose();
      return;
    }
    _switching = false;
  }

  // Quando um vídeo termina, passa para o próximo.
  void _onTick(VideoPlayerController c) {
    if (_switching || c != _video || videoPaths.length < 2) return;
    final v = c.value;
    if (v.isInitialized && v.duration > Duration.zero && v.position >= v.duration) {
      _switching = true;
      _startVideo((_clip + 1) % videoPaths.length);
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
        backgroundColor: const Color(0xFF0B0B0D),
        body: Stack(
          fit: StackFit.expand,
          children: [
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xFF151518), Color(0xFF0B0B0D)],
                ),
              ),
            ),
            if (v != null && v.value.isInitialized)
              TweenAnimationBuilder<double>(
                key: ValueKey(_clip),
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
                  colors: [Color(0x55000000), Color(0x33000000), Color(0xEE0B0B0D)],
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
                            fontSize: 52, fontWeight: FontWeight.w800, letterSpacing: -2, color: Colors.white)),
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
                          backgroundColor: Colors.white,
                          foregroundColor: Colors.black,
                          shape: const StadiumBorder(),
                        ),
                        child: const Text('Começar',
                            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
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
                            child: Text('Entrar',
                                style: TextStyle(
                                    color: Colors.white, fontWeight: FontWeight.w600)),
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
