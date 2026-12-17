import 'package:material_ui/material_ui.dart';

import '../brand.dart';

/// Cores de situação (iguais no claro e no escuro, com contraste suficiente).
class Cores {
  static const bad = Color(0xFFC8161C);
  static const badBg = Color(0xFFFDE8E7);
  static const warn = Color(0xFF8A5A00);
  static const warnBg = Color(0xFFFDF2D8);
  static const ok = Color(0xFF176B31);
  static const okBg = Color(0xFFE3F4E7);
  static const manual = Color(0xFF6B7280);
}

ThemeData temaApp(Brightness b) {
  final cs = ColorScheme.fromSeed(seedColor: Brand.corPrimaria, brightness: b, primary: b == Brightness.light ? Brand.corPrimaria : null);
  return ThemeData(
    colorScheme: cs,
    useMaterial3: true,
    visualDensity: VisualDensity.standard,
    inputDecorationTheme: const InputDecorationTheme(border: OutlineInputBorder(), isDense: true),
    cardTheme: CardThemeData(
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: cs.outlineVariant)),
      margin: EdgeInsets.zero,
    ),
    filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(minimumSize: const Size(44, 44))),
    outlinedButtonTheme: OutlinedButtonThemeData(style: OutlinedButton.styleFrom(minimumSize: const Size(44, 44))),
  );
}

Color corHex(String? hex) {
  final h = (hex ?? '').replaceAll('#', '');
  if (h.length != 6) return Cores.manual;
  return Color(int.parse('FF$h', radix: 16));
}

String hexDe(Color c) => '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';

/// Texto preto ou branco, o que ler melhor sobre a cor.
Color tintaPara(Color c) => c.computeLuminance() > 0.45 ? const Color(0xFF111111) : Colors.white;
