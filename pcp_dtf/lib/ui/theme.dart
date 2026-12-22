// ============================================================================
//  TEMA DO APP: todas as cores e fontes ficam AQUI.
//  Para trocar quando a marca for definida, mude só os valores da classe Tema.
//  (Nome e logo ficam em lib/brand.dart; os arquivos de fonte em assets/fonts.)
//
//  Direção atual: "street gráfico". Fundo escuro; ciano, magenta e amarelo
//  (as cores da tinta) só em destaques e situações; títulos condensados de pôster.
// ============================================================================
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

class Tema {
  // ---- fundo e superfícies (do mais escuro ao mais claro)
  static const fundo = Color(0xFF0B0B0D);
  static const superficie = Color(0xFF151518);
  static const superficie2 = Color(0xFF1E1E23);
  static const superficie3 = Color(0xFF2A2A30);
  static const linha = Color(0xFF34343B);
  static const linhaForte = Color(0xFF55555E);

  // ---- texto
  static const texto = Color(0xFFF5F2EA);
  static const textoFraco = Color(0xFFAAA8B2);
  static const textoSobreDestaque = Color(0xFF0B0B0D);

  // ---- tinta: só em destaques e situações
  static const ciano = Color(0xFF19D3FF);
  static const magenta = Color(0xFFFF2D8A);
  static const amarelo = Color(0xFFFFE600);

  /// Botões principais, item escolhido no menu, foco dos campos.
  static const destaque = amarelo;

  /// Situações: ok = em dia/feito, aviso = atenção, ruim = atrasado/falta.
  static const ok = ciano;
  static const aviso = amarelo;
  static const ruim = magenta;
  static const manual = Color(0xFF8B8B96);

  // ---- fontes (declaradas no pubspec.yaml)
  static const fonteTitulo = 'Anton'; // títulos e números grandes, estilo pôster
  static const fonteRotulo = 'Barlow Condensed'; // botões, etiquetas, menus
  static const fonteTexto = 'Barlow'; // texto corrido, legível no celular

  // ---- forma e movimento
  static const raio = 6.0;
  static const duracao = Duration(milliseconds: 260);
  static const curva = Curves.easeOutCubic;

  /// Título grande de pôster (use com texto em MAIÚSCULAS).
  static TextStyle titulo(double tamanho, {Color? cor}) =>
      TextStyle(fontFamily: fonteTitulo, fontSize: tamanho, height: 1.05, letterSpacing: .4, color: cor ?? texto, fontWeight: FontWeight.w400);

  /// Números grandes: prazos, meta do dia, horários.
  static TextStyle numero(double tamanho, {Color? cor}) =>
      TextStyle(fontFamily: fonteTitulo, fontSize: tamanho, height: 1, color: cor ?? texto, fontWeight: FontWeight.w400, fontFeatures: const [FontFeature.tabularFigures()]);

  /// Rótulo condensado (etiquetas, cabeçalhos pequenos).
  static TextStyle rotulo(double tamanho, {Color? cor, FontWeight peso = FontWeight.w700}) =>
      TextStyle(fontFamily: fonteRotulo, fontSize: tamanho, fontWeight: peso, letterSpacing: .6, color: cor ?? textoFraco);
}

/// Cores de situação usadas pelas telas (apelidos do Tema).
class Cores {
  static const bad = Tema.ruim;
  static const warn = Tema.aviso;
  static const ok = Tema.ok;
  static const manual = Tema.manual;
  static Color fundoDe(Color c) => c.withValues(alpha: .16);
  static final badBg = fundoDe(bad);
  static final warnBg = fundoDe(warn);
  static final okBg = fundoDe(ok);
}

ThemeData temaApp() {
  const cs = ColorScheme(
    brightness: Brightness.dark,
    primary: Tema.destaque,
    onPrimary: Tema.textoSobreDestaque,
    primaryContainer: Color(0xFF2E2A00),
    onPrimaryContainer: Tema.amarelo,
    secondary: Tema.ciano,
    onSecondary: Tema.textoSobreDestaque,
    secondaryContainer: Color(0xFF0A3440),
    onSecondaryContainer: Tema.ciano,
    tertiary: Tema.magenta,
    onTertiary: Tema.textoSobreDestaque,
    error: Tema.ruim,
    onError: Tema.textoSobreDestaque,
    surface: Tema.fundo,
    onSurface: Tema.texto,
    onSurfaceVariant: Tema.textoFraco,
    surfaceContainerLowest: Color(0xFF08080A),
    surfaceContainerLow: Tema.superficie,
    surfaceContainer: Tema.superficie,
    surfaceContainerHigh: Tema.superficie2,
    surfaceContainerHighest: Tema.superficie3,
    outline: Tema.linhaForte,
    outlineVariant: Tema.linha,
    inverseSurface: Tema.texto,
    onInverseSurface: Tema.fundo,
    inversePrimary: Color(0xFF6B6000),
    shadow: Colors.black,
    scrim: Colors.black,
  );
  final base = ThemeData(brightness: Brightness.dark, useMaterial3: true, fontFamily: Tema.fonteTexto, colorScheme: cs);
  final tt = base.textTheme;
  final forma = RoundedRectangleBorder(borderRadius: BorderRadius.circular(Tema.raio));
  final rotuloBotao = Tema.rotulo(17, cor: null).copyWith(letterSpacing: .8);

  return base.copyWith(
    scaffoldBackgroundColor: Tema.fundo,
    canvasColor: Tema.fundo,
    visualDensity: VisualDensity.standard,
    textTheme: tt.copyWith(
      displayLarge: Tema.titulo(64),
      displayMedium: Tema.titulo(52),
      displaySmall: Tema.titulo(42),
      headlineLarge: Tema.titulo(36),
      headlineMedium: Tema.titulo(30),
      headlineSmall: Tema.titulo(24),
      titleLarge: tt.titleLarge?.copyWith(fontWeight: FontWeight.w700, color: Tema.texto),
      titleMedium: tt.titleMedium?.copyWith(fontWeight: FontWeight.w600, color: Tema.texto),
      titleSmall: tt.titleSmall?.copyWith(fontWeight: FontWeight.w600, color: Tema.texto),
      bodyLarge: tt.bodyLarge?.copyWith(fontSize: 17, color: Tema.texto),
      bodyMedium: tt.bodyMedium?.copyWith(fontSize: 15.5, color: Tema.texto),
      bodySmall: tt.bodySmall?.copyWith(fontSize: 13.5, color: Tema.textoFraco),
      labelLarge: Tema.rotulo(16, cor: Tema.texto),
      labelMedium: Tema.rotulo(14, cor: Tema.texto),
      labelSmall: Tema.rotulo(12.5),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: Tema.fundo,
      foregroundColor: Tema.texto,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      systemOverlayStyle: SystemUiOverlayStyle.light,
      titleTextStyle: Tema.titulo(22),
      shape: const Border(bottom: BorderSide(color: Tema.linha)),
    ),
    cardTheme: CardThemeData(
      color: Tema.superficie,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Tema.raio), side: const BorderSide(color: Tema.linha)),
    ),
    dividerTheme: const DividerThemeData(color: Tema.linha, space: 1, thickness: 1),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: Tema.destaque,
        foregroundColor: Tema.textoSobreDestaque,
        disabledBackgroundColor: Tema.superficie3,
        disabledForegroundColor: Tema.textoFraco,
        minimumSize: const Size(48, 48),
        padding: const EdgeInsets.symmetric(horizontal: 18),
        shape: forma,
        textStyle: rotuloBotao,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: Tema.texto,
        minimumSize: const Size(48, 48),
        padding: const EdgeInsets.symmetric(horizontal: 16),
        side: const BorderSide(color: Tema.linhaForte, width: 1.5),
        shape: forma,
        textStyle: rotuloBotao,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(foregroundColor: Tema.destaque, minimumSize: const Size(44, 44), shape: forma, textStyle: rotuloBotao),
    ),
    iconButtonTheme: IconButtonThemeData(style: IconButton.styleFrom(minimumSize: const Size(44, 44))),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: Tema.destaque, foregroundColor: Tema.textoSobreDestaque, shape: forma, extendedTextStyle: rotuloBotao),
    inputDecorationTheme: InputDecorationTheme(
      isDense: true,
      filled: true,
      fillColor: Tema.superficie2,
      labelStyle: const TextStyle(color: Tema.textoFraco),
      floatingLabelStyle: const TextStyle(color: Tema.destaque, fontWeight: FontWeight.w600),
      hintStyle: TextStyle(color: Tema.textoFraco.withValues(alpha: .7)),
      prefixIconColor: Tema.textoFraco,
      suffixIconColor: Tema.textoFraco,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(Tema.raio), borderSide: const BorderSide(color: Tema.linha)),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(Tema.raio), borderSide: const BorderSide(color: Tema.linha)),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(Tema.raio), borderSide: const BorderSide(color: Tema.destaque, width: 2)),
      errorBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(Tema.raio), borderSide: const BorderSide(color: Tema.ruim)),
      focusedErrorBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(Tema.raio), borderSide: const BorderSide(color: Tema.ruim, width: 2)),
      errorStyle: const TextStyle(color: Tema.ruim),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: Tema.superficie,
      surfaceTintColor: Colors.transparent,
      indicatorColor: Tema.destaque,
      indicatorShape: forma,
      height: 72,
      elevation: 0,
      labelTextStyle: WidgetStateProperty.resolveWith(
          (st) => Tema.rotulo(13.5, cor: st.contains(WidgetState.selected) ? Tema.texto : Tema.textoFraco)),
      iconTheme: WidgetStateProperty.resolveWith(
          (st) => IconThemeData(size: 26, color: st.contains(WidgetState.selected) ? Tema.textoSobreDestaque : Tema.textoFraco)),
    ),
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: Tema.fundo,
      indicatorColor: Tema.destaque,
      indicatorShape: forma,
      selectedIconTheme: const IconThemeData(color: Tema.textoSobreDestaque),
      unselectedIconTheme: const IconThemeData(color: Tema.textoFraco),
      selectedLabelTextStyle: Tema.rotulo(16, cor: Tema.texto),
      unselectedLabelTextStyle: Tema.rotulo(16, cor: Tema.textoFraco, peso: FontWeight.w600),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        shape: WidgetStatePropertyAll(forma),
        side: const WidgetStatePropertyAll(BorderSide(color: Tema.linhaForte)),
        textStyle: WidgetStatePropertyAll(Tema.rotulo(15)),
        backgroundColor: WidgetStateProperty.resolveWith((st) => st.contains(WidgetState.selected) ? Tema.destaque : Colors.transparent),
        foregroundColor: WidgetStateProperty.resolveWith((st) => st.contains(WidgetState.selected) ? Tema.textoSobreDestaque : Tema.texto),
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: Tema.superficie2,
      selectedColor: Tema.destaque,
      checkmarkColor: Tema.textoSobreDestaque,
      side: const BorderSide(color: Tema.linha),
      shape: forma,
      labelStyle: Tema.rotulo(15, cor: WidgetStateColor.resolveWith((e) => e.contains(WidgetState.selected) ? Tema.textoSobreDestaque : Tema.texto), peso: FontWeight.w600),
      secondaryLabelStyle: Tema.rotulo(15, cor: Tema.textoSobreDestaque),
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(color: Tema.ciano, linearTrackColor: Tema.superficie3, circularTrackColor: Colors.transparent),
    snackBarTheme: SnackBarThemeData(
      // flutua acima da barra de preço do Mockup e dos botões de rodapé
      behavior: SnackBarBehavior.floating,
      insetPadding: const EdgeInsets.fromLTRB(14, 5, 14, 78),
      backgroundColor: Tema.superficie3,
      contentTextStyle: const TextStyle(fontFamily: Tema.fonteTexto, fontSize: 15.5, color: Tema.texto),
      actionTextColor: Tema.destaque,
      shape: forma,
    ),
    dialogTheme: DialogThemeData(backgroundColor: Tema.superficie, surfaceTintColor: Colors.transparent, shape: forma),
    bottomSheetTheme: const BottomSheetThemeData(backgroundColor: Tema.superficie, surfaceTintColor: Colors.transparent, dragHandleColor: Tema.linhaForte),
    popupMenuTheme: PopupMenuThemeData(color: Tema.superficie2, surfaceTintColor: Colors.transparent, shape: forma),
    listTileTheme: const ListTileThemeData(iconColor: Tema.textoFraco, selectedColor: Tema.destaque),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((st) => st.contains(WidgetState.selected) ? Tema.textoSobreDestaque : Tema.textoFraco),
      trackColor: WidgetStateProperty.resolveWith((st) => st.contains(WidgetState.selected) ? Tema.destaque : Tema.superficie3),
    ),
    checkboxTheme: CheckboxThemeData(
      fillColor: WidgetStateProperty.resolveWith((st) => st.contains(WidgetState.selected) ? Tema.destaque : Colors.transparent),
      checkColor: const WidgetStatePropertyAll(Tema.textoSobreDestaque),
    ),
    tabBarTheme: TabBarThemeData(
      indicatorColor: Tema.destaque,
      labelColor: Tema.texto,
      unselectedLabelColor: Tema.textoFraco,
      labelStyle: Tema.rotulo(16),
      unselectedLabelStyle: Tema.rotulo(16, peso: FontWeight.w600),
      dividerColor: Tema.linha,
    ),
    dataTableTheme: DataTableThemeData(
      headingTextStyle: Tema.rotulo(14),
      dividerThickness: 1,
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(color: Tema.texto, borderRadius: BorderRadius.circular(4)),
      textStyle: const TextStyle(color: Tema.fundo, fontSize: 13),
    ),
    pageTransitionsTheme: const PageTransitionsTheme(builders: {
      TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
      TargetPlatform.iOS: FadeForwardsPageTransitionsBuilder(),
      TargetPlatform.windows: FadeForwardsPageTransitionsBuilder(),
      TargetPlatform.macOS: FadeForwardsPageTransitionsBuilder(),
      TargetPlatform.linux: FadeForwardsPageTransitionsBuilder(),
    }),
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
