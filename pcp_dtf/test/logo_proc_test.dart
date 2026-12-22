import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:pcp_dtf/core/logo_proc.dart';

const jpgCinza = '/9j/4AAQSkZJRgABAQAAAQABAAD/2wBDAA0JCgsKCA0LCgsODg0PEyAVExISEyccHhcgLikxMC4pLSwzOko+MzZGNywtQFdBRkxOUlNSMj5aYVpQYEpRUk//wAALCAAwADABAREA/8QAFgABAQEAAAAAAAAAAAAAAAAAAAcG/8QAKBAAAQECDgMAAAAAAAAAAAAAABIGFAEHERMWFyQyQ0ViZYOhpMPi/9oACAEBAAA/AKcAAAZhs2uoq52B7el402lKdMMt7ozFbmw+X8CtzYfL+DTsY11KnywOjqjGnFKVpgku9mnBMY58m5/WTAFPiYzng9hTgTGOfJuf1kwBT4mM54PYU4GYbNkaVOdvdHVeDOKUnVBJd7MxVHv3ifYqj37xPs07GMjRV8t729IwZtKVaoZb3RpwAAD/2Q==';

void main() {
  final branco = img.ColorRgb8(255, 255, 255);
  const n = 400, c = 200, raio = 150, furo = 60;

  /// Disco com furo branco no meio, sobre branco.
  img.Image disco(img.Color cor) {
    final im = img.Image(width: n, height: n)..clear(branco);
    img.fillCircle(im, x: c, y: c, radius: raio, color: cor, antialias: true);
    return img.fillCircle(im, x: c, y: c, radius: furo, color: branco, antialias: true);
  }

  /// Como chega do WhatsApp: comprimida duas vezes.
  Uint8List jpgRuim(img.Image im) => img.encodeJpg(img.decodeJpg(img.encodeJpg(im, quality: 70))!, quality: 55);

  double dist(int x, int y) => sqrt(pow(x - c, 2) + pow(y - c, 2));
  int a(img.Image im, int x, int y) => im.getPixel(x, y).a.toInt();
  LogoTratado tratar(Uint8List b, {List<({double x, double y})> toques = const [], bool fundo = true, double tol = 12, int borda = 1, int? maxPx, bool recortar = false}) =>
      tratarBytes((bytes: b, fundoRemovido: fundo, tolerancia: tol, limpezaBordaPx: borda, toques: toques, maxPx: maxPx, recortar: recortar))!;

  for (final (nome, r, g, b) in [('preto', 10, 10, 10), ('vermelho', 200, 20, 40), ('azul', 20, 60, 170), ('amarelo', 250, 200, 10)]) {
    test('JPG de WhatsApp ($nome) perde o fundo sem halo sobre preto e mantém o branco interno', () {
      final im = img.decodePng(tratar(jpgRuim(disco(img.ColorRgb8(r, g, b)))).png)!;
      var piorFora = 0.0, piorBeira = 0.0;
      for (final p in im) {
        final d = dist(p.x, p.y), k = p.a / 255; // sobre preto, a cor vista é cor x alfa
        if (d > raio + 3) piorFora = max(piorFora, max(p.r, max(p.g, p.b)) * k);
        // na beira nenhum canal pode passar da cor do logo: seria branco sobrando
        if (d > raio - 5 && d <= raio + 3) piorBeira = max(piorBeira, max(p.r * k - r, max(p.g * k - g, p.b * k - b)).toDouble());
        if (d < furo - 4) expect(p.a, 255, reason: 'branco interno em ${p.x},${p.y}');
        if (d < furo - 8) expect(min(p.r, min(p.g, p.b)), greaterThan(215));
        if (d > furo + 4 && d < raio - 5) expect(p.a, 255, reason: 'miolo furado em ${p.x},${p.y}');
      }
      expect(piorFora, 0, reason: 'chuvisco');
      expect(piorBeira, lessThan(75), reason: 'halo');
    });
  }

  test('fundo cinza claro, desenho branco com contorno que encosta na borda da imagem', () {
    // anel branco contornado de azul, cortado rente: o contorno toca os quatro lados; dentro, um quadro fechado com fundo cinza
    final cinza = img.ColorRgb8(247, 247, 247), azul = img.ColorRgb8(38, 124, 188);
    final im = img.Image(width: 400, height: 400)..clear(cinza);
    img.fillCircle(im, x: c, y: c, radius: 200, color: azul, antialias: true);
    img.fillCircle(im, x: c, y: c, radius: 194, color: branco, antialias: true);
    img.fillCircle(im, x: c, y: c, radius: 120, color: azul, antialias: true);
    img.fillCircle(im, x: c, y: c, radius: 114, color: cinza, antialias: true);
    final fechado = img.decodePng(tratar(jpgRuim(im)).png)!;
    // canal aberto pela esquerda: agora o fundo de dentro liga à borda
    img.fillRect(im, x1: 0, y1: 185, x2: 100, y2: 215, color: azul);
    img.fillRect(im, x1: 0, y1: 191, x2: 100, y2: 209, color: cinza);
    final aberto = img.decodePng(tratar(jpgRuim(im)).png)!;
    for (final s in [fechado, aberto]) {
      expect([a(s, 3, 3), a(s, 396, 3), a(s, 3, 396), a(s, 396, 396)], everyElement(0));
      // o branco do desenho não vaza onde o contorno toca a borda
      for (final p in s) {
        final d = dist(p.x, p.y);
        if (d > 126 && d < 188 && (p.x > 200 || (p.y - 200).abs() > 25)) expect(p.a, 255, reason: '${p.x},${p.y}');
        if (d > 203) expect(p.a, 0, reason: 'sobra em ${p.x},${p.y}');
      }
    }
    expect((a(fechado, c, c), a(aberto, c, c)), (255, 0)); // cercado fica; ligado à borda sai
  });

  group('tocar para apagar', () {
    // disco azul com um quadro cercado cinza (247) e, ao lado, branco (255) separado só por um contorno de 3 px
    final azul = img.ColorRgb8(38, 124, 188), cinza = img.ColorRgb8(247, 247, 247);
    img.Image desenho() {
      final im = img.Image(width: n, height: n)..clear(cinza);
      img.fillCircle(im, x: c, y: c, radius: raio, color: azul, antialias: true);
      img.fillRect(im, x1: 130, y1: 150, x2: 270, y2: 250, color: branco);
      img.fillRect(im, x1: 197, y1: 150, x2: 199, y2: 250, color: azul);
      img.fillRect(im, x1: 130, y1: 150, x2: 196, y2: 250, color: cinza); // esquerda = fundo cercado
      img.fillRect(im, x1: 180, y1: 290, x2: 220, y2: 320, color: cinza); // outro pedaço cercado
      return im;
    }

    const esq = (x: 160 / n, y: 200 / n), baixo = (x: 200 / n, y: 305 / n);
    for (final (nome, arq) in [('PNG', img.encodePng(desenho())), ('JPG ruim', jpgRuim(desenho()))]) {
      test('$nome: sai só o pedaço tocado, sem halo e sem vazar para o branco', () {
        final sem = img.decodePng(tratar(arq).png)!, s = img.decodePng(tratar(arq, toques: [esq]).png)!;
        expect((a(sem, 160, 200), a(sem, 235, 200), a(sem, 200, 305)), (255, 255, 255));
        var halo = 0.0;
        for (var y = 0; y < n; y++) {
          for (var x = 0; x < n; x++) {
            final p = s.getPixel(x, y), k = p.a / 255;
            if (x > 135 && x < 191 && y > 155 && y < 245) expect(p.a, 0, reason: '$x,$y');
            if (x > 203 && x < 268 && y > 153 && y < 247) {
              expect(p.a, 255, reason: 'vazou em $x,$y');
              expect(p.r, greaterThan(225));
            }
            if (x > 135 && x < 197 && y > 155 && y < 245) halo = max(halo, p.r * k - 38);
            // longe do toque nada muda
            if (y > 262 || x < 120 || x > 280) expect((p.r, p.a), (sem.getPixel(x, y).r, sem.getPixel(x, y).a));
          }
        }
        expect(halo, lessThan(75));
        expect(a(s, 198, 200), greaterThan(200)); // o contorno fino continua
      });
    }

    test('ordem, desfazer, toque no transparente e manter fundo', () {
      final png = img.encodePng(desenho());
      final um = tratar(png, toques: [esq]).png, dois = img.decodePng(tratar(png, toques: [esq, baixo]).png)!;
      expect((a(dois, 160, 200), a(dois, 200, 305), a(dois, 235, 200)), (0, 0, 255));
      expect(tratar(png, toques: [esq, (x: 0, y: 0), esq, (x: 1, y: 1)]).png, um); // já transparente: nada
      expect(tratar(png, toques: [esq], fundo: false).png, png);
      final im = desenho(), antes = im.toUint8List().toList();
      apagarToques(im, [esq]);
      expect(im.toUint8List(), antes);
    });

    test('pega na cor tocada, não atravessa o transparente e respeita a tolerância', () {
      final im = img.Image(width: 90, height: 30, numChannels: 4);
      img.fillRect(im, x1: 5, y1: 5, x2: 30, y2: 25, color: img.ColorRgba8(200, 200, 200, 255));
      img.fillRect(im, x1: 50, y1: 5, x2: 80, y2: 25, color: img.ColorRgba8(200, 200, 200, 255));
      img.fillRect(im, x1: 20, y1: 5, x2: 30, y2: 25, color: img.ColorRgba8(150, 150, 150, 255));
      const t = [(x: 10 / 90, y: .5)];
      final s = apagarToques(im, t, tolerancia: 10);
      expect((a(s, 10, 15), a(s, 28, 15), a(s, 60, 15)), (0, 255, 255));
      expect(a(apagarToques(im, t, tolerancia: 30), 28, 15), 0);
    });
  });

  test('tolerância: fundo acinzentado só sai com ela maior', () {
    final im = img.Image(width: 60, height: 60)..clear(img.ColorRgb8(200, 200, 200));
    img.fillRect(im, x1: 20, y1: 20, x2: 40, y2: 40, color: img.ColorRgb8(0, 0, 0));
    expect(a(removerFundo(im), 0, 0), 255);
    final s = removerFundo(im, tolerancia: 30);
    expect((a(s, 0, 0), a(s, 30, 30)), (0, 255));
    expect(im.getPixel(0, 0).r, 200); // não mexe na imagem recebida
  });

  group('logo com contorno branco', () {
    // PNG já recortado: disco azul com contorno branco de 2 px, resto transparente
    img.Image contorno() {
      final im = img.Image(width: 100, height: 100, numChannels: 4);
      for (final p in im) {
        final d = sqrt(pow(p.x - 50, 2) + pow(p.y - 50, 2));
        if (d <= 42) p.setRgba(255, 255, 255, 255);
        if (d <= 40) p.setRgba(20, 60, 170, 255);
      }
      return im;
    }

    test('remover fundo não come o contorno do PNG recortado', () {
      expect(removerFundo(contorno(), tolerancia: 40).toUint8List(), contorno().toUint8List());
    });

    test('limpar borda come o contorno; com 0 ele fica intacto', () {
      final png = img.encodePng(contorno());
      final com = tratar(png, borda: 3), sem = tratar(png, borda: 0);
      expect(com.bordaClara && sem.bordaClara, isTrue); // a tela avisa
      expect(a(img.decodePng(com.png)!, 92, 50), 0);
      expect(a(img.decodePng(com.png)!, 88, 50), 255); // o azul não sai
      expect(img.decodePng(sem.png)!.toUint8List(), contorno().toUint8List());
    });

    test('manter fundo não mexe em nada', () {
      final png = img.encodePng(contorno());
      expect(tratar(png, fundo: false, borda: 3, tol: 40).png, png);
      final jpg = img.encodeJpg(disco(img.ColorRgb8(200, 20, 40)));
      final j = img.decodePng(tratar(jpg, fundo: false, borda: 3).png)!;
      expect(j.convert(numChannels: 3).toUint8List(), img.decodeJpg(jpg)!.toUint8List());
    });

    test('temBordaClara', () {
      expect(temBordaClara(contorno()), isTrue);
      expect(temBordaClara(removerFundo(disco(img.ColorRgb8(200, 20, 40)))), isFalse);
      expect(temBordaClara(disco(img.ColorRgb8(0, 0, 0))), isFalse); // sem transparência
    });
  });

  test('área da tinta: ignora chuvisco e transparência residual, não corta traço fino', () {
    final im = img.Image(width: 100, height: 60, numChannels: 4);
    expect(areaDaTinta(im), isNull);
    im.getPixel(2, 2).setRgba(0, 0, 0, 255); // ponto solto
    expect(areaDaTinta(im), (x: 1, y: 1, largura: 3, altura: 3)); // só ele: é o que tem
    img.fillRect(im, x1: 0, y1: 50, x2: 99, y2: 59, color: img.ColorRgba8(0, 0, 0, 20)); // quase transparente
    img.fillRect(im, x1: 30, y1: 20, x2: 59, y2: 20, color: img.ColorRgba8(0, 0, 0, 255), alphaBlend: false); // traço de 1 px
    img.fillRect(im, x1: 40, y1: 20, x2: 49, y2: 39, color: img.ColorRgba8(0, 0, 0, 255), alphaBlend: false);
    final r = areaDaTinta(im)!;
    expect((r.x <= 30, r.x + r.largura >= 60, r.y, r.y + r.altura), (true, true, 19, 41));

    // PNG que já vem com margem transparente: recorta sem mudar a tinta; com "manter fundo" não recorta
    final png = img.Image(width: 200, height: 100, numChannels: 4);
    img.fillRect(png, x1: 50, y1: 30, x2: 149, y2: 69, color: img.ColorRgba8(255, 255, 255, 255));
    final arq = img.encodePng(png), t = tratar(arq, borda: 0, recortar: true), s = img.decodePng(t.png)!;
    expect((t.largura, t.altura, t.recorte), (102, 42, (x: 49 / 200, y: 29 / 100, largura: 102 / 200, altura: 42 / 100)));
    expect((s.width, a(s, 1, 1), a(s, 0, 0)), (102, 255, 0));
    final m = tratar(arq, fundo: false, recortar: true);
    expect((m.png, m.recorte), (arq, (x: 0.0, y: 0.0, largura: 1.0, altura: 1.0)));
  });

  test('formatos: cinza, cinza com alfa, paleta e 16 bits', () {
    final base = disco(img.ColorRgb8(0, 0, 0));
    final casos = {
      'cinza': base.convert(numChannels: 1),
      'paleta': img.quantize(base, numberOfColors: 8),
      '16 bits': base.convert(format: img.Format.uint16, numChannels: 4),
    };
    casos.forEach((nome, im) {
      final t = tratar(img.encodePng(im)), s = img.decodePng(t.png)!;
      expect((a(s, 2, 2), a(s, c, c), a(s, c + 100, c)), (0, 255, 255), reason: nome);
      expect(s.getPixel(c, c).b, greaterThan(230), reason: nome);
      expect(s.getPixel(c + 100, c).g, lessThan(25), reason: nome);
    });
    final ca = img.Image(width: 20, height: 20, numChannels: 2);
    for (final p in ca) {
      if (p.x > 5 && p.x < 15 && p.y > 5 && p.y < 15) p.setRgba(90, 90, 90, 255);
    }
    final s = img.decodePng(tratar(img.encodePng(ca)).png)!;
    expect((a(s, 0, 0), a(s, 10, 10), s.getPixel(10, 10).b), (0, 255, 90));
    // JPG de um canal só (o encodeJpg do pacote não grava certo): 48 x 48 com um quadrado preto no meio
    final jc = img.decodePng(tratar(base64Decode(jpgCinza)).png)!;
    expect((a(jc, 1, 1), a(jc, 24, 24)), (0, 255));
    expect(jc.getPixel(24, 24).g, lessThan(25));
    expect(abrirLogo(Uint8List.fromList([1, 2, 3])), isNull);
    expect(abrirLogo(Uint8List.fromList([0xff, 0xd8, 0xff, 0, 1])), isNull);
  });

  test('rotação EXIF: a foto deitada fica em pé', () {
    // 60 x 40 com o canto superior esquerdo vermelho; orientação 6 = girar 90° à direita
    final im = img.Image(width: 60, height: 40)..clear(img.ColorRgb8(0, 0, 0));
    img.fillRect(im, x1: 0, y1: 0, x2: 15, y2: 15, color: img.ColorRgb8(255, 0, 0));
    im.exif.imageIfd.orientation = 6;
    final b = img.encodeJpg(im);
    for (final fundo in [true, false]) {
      final t = tratar(b, fundo: fundo), s = img.decodePng(t.png)!;
      expect((t.largura, t.altura, s.width, s.height), (40, 60, 40, 60));
      expect(s.getPixel(35, 5).r, greaterThan(200)); // foi para a direita
      expect(s.getPixel(5, 5).r, lessThan(60));
      expect(s.exif.imageIfd.orientation ?? 1, 1);
    }
  });

  test('reduzir: proporção, cor e transparência', () {
    final im = img.Image(width: 300, height: 100, numChannels: 4);
    img.fillRect(im, x1: 0, y1: 0, x2: 149, y2: 99, color: img.ColorRgba8(200, 20, 40, 255));
    final s = reduzirSeMaior(im, 70);
    expect((s.width, s.height), (70, 23));
    for (final p in s) {
      if (p.a > 0) expect((p.r, p.g, p.b), (200, 20, 40)); // sem escurecer na beira
    }
    expect(identical(reduzirSeMaior(im, 300), im), isTrue);
    expect(miniatura(im, 30).width, 30);
    expect(tratar(img.encodePng(im), maxPx: 150).largura, 150);
  });
}
