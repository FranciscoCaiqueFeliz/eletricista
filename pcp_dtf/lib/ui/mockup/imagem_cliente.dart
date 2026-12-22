// A imagem que o cliente recebe: frente e costas, só camiseta e logo. Sem régua, filme, preço nem custo.
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';

import '../../core/mockup.dart';
import 'camiseta.dart';
import 'palco.dart';

const _kLarguraJpg = 1800.0;

class ImagemCliente extends StatelessWidget {
  final Mockup mockup;
  final ui.Image? Function(LogoMockup?) imagemDe;

  /// Marca o que vira JPG em [fotografar].
  final GlobalKey chave;
  const ImagemCliente({super.key, required this.chave, required this.mockup, required this.imagemDe});

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (c, k) {
        final mq = MediaQuery.of(context);
        return AspectRatio(
          aspectRatio: kQuadroCamiseta.width * 2 / kQuadroCamiseta.height,
          child: RepaintBoundary(
            key: chave,
            // a malha é desenhada já na resolução do JPG
            child: MediaQuery(
              data: mq.copyWith(devicePixelRatio: math.max(mq.devicePixelRatio, _kLarguraJpg / k.maxWidth)),
              child: FundoEstudio(
                raio: 0, // JPG não tem transparência: canto redondo sairia branco
                child: Row(children: [
                  for (final f in Face.values)
                    Expanded(child: PalcoCamiseta(cor: corCamiseta(mockup.corId), face: f, logo: mockup.logoDe(f), imagem: imagemDe(mockup.logoDe(f)), limpo: true)),
                ]),
              ),
            ),
          ),
        );
      });
}

Future<Uint8List> fotografar(GlobalKey chave) async {
  final b = chave.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final im = await b.toImage(pixelRatio: _kLarguraJpg / b.size.width);
  final (w, h) = (im.width, im.height);
  final d = await im.toByteData(format: ui.ImageByteFormat.rawRgba);
  im.dispose();
  return compute(_jpg, (d!.buffer.asUint8List(d.offsetInBytes, d.lengthInBytes), w, h));
}

Uint8List _jpg((Uint8List, int, int) t) {
  final (b, w, h) = t;
  return img.encodeJpg(img.Image.fromBytes(width: w, height: h, bytes: b.buffer, bytesOffset: b.offsetInBytes, numChannels: 4), quality: 90);
}
