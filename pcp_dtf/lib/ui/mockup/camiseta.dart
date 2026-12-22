// Camiseta do mockup, desenhada por código em centímetros reais (tamanho M).
//
// Coordenadas: x de 0 a 52 é o corpo (de lateral a lateral) e y de 0 a 72 vai do
// ponto mais alto do ombro até a barra. As mangas e a gola passam desse retângulo,
// por isso o desenho usa o quadro kQuadroCamiseta. A conversão cm <-> px está em
// EscalaCamiseta: é ela que o editor usa para posicionar o logo.
//
// O volume não é "pintado à mão": cada peça (corpo e mangas) tem um relevo em cm
// (caimento + dobras) e a luz é calculada em cima dele, como numa foto de produto.
// Daí saem as três camadas: silhueta na cor, sombras (multiply) e brilhos (screen).
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../core/mockup.dart';
import '../theme.dart';

/// Quadro do desenho em cm: corpo (0..52 x 0..72) mais mangas, gola e uma folga.
const kQuadroCamiseta = Rect.fromLTRB(-15, -4, 67, 76);

/// Conversão entre centímetros da camiseta e pixels de um quadro de tamanho [tamanho].
class EscalaCamiseta {
  final Size tamanho;

  /// Parte da camiseta que aparece. O padrão é a peça inteira; o editor aproxima no celular.
  final Rect quadro;
  const EscalaCamiseta(this.tamanho, {this.quadro = kQuadroCamiseta});

  double get pxPorCm => math.min(tamanho.width / quadro.width, tamanho.height / quadro.height);

  /// Onde fica, em px, o ponto (0, 0) da camiseta.
  Offset get origem => Offset(
        (tamanho.width - quadro.width * pxPorCm) / 2 - quadro.left * pxPorCm,
        (tamanho.height - quadro.height * pxPorCm) / 2 - quadro.top * pxPorCm,
      );

  Offset paraPx(Offset cm) => origem + cm * pxPorCm;
  Offset paraCm(Offset px) => (px - origem) / pxPorCm;
  Rect retParaPx(Rect cm) => Rect.fromPoints(paraPx(cm.topLeft), paraPx(cm.bottomRight));
  Rect retParaCm(Rect px) => Rect.fromPoints(paraCm(px.topLeft), paraCm(px.bottomRight));
}

/// Área de impressão da face, em cm da camiseta.
Rect areaImpressaoCm(Face face) {
  final a = AreaImpressao.de(face);
  return Rect.fromLTWH(a.xCm, a.yCm, a.larguraCm, a.alturaCm);
}

/// Cores que já têm foto em assets/camisetas/{cor}-{face}.png. Ao incluir as fotos
/// (frente e costas), ponha o id da cor aqui e a tela passa a usar a foto.
const kCoresComFoto = <String>{};

/// Encaixe da camiseta: quem usa não sabe se por trás há desenho ou foto.
abstract class CamisetaBase extends StatelessWidget {
  final CorCamiseta cor;
  final Face face;
  const CamisetaBase.encaixe({super.key, required this.cor, required this.face});

  factory CamisetaBase({Key? key, required CorCamiseta cor, required Face face}) => kCoresComFoto.contains(cor.id)
      ? CamisetaFoto(key: key, cor: cor, face: face)
      : CamisetaDesenhada(key: key, cor: cor, face: face);

  String get descricao => 'Camiseta na cor ${cor.nome.toLowerCase()}, ${face == Face.frente ? 'frente' : 'costas'}';
}

class CamisetaDesenhada extends CamisetaBase {
  const CamisetaDesenhada({super.key, required super.cor, required super.face}) : super.encaixe();
  @override
  Widget build(BuildContext context) => Semantics(
        image: true,
        label: descricao,
        child: RepaintBoundary(child: CustomPaint(painter: _CamisetaPronta(CamisetaPainter(cor: cor, face: face), MediaQuery.devicePixelRatioOf(context)), size: Size.infinite)),
      );
}

/// Foto real, recortada no mesmo quadro do desenho (kQuadroCamiseta). Sem o arquivo, cai no desenho.
class CamisetaFoto extends CamisetaBase {
  const CamisetaFoto({super.key, required super.cor, required super.face}) : super.encaixe();
  @override
  Widget build(BuildContext context) => Image.asset(
        'assets/camisetas/${cor.id}-${face.name}.png',
        fit: BoxFit.contain,
        semanticLabel: descricao,
        errorBuilder: (c, e, st) => CamisetaDesenhada(cor: cor, face: face),
      );
}

// ---------------------------------------------------------------- força por cor
/// Quanto cada camada pesa em cada malha. Malha escura quase não mostra sombra: quem dá
/// volume é o brilho. Na clara é o contrário.
class _Forca {
  final double sombra, brilho, costura, textura;
  const _Forca(this.sombra, this.brilho, this.costura, this.textura);

  static const _porCor = {
    'preto': _Forca(.95, .30, .60, .05),
    'branco': _Forca(.52, 0, .20, .05),
    'cinza-mescla': _Forca(.60, .10, .38, .16),
    'marinho': _Forca(.90, .13, .50, .09),
    'vermelho': _Forca(.70, .08, .45, .08),
    'verde-bandeira': _Forca(.76, .10, .45, .08),
    'amarelo-ouro': _Forca(.54, .08, .38, .07),
    'azul-royal': _Forca(.76, .11, .45, .08),
  };
  static _Forca de(CorCamiseta c) => _porCor[c.id] ?? (c.escura ? const _Forca(.88, .28, .5, .09) : const _Forca(.7, .1, .38, .07));
}

// ---------------------------------------------------------------- relevo
/// Dobra do tecido: crista ao longo de uma curva, íngreme de um lado e suave do outro.
class _Dobra {
  final Offset a, b, c;
  final double larguraEsq, larguraDir, altura;

  /// Falso quando a dobra morre fora da peça (na barra, por exemplo) e não deve afinar no fim.
  final bool afina;
  const _Dobra(this.a, this.b, this.c, this.larguraEsq, this.larguraDir, this.altura, {this.afina = true});
}

double _suave(double e0, double e1, double x) {
  final t = ((x - e0) / (e1 - e0)).clamp(0.0, 1.0);
  return t * t * (3 - 2 * t);
}

/// Ruído suave, para o tecido nunca ficar perfeitamente liso.
double _ruido(double x, double y, int semente) {
  double h(int i, int j) {
    final v = math.sin(i * 127.1 + j * 311.7 + semente * 74.7) * 43758.5453;
    return v - v.floorToDouble();
  }

  final i = x.floor(), j = y.floor();
  final u = _suave(0, 1, x - i), v = _suave(0, 1, y - j);
  return (h(i, j) * (1 - u) + h(i + 1, j) * u) * (1 - v) + (h(i, j + 1) * (1 - u) + h(i + 1, j + 1) * u) * v - .5;
}

/// Uma peça de tecido (corpo ou manga): contorno e malhas de sombra e brilho já calculadas.
class _Peca {
  final Path contorno;
  final ui.Vertices sombra, brilho;
  _Peca(this.contorno, this.sombra, this.brilho);

  static const _passo = .5; // cm entre pontos da malha

  factory _Peca.calcular({
    required Path contorno,
    required double Function(double x, double y) volume,
    required List<_Dobra> dobras,
    required double Function(double x, double y) oclusao,
    required int semente,
  }) {
    final r = contorno.getBounds().inflate(_passo * 2);
    final nx = (r.width / _passo).ceil() + 1, ny = (r.height / _passo).ceil() + 1;
    final h = Float64List(nx * ny);
    for (var j = 0; j < ny; j++) {
      for (var i = 0; i < nx; i++) {
        final x = r.left + i * _passo, y = r.top + j * _passo;
        h[j * nx + i] = volume(x, y) + _ruido(x / 7, y / 13, semente) * .55 + _ruido(x / 2.8, y / 4.6, semente + 9) * .13;
      }
    }
    for (final d in dobras) {
      _somarDobra(h, nx, ny, r, d);
    }

    final pos = Float32List(nx * ny * 2);
    final cs = Int32List(nx * ny), cb = Int32List(nx * ny);
    // luz principal vinda do alto, à esquerda
    const lx = -.40, ly = -.50, lz = .77;
    for (var j = 0; j < ny; j++) {
      for (var i = 0; i < nx; i++) {
        final k = j * nx + i;
        final x = r.left + i * _passo, y = r.top + j * _passo;
        pos[k * 2] = x;
        pos[k * 2 + 1] = y;
        final i0 = i == 0 ? 0 : i - 1, i1 = i == nx - 1 ? i : i + 1;
        final j0 = j == 0 ? 0 : j - 1, j1 = j == ny - 1 ? j : j + 1;
        final gx = (h[j * nx + i1] - h[j * nx + i0]) / ((i1 - i0) * _passo);
        final gy = (h[j1 * nx + i] - h[j0 * nx + i]) / ((j1 - j0) * _passo);
        final v = math.max(0.0, (-gx * lx - gy * ly + lz) / math.sqrt(1 + gx * gx + gy * gy)) / lz;
        final o = oclusao(x, y);
        final cru = math.max(0.0, (1.10 - v) * 1.05 + o);
        final s = cru / (1 + cru * .55); // comprime a sombra funda: algodão é fosco, não vira buraco
        final b = (math.pow(v, 3.4) * .34 * (1 - o)).clamp(0.0, 1.0);
        cs[k] = (s * 255).round() << 24;
        cb[k] = ((b * 255).round() << 24) | 0xFFFFFF;
      }
    }
    final idx = Uint16List((nx - 1) * (ny - 1) * 6);
    var n = 0;
    for (var j = 0; j < ny - 1; j++) {
      for (var i = 0; i < nx - 1; i++) {
        final k = j * nx + i;
        idx[n++] = k;
        idx[n++] = k + 1;
        idx[n++] = k + nx;
        idx[n++] = k + 1;
        idx[n++] = k + nx + 1;
        idx[n++] = k + nx;
      }
    }
    ui.Vertices malha(Int32List cores) => ui.Vertices.raw(ui.VertexMode.triangles, pos, colors: cores, indices: idx);
    return _Peca(contorno, malha(cs), malha(cb));
  }

  static void _somarDobra(Float64List h, int nx, int ny, Rect r, _Dobra d) {
    const n = 14;
    final px = List.filled(n + 1, 0.0), py = List.filled(n + 1, 0.0);
    var x0 = double.infinity, x1 = -double.infinity, y0 = double.infinity, y1 = -double.infinity;
    for (var i = 0; i <= n; i++) {
      final t = i / n, u = 1 - t;
      px[i] = u * u * d.a.dx + 2 * u * t * d.b.dx + t * t * d.c.dx;
      py[i] = u * u * d.a.dy + 2 * u * t * d.b.dy + t * t * d.c.dy;
      x0 = math.min(x0, px[i]);
      x1 = math.max(x1, px[i]);
      y0 = math.min(y0, py[i]);
      y1 = math.max(y1, py[i]);
    }
    final m = math.max(d.larguraEsq, d.larguraDir) * 2.6;
    final i0 = ((x0 - m - r.left) / _passo).floor().clamp(0, nx - 1), i1 = ((x1 + m - r.left) / _passo).ceil().clamp(0, nx - 1);
    final j0 = ((y0 - m - r.top) / _passo).floor().clamp(0, ny - 1), j1 = ((y1 + m - r.top) / _passo).ceil().clamp(0, ny - 1);
    for (var j = j0; j <= j1; j++) {
      final y = r.top + j * _passo;
      for (var i = i0; i <= i1; i++) {
        final x = r.left + i * _passo;
        var melhor = double.infinity, tt = 0.0, lado = 1.0;
        for (var k = 0; k < n; k++) {
          final ex = px[k + 1] - px[k], ey = py[k + 1] - py[k];
          final q = (((x - px[k]) * ex + (y - py[k]) * ey) / (ex * ex + ey * ey)).clamp(0.0, 1.0);
          final dx = x - px[k] - q * ex, dy = y - py[k] - q * ey;
          final dist = dx * dx + dy * dy;
          if (dist < melhor) {
            melhor = dist;
            tt = (k + q) / n;
            lado = ex * dy - ey * dx;
          }
        }
        final larg = (lado > 0 ? d.larguraEsq : d.larguraDir) * (.75 + .6 * tt);
        final g = math.exp(-melhor / (larg * larg));
        final forca = _suave(0, .45, tt) * (d.afina ? 1 - _suave(.55, 1, tt) : 1);
        h[j * nx + i] += d.altura * g * forca;
      }
    }
  }
}

// ---------------------------------------------------------------- modelagem
/// Modelagem de uma manga M, em cm: topo ~23, boca ~17, da axila à boca ~10.
/// Os cantos são os pontos de encontro das costuras; o contorno os arredonda.
class _FormaManga {
  final Offset ombro, axila, fora, dentro; // fora/dentro = cantos da boca
  final Offset c1, c2; // controles da curva do topo
  const _FormaManga(this.ombro, this.axila, this.fora, this.dentro, this.c1, this.c2);

  static const esquerda = _FormaManga(Offset(4.5, 5.7), Offset(.9, 25.4), Offset(-12.9, 20.9), Offset(-2.5, 34.5), Offset(.2, 7.3), Offset(-5.6, 12.7));
  static const direita = _FormaManga(Offset(47.7, 5.6), Offset(51.2, 25.1), Offset(64.9, 21.6), Offset(54.1, 34.9), Offset(52.1, 7.2), Offset(57.7, 13.2));

  static const _canto = 1.1; // raio de arredondamento da boca

  static Offset _dir(Offset de, Offset para) => (para - de) / (para - de).distance;
  double get boca => (dentro - fora).distance;
  Offset get _naBoca => _dir(fora, dentro);
  Offset get _noTopo => _dir(fora, c2);
  Offset get _embaixo => _dir(dentro, axila);

  /// Para fora da manga, no sentido do braço.
  Offset get _saida {
    final n = Offset(-_naBoca.dy, _naBoca.dx);
    final braco = (fora + dentro - ombro - axila);
    return n.dx * braco.dx + n.dy * braco.dy > 0 ? n : -n;
  }

  /// Peça completa; [xInterno] é até onde ela entra por baixo do corpo.
  Path contorno(double xInterno) {
    final t = fora + _noTopo * _canto, f = fora + _naBoca * _canto;
    final d = dentro - _naBoca * _canto, e = dentro + _embaixo * _canto;
    final meio = (fora + dentro) / 2 + _saida * .7;
    return Path()
      ..moveTo(xInterno, 6)
      ..lineTo(ombro.dx, ombro.dy)
      ..cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, t.dx, t.dy)
      ..quadraticBezierTo(fora.dx, fora.dy, f.dx, f.dy)
      ..quadraticBezierTo(meio.dx, meio.dy, d.dx, d.dy)
      ..quadraticBezierTo(dentro.dx, dentro.dy, e.dx, e.dy)
      ..lineTo(axila.dx, axila.dy)
      ..lineTo(xInterno, 22)
      ..close();
  }

  /// Meia-lua do avesso: a parte de trás da boca passa um pouco da parte da frente.
  Path interior() {
    final f = fora + _naBoca * (_canto * .8), d = dentro - _naBoca * (_canto * .8);
    final a = f + _naBoca * 3.5 + _saida * 1.5, b = d - _naBoca * 3.5 + _saida * 1.5;
    return Path()
      ..moveTo(f.dx, f.dy)
      ..cubicTo(a.dx, a.dy, b.dx, b.dy, d.dx, d.dy)
      ..lineTo((d - _saida).dx, (d - _saida).dy)
      ..lineTo((f - _saida).dx, (f - _saida).dy)
      ..close();
  }

  /// Linha paralela à boca, [d] cm para dentro da manga.
  Path linhaDaBarra(double d) {
    final a = fora + _noTopo * d, b = dentro + _embaixo * d;
    final m = (a + b) / 2 + _saida * .7;
    return Path()
      ..moveTo(a.dx, a.dy)
      ..quadraticBezierTo(m.dx, m.dy, b.dx, b.dy);
  }
}

/// Tudo que não depende da cor nem do tamanho na tela. Calculado uma vez por face.
class _Modelo {
  final _Peca corpo, mangaE, mangaD;
  final Path silhueta;

  /// Avesso das mangas, que aparece pela boca.
  final Path bocas;

  /// Gola: faixa de ribana, abertura (só na frente) e linhas.
  final Path ribana, golaFora, golaDentro, canelado;
  final Path? abertura, ribanaFundo, fundoLinha;
  final Path costuraOmbro, cavas, pespontos, vincos;

  _Modelo._({
    required this.corpo,
    required this.mangaE,
    required this.mangaD,
    required this.silhueta,
    required this.bocas,
    required this.ribana,
    required this.golaFora,
    required this.golaDentro,
    required this.canelado,
    required this.abertura,
    required this.ribanaFundo,
    required this.fundoLinha,
    required this.costuraOmbro,
    required this.cavas,
    required this.pespontos,
    required this.vincos,
  });

  static final _cache = <Face, _Modelo>{};
  factory _Modelo.de(Face f) => _cache[f] ??= _Modelo._montar(f);

  factory _Modelo._montar(Face face) {
    final frente = face == Face.frente;

    // --- gola
    final fora = frente
        ? (Path()
          ..moveTo(16.5, 1.0)
          ..cubicTo(17.2, 6.9, 21.2, 10.4, 26.1, 10.4)
          ..cubicTo(31.0, 10.4, 34.9, 6.9, 35.6, 1.0))
        : (Path()
          ..moveTo(16.5, 1.0)
          ..cubicTo(19.0, 2.6, 22.6, 3.2, 26.0, 3.2)
          ..cubicTo(29.5, 3.2, 33.1, 2.6, 35.6, 1.0));
    final dentro = frente
        ? (Path()
          ..moveTo(17.9, -.8)
          ..cubicTo(18.7, 5.0, 22.0, 8.5, 26.1, 8.5)
          ..cubicTo(30.2, 8.5, 33.4, 5.0, 34.2, -.8))
        : (Path()
          ..moveTo(17.9, -.8)
          ..cubicTo(20.4, .8, 23.3, 1.4, 26.0, 1.4)
          ..cubicTo(28.8, 1.4, 31.7, .8, 34.2, -.8));
    final faixa = _faixa(fora, dentro);

    // --- corpo
    final corpoP = Path()
      ..moveTo(16.5, 1.0)
      ..quadraticBezierTo(11.2, 3.0, 4.5, 5.7)
      ..cubicTo(6.9, 10.0, 6.9, 18.6, .9, 25.4)
      ..cubicTo(1.9, 38, .1, 55, .5, 71.0)
      ..cubicTo(6, 72.2, 10.5, 71.7, 15.5, 72.4)
      ..cubicTo(21, 73.1, 25, 71.9, 31, 72.5)
      ..cubicTo(37, 73.0, 43, 71.7, 51.4, 70.8)
      ..cubicTo(52.1, 56, 50.3, 39, 51.2, 25.1)
      ..cubicTo(45.2, 18.4, 45.3, 9.8, 47.7, 5.6)
      ..quadraticBezierTo(41.0, 2.9, 35.6, 1.0);
    if (frente) {
      corpoP
        ..cubicTo(34.9, 6.9, 31.0, 10.4, 26.1, 10.4)
        ..cubicTo(21.2, 10.4, 17.2, 6.9, 16.5, 1.0);
    } else {
      corpoP
        ..cubicTo(33.1, 2.6, 29.5, 3.2, 26.0, 3.2)
        ..cubicTo(22.6, 3.2, 19.0, 2.6, 16.5, 1.0);
    }
    corpoP.close();

    // --- mangas (entram 2 cm por baixo do corpo; a cava do corpo fecha por cima)
    final mangaEP = _FormaManga.esquerda.contorno(9), mangaDP = _FormaManga.direita.contorno(43);

    final lado = frente ? 0 : 100;
    double volCorpo(double x, double y) {
      final u = ((x - 26) / 26.8).abs().clamp(0.0, 1.0);
      final fundo = 5.4 - 1.6 * _suave(20, 70, y);
      final arred = fundo * math.pow(1 - math.pow(u, 3.4), .62);
      // peito projeta e o tecido cai reto dali para baixo; ombro vira para trás
      final peito = 1.5 * math.exp(-math.pow((y - 21) / 13, 2)) * (1 - u * u);
      final ombro = -2.4 * math.pow(1 - _suave(-1, 13, y), 2);
      // caimento: ondas verticais irregulares que nascem abaixo do peito e crescem até a barra
      final desvio = 1.6 * _ruido(x / 11, y / 15, 31 + lado);
      final cai = .15 + .85 * _suave(24, 66, y);
      final ondas = (_ruido(x / 5.2 + desvio, y / 34, 40 + lado) * 1.05 + _ruido(x / 2.3 + desvio, y / 21, 50 + lado) * .26) * cai;
      // tensão em diagonal, das axilas para o centro
      final dl = math.min(x, 52 - x), diag = y - 24 - dl * .62;
      final tensao = _ruido(diag / 3.1, dl / 17, x < 26 ? 60 + lado : 70 + lado) * .8 * math.exp(-math.pow(dl / 13, 2)) * _suave(20, 28, y) * (1 - _suave(38, 58, y));
      return arred + peito + ombro + ondas + tensao;
    }

    double oclCorpo(double x, double y) {
      final u = ((x - 26) / 26).abs();
      final lateral = .30 * _suave(.80, 1.02, u) * _suave(18, 30, y);
      final cava = .20 * math.exp(-(math.pow((26 - (x - 26).abs()) - 1.5, 2) / 26 + math.pow(y - 26, 2) / 60));
      final barra = .10 * _suave(46, 74, y);
      return lateral + cava + barra;
    }

    double Function(double, double) volManga(_FormaManga m) {
      final m0 = (m.ombro + m.axila) / 2, m1 = (m.fora + m.dentro) / 2;
      final e = (m1 - m0) / (m1 - m0).distance, comp = (m1 - m0).distance;
      final w0 = (m.ombro - m.axila).distance / 2, w1 = m.boca / 2;
      return (x, y) {
        final dx = x - m0.dx, dy = y - m0.dy;
        final t = (dx * e.dx + dy * e.dy) / comp;
        final w = w0 + (w1 - w0) * t.clamp(-.2, 1.1);
        final q = ((dx * -e.dy + dy * e.dx) / w).abs().clamp(0.0, 1.0);
        return 3.6 * math.pow(1 - math.pow(q, 2.6), .6) - 1.2 * math.pow((.35 - t).clamp(0.0, 1.0), 2);
      };
    }

    double Function(double, double) oclManga(_FormaManga m) => (x, y) {
          final d = (Offset(x, y) - m.axila).distance;
          return .34 * math.exp(-d * d / 48) + .05;
        };

    final corpo = _Peca.calcular(contorno: corpoP, volume: volCorpo, dobras: frente ? _dobrasFrente : _dobrasCostas, oclusao: oclCorpo, semente: frente ? 3 : 11);
    final mE = _Peca.calcular(
      contorno: mangaEP,
      volume: volManga(_FormaManga.esquerda),
      dobras: _dobrasMangaE,
      oclusao: oclManga(_FormaManga.esquerda),
      semente: frente ? 5 : 21,
    );
    final mD = _Peca.calcular(
      contorno: mangaDP,
      volume: volManga(_FormaManga.direita),
      dobras: _dobrasMangaD,
      oclusao: oclManga(_FormaManga.direita),
      semente: frente ? 8 : 25,
    );

    // --- interior da gola, visto pela frente
    Path? abertura, ribanaFundo, fundoLinha;
    if (frente) {
      abertura = Path()
        ..moveTo(17.9, -.8)
        ..quadraticBezierTo(26, 1.7, 34.2, -.8)
        ..cubicTo(33.4, 5.0, 30.2, 8.5, 26.1, 8.5)
        ..cubicTo(22.0, 8.5, 18.7, 5.0, 17.9, -.8)
        ..close();
      ribanaFundo = Path()
        ..moveTo(17.9, -.8)
        ..quadraticBezierTo(26, 1.7, 34.2, -.8)
        ..lineTo(33.9, 1.1)
        ..quadraticBezierTo(26, 3.7, 18.2, 1.1)
        ..close();
      fundoLinha = Path()
        ..moveTo(18.2, 1.8)
        ..quadraticBezierTo(26, 4.5, 33.9, 1.8);
    }

    final bocas = Path()
      ..addPath(_FormaManga.esquerda.interior(), Offset.zero)
      ..addPath(_FormaManga.direita.interior(), Offset.zero);

    // --- costuras
    final omb = Path();
    if (frente) {
      omb
        ..moveTo(16.8, 2.5)
        ..quadraticBezierTo(11.6, 4.3, 5.4, 7.3)
        ..moveTo(35.3, 2.5)
        ..quadraticBezierTo(40.6, 4.2, 46.9, 7.2);
    }
    final cavas = Path()
      ..moveTo(4.5, 5.7)
      ..cubicTo(6.9, 10.0, 6.9, 18.6, .9, 25.4)
      ..moveTo(47.7, 5.6)
      ..cubicTo(45.3, 9.8, 45.2, 18.4, 51.2, 25.1);

    final pesp = Path();
    void ponto(Path p) => pesp.addPath(_tracejar(p, .30, .16), Offset.zero);
    // barra dupla
    for (final d in [2.1, 2.7]) {
      ponto(Path()
        ..moveTo(.5, 71.0 - d)
        ..cubicTo(6, 72.2 - d, 10.5, 71.7 - d, 15.5, 72.4 - d)
        ..cubicTo(21, 73.1 - d, 25, 71.9 - d, 31, 72.5 - d)
        ..cubicTo(37, 73.0 - d, 43, 71.7 - d, 51.4, 70.8 - d));
    }
    // barra das mangas
    for (final m in const [_FormaManga.esquerda, _FormaManga.direita]) {
      ponto(m.linhaDaBarra(1.9));
      ponto(m.linhaDaBarra(2.5));
    }
    // pesponto da gola, 0,5 cm abaixo da ribana
    ponto(frente
        ? (Path()
          ..moveTo(16.2, 2.2)
          ..cubicTo(17.0, 7.6, 21.0, 11.0, 26.1, 11.0)
          ..cubicTo(31.2, 11.0, 35.1, 7.6, 35.9, 2.2))
        : (Path()
          ..moveTo(15.9, 1.4)
          ..cubicTo(18.8, 3.2, 22.5, 3.8, 26.0, 3.8)
          ..cubicTo(29.6, 3.8, 33.3, 3.2, 36.2, 1.4)));

    // vincos finos, só onde o tecido realmente junta (axilas)
    final vincos = Path()
      ..moveTo(1.6, 25.8)
      ..quadraticBezierTo(4.2, 27.6, 6.4, 31.6)
      ..moveTo(50.6, 25.6)
      ..quadraticBezierTo(48.0, 26.9, 45.6, 30.2);

    var sil = Path.combine(PathOperation.union, corpoP, mangaEP);
    sil = Path.combine(PathOperation.union, sil, mangaDP);
    sil = Path.combine(PathOperation.union, sil, bocas);
    sil = Path.combine(PathOperation.union, sil, faixa);
    if (abertura != null) sil = Path.combine(PathOperation.union, sil, abertura);
    // fecha as frestas entre a ribana e o corpo, senão o contorno passaria por dentro da gola
    final tampa = Path()..addPolygon(const [Offset(16.5, 1.05), Offset(26, 3), Offset(35.6, 1.05), Offset(37, 3), Offset(35, 14), Offset(17, 14), Offset(15, 3)], true);
    sil = Path.combine(PathOperation.union, sil, tampa);

    return _Modelo._(
      corpo: corpo,
      mangaE: mE,
      mangaD: mD,
      silhueta: sil,
      bocas: bocas,
      ribana: faixa,
      golaFora: fora,
      golaDentro: dentro,
      canelado: _canelar(fora, dentro),
      abertura: abertura,
      ribanaFundo: ribanaFundo,
      fundoLinha: fundoLinha,
      costuraOmbro: omb,
      cavas: cavas,
      pespontos: pesp,
      vincos: vincos,
    );
  }

  // As dobras são de propósito diferentes dos dois lados: tecido nunca cai simétrico.
  static const _dobrasFrente = [
    _Dobra(Offset(1.2, 25), Offset(8, 28.5), Offset(18, 41), .8, 2.8, .55),
    _Dobra(Offset(1.0, 27), Offset(5.0, 37), Offset(9, 60), 1.0, 3.2, .60),
    _Dobra(Offset(.6, 33), Offset(3.2, 48), Offset(4.6, 70), .9, 2.4, .42),
    _Dobra(Offset(51, 24.6), Offset(43.5, 27.5), Offset(34.5, 39), 2.8, .8, .52),
    _Dobra(Offset(51, 27), Offset(46.4, 36), Offset(42.5, 58), 3.2, 1.0, .62),
    _Dobra(Offset(51.2, 35), Offset(48.4, 50), Offset(48, 74), 2.4, .9, .40, afina: false),
    _Dobra(Offset(7, 7), Offset(11, 16), Offset(10.5, 32), 1.5, 3.0, .26),
    _Dobra(Offset(45.5, 7), Offset(41, 16), Offset(42, 31), 3.0, 1.4, .30),
    _Dobra(Offset(20, 33), Offset(14.5, 54), Offset(16.5, 75), 1.8, 4.0, .50, afina: false),
    _Dobra(Offset(29, 34), Offset(35.5, 54), Offset(32.5, 75), 4.2, 1.7, .55, afina: false),
  ];
  static const _dobrasCostas = [
    _Dobra(Offset(1.2, 25), Offset(9, 27.5), Offset(20, 37), .8, 2.8, .52),
    _Dobra(Offset(1.0, 28), Offset(6.0, 39), Offset(10, 63), 1.0, 3.2, .55),
    _Dobra(Offset(51, 25), Offset(42.5, 28), Offset(33, 42), 2.8, .8, .56),
    _Dobra(Offset(51, 29), Offset(46.6, 39), Offset(44, 62), 3.2, 1.0, .52),
    _Dobra(Offset(12, 5), Offset(15.5, 16), Offset(14, 36), 1.8, 3.6, .30),
    _Dobra(Offset(40.5, 5), Offset(36.5, 15), Offset(38.5, 34), 3.6, 1.8, .28),
    _Dobra(Offset(27.5, 16), Offset(24, 46), Offset(27, 75), 2.4, 4.4, .42, afina: false),
    _Dobra(Offset(12, 38), Offset(18.5, 58), Offset(15.5, 75), 3.6, 1.6, .46, afina: false),
    _Dobra(Offset(41, 40), Offset(34.5, 58), Offset(37.5, 75), 1.6, 3.6, .46, afina: false),
  ];
  static const _dobrasMangaE = [
    _Dobra(Offset(1.4, 23.5), Offset(-3.6, 21), Offset(-5.6, 12.5), .9, 2.5, .40),
    _Dobra(Offset(.4, 26.5), Offset(-5.6, 25.4), Offset(-10.6, 18.5), .9, 2.5, .42),
    _Dobra(Offset(-.6, 30), Offset(-5.4, 29.6), Offset(-10.5, 24.5), .8, 2.0, .24),
    _Dobra(Offset(5, 7), Offset(.5, 13), Offset(-5.5, 28), 2.8, 1.4, .30),
  ];
  static const _dobrasMangaD = [
    _Dobra(Offset(50.8, 23), Offset(55.4, 20.5), Offset(56.6, 12), 2.6, 1.0, .36),
    _Dobra(Offset(51.8, 26.6), Offset(57.6, 26), Offset(63, 20), 2.6, 1.0, .32),
    _Dobra(Offset(52.8, 30.6), Offset(57.6, 30.6), Offset(62.8, 26), 2.0, .8, .24),
    _Dobra(Offset(47.6, 7), Offset(53, 14), Offset(57.5, 29), 1.4, 2.8, .28),
  ];

  static Path _faixa(Path fora, Path dentro) {
    final a = _pontos(fora, 60), b = _pontos(dentro, 60);
    final p = Path()..moveTo(a.first.dx, a.first.dy);
    for (final o in a.skip(1)) {
      p.lineTo(o.dx, o.dy);
    }
    // a lateral da ribana sobe pelo pescoço levemente arredondada
    p.quadraticBezierTo(a.last.dx - .15, a.last.dy - 1.1, b.last.dx, b.last.dy);
    for (final o in b.reversed.skip(1)) {
      p.lineTo(o.dx, o.dy);
    }
    p.quadraticBezierTo(a.first.dx + .15, a.first.dy - 1.1, a.first.dx, a.first.dy);
    return p..close();
  }

  static List<Offset> _pontos(Path p, int n) {
    final m = p.computeMetrics().first;
    return [for (var i = 0; i <= n; i++) m.getTangentForOffset(m.length * i / n)!.position];
  }

  /// Nervuras da ribana, atravessando a gola.
  static Path _canelar(Path fora, Path dentro) {
    final n = (fora.computeMetrics().first.length / .26).round();
    final a = _pontos(fora, n), b = _pontos(dentro, n);
    final p = Path();
    for (var i = 1; i < n; i++) {
      final u = Offset.lerp(a[i], b[i], .05)!, v = Offset.lerp(a[i], b[i], .95)!;
      p
        ..moveTo(u.dx, u.dy)
        ..lineTo(v.dx, v.dy);
    }
    return p;
  }

  static Path _tracejar(Path p, double cheio, double vao) {
    final r = Path();
    for (final m in p.computeMetrics()) {
      for (var d = 0.0; d < m.length; d += cheio + vao) {
        r.addPath(m.extractPath(d, math.min(d + cheio, m.length)), Offset.zero);
      }
    }
    return r;
  }
}

// ---------------------------------------------------------------- textura
ui.Image? _malhaCache;

/// Trama da meia-malha: colunas finas irregulares, em cinza sobre transparente.
ui.Image _malha() {
  if (_malhaCache != null) return _malhaCache!;
  const n = 192;
  final rec = ui.PictureRecorder();
  final c = Canvas(rec);
  final rnd = math.Random(7);
  final claros = <Offset>[], escuros = <Offset>[];
  for (var x = 0; x < n; x++) {
    for (var y = 0; y < n; y++) {
      final coluna = x.isEven ? .16 : -.16;
      final v = rnd.nextDouble() - .5 + coluna;
      if (v > .28) claros.add(Offset(x + .5, y + .5));
      if (v < -.28) escuros.add(Offset(x + .5, y + .5));
    }
  }
  final p = Paint()..strokeWidth = 1;
  c.drawPoints(ui.PointMode.points, claros, p..color = Colors.white);
  c.drawPoints(ui.PointMode.points, escuros, p..color = Colors.black);
  return _malhaCache = rec.endRecording().toImageSync(n, n);
}

/// Passa a trama do tecido por cima de [area] (em cm). O editor usa com força .08 sobre o logo.
void pintarTexturaTecido(Canvas canvas, Rect area, double forca, {BlendMode modo = BlendMode.srcOver}) {
  const cmPorPonto = 9.0 / 192;
  final m = Matrix4.diagonal3Values(cmPorPonto, cmPorPonto, 1);
  canvas.drawRect(
    area,
    Paint()
      ..blendMode = modo
      ..shader = ImageShader(_malha(), TileMode.repeated, TileMode.repeated, m.storage, filterQuality: FilterQuality.medium)
      ..colorFilter = ColorFilter.matrix([1, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, forca, 0]),
  );
}

/// Passa de leve as sombras e os brilhos da malha por cima do que já está na camada atual
/// (a estampa), sem sair do desenho dela. Canvas em cm.
void pintarLuzNaEstampa(Canvas canvas, Face face, Rect area) {
  final corpo = _Modelo.de(face).corpo;
  void camada(ui.Vertices v, double forca) {
    canvas.saveLayer(
      area,
      Paint()
        ..blendMode = BlendMode.srcATop
        ..color = Colors.black.withValues(alpha: forca),
    );
    canvas.drawVertices(v, BlendMode.dst, Paint());
    canvas.restore();
  }

  camada(corpo.sombra, .48);
  camada(corpo.brilho, .14);
}

// ---------------------------------------------------------------- pintura
class CamisetaPainter extends CustomPainter {
  final CorCamiseta cor;
  final Face face;
  const CamisetaPainter({required this.cor, required this.face});

  @override
  bool shouldRepaint(CamisetaPainter old) => old.cor.id != cor.id || old.face != face;

  @override
  void paint(Canvas canvas, Size size) {
    final e = EscalaCamiseta(size);
    if (e.pxPorCm <= 0) return;
    final m = _Modelo.de(face);
    final f = _Forca.de(cor);
    final base = corHex(cor.hex);
    canvas.save();
    canvas.translate(e.origem.dx, e.origem.dy);
    canvas.scale(e.pxPorCm);

    // sombra da peça na parede do estúdio
    canvas.drawPath(
      m.silhueta.shift(const Offset(1.0, 1.6)),
      Paint()
        ..color = Colors.black.withValues(alpha: .55)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.8),
    );

    if (m.abertura != null) _interior(canvas, m, f, base);
    // avesso das mangas: a mesma malha, na sombra
    canvas.drawPath(m.bocas, Paint()..color = base);
    canvas.drawPath(m.bocas, Paint()..color = Colors.black.withValues(alpha: .62 * f.sombra));
    _peca(canvas, m.mangaE, f, base);
    _peca(canvas, m.mangaD, f, base);
    // o corpo cobre a manga na cava e encosta nela uma sombra curta
    canvas.save();
    canvas.clipPath(m.silhueta);
    canvas.drawPath(m.cavas, _traco(Colors.black.withValues(alpha: .5 * f.sombra), 1.1, borrao: .55));
    canvas.restore();
    _peca(canvas, m.corpo, f, base);

    canvas.save();
    canvas.clipPath(m.silhueta);
    _costuras(canvas, m, f);
    _gola(canvas, m, f, base);
    pintarTexturaTecido(canvas, kQuadroCamiseta, f.textura);
    _contorno(canvas, m, f);
    canvas.restore();
    canvas.restore();
  }

  Paint _traco(Color c, double largura, {double borrao = 0, BlendMode modo = BlendMode.srcOver}) => Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeWidth = largura
    ..color = c
    ..blendMode = modo
    ..maskFilter = borrao > 0 ? MaskFilter.blur(BlurStyle.normal, borrao) : null;

  /// As três camadas de uma peça: cor, sombras em multiply e brilhos em screen.
  void _peca(Canvas canvas, _Peca p, _Forca f, Color base) {
    final area = p.contorno.getBounds().inflate(1);
    canvas.drawPath(p.contorno, Paint()..color = base);
    canvas.save();
    canvas.clipPath(p.contorno);
    void camada(ui.Vertices v, double forca, BlendMode modo) {
      if (forca <= 0) return;
      canvas.saveLayer(
        area,
        Paint()
          ..blendMode = modo
          ..color = Colors.black.withValues(alpha: forca),
      );
      canvas.drawVertices(v, BlendMode.dst, Paint());
      canvas.restore();
    }

    camada(p.sombra, f.sombra, BlendMode.multiply);
    camada(p.brilho, f.brilho, BlendMode.screen);
    canvas.restore();
  }

  /// Parte de dentro das costas, que aparece pela abertura da gola.
  void _interior(Canvas canvas, _Modelo m, _Forca f, Color base) {
    canvas.save();
    canvas.clipPath(m.abertura!);
    final r = m.abertura!.getBounds();
    canvas.drawRect(r, Paint()..color = base);
    canvas.drawRect(
      r,
      Paint()
        ..blendMode = BlendMode.multiply
        ..shader = ui.Gradient.linear(r.topCenter, r.bottomCenter, [
          Colors.black.withValues(alpha: .30 * f.sombra),
          Colors.black.withValues(alpha: .62 * f.sombra),
          Colors.black.withValues(alpha: .80 * f.sombra),
        ], [0, .45, 1]),
    );
    // ribana de trás, do avesso, e a fita de limpeza logo abaixo
    canvas.drawPath(m.ribanaFundo!, Paint()..color = Color.lerp(base, Colors.white, .12 * f.brilho)!);
    canvas.drawPath(m.ribanaFundo!, Paint()..color = Colors.black.withValues(alpha: .20 * f.sombra));
    canvas.drawPath(m.fundoLinha!, _traco(Colors.black.withValues(alpha: .28 * f.sombra), .9, borrao: .35));
    canvas.drawPath(m.fundoLinha!, _traco(Colors.white.withValues(alpha: .20 * f.brilho + .03), .10));
    // a frente da gola faz sombra para dentro
    canvas.drawPath(m.golaDentro, _traco(Colors.black.withValues(alpha: .55 * f.sombra), 2.2, borrao: .9));
    canvas.restore();
  }

  void _costuras(Canvas canvas, _Modelo m, _Forca f) {
    final escuro = Colors.black.withValues(alpha: f.costura);
    final claro = Colors.white.withValues(alpha: .08 + .18 * f.brilho);
    // cava e ombro: sulco com a borda de baixo pegando luz
    for (final p in [m.cavas, m.costuraOmbro]) {
      canvas.drawPath(p, _traco(Colors.black.withValues(alpha: .35 * f.costura), .9, borrao: .35));
      canvas.drawPath(p.shift(const Offset(.10, .13)), _traco(claro, .11));
      canvas.drawPath(p, _traco(escuro, .09));
    }
    canvas.drawPath(m.vincos, _traco(Colors.black.withValues(alpha: .4 * f.costura), .5, borrao: .28));
    canvas.drawPath(m.pespontos.shift(const Offset(.05, .08)), _traco(claro, .07));
    canvas.drawPath(m.pespontos, _traco(Colors.black.withValues(alpha: .75 * f.costura), .08));
  }

  void _gola(Canvas canvas, _Modelo m, _Forca f, Color base) {
    // a ribana assenta sobre o corpo
    canvas.drawPath(m.golaFora, _traco(Colors.black.withValues(alpha: .45 * f.sombra), 1.1, borrao: .5));
    canvas.drawPath(m.ribana, Paint()..color = base);
    canvas.save();
    canvas.clipPath(m.ribana);
    canvas.drawPath(m.ribana, Paint()..color = Colors.white.withValues(alpha: .34 * f.brilho));
    canvas.drawPath(m.ribana, Paint()..color = Colors.black.withValues(alpha: .10 * f.sombra));
    canvas.drawPath(m.canelado, _traco(Colors.black.withValues(alpha: .22 * f.costura), .10));
    canvas.drawPath(m.golaFora, _traco(Colors.black.withValues(alpha: .42 * f.sombra), 1.0, borrao: .4));
    canvas.drawPath(m.golaDentro, _traco(Colors.black.withValues(alpha: .30 * f.sombra), .7, borrao: .3));
    canvas.restore();
    canvas.drawPath(m.golaFora, _traco(Colors.black.withValues(alpha: f.costura), .09));
    if (m.abertura != null) canvas.drawPath(m.golaDentro, _traco(Colors.white.withValues(alpha: .10 + .3 * f.brilho), .10));
  }

  /// Luz de recorte: separa a malha escura do fundo escuro; na clara, fecha o contorno com sombra.
  void _contorno(Canvas canvas, _Modelo m, _Forca f) {
    if (cor.escura) {
      canvas.drawPath(m.silhueta, _traco(Colors.white.withValues(alpha: .10), .9, borrao: .35, modo: BlendMode.screen));
      canvas.drawPath(m.silhueta, _traco(Colors.white.withValues(alpha: .20), .12, modo: BlendMode.screen));
    } else {
      canvas.drawPath(m.silhueta, _traco(Colors.black.withValues(alpha: .16), .8, borrao: .35));
    }
  }
}

/// Pinta a camiseta uma vez, na resolução da tela, e reaproveita a imagem. Sem isto, cada
/// quadro do arraste do logo refaria malhas e desfoques da peça inteira.
class _CamisetaPronta extends CustomPainter {
  final CamisetaPainter camiseta;
  final double densidade;
  const _CamisetaPronta(this.camiseta, this.densidade);

  static const _guardar = 6;
  static const _sobra = .08; // a sombra desce um pouco além do quadro; sem isto ela acaba numa linha reta
  static final _prontas = <(String, Face, int, int), ui.Image>{};

  @override
  bool shouldRepaint(_CamisetaPronta old) => old.densidade != densidade || camiseta.shouldRepaint(old.camiseta);

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final w = (size.width * densidade).ceil(), h = (size.height * (1 + _sobra) * densidade).ceil();
    final chave = (camiseta.cor.id, camiseta.face, w, h);
    // tirar e pôr de novo mantém as usadas por último no fim da fila
    final im = _prontas.remove(chave) ?? _fazer(size, w, h);
    _prontas[chave] = im;
    while (_prontas.length > _guardar) {
      _prontas.remove(_prontas.keys.first)!.dispose();
    }
    canvas.drawImageRect(im, Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()), Rect.fromLTWH(0, 0, w / densidade, h / densidade), Paint()..filterQuality = FilterQuality.medium);
  }

  ui.Image _fazer(Size size, int w, int h) {
    final rec = ui.PictureRecorder();
    final c = Canvas(rec)..scale(densidade);
    camiseta.paint(c, size);
    final p = rec.endRecording();
    final im = p.toImageSync(w, h);
    p.dispose();
    return im;
  }
}

/// Fundo de estúdio atrás da camiseta: cinza do tema mais claro no centro, para a malha
/// preta destacar e a branca não estourar.
class FundoEstudio extends StatelessWidget {
  final Widget child;
  const FundoEstudio({super.key, required this.child});
  static const luz = RadialGradient(center: Alignment(-.15, -.2), radius: .95, colors: [Tema.linhaForte, Tema.linha, Tema.superficie], stops: [0, .55, 1]);
  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(Tema.raio),
          gradient: luz,
        ),
        child: child,
      );
}
