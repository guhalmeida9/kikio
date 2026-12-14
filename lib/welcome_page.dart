import 'dart:math';
import 'package:flutter/material.dart';

const _purple = Color(0xFF9B6DFF);

// Tela inicial: animação em loop ao fundo, botão "Começar" e link "Logar >".
class WelcomePage extends StatefulWidget {
  final VoidCallback onStart;
  final VoidCallback onLogin;
  const WelcomePage({super.key, required this.onStart, required this.onLogin});

  @override
  State<WelcomePage> createState() => _WelcomePageState();
}

class _WelcomePageState extends State<WelcomePage>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(vsync: this, duration: const Duration(seconds: 8))
      ..repeat();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF09090F),
      body: Stack(
        fit: StackFit.expand,
        children: [
          AnimatedBuilder(
            animation: _ctrl,
            builder: (c, _) => CustomPaint(painter: _BgPainter(_ctrl.value)),
          ),
          // Degradê escuro embaixo para o texto ficar legível.
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0x00000000), Color(0x00000000), Color(0xCC09090F)],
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
    );
  }
}

// Desenha: luzes de estádio, círculo central do campo, partículas e uma bola
// cruzando a tela em arco, com rastro. t vai de 0 a 1 e recomeça (loop).
class _BgPainter extends CustomPainter {
  final double t;
  _BgPainter(this.t);

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final rect = Offset.zero & size;

    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF1E1236), Color(0xFF09090F)],
        ).createShader(rect),
    );

    // Feixes de luz do estádio balançando.
    for (var i = 0; i < 3; i++) {
      final angle = sin((t + i / 3) * 2 * pi) * 0.35;
      canvas.save();
      canvas.translate(w * (0.2 + 0.3 * i), -20);
      canvas.rotate(angle);
      final beam = Path()
        ..moveTo(-10, 0)
        ..lineTo(10, 0)
        ..lineTo(90, h * 0.8)
        ..lineTo(-90, h * 0.8)
        ..close();
      canvas.drawPath(beam, Paint()..color = _purple.withAlpha(28));
      canvas.restore();
    }

    // Linhas do campo (círculo central pulsando).
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = Colors.white.withAlpha(30);
    final pulse = 1 + 0.04 * sin(t * 2 * pi);
    canvas.drawCircle(Offset(w / 2, h * 0.72), w * 0.28 * pulse, line);
    canvas.drawLine(Offset(0, h * 0.72), Offset(w, h * 0.72), line);

    // Partículas subindo.
    final rnd = Random(7);
    for (var i = 0; i < 24; i++) {
      final x = rnd.nextDouble() * w;
      final speed = 0.5 + rnd.nextDouble();
      final offset = rnd.nextDouble();
      final radius = 1 + rnd.nextDouble() * 2;
      final y = h - ((t * speed + offset) % 1) * h;
      canvas.drawCircle(Offset(x, y), radius, Paint()..color = Colors.white.withAlpha(40));
    }

    // Bola em arco com rastro roxo.
    for (var k = 12; k >= 0; k--) {
      final tt = (t - k * 0.012) % 1;
      final center = Offset(-30 + (w + 60) * tt, h * 0.62 - sin(pi * tt) * h * 0.32);
      if (k > 0) {
        canvas.drawCircle(
          center,
          14.0 * (1 - k * 0.05),
          Paint()..color = _purple.withAlpha(((13 - k) * 7).clamp(0, 90)),
        );
      } else {
        canvas.drawCircle(center, 14, Paint()..color = Colors.white);
        final spin = tt * 8 * pi;
        for (var j = 0; j < 3; j++) {
          final a = spin + j * 2 * pi / 3;
          canvas.drawCircle(
            center + Offset(cos(a), sin(a)) * 7,
            3.2,
            Paint()..color = const Color(0xFF09090F),
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(_BgPainter old) => old.t != t;
}
