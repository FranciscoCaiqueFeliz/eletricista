// Gera o PNG de um pedaço da tira, a partir das posições salvas (nunca roda a montagem).
// Um pedaço de 1 m a 300 DPI tem 81 milhões de pixels: sai linha a linha, sem guardar a imagem inteira na memória.
import 'dart:math';
import 'dart:typed_data';

import 'package:image/image.dart' as img;

import 'compressor.dart';
import 'logo_proc.dart';
import 'montagem.dart';
import 'sha256.dart';

/// O logo salvo na tira não é mais o mesmo (ou sumiu): o arquivo não pode ser gerado de novo.
class ArteMudou implements Exception {
  final String pedidos;
  final bool sumiu;
  const ArteMudou(this.pedidos, {this.sumiu = false});
  @override
  String toString() => sumiu
      ? 'O logo de $pedidos não foi encontrado. O arquivo desta tira não pode ser gerado de novo.'
      : 'O logo de $pedidos mudou depois do envio. O arquivo desta tira não pode ser gerado de novo.';
}

int mmPx(int mm, int dpi) => (mm * dpi * 10 + 127) ~/ 254;

/// Confere o hash de cada logo da tira. Lança [ArteMudou].
void conferirArtes(Tira t, Map<String, Uint8List> artes) {
  for (final a in artesDaTira(t)) {
    final b = artes[a], h = t.hashes[a];
    if (b != null && h == sha256Hex(b)) continue;
    final quem = {for (final bl in t.blocos) if (bl.itens.any((i) => i.artePath == a)) bl.codigo}.join(', ');
    throw ArteMudou(quem, sumiu: b == null);
  }
}

/// Para o compute(): tira em JSON, número do pedaço (de 0) e os arquivos dos logos.
typedef PedidoPng = ({Map<String, dynamic> tira, int pedaco, Map<String, Uint8List> artes});
Future<Uint8List> gerarPedacoCompute(PedidoPng r) => gerarPedaco(Tira.fromJson(r.tira), r.pedaco, r.artes);

/// PNG RGBA (fundo transparente) do pedaço [n]. Lança [ArteMudou] se algum logo não for o do envio.
Future<Uint8List> gerarPedaco(Tira t, int n, Map<String, Uint8List> artes) async {
  if (!t.enviada) throw StateError('A tira ainda não foi enviada.');
  conferirArtes(t, artes);
  final pd = t.pedacos[n], pr = t.params, dpi = pr.saida.dpi;
  int px(int mm) => mmPx(mm, dpi);
  final y0 = px(pd.deMm), y1 = px(pd.ateMm), largura = px(pr.larguraMm), inicios = t.iniciosMm;

  // tudo o que tem tinta neste pedaço, de cima para baixo
  final camadas = <_Camada>[];
  void poe(int y, _Fonte f, int x, {bool arte = false}) {
    if (y + f.altura <= y0 || y >= y1) return;
    if (arte && (y < y0 || y + f.altura > y1)) throw StateError('O pedaço ${pd.nome} cortaria uma estampa.');
    camadas.add(_Camada(y, x, f));
  }

  final faixaTinta = pr.testeBicosMm * 10 ~/ 4; // décimos de mm por cor
  for (final (k, cor) in const [(0, 255, 255), (255, 0, 255), (255, 255, 0), (0, 0, 0)].indexed) {
    final a = px(pr.margemMm) + (faixaTinta * k * dpi + 127) ~/ 254, h = max(1, (faixaTinta * 4 ~/ 5 * dpi + 127) ~/ 254);
    poe(a, _Cheia(largura, h, cor), 0);
  }
  final hex = int.parse(pr.saida.corMarca.substring(1), radix: 16), marca = (hex >> 16 & 255, hex >> 8 & 255, hex & 255);
  final decodificadas = <String, _Imagem>{}, fontes = <String, _Arte>{};
  for (final (k, b) in t.blocos.indexed) {
    final yb = inicios[k];
    if (yb < pd.ateMm && yb + pr.faixaMm > pd.deMm) poe(px(yb), _Texto(textoFaixa(t, k), px(pr.faixaMm), largura, marca, dpi), 0);
    for (final f in b.fileiras) {
      final yf = yb + f.yMm;
      if (yf >= pd.ateMm || yf + f.alturaMm <= pd.deMm) continue;
      for (final p in f.pecas) {
        final path = b.itens[p.item].artePath!, w = px(p.larguraMm), h = px(p.alturaMm);
        final im = decodificadas[path] ??= _Imagem.ler(artes[path]!);
        poe(px(yf), fontes['$path|$w|$h|${p.girada}'] ??= _Arte(im, w, h, p.girada), px(p.xMm), arte: true);
      }
    }
  }

  final png = _Png(largura, y1 - y0, dpi);
  final linha = Uint8List(largura * 4), relogio = Stopwatch()..start();
  var ativas = <_Camada>[], prox = 0;
  camadas.sort((a, b) => a.y.compareTo(b.y));
  for (var y = y0; y < y1; y++) {
    while (prox < camadas.length && camadas[prox].y <= y) {
      ativas.add(camadas[prox++]);
    }
    if (ativas.any((c) => c.y + c.f.altura <= y)) ativas = ativas.where((c) => c.y + c.f.altura > y).toList();
    if (ativas.isEmpty) {
      await png.vazia();
    } else {
      linha.fillRange(0, linha.length, 0);
      for (final c in ativas) {
        final s = c.f.linha(y - c.y), larg = min(c.f.largura, largura - c.x);
        if (s != null && larg > 0) linha.setRange(c.x * 4, (c.x + larg) * 4, s);
      }
      if (pr.saida.espelhar) _espelhar(linha);
      await png.linha(linha);
    }
    // na web isto roda na linha da tela: devolve a vez para ela não congelar
    if (relogio.elapsedMilliseconds > 40) {
      await Future<void>.delayed(Duration.zero);
      relogio.reset();
    }
  }
  return png.fim();
}

void _espelhar(Uint8List l) {
  final p = Uint32List.view(l.buffer, l.offsetInBytes, l.length ~/ 4);
  for (var a = 0, b = p.length - 1; a < b; a++, b--) {
    final t = p[a];
    p[a] = p[b];
    p[b] = t;
  }
}

// ---------------------------------------------------------------- fontes de linhas
abstract class _Fonte {
  int get largura;
  int get altura;

  /// Pixels RGBA da linha [y]; null = toda transparente. O buffer é reaproveitado na próxima chamada.
  Uint8List? linha(int y);
}

class _Camada {
  final int y, x;
  final _Fonte f;
  const _Camada(this.y, this.x, this.f);
}

class _Cheia implements _Fonte {
  @override
  final int largura, altura;
  final Uint8List _l;
  _Cheia(this.largura, this.altura, (int, int, int) c)
      : _l = Uint8List.fromList([for (var i = 0; i < largura; i++) ...[c.$1, c.$2, c.$3, 255]]);
  @override
  Uint8List linha(int y) => _l;
}

/// Texto da faixa, com a fonte de pixels do pacote image (igual em todo aparelho).
class _Texto implements _Fonte {
  @override
  final int largura, altura;
  final (int, int, int) cor;
  late final img.Image _im;
  late final int _escala, _topo;
  final Uint8List _l;
  _Texto(String texto, this.altura, this.largura, this.cor, int dpi) : _l = Uint8List(largura * 4) {
    final f = img.arial48, w = texto.codeUnits.fold(0, (s, c) => s + (f.characters[c]?.xAdvance ?? f.base ~/ 2));
    final margem = largura ~/ 60;
    var e = max(1, (dpi / 150).round());
    while (e > 1 && (w * e + 2 * margem > largura || f.lineHeight * e > altura)) {
      e--;
    }
    _escala = e;
    _topo = max(0, (altura - f.lineHeight * e) ~/ 2);
    _im = img.Image(width: w + margem ~/ e + 1, height: f.lineHeight, numChannels: 4);
    img.drawString(_im, texto, font: f, x: margem ~/ e, y: 0, color: img.ColorRgba8(255, 255, 255, 255));
  }
  @override
  Uint8List? linha(int y) {
    final sy = (y - _topo) ~/ _escala;
    if (y < _topo || sy >= _im.height) return null;
    _l.fillRange(0, _l.length, 0);
    for (var x = 0; x < min(largura, _im.width * _escala); x++) {
      if (_im.getPixel(x ~/ _escala, sy).a < 128) continue; // traço cheio: meio-tom não vira tinta borrada
      _l[x * 4] = cor.$1;
      _l[x * 4 + 1] = cor.$2;
      _l[x * 4 + 2] = cor.$3;
      _l[x * 4 + 3] = 255;
    }
    return _l;
  }
}

class _Imagem {
  final int w, h;
  final Uint8List d;
  const _Imagem(this.w, this.h, this.d);
  factory _Imagem.ler(Uint8List b) {
    final im = img.decodePng(b);
    if (im == null) throw const FormatException('Um dos logos não abriu.');
    return _Imagem(im.width, im.height, bytesRgba(im));
  }
}

/// Pesos de redução/ampliação de um eixo: média da área ao reduzir, bilinear ao ampliar.
class _Pesos {
  final int n; // amostras por ponto
  final Int32List de;
  final Float64List peso;
  _Pesos._(this.n, this.de, this.peso);
  factory _Pesos(int origem, int destino) {
    final e = origem / destino, n = e <= 1 ? 2 : e.ceil() + 1;
    final de = Int32List(destino), p = Float64List(destino * n);
    for (var o = 0; o < destino; o++) {
      if (e <= 1) {
        final c = min(max((o + .5) * e - .5, 0.0), origem - 1.0), i = min(c.floor(), max(0, origem - 2));
        de[o] = i;
        p[o * 2] = 1 - (c - i);
        p[o * 2 + 1] = c - i;
      } else {
        final a = o * e, b = min((o + 1) * e, origem.toDouble()), i = a.floor();
        de[o] = i;
        for (var k = 0; k < n; k++) {
          p[o * n + k] = max(0.0, min(b, i + k + 1.0) - max(a, i + k.toDouble())) / (b - a);
        }
      }
    }
    return _Pesos._(n, de, p);
  }
}

/// Logo no tamanho final, uma linha por vez. Girado = 90° no sentido do relógio.
class _Arte implements _Fonte {
  @override
  final int largura, altura;
  final _Imagem im;
  final int _base, _passoX, _passoY, _maxX, _maxY; // caminho nos pixels do logo para cada eixo da saída
  final _Pesos _px, _py;
  final Float64List _acc;
  final Uint8List _l;
  int _feita = -1;
  _Arte(this.im, this.largura, this.altura, bool girada)
      : _base = girada ? (im.h - 1) * im.w : 0,
        _passoX = girada ? -im.w : 1,
        _passoY = girada ? 1 : im.w,
        _maxX = girada ? im.h : im.w,
        _maxY = girada ? im.w : im.h,
        _px = _Pesos(girada ? im.h : im.w, largura),
        _py = _Pesos(girada ? im.w : im.h, altura),
        _acc = Float64List(largura * 4),
        _l = Uint8List(largura * 4);

  @override
  Uint8List linha(int y) {
    if (y == _feita) return _l; // as cópias lado a lado usam a mesma linha
    _feita = y;
    final d = im.d, acc = _acc, nx = _px.n, wx = _px.peso, dx = _px.de;
    acc.fillRange(0, acc.length, 0);
    for (var ky = 0; ky < _py.n; ky++) {
      final wy = _py.peso[y * _py.n + ky], sy = _py.de[y] + ky;
      if (wy <= 0 || sy >= _maxY) continue;
      final ini = _base + sy * _passoY;
      for (var x = 0, o = 0; x < largura; x++, o += 4) {
        final sx = dx[x];
        for (var k = 0; k < nx; k++) {
          final w = wx[x * nx + k];
          if (w <= 0 || sx + k >= _maxX) continue;
          final i = (ini + (sx + k) * _passoX) * 4, a = d[i + 3];
          if (a == 0) continue;
          final p = w * wy * a; // cor pesada pelo alfa: o transparente não suja a borda
          acc[o] += d[i] * p;
          acc[o + 1] += d[i + 1] * p;
          acc[o + 2] += d[i + 2] * p;
          acc[o + 3] += p;
        }
      }
    }
    for (var o = 0; o < _l.length; o += 4) {
      // borda dura: o RIP põe branco embaixo de todo meio-tom, e ele aparece como contorno em volta da arte
      final a = acc[o + 3];
      if (a < 127.5) {
        _l[o] = _l[o + 1] = _l[o + 2] = _l[o + 3] = 0;
        continue;
      }
      _l[o] = min(255, (acc[o] / a + .5).floor());
      _l[o + 1] = min(255, (acc[o + 1] / a + .5).floor());
      _l[o + 2] = min(255, (acc[o + 2] / a + .5).floor());
      _l[o + 3] = 255;
    }
    return _l;
  }
}

// ---------------------------------------------------------------- PNG
class _Png {
  static const _linhasPorVez = 32;
  final int largura, altura, dpi, _n;
  final Uint8List _buf, _ant;
  final _z = Compressor();
  int _k = 0;
  bool _antVazia = true;
  _Png(this.largura, this.altura, this.dpi)
      : _n = largura * 4 + 1,
        _buf = Uint8List((largura * 4 + 1) * _linhasPorVez),
        _ant = Uint8List(largura * 4);

  Future<void> vazia() {
    _buf.fillRange(_k * _n, (_k + 1) * _n, 0);
    if (!_antVazia) _ant.fillRange(0, _ant.length, 0);
    _antVazia = true;
    return _avanca();
  }

  Future<void> linha(Uint8List l) {
    final o = _k * _n;
    _buf[o] = 2; // filtro "Up": diferença para a linha de cima, comprime bem melhor
    for (var i = 0; i < l.length; i++) {
      _buf[o + 1 + i] = l[i] - _ant[i];
    }
    _ant.setRange(0, l.length, l);
    _antVazia = false;
    return _avanca();
  }

  Future<void> _avanca() async {
    if (++_k < _linhasPorVez) return;
    _k = 0;
    await _z.add(_buf);
  }

  Future<Uint8List> fim() async {
    if (_k > 0) await _z.add(Uint8List.sublistView(_buf, 0, _k * _n));
    final out = BytesBuilder(copy: false)..add(const [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]);
    void bloco(String tipo, List<Uint8List> partes) {
      final n = partes.fold(0, (s, p) => s + p.length), t = Uint8List.fromList(tipo.codeUnits);
      var c = 0xffffffff;
      for (final p in [t, ...partes]) {
        c = _crc(c, p);
      }
      out.add(_u32([n]));
      out.add(t);
      partes.forEach(out.add);
      out.add(_u32([c ^ 0xffffffff]));
    }

    final ppm = (dpi / .0254).round();
    bloco('IHDR', [_u32([largura, altura]), Uint8List.fromList(const [8, 6, 0, 0, 0])]);
    bloco('pHYs', [_u32([ppm, ppm]), Uint8List.fromList(const [1])]); // é daqui que o RIP tira o tamanho em cm
    bloco('IDAT', await _z.fim());
    bloco('IEND', const []);
    return out.takeBytes();
  }

  static Uint8List _u32(List<int> v) {
    final b = ByteData(v.length * 4);
    for (final (i, x) in v.indexed) {
      b.setUint32(i * 4, x);
    }
    return b.buffer.asUint8List();
  }

  static final _tabela = Uint32List.fromList([
    for (var n = 0; n < 256; n++)
      () {
        var c = n;
        for (var k = 0; k < 8; k++) {
          c = c & 1 == 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1;
        }
        return c;
      }(),
  ]);
  static int _crc(int c, Uint8List b) {
    for (var i = 0; i < b.length; i++) {
      c = _tabela[(c ^ b[i]) & 255] ^ (c >>> 8);
    }
    return c;
  }
}
