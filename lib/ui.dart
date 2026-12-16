import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

// Visual do Kikio: fundo quase preto neutro, superfícies cinza translúcidas,
// bordas finas e o roxo só como detalhe (nunca como bloco de cor).
class K {
  static const bg = Color(0xFF0B0B0D);
  static const surface = Color(0xFF16171A);
  static const surfaceHi = Color(0xFF1E1F23);
  static const line = Color(0x14FFFFFF); // branco 8%
  static const text = Color(0xFFF2F2F3);
  static const muted = Color(0xFF8A8B91);
  static const accent = Color(0xFFA98BFF);
  static const live = Color(0xFFFF4D5E);

  static ThemeData theme() {
    final base = ThemeData(useMaterial3: true, brightness: Brightness.dark);
    final font = GoogleFonts.interTextTheme(base.textTheme)
        .apply(bodyColor: text, displayColor: text);
    return base.copyWith(
      scaffoldBackgroundColor: bg,
      textTheme: font,
      colorScheme: const ColorScheme.dark(
        primary: accent,
        surface: surface,
        onSurface: text,
      ),
      cardTheme: CardThemeData(
        color: surface,
        elevation: 0,
        margin: const EdgeInsets.symmetric(vertical: 4),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: line),
        ),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: bg,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      dividerColor: line,
      dividerTheme: const DividerThemeData(color: line, thickness: 1, space: 1),
      chipTheme: ChipThemeData(
        backgroundColor: surface,
        selectedColor: Colors.white,
        side: const BorderSide(color: line),
        shape: const StadiumBorder(),
        labelStyle: WidgetStateTextStyle.resolveWith((s) => TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: s.contains(WidgetState.selected) ? Colors.black : text)),
        showCheckmark: false,
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(color: text),
      listTileTheme: const ListTileThemeData(iconColor: muted),
      splashFactory: InkSparkle.splashFactory,
    );
  }
}

// Rótulo pequeno de seção, em cinza.
class SectionLabel extends StatelessWidget {
  final String text;
  final EdgeInsets padding;
  const SectionLabel(this.text,
      {super.key, this.padding = const EdgeInsets.fromLTRB(16, 16, 16, 8)});

  @override
  Widget build(BuildContext context) => Padding(
        padding: padding,
        child: Text(text.toUpperCase(),
            style: const TextStyle(
                fontSize: 11, letterSpacing: 1.2, fontWeight: FontWeight.w600, color: K.muted)),
      );
}

// Seletor em pílula (substitui o SegmentedButton padrão).
class PillTabs extends StatelessWidget {
  final List<String> labels;
  final int selected;
  final ValueChanged<int> onChanged;
  const PillTabs({super.key, required this.labels, required this.selected, required this.onChanged});

  @override
  Widget build(BuildContext context) => Container(
        height: 40,
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: K.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: K.line),
        ),
        child: Row(children: [
          for (var i = 0; i < labels.length; i++)
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onChanged(i),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: i == selected ? K.surfaceHi : Colors.transparent,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: i == selected ? K.line : Colors.transparent),
                  ),
                  child: Text(labels[i],
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: i == selected ? K.text : K.muted,
                      )),
                ),
              ),
            ),
        ]),
      );
}

// Botão redondo discreto (setas de data/rodada).
class RoundIconButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  const RoundIconButton(this.icon, {super.key, required this.onTap});

  @override
  Widget build(BuildContext context) => Material(
        color: K.surface,
        shape: const CircleBorder(side: BorderSide(color: K.line)),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Icon(icon, size: 18, color: K.text),
          ),
        ),
      );
}

// Barra de navegação flutuante em pílula, só com ícones.
class FloatingNav extends StatelessWidget {
  final int index;
  final ValueChanged<int> onTap;
  final List<(IconData, IconData, String)> items; // (normal, ativo, nome)
  const FloatingNav({super.key, required this.index, required this.onTap, required this.items});

  @override
  Widget build(BuildContext context) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: Container(
            height: 64,
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: const Color(0xF21A1B1E),
              borderRadius: BorderRadius.circular(32),
              border: Border.all(color: K.line),
              boxShadow: const [
                BoxShadow(color: Color(0x99000000), blurRadius: 24, offset: Offset(0, 8)),
              ],
            ),
            child: Row(children: [
              for (var i = 0; i < items.length; i++)
                Expanded(
                  child: Tooltip(
                    message: items[i].$3,
                    child: Semantics(
                      label: items[i].$3,
                      selected: i == index,
                      button: true,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => onTap(i),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          curve: Curves.easeOut,
                          decoration: BoxDecoration(
                            color: i == index ? const Color(0xFF2A2B30) : Colors.transparent,
                            borderRadius: BorderRadius.circular(26),
                          ),
                          child: Icon(
                            i == index ? items[i].$2 : items[i].$1,
                            size: 26,
                            color: i == index ? Colors.white : const Color(0xFFB5B6BB),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ]),
          ),
        ),
      );
}
