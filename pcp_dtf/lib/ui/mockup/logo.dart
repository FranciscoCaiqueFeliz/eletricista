// O logo sobre a camiseta: como ele aparece impresso (CamadaLogo) e como se move (EditorLogo).
// A posição é sempre em cm da camiseta M; px só existem aqui dentro, por EscalaCamiseta.
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter_box_transform/flutter_box_transform.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/mockup.dart';
import '../../core/util.dart';
import '../theme.dart';
import 'camiseta.dart';

/// Lado maior da imagem usada na tela. O arquivo original não muda.
const _kPreviaPx = 1200;

/// Abre o arquivo do logo já reduzido para a prévia.
Future<ui.Image> abrirLogo(Uint8List bytes) async {
  final buf = await ui.ImmutableBuffer.fromUint8List(bytes);
  final codec = await ui.instantiateImageCodecWithSize(buf, getTargetSize: (w, h) {
    final f = math.min(1.0, _kPreviaPx / math.max(w, h));
    return ui.TargetImageSize(width: math.max(1, (w * f).round()), height: math.max(1, (h * f).round()));
  });
  final q = await codec.getNextFrame();
  codec.dispose();
  return q.image;
}

Rect retanguloDoLogo(LogoMockup l) => Rect.fromLTWH(l.xCm, l.yCm, l.larguraCm, l.alturaCm);

String medidaCm(double v) => nf(v, 1);
String tamanhoDoLogo(LogoMockup l) => '${medidaCm(l.larguraCm)} × ${medidaCm(l.alturaCm)} CM';

/// Estampa: branco por baixo (malha escura), tinta, textura e luz do tecido por cima.
/// [cola] vai de 0 (recém-chegado, ainda descolado) a 1 (assentado).
class CamadaLogo extends StatelessWidget {
  final LogoMockup logo;
  final ui.Image imagem;
  final CorCamiseta cor;
  final EscalaCamiseta escala;
  final Animation<double> cola;

  /// Sendo arrastado: fica descolado até soltar.
  final bool solto;
  const CamadaLogo({super.key, required this.logo, required this.imagem, required this.cor, required this.escala, required this.cola, this.solto = false});

  @override
  Widget build(BuildContext context) => Semantics(
        image: true,
        label: 'Logo com ${medidaCm(logo.larguraCm)} por ${medidaCm(logo.alturaCm)} centímetros',
        child: RepaintBoundary(child: CustomPaint(size: Size.infinite, painter: _LogoPainter(retanguloDoLogo(logo), logo.face, imagem, cor, escala, cola, solto))),
      );
}

class _LogoPainter extends CustomPainter {
  final Rect ret; // cm
  final Face face;
  final ui.Image imagem;
  final CorCamiseta cor;
  final EscalaCamiseta escala;
  final Animation<double> cola;
  final bool solto;
  _LogoPainter(this.ret, this.face, this.imagem, this.cor, this.escala, this.cola, this.solto) : super(repaint: cola);

  @override
  bool shouldRepaint(_LogoPainter o) =>
      o.ret != ret || o.face != face || o.imagem != imagem || o.cor.id != cor.id || o.solto != solto || o.escala.pxPorCm != escala.pxPorCm || o.escala.origem != escala.origem;

  @override
  void paint(Canvas canvas, Size size) {
    final v = solto ? 0.0 : Curves.easeOutCubic.transform(cola.value);
    final fonte = Rect.fromLTWH(0, 0, imagem.width.toDouble(), imagem.height.toDouble());
    final tudo = ret.inflate(3);
    void estampa(Paint p) => canvas.drawImageRect(imagem, fonte, ret, p..filterQuality = FilterQuality.medium);

    canvas.save();
    canvas.translate(escala.origem.dx, escala.origem.dy);
    canvas.scale(escala.pxPorCm);

    if (!solto && v < 1) {
      // chega um pouco maior e assenta no tamanho real
      final e = 1 + .05 * (1 - v);
      canvas.translate(ret.center.dx, ret.center.dy);
      canvas.scale(e);
      canvas.translate(-ret.center.dx, -ret.center.dy);
    }
    if (v < 1) {
      // descolado: faz sombra na malha
      canvas.saveLayer(tudo, Paint()..imageFilter = ui.ImageFilter.blur(sigmaX: .5, sigmaY: .5, tileMode: TileMode.decal));
      canvas.translate(.35, .6);
      estampa(Paint()..colorFilter = ColorFilter.mode(Colors.black.withValues(alpha: .5 * (1 - v)), BlendMode.srcIn));
      canvas.restore();
    }

    canvas.saveLayer(tudo, Paint());
    if (cor.escura) {
      // branco do DTF: a silhueta do logo, um fio menor que a tinta, para não sobrar contorno branco
      const fio = .05;
      canvas.saveLayer(tudo, Paint()..imageFilter = ui.ImageFilter.erode(radiusX: fio, radiusY: fio));
      estampa(Paint()..colorFilter = ColorFilter.mode(Colors.white.withValues(alpha: .92), BlendMode.srcIn));
      canvas.restore();
    }
    estampa(Paint());
    pintarTexturaTecido(canvas, tudo, .08, modo: BlendMode.srcATop);
    pintarLuzNaEstampa(canvas, face, tudo);
    if (!solto && v > 0 && v < 1) {
      // reflexo do filme passando enquanto cola
      final w = ret.width + ret.height, x = ret.left - ret.height * .5 + w * 1.2 * v;
      canvas.drawRect(
        tudo,
        Paint()
          ..blendMode = BlendMode.srcATop
          ..shader = ui.Gradient.linear(
            Offset(x - w * .18, ret.top),
            Offset(x + w * .06, ret.top + w * .12),
            [Colors.white.withValues(alpha: 0), Colors.white.withValues(alpha: .42 * (1 - v)), Colors.white.withValues(alpha: 0)],
            const [0, .5, 1],
          ),
      );
    }
    canvas.restore();
    canvas.restore();
  }
}

/// Caixa que move e redimensiona o logo dentro da área de impressão. Sem rotação nem espelhamento.
class EditorLogo extends StatelessWidget {
  final LogoMockup logo;
  final EscalaCamiseta escala;
  final ValueChanged<LogoMockup> onMudou;
  final ValueChanged<bool> onGesto; // true = começou, false = soltou
  const EditorLogo({super.key, required this.logo, required this.escala, required this.onMudou, required this.onGesto});

  static const _toque = 48.0;
  static const _ima = .35; // cm: a esta distância do centro o logo encaixa

  void _mudou(Rect px, {required bool movendo}) {
    final r = escala.retParaCm(px);
    var l = logo.copy()
      ..xCm = r.left
      ..yCm = r.top
      ..larguraCm = r.width
      ..alturaCm = r.height;
    final centro = AreaImpressao.de(l.face).centroX;
    if (movendo && (r.center.dx - centro).abs() < _ima) l.xCm = centro - r.width / 2;
    onMudou(prenderNaArea(l));
  }

  @override
  Widget build(BuildContext context) {
    final area = areaImpressaoCm(logo.face);
    final mq = MediaQuery.of(context);
    // O arraste do logo precisa vencer a rolagem da página: reage com menos movimento que ela.
    return MediaQuery(
      data: mq.copyWith(gestureSettings: const DeviceGestureSettings(touchSlop: 4)),
      child: Stack(clipBehavior: Clip.none, children: [
        TransformableBox(
          key: ValueKey(logo.face),
          rect: escala.retParaPx(retanguloDoLogo(logo)),
          clampingRect: escala.retParaPx(area),
          constraints: BoxConstraints(minWidth: kLogoMinCm * escala.pxPorCm),
          resizeModeResolver: _proporcional,
          allowFlippingWhileResizing: false,
          allowContentFlipping: false,
          // alças para fora: num logo pequeno, por dentro elas cobririam a parte que se arrasta
          handleAlignment: HandleAlignment.outside,
          handleTapSize: _toque,
          enabledHandles: const {...HandlePosition.corners},
          visibleHandles: const {...HandlePosition.corners},
          cornerHandleBuilder: (c, h) => _Alca(h),
          onDragStart: (_) => onGesto(true),
          onDragUpdate: (r, _) => _mudou(r.rect, movendo: true),
          onDragEnd: (_) => onGesto(false),
          onDragCancel: () => onGesto(false),
          onResizeStart: (_, _) => onGesto(true),
          onResizeUpdate: (r, _) => _mudou(r.rect, movendo: false),
          onResizeEnd: (_, _) => onGesto(false),
          onResizeCancel: (_) => onGesto(false),
          contentBuilder: (c, r, f) => const MouseRegion(
            cursor: SystemMouseCursors.move,
            child: DecoratedBox(
              decoration: BoxDecoration(border: Border.fromBorderSide(BorderSide(color: Tema.fundo, width: 3, strokeAlign: BorderSide.strokeAlignOutside))),
              child: DecoratedBox(
                decoration: BoxDecoration(border: Border.fromBorderSide(BorderSide(color: Tema.destaque, width: 1.5, strokeAlign: BorderSide.strokeAlignOutside))),
              ),
            ),
          ),
        ),
      ]),
    );
  }

  static ResizeMode _proporcional() => ResizeMode.scale;
}

/// Menor largura que o editor aceita.
const kLogoMinCm = 2.0;

class _Alca extends StatelessWidget {
  final HandlePosition canto;
  const _Alca(this.canto);
  @override
  Widget build(BuildContext context) {
    final dx = canto.influencesLeft ? 1.0 : -1.0, dy = canto.influencesTop ? 1.0 : -1.0;
    return MouseRegion(
      cursor: dx == dy ? SystemMouseCursors.resizeUpLeftDownRight : SystemMouseCursors.resizeUpRightDownLeft,
      child: Align(
        alignment: Alignment(dx, dy),
        child: Transform.translate(
          offset: Offset(dx * 3, dy * 3),
          child: Container(
            width: 14,
            height: 14,
            decoration: BoxDecoration(color: Tema.destaque, border: Border.all(color: Tema.fundo, width: 2)),
          ),
        ),
      ),
    );
  }
}
