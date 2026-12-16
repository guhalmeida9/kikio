import 'package:flutter/material.dart';
import 'services/football_api.dart';

// Escudo do time (a imagem vem pelo Worker). Se faltar ou falhar, mostra um ícone.
class Crest extends StatelessWidget {
  final String? url;
  final double size;
  const Crest({super.key, required this.url, this.size = 24});

  @override
  Widget build(BuildContext context) {
    final src = FootballApi.crestUrl(url);
    final fallback = Icon(Icons.shield_outlined, size: size * 0.8, color: Colors.white38);
    return SizedBox(
      width: size,
      height: size,
      child: src.isEmpty
          ? fallback
          : Image.network(
              src,
              fit: BoxFit.contain,
              errorBuilder: (c, e, s) => fallback,
            ),
    );
  }
}

// Avatar com as iniciais do jogador (não há fonte gratuita de fotos).
class PlayerAvatar extends StatelessWidget {
  final String name;
  final double size;
  const PlayerAvatar({super.key, required this.name, this.size = 36});

  @override
  Widget build(BuildContext context) => CircleAvatar(
        radius: size / 2,
        backgroundColor: const Color(0xFF1E1F23),
        child: Text(
          initialsOf(name),
          style: TextStyle(
            fontSize: size * 0.38,
            fontWeight: FontWeight.bold,
            color: const Color(0xFFB5B6BB),
          ),
        ),
      );
}
