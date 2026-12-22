// Tratamento do logo, só com o pacote image. Funções puras (não mudam a imagem recebida), prontas para compute().
// Trabalham direto nos bytes RGBA: getPixel em laço é lento demais numa imagem de 4000 px.
import 'dart:math';
import 'dart:typed_data';

import 'package:image/image.dart' as img;

const _transp = 8; // alfa até aqui conta como transparente

/// Claro e pouco saturado: o que sobra do papel branco em volta do logo.
bool _claro(Uint8List d, int i) {
  final r = d[i], g = d[i + 1], b = d[i + 2];
  final mn = r < g ? (r < b ? r : b) : (g < b ? g : b), mx = r > g ? (r > b ? r : b) : (g > b ? g : b);
  return mn >= 160 && mx - mn <= 40;
}

/// Bytes RGBA de 8 bits, sempre numa cópia (JPG sem alfa, paleta, cinza e 16 bits também).
Uint8List _rgba(img.Image im) {
  final n = im.width * im.height, simples = im.format == img.Format.uint8 && !im.hasPalette;
  if (simples && im.numChannels == 4) return Uint8List.fromList(im.toUint8List());
  final out = Uint8List(n * 4);
  if (simples && im.numChannels == 3) {
    final s = im.toUint8List();
    for (var i = 0, j = 0; j < n * 4; i += 3, j += 4) {
      out[j] = s[i];
      out[j + 1] = s[i + 1];
      out[j + 2] = s[i + 2];
      out[j + 3] = 255;
    }
    return out;
  }
  final cinza = im.numChannels < 3, alfa = im.hasAlpha;
  var j = 0;
  for (final p in im.frames.first) {
    final r = (p.rNormalized * 255).round();
    out[j] = r;
    out[j + 1] = cinza ? r : (p.gNormalized * 255).round();
    out[j + 2] = cinza ? r : (p.bNormalized * 255).round();
    out[j + 3] = !alfa ? 255 : (p.aNormalized * 255).round();
    j += 4;
  }
  return out;
}

Uint8List bytesRgba(img.Image im) => _rgba(im);

img.Image _imagem(Uint8List d, int w, int h, img.Image de) =>
    img.Image.fromBytes(width: w, height: h, bytes: d.buffer, bytesOffset: d.offsetInBytes, numChannels: 4, iccp: de.iccProfile);

/// Tira o branco ligado à borda ("balde de tinta"); o branco de dentro fica. [tolerancia] de 0 a 40 (%).
/// Também apaga o chuvisco do JPG e troca o serrilhado misturado com branco por transparência na cor do logo (sem halo).
/// Imagem que já vem recortada (borda transparente) volta igual: ali o branco é do logo.
img.Image removerFundo(img.Image im, {double tolerancia = 12}) {
  final w = im.width, h = im.height, n = w * h, d = _rgba(im);
  var transp = 0, total = 0;
  void borda(int p) {
    total++;
    if (d[p * 4 + 3] <= _transp) transp++;
  }

  for (var x = 0; x < w; x++) {
    borda(x);
    borda(n - w + x);
  }
  for (var y = 0; y < h; y++) {
    borda(y * w);
    borda(y * w + w - 1);
  }
  if (transp >= total * .25) return _imagem(d, w, h, im);

  final pilha = <int>[];
  for (var x = 0; x < w; x++) {
    pilha
      ..add(x)
      ..add(n - w + x);
  }
  for (var y = 0; y < h; y++) {
    pilha
      ..add(y * w)
      ..add(y * w + w - 1);
  }
  _apagarArea(d, w, h, pilha, (255, 255, 255), tolerancia, transparente: true);
  return _imagem(d, w, h, im);
}

/// Apaga o pedaço contíguo da cor de cada ponto tocado (fração 0 a 1 da imagem), com o mesmo cuidado de borda.
/// Para o fundo cercado pelo desenho. Toque em ponto já transparente não faz nada.
img.Image apagarToques(img.Image im, List<({double x, double y})> toques, {double tolerancia = 12}) {
  if (toques.isEmpty) return im;
  final w = im.width, h = im.height, d = _rgba(im);
  for (final t in toques) {
    final p = (t.y * h).floor().clamp(0, h - 1) * w + (t.x * w).floor().clamp(0, w - 1), i = p * 4;
    if (d[i + 3] > _transp) _apagarArea(d, w, h, [p], (d[i], d[i + 1], d[i + 2]), tolerancia);
  }
  return _imagem(d, w, h, im);
}

/// Balde de tinta a partir de [pilha], na cor [fundoRgb] com [tolerancia] (%), e acabamento da borda. Muda [d].
/// [transparente]: atravessa também o que já é transparente.
void _apagarArea(Uint8List d, int w, int h, List<int> pilha, (int, int, int) fundoRgb, double tolerancia, {bool transparente = false}) {
  final (fr, fg, fb) = fundoRgb;
  final n = w * h, lim = 255 - (255 * (1 - tolerancia.clamp(0, 40) / 100)).floor();
  final fora = Uint8List(n); // 1 = já era transparente, 2 = apagado agora
  if (!transparente) {
    for (var p = 0; p < n; p++) {
      if (d[p * 4 + 3] <= _transp) fora[p] = 1;
    }
  }
  bool fundo(int p) {
    final i = p * 4;
    return fora[p] == 0 && (d[i + 3] <= _transp || ((d[i] - fr).abs() <= lim && (d[i + 1] - fg).abs() <= lim && (d[i + 2] - fb).abs() <= lim));
  }

  // 1) balde por linhas: guarda só um ponto de partida por trecho
  var topo = h, base = -1;
  while (pilha.isNotEmpty) {
    final p = pilha.removeLast();
    if (!fundo(p)) continue;
    final ini = p - p % w, fim = ini + w;
    var a = p, b = p + 1;
    while (a > ini && fundo(a - 1)) {
      a--;
    }
    while (b < fim && fundo(b)) {
      b++;
    }
    fora.fillRange(a, b, 2);
    topo = min(topo, p ~/ w);
    base = max(base, p ~/ w);
    for (final dy in [-w, w]) {
      if (a + dy < 0 || a + dy >= n) continue;
      var dentro = false;
      for (var q = a + dy; q < b + dy; q++) {
        final f = fundo(q);
        if (f && !dentro) pilha.add(q);
        dentro = f;
      }
    }
  }

  // vizinhos (até r px) dentro da imagem
  Iterable<int> perto(int p, [int r = 1]) sync* {
    final x = p % w, y = p ~/ w;
    for (var v = max(0, y - r); v <= min(h - 1, y + r); v++) {
      for (var u = max(0, x - r); u <= min(w - 1, x + r); u++) {
        if (u != x || v != y) yield v * w + u;
      }
    }
  }

  bool encosta(int p) {
    final x = p % w, e = x > 0, dir = x < w - 1;
    if ((e && fora[p - 1] == 2) || (dir && fora[p + 1] == 2)) return true;
    if (p >= w && (fora[p - w] == 2 || (e && fora[p - w - 1] == 2) || (dir && fora[p - w + 1] == 2))) return true;
    return p < n - w && (fora[p + w] == 2 || (e && fora[p + w - 1] == 2) || (dir && fora[p + w + 1] == 2));
  }

  // 2) chuvisco do JPG: ilhas pequenas e claras (ou quase transparentes) soltas no meio do fundo
  bool quaseFundo(int p) {
    final i = p * 4, r = fr - d[i], g = fg - d[i + 1], b = fb - d[i + 2];
    final mx = max(r, max(g, b)), mn = min(r, min(g, b));
    return d[i + 3] < 128 || (mx <= 127 && mn >= -127 && mx - mn <= 90); // o JPG tinge o fundo perto de cor forte
  }

  // fundo tingido: o JPG espalha a cor forte por até 8 px (um bloco) em volta dela, e a tolerância não pega
  bool tingido(int p) {
    final i = p * 4, r = d[i], g = d[i + 1], b = d[i + 2];
    final dr = fr - r, dg = fg - g, db = fb - b;
    if (max(dr.abs(), max(dg.abs(), db.abs())) > 95 || (299 * dr + 587 * dg + 114 * db).abs() > 30000) return false;
    var iguais = 0;
    for (final q in perto(p, 3)) {
      final j = q * 4;
      if (fora[q] == 0 && (d[j] - r).abs() + (d[j + 1] - g).abs() + (d[j + 2] - b).abs() <= 24 && ++iguais > 13) return false; // área clara do logo
    }
    for (final q in perto(p, 6)) {
      final j = q * 4;
      if (d[j + 3] > _transp && max((fr - d[j]).abs(), max((fg - d[j + 1]).abs(), (fb - d[j + 2]).abs())) > 135) return true;
    }
    return false;
  }

  var beira = <int>[
    for (var p = max(0, topo - 1) * w; p < min(h, base + 2) * w; p++)
      if (fora[p] == 0 && encosta(p)) p
  ];
  for (var k = 0; k < 8; k++) {
    final sai = beira.where(tingido).toList();
    if (sai.isEmpty) break;
    final prox = {...beira}..removeAll(sai);
    for (final p in sai) {
      fora[p] = 2;
    }
    for (final p in sai) {
      for (final q in perto(p)) {
        if (fora[q] == 0) prox.add(q);
      }
    }
    beira = prox.toList();
  }
  void tirarIlhas(List<int> ps) {
    for (final p in ps) {
      if (fora[p] != 0 || !quaseFundo(p)) continue;
      final ilha = <int>[p];
      var solta = true;
      for (var k = 0; solta && k < ilha.length; k++) {
        for (final q in perto(ilha[k])) {
          if (fora[q] != 0 || ilha.contains(q)) continue;
          if (ilha.length >= 24 || !quaseFundo(q)) {
            solta = false;
            break;
          }
          ilha.add(q);
        }
      }
      if (solta) {
        for (final q in ilha) {
          fora[q] = 2;
        }
      }
    }
  }

  tirarIlhas(beira);

  // 3) serrilhado: os 2 px junto ao fundo que são mistura do fundo com a cor do logo ao lado
  final faixa = <int>[
    for (final p in beira)
      if (fora[p] == 0) p
  ];
  final naFaixa = {...faixa}, primeira = {...faixa};
  for (final p in faixa.toList()) {
    for (final q in perto(p)) {
      if (fora[q] == 0 && naFaixa.add(q)) faixa.add(q);
    }
  }
  int forcaDe(int p) {
    final i = p * 4, r = fr - d[i], g = fg - d[i + 1], b = fb - d[i + 2];
    return r * r + g * g + b * b;
  }

  final trocas = <(int, int, int)>[]; // (pixel, pixel com a cor cheia, alfa); lê tudo antes de gravar
  for (final p in faixa) {
    final i = p * 4, r = fr - d[i], g = fg - d[i + 1], b = fb - d[i + 2];
    // mais fraco que o de fora = já é o outro lado de um contorno fino
    if (!primeira.contains(p) && perto(p).any((q) => primeira.contains(q) && forcaDe(q) > forcaDe(p) * 3 + 900)) continue;
    var melhor = -1, forca = 60 * 60, iguais = 0;
    var alfa = 1.0;
    var forte = false; // tem cor cheia por perto
    final palido = r.abs() <= 95 && g.abs() <= 95 && b.abs() <= 95;
    for (final q in perto(p, 3)) {
      if (fora[q] != 0) continue;
      final j = q * 4, r2 = fr - d[j], g2 = fg - d[j + 1], b2 = fb - d[j + 2];
      if ((r2 - r).abs() + (g2 - g).abs() + (b2 - b).abs() <= 24) iguais++;
      final f = r2 * r2 + g2 * g2 + b2 * b2;
      if (f > 120 * 120) forte = true;
      if (f <= forca) continue;
      final t = (r * r2 + g * g2 + b * b2) / f;
      final er = r - t * r2, eg = g - t * g2, eb = b - t * b2;
      if (er * er + eg * eg + eb * eb > 55 * 55) continue; // outra cor, não é mistura desta com o fundo
      melhor = q;
      forca = f;
      alfa = t;
    }
    // muitos vizinhos iguais = área chapada de cor clara do próprio logo
    if (iguais > 13) continue;
    if (melhor < 0 && palido && forte) {
      trocas.add((p, p, 0)); // fundo tingido pelo JPG com outra cor
      continue;
    }
    if (melhor < 0 || alfa >= .92) continue;
    trocas.add((p, melhor, alfa < .12 ? 0 : (alfa * 255).round()));
  }
  final cores = [for (final t in trocas) (d[t.$2 * 4], d[t.$2 * 4 + 1], d[t.$2 * 4 + 2])];
  for (var k = 0; k < trocas.length; k++) {
    final i = trocas[k].$1 * 4;
    d[i] = cores[k].$1;
    d[i + 1] = cores[k].$2;
    d[i + 2] = cores[k].$3;
    d[i + 3] = min(d[i + 3], trocas[k].$3);
    if (trocas[k].$3 == 0) fora[trocas[k].$1] = 2;
  }
  tirarIlhas(faixa); // o que ficou solto depois de limpar a beira
  for (var p = 0; p < n; p++) {
    if (fora[p] == 2) d.fillRange(p * 4, p * 4 + 4, 0);
  }
}

/// Chama [f] para cada pixel visível que encosta (8 vizinhos) em um com alfa até [lim].
void _naBorda(Uint8List d, int w, int h, int lim, void Function(int i) f) {
  final l = w * 4;
  for (var y = 0, i = 0; y < h; y++) {
    for (var x = 0; x < w; x++, i += 4) {
      if (d[i + 3] <= lim) continue;
      final e = x > 0, r = x < w - 1;
      bool t(int j) => d[j + 3] <= lim;
      if ((e && t(i - 4)) ||
          (r && t(i + 4)) ||
          (y > 0 && (t(i - l) || (e && t(i - l - 4)) || (r && t(i - l + 4)))) ||
          (y < h - 1 && (t(i + l) || (e && t(i + l - 4)) || (r && t(i + l + 4))))) {
        f(i);
      }
    }
  }
}

/// Apaga pixels claros e pouco saturados junto ao transparente, até [px] pixels para dentro (0 a 3; 0 = desligado).
/// Não sabe separar resto de papel de contorno branco de verdade: veja [temBordaClara].
img.Image limparBorda(img.Image im, int px) {
  if (px <= 0) return im;
  final w = im.width, h = im.height, d = _rgba(im);
  for (var k = 0; k < min(px, 3); k++) {
    final sai = <int>[];
    _naBorda(d, w, h, _transp, (i) {
      if (_claro(d, i)) sai.add(i);
    });
    if (sai.isEmpty) break;
    for (final i in sai) {
      d.fillRange(i, i + 4, 0);
    }
  }
  return _imagem(d, w, h, im);
}

/// O logo tem contorno claro junto ao transparente (10% da borda ou mais)? Limpar a borda pode apagá-lo.
bool temBordaClara(img.Image im) {
  if (!im.hasAlpha) return false;
  final d = _rgba(im);
  var tot = 0, claros = 0;
  _naBorda(d, im.width, im.height, 127, (i) {
    tot++;
    if (_claro(d, i)) claros++;
  });
  return tot > 0 && claros >= tot * .1;
}

/// Reduz mantendo a proporção se o lado maior passar de [maxPx]. Média por área, com o alfa pesando na cor
/// (o copyResize mistura o preto dos pixels transparentes e escurece a borda).
img.Image reduzirSeMaior(img.Image im, int maxPx) {
  final w = im.width, h = im.height, maior = max(w, h);
  if (maior <= maxPx) return im;
  final nw = max(1, (w * maxPx / maior).round()), nh = max(1, (h * maxPx / maior).round());
  final s = _rgba(im), out = Uint8List(nw * nh * 4), ex = w / nw, ey = h / nh;
  final x0 = Int32List(nw), x1 = Int32List(nw);
  for (var x = 0; x < nw; x++) {
    x0[x] = (x * ex).floor();
    x1[x] = min(w, ((x + 1) * ex - 1e-9).ceil());
  }
  for (var y = 0, o = 0; y < nh; y++) {
    final ya = y * ey, yb = (y + 1) * ey, v0 = ya.floor(), v1 = min(h, (yb - 1e-9).ceil());
    for (var x = 0; x < nw; x++, o += 4) {
      final xa = x * ex, xb = (x + 1) * ex;
      var r = 0.0, g = 0.0, b = 0.0, a = 0.0, peso = 0.0;
      for (var v = v0; v < v1; v++) {
        final py = (v + 1 < yb ? v + 1 : yb) - (v > ya ? v : ya);
        for (var u = x0[x], i = (v * w + u) * 4; u < x1[x]; u++, i += 4) {
          final p = py * ((u + 1 < xb ? u + 1 : xb) - (u > xa ? u : xa)), pa = p * s[i + 3];
          peso += p;
          a += pa;
          r += pa * s[i];
          g += pa * s[i + 1];
          b += pa * s[i + 2];
        }
      }
      if (a <= 0) continue;
      out[o] = (r / a).round();
      out[o + 1] = (g / a).round();
      out[o + 2] = (b / a).round();
      out[o + 3] = (a / peso).round();
    }
  }
  return _imagem(out, nw, nh, im);
}

/// Cópia pequena para a prévia (lado maior com até [maxPx]).
img.Image miniatura(img.Image im, int maxPx) => reduzirSeMaior(im, maxPx);

/// Retângulo rente à tinta (x, y, largura, altura em pixels), com 1 px de folga. Ignora transparência residual e
/// pontos soltos de até 2 px. null = não sobrou nada.
({int x, int y, int largura, int altura})? areaDaTinta(img.Image im) {
  final w = im.width, h = im.height;
  if (!im.hasAlpha) return (x: 0, y: 0, largura: w, altura: h);
  final d = _rgba(im), l = w * 4;
  bool tinta(int i) => d[i + 3] >= 32;
  ({int x, int y, int largura, int altura})? medir(bool Function(int x, int y, int i) vale) {
    var x0 = w, x1 = -1, y0 = h, y1 = -1;
    for (var y = 0, i = 0; y < h; y++) {
      for (var x = 0; x < w; x++, i += 4) {
        // dentro do que já foi medido não muda nada
        if (y0 <= y && x >= x0 && x <= x1 && y <= y1) continue;
        if (!tinta(i) || !vale(x, y, i)) continue;
        x0 = min(x0, x);
        x1 = max(x1, x);
        y0 = min(y0, y);
        y1 = max(y1, y);
      }
    }
    if (x1 < 0) return null;
    x0 = max(0, x0 - 1);
    y0 = max(0, y0 - 1);
    return (x: x0, y: y0, largura: min(w - 1, x1 + 1) - x0 + 1, altura: min(h - 1, y1 + 1) - y0 + 1);
  }

  return medir((x, y, i) {
        var n = 0;
        for (var v = max(0, y - 1); v <= min(h - 1, y + 1); v++) {
          for (var u = max(0, x - 1); u <= min(w - 1, x + 1); u++) {
            if ((u != x || v != y) && tinta(v * l + u * 4) && ++n == 2) return true;
          }
        }
        return false;
      }) ??
      medir((_, _, _) => true); // só pontinhos: é o que tem
}

// ---------------------------------------------------------------- do arquivo ao PNG (corpo do compute)
bool _ehPng(Uint8List b) => b.length > 8 && b[0] == 0x89 && b[1] == 0x50 && b[2] == 0x4e && b[3] == 0x47;
bool _ehJpg(Uint8List b) => b.length > 3 && b[0] == 0xff && b[1] == 0xd8 && b[2] == 0xff;

/// Abre PNG ou JPG já na posição certa (rotação EXIF aplicada). null = outro formato ou arquivo estragado.
img.Image? abrirLogo(Uint8List b) => _abrir(b)?.$1;

/// A imagem e se ela precisou ser girada aqui (o JPG já sai girado do decodeJpg).
(img.Image, bool)? _abrir(Uint8List b) {
  try {
    final im = _ehPng(b) ? img.decodePng(b) : _ehJpg(b) ? img.decodeJpg(b) : null;
    if (im == null || !im.isValid) return null;
    final gira = (im.exif.imageIfd.orientation ?? 1) > 1;
    return (gira ? img.bakeOrientation(im) : im, gira);
  } catch (_) {
    return null;
  }
}

typedef TratoLogo = ({Uint8List bytes, bool fundoRemovido, double tolerancia, int limpezaBordaPx, List<({double x, double y})> toques, int? maxPx, bool recortar});
typedef LogoTratado = ({Uint8List png, int largura, int altura, bool bordaClara, bool origemPng, ({double x, double y, double largura, double altura})? recorte});

/// Abre, reduz (se [TratoLogo.maxPx]), tira o fundo, aplica os toques, limpa a borda, recorta rente à tinta (se
/// [TratoLogo.recortar]) e grava em PNG. Com "manter fundo" só troca o formato.
/// [LogoTratado.recorte] em fração da imagem original; null = o logo ficou todo apagado (sai inteiro, sem recorte).
/// null = não é PNG nem JPG válido.
LogoTratado? tratarBytes(TratoLogo t) {
  final a = _abrir(t.bytes);
  if (a == null) return null;
  final (aberto, girada) = a;
  final png = _ehPng(t.bytes);
  var im = t.maxPx == null ? aberto : reduzirSeMaior(aberto, t.maxPx!);
  var clara = false;
  ({double x, double y, double largura, double altura})? recorte = (x: 0, y: 0, largura: 1, altura: 1);
  if (t.fundoRemovido) {
    im = apagarToques(removerFundo(im, tolerancia: t.tolerancia), t.toques, tolerancia: t.tolerancia);
    clara = temBordaClara(im);
    im = limparBorda(im, t.limpezaBordaPx);
    if (t.recortar) {
      final a = areaDaTinta(im), w = im.width, h = im.height;
      recorte = a == null ? null : (x: a.x / w, y: a.y / h, largura: a.largura / w, altura: a.altura / h);
      if (a != null && (a.largura < w || a.altura < h)) im = img.copyCrop(im, x: a.x, y: a.y, width: a.largura, height: a.altura);
    }
  } else if (png && !girada && identical(im, aberto)) {
    return (png: t.bytes, largura: im.width, altura: im.height, bordaClara: false, origemPng: true, recorte: recorte);
  }
  return (png: img.encodePng(im, level: 4, singleFrame: true), largura: im.width, altura: im.height, bordaClara: clara, origemPng: png, recorte: recorte);
}

/// Cópia com no máximo [maxPx] de lado, para guardar em pouco espaço. PNG continua PNG (transparência). null = não abriu ou já é pequena.
Uint8List? reduzirArquivo(({Uint8List bytes, int maxPx, bool png}) p) {
  img.Image? im;
  try {
    im = img.decodeImage(p.bytes);
  } catch (_) {}
  if (im == null || (im.width <= p.maxPx && im.height <= p.maxPx)) return null;
  im = img.bakeOrientation(im);
  final deitado = im.width >= im.height;
  final c = img.copyResize(im, width: deitado ? p.maxPx : null, height: deitado ? null : p.maxPx, interpolation: img.Interpolation.average);
  return p.png ? img.encodePng(c) : img.encodeJpg(c, quality: 85);
}
