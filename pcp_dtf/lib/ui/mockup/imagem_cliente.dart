// A imagem que o cliente recebe: os lados com logo e, no rodapé, a marca e o aviso de prévia. Sem régua, filme, preço nem custo.
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';

import '../../brand.dart';
import '../../core/mockup.dart';
import '../theme.dart';
import 'camiseta.dart';
import 'palco.dart';

// O tamanho é sempre o mesmo, seja qual for a tela: a prévia só reduz o que já está pronto.
// A trama da malha tem 64/3 pontos por cm. Um pixel do JPG por ponto (ou por dois pontos) evita listras.
const _kDensidade = 2.0;
const _kMargem = 6.0; // a do PalcoCamiseta
const _kRodape = 84.0;

/// Os lados que levam logo (a frente, enquanto não há nenhum).
List<Face> _faces(Mockup m) => m.logos.isEmpty ? const [Face.frente] : [for (final f in Face.values) if (m.logoDe(f) != null) f];

class ImagemCliente extends StatelessWidget {
  final Mockup mockup;
  final ui.Image? Function(LogoMockup?) imagemDe;

  /// Marca o que vira JPG em [fotografar]. O fundo não entra aqui: quem mostra põe [FundoEstudio] atrás.
  final GlobalKey chave;
  const ImagemCliente({super.key, required this.chave, required this.mockup, required this.imagemDe});

  /// Largura sobre altura da imagem pronta.
  static double proporcao(Mockup m) {
    final t = _tamanho(_faces(m).length);
    return t.width / t.height;
  }

  static Size _tamanho(int lados) {
    final pxPorCm = (lados == 1 ? 64 / 3 : 32 / 3) / _kDensidade;
    return Size((kQuadroCamiseta.width * pxPorCm + _kMargem * 2) * lados, kQuadroCamiseta.height * pxPorCm + _kMargem * 2 + _kRodape);
  }

  @override
  Widget build(BuildContext context) {
    final faces = _faces(mockup);
    return FittedBox(
      child: RepaintBoundary(
        key: chave,
        child: MediaQuery(
          data: MediaQuery.of(context).copyWith(devicePixelRatio: _kDensidade, textScaler: TextScaler.noScaling),
          child: SizedBox.fromSize(
            size: _tamanho(faces.length),
            child: Column(children: [
              Expanded(
                child: Row(children: [
                  for (final f in faces)
                    Expanded(
                      child: PalcoCamiseta(key: ValueKey(f), cor: corCamiseta(mockup.corId), face: f, logo: mockup.logoDe(f), imagem: imagemDe(mockup.logoDe(f)), limpo: true),
                    ),
                ]),
              ),
              const SizedBox(height: _kRodape, child: _Rodape()),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Marca e aviso, num tamanho que se lê na conversa do WhatsApp. Os textos ficam em lib/brand.dart.
class _Rodape extends StatelessWidget {
  const _Rodape();
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(32, 0, 32, 20),
        child: Row(children: [
          Expanded(
            child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(Brand.nome.toUpperCase(), style: Tema.titulo(38))),
          ),
          const SizedBox(width: 24),
          Text(Brand.avisoMockup, style: Tema.rotulo(29, cor: Tema.texto)),
        ]),
      );
}

Future<Uint8List> fotografar(GlobalKey chave) async {
  final b = chave.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final pecas = await b.toImage(pixelRatio: _kDensidade);
  final (w, h) = (pecas.width, pecas.height);
  final rec = ui.PictureRecorder(), area = Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble());
  Canvas(rec)
    ..drawRect(area, Paint()..shader = FundoEstudio.luz.createShader(area))
    ..drawImage(pecas, Offset.zero, Paint());
  final p = rec.endRecording();
  final im = await p.toImage(w, h);
  p.dispose();
  pecas.dispose();
  final d = await im.toByteData(format: ui.ImageByteFormat.rawRgba);
  im.dispose();
  return compute(_jpg, (d!.buffer.asUint8List(d.offsetInBytes, d.lengthInBytes), w, h));
}

Uint8List _jpg((Uint8List, int, int) t) {
  final (b, w, h) = t;
  return img.encodeJpg(img.Image.fromBytes(width: w, height: h, bytes: b.buffer, bytesOffset: b.offsetInBytes, numChannels: 4), quality: 90);
}
