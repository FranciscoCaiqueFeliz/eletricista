// Assinatura visual do mockup: a área de impressão como um recorte do filme DTF
// (brilho do PET, marcas de registro, régua em cm) e a faixa C, M, Y e branco.
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../core/util.dart';
import '../theme.dart';

/// As tintas da impressora DTF, na ordem da faixa.
const kTintasDtf = [Tema.ciano, Tema.magenta, Tema.amarelo, Tema.texto];

/// Faixa C, M, Y e branco: marca do app no mockup e na imagem que vai para o cliente.
class FaixaTintas extends StatelessWidget {
  final double altura;
  const FaixaTintas({super.key, this.altura = 6});
  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: SizedBox(height: altura, child: Row(children: [for (final c in kTintasDtf) Expanded(child: ColoredBox(color: c, child: const SizedBox.expand()))])),
      );
}

/// Recorte do filme. O tamanho do widget é a área de impressão; a margem do PET
/// (kMargemFilmeCm) é pintada um pouco para fora.
class FilmeDtf extends StatelessWidget {
  final double larguraCm, alturaCm;

  /// Malha escura por baixo: troca a tinta das marcas para continuarem legíveis.
  final bool escura;

  /// Sem logo na face, o filme mostra o próprio tamanho; com logo, quem aparece é o tamanho do logo.
  final bool mostrarTamanho;

  /// Força do reflexo em malha clara: só a branca aguenta o brilho cheio.
  final double reflexo;
  const FilmeDtf({super.key, required this.larguraCm, required this.alturaCm, required this.escura, this.mostrarTamanho = true, this.reflexo = 1});

  @override
  Widget build(BuildContext context) => Semantics(
        label: 'Área de impressão, ${nf(larguraCm)} por ${nf(alturaCm)} centímetros',
        child: RepaintBoundary(child: CustomPaint(painter: _FilmePainter(larguraCm, alturaCm, escura, mostrarTamanho, reflexo), size: Size.infinite)),
      );
}

const kMargemFilmeCm = .8;

class _FilmePainter extends CustomPainter {
  final double larguraCm, alturaCm;
  final bool escura, mostrarTamanho;
  final double reflexo;
  const _FilmePainter(this.larguraCm, this.alturaCm, this.escura, this.mostrarTamanho, this.reflexo);

  @override
  bool shouldRepaint(_FilmePainter o) => o.larguraCm != larguraCm || o.alturaCm != alturaCm || o.escura != escura || o.mostrarTamanho != mostrarTamanho || o.reflexo != reflexo;

  @override
  void paint(Canvas canvas, Size size) {
    final cm = size.width / larguraCm;
    final tinta = escura ? Tema.texto : Tema.fundo;
    final area = Offset.zero & size;
    final filme = RRect.fromRectAndRadius(area.inflate(kMargemFilmeCm * cm), Radius.circular(math.max(1.5, .35 * cm)));

    _pet(canvas, filme, cm);
    _regua(canvas, size, cm, tinta);
    _registro(canvas, area, cm, tinta);
    _tintas(canvas, size, cm, tinta);
    if (mostrarTamanho) _tamanho(canvas, size, cm, tinta);
  }

  /// PET: quase transparente, com um véu leitoso e reflexos na diagonal.
  void _pet(Canvas canvas, RRect filme, double cm) {
    final r = filme.outerRect;
    // o filme descola um pouco do tecido; a sombra só aparece em volta dele
    canvas.save();
    canvas.clipPath(Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(r.inflate(3 * cm))
      ..addRRect(filme));
    canvas.drawRRect(
      filme.shift(Offset(.25 * cm, .45 * cm)),
      Paint()
        ..color = Colors.black.withValues(alpha: escura ? .55 : .30)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, .45 * cm),
    );
    canvas.restore();
    canvas.drawRRect(filme, Paint()..color = escura ? Colors.white.withValues(alpha: .055) : Colors.black.withValues(alpha: .075));
    Color b(double a) => Colors.white.withValues(alpha: escura ? a * .16 : a * .75 * reflexo);
    canvas.drawRRect(
      filme,
      Paint()
        ..shader = ui.Gradient.linear(
          r.topLeft,
          Offset(r.left + r.width, r.top + r.width * .62),
          [b(.55), b(.10), b(0), b(.75), b(.85), b(.05), b(0), b(.35), b(.05)],
          const [0, .10, .30, .42, .50, .53, .72, .80, 1],
        ),
    );
    // corte do filme: fio de luz por dentro, fio escuro por fora
    canvas.drawRRect(filme, _fio(Colors.black.withValues(alpha: escura ? .6 : .38), 1));
    canvas.drawRRect(filme.deflate(1), _fio(Colors.white.withValues(alpha: escura ? .42 : .9), 1));
  }

  Paint _fio(Color c, double l) => Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = l
    ..color = c;

  void _regua(Canvas canvas, Size size, double cm, Color tinta) {
    final fraco = _fio(tinta.withValues(alpha: .45), 1), forte = _fio(tinta.withValues(alpha: .8), 1);
    final u = (cm / 8).clamp(.75, 1.6);
    double comp(int i) => (i % 10 == 0 ? 10 : i % 5 == 0 ? 7 : 3.5) * u;
    final corpo = (1.35 * cm).clamp(9.0, 14.0);
    for (var i = 1; i < larguraCm; i++) {
      canvas.drawLine(Offset(i * cm, 0), Offset(i * cm, comp(i)), i % 5 == 0 ? forte : fraco);
      if (i % 10 == 0) _texto(canvas, '$i', Tema.rotulo(corpo, cor: tinta.withValues(alpha: .85)), Offset(i * cm, comp(i) + 1), const Offset(-.5, 0));
    }
    for (var i = 1; i < alturaCm; i++) {
      canvas.drawLine(Offset(0, i * cm), Offset(comp(i), i * cm), i % 5 == 0 ? forte : fraco);
      // o número que cairia em cima do tamanho em Anton fica de fora
      if (i % 10 == 0 && (alturaCm - i > 6 || !mostrarTamanho)) _texto(canvas, '$i', Tema.rotulo(corpo, cor: tinta.withValues(alpha: .85)), Offset(comp(i) + 3, i * cm), const Offset(0, -.5));
    }
  }

  /// Marcas de registro: o canto exato da área fica no centro da mira.
  void _registro(Canvas canvas, Rect area, double cm, Color tinta) {
    final raio = (.5 * cm).clamp(3.0, 9.0), braco = raio * 1.6;
    final p = _fio(tinta.withValues(alpha: .95), (cm / 9).clamp(1.0, 1.5));
    for (final c in [area.topLeft, area.topRight, area.bottomLeft, area.bottomRight]) {
      canvas.drawCircle(c, raio, p);
      canvas.drawLine(c - Offset(braco, 0), c + Offset(braco, 0), p);
      canvas.drawLine(c - Offset(0, braco), c + Offset(0, braco), p);
    }
  }

  /// Faixa de controle de cor na borda direita, como na sobra do filme impresso.
  void _tintas(Canvas canvas, Size size, double cm, Color tinta) {
    final l = (.9 * cm).clamp(5.0, 12.0);
    var y = size.height / 2 - 2 * l;
    for (final c in kTintasDtf) {
      final r = Rect.fromLTWH(size.width - l, y, l, l);
      canvas.drawRect(r, Paint()..color = c);
      if (!escura && c == kTintasDtf.last) canvas.drawRect(r.deflate(.5), _fio(tinta.withValues(alpha: .45), 1));
      y += l;
    }
  }

  void _tamanho(Canvas canvas, Size size, double cm, Color tinta) {
    final corpo = (3.2 * cm).clamp(17.0, 34.0);
    _texto(canvas, '${nf(larguraCm)} × ${nf(alturaCm)} CM', Tema.titulo(corpo, cor: tinta), Offset(size.width / 2, size.height - math.max(1.3 * cm, 7)), const Offset(-.5, -1));
  }

  void _texto(Canvas canvas, String t, TextStyle estilo, Offset em, Offset ancora) {
    final tp = TextPainter(text: TextSpan(text: t, style: estilo), textDirection: TextDirection.ltr)..layout();
    tp.paint(canvas, em + Offset(tp.width * ancora.dx, tp.height * ancora.dy));
    tp.dispose();
  }
}
