// Prévia da tira em escala. O filme é desenhado em trechos dentro da rolagem da própria página:
// só existe o trecho que está na tela, e o dedo nunca fica preso numa caixa que rola sozinha.
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../core/montagem.dart';
import '../../core/util.dart';
import '../../state/app_state.dart';
import '../theme.dart';
import 'comum.dart';

const _kTrechoMm = 200;
const _kEsquerda = 58.0, _kDireita = 32.0; // código do pedido e nome do pedaço
const _kFilmeMax = 560.0;

/// Fileira com a posição dela na tira inteira.
class _Linha {
  final Bloco b;
  final Fileira f;
  final int yMm;
  const _Linha(this.b, this.f, this.yMm);
}

/// A tira pronta para desenhar: tudo com o y contado do começo dela.
class MapaTira {
  final Tira t;
  final List<int> inicios;
  final List<Pedaco> pedacos;
  final List<_Linha> _linhas;
  MapaTira(this.t)
      : inicios = t.iniciosMm,
        pedacos = t.pedacos.isNotEmpty ? t.pedacos : _dividir(t),
        _linhas = [
          for (final (k, y) in t.iniciosMm.indexed)
            for (final f in t.blocos[k].fileiras) _Linha(t.blocos[k], f, y + f.yMm),
        ];
  static List<Pedaco> _dividir(Tira t) {
    try {
      return dividirEmPedacos(t);
    } on StateError {
      return const [];
    }
  }

  int inicioDe(String pedidoId) => inicios[math.max(0, t.blocos.indexWhere((b) => b.pedidoId == pedidoId))];
}

/// px por mm.
double _escala(double largura, int filmeMm) => math.min(largura - _kEsquerda - _kDireita, _kFilmeMax) / filmeMm;

/// Altura na tela, em px, de [mm] do filme numa página com [largura].
double alturaPrevia(double largura, Tira t, int mm) => mm * _escala(largura, t.params.larguraMm);

class PreviaTira extends StatelessWidget {
  final AppState s;
  final MapaTira mapa;
  final ArtesPrevia artes;
  const PreviaTira({super.key, required this.s, required this.mapa, required this.artes});
  @override
  Widget build(BuildContext context) => SliverLayoutBuilder(builder: (c, k) {
        final e = _escala(k.crossAxisExtent, mapa.t.params.larguraMm), hoje = agoraMs();
        return SliverFixedExtentList(
          itemExtent: _kTrechoMm * e,
          delegate: SliverChildBuilderDelegate(childCount: (mapa.t.alturaMm / _kTrechoMm).ceil(), addSemanticIndexes: false, (c, i) {
            final de = i * _kTrechoMm, ate = de + _kTrechoMm;
            final linhas = [for (final l in mapa._linhas) if (l.yMm < ate && l.yMm + l.f.alturaMm > de) l];
            for (final p in {for (final l in linhas) for (final x in l.f.pecas) ?l.b.itens[x.item].artePath}) {
              artes.pedir(s, p);
            }
            return CustomPaint(size: Size.infinite, painter: _TrechoPainter(mapa, linhas, artes, de, e, hoje));
          }),
        );
      });
}

class _TrechoPainter extends CustomPainter {
  final MapaTira mapa;
  final List<_Linha> linhas;
  final ArtesPrevia artes;
  final int deMm, hoje;
  final double e;
  _TrechoPainter(this.mapa, this.linhas, this.artes, this.deMm, this.e, this.hoje) : super(repaint: artes);

  static final _textos = <(String, double, Color), TextPainter>{};
  static TextPainter _texto(String t, double tam, Color cor) {
    if (_textos.length > 300) _textos.clear();
    return _textos[(t, tam, cor)] ??= TextPainter(text: TextSpan(text: t, style: Tema.rotulo(tam, cor: cor).copyWith(letterSpacing: 0)), textDirection: TextDirection.ltr, maxLines: 1)..layout();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final t = mapa.t, larg = t.params.larguraMm * e, fim = t.alturaMm * e;
    final p = Paint();
    canvas.clipRect(Rect.fromLTRB(0, -1, size.width, size.height + 1), doAntiAlias: false); // 1 px por cima do vizinho: sem emenda à vista
    canvas.translate(0, -deMm * e); // daqui em diante o y é o da tira inteira
    final topo = deMm * e - 1, base = topo + size.height + 2;
    bool visivel(double a, double b) => b > topo && a < base;
    canvas.save();
    canvas.translate(_kEsquerda, 0);
    canvas.drawRect(Rect.fromLTRB(0, math.max(0, topo), larg, math.min(base, fim)), p..color = Tema.manual); // cinza médio: arte clara e escura aparecem

    // teste de bicos
    final h = t.params.testeBicosMm * e / 4;
    for (final (i, c) in const [Tema.ciano, Tema.magenta, Tema.amarelo, Tema.fundo].indexed) {
      canvas.drawRect(Rect.fromLTWH(0, t.params.margemMm * e + i * h, larg, h * .8), p..color = c);
    }

    for (final l in linhas) {
      for (final x in l.f.pecas) {
        _peca(canvas, l.b, x, Rect.fromLTWH(x.xMm * e, l.yMm * e, x.larguraMm * e, x.alturaMm * e));
      }
    }

    for (final (k, b) in t.blocos.indexed) {
      final y = mapa.inicios[k] * e;
      if (!visivel(y - 2, y + 40)) continue;
      final cor = b.vencido(hoje) ? Tema.ruim : Tema.destaque;
      canvas.drawRect(Rect.fromLTWH(0, y, larg, t.params.faixaMm * e), p..color = b.vencido(hoje) ? Tema.ruim : Tema.fundo);
      canvas.drawRect(Rect.fromLTWH(-_kEsquerda, y, _kEsquerda, 2), p..color = cor);
      _escreve(canvas, _texto(b.codigo, 14, cor), Offset(-_kEsquerda, y + 3), _kEsquerda - 6);
      _escreve(canvas, _texto(metros(mapa.inicios[k]), 12, Tema.textoFraco), Offset(-_kEsquerda, y + 19), _kEsquerda - 6);
    }

    for (final (i, d) in mapa.pedacos.indexed) {
      final y = d.deMm * e;
      if (!visivel(y - 2, y + 24)) continue;
      if (i > 0) {
        for (var x = 0.0; x < larg + _kDireita; x += 10) {
          canvas.drawRect(Rect.fromLTWH(x, y - 1, 6, 2), p..color = Tema.texto);
        }
      }
      _escreve(canvas, _texto('P${pad(i + 1)}', 14, Tema.texto), Offset(larg + 6, y + 3), _kDireita - 6);
    }
    canvas.restore();
  }

  void _escreve(Canvas canvas, TextPainter t, Offset o, double larg) {
    final f = math.min(1.0, larg / t.width);
    canvas.save();
    canvas.translate(o.dx, o.dy);
    canvas.scale(f);
    t.paint(canvas, Offset.zero);
    canvas.restore();
  }

  /// A mesma borda dura do arquivo: abaixo de 50% some, acima sai cheio. Sombra suave aparece aqui como vai imprimir.
  static const _bordaDura = ColorFilter.matrix([1, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 255, -127.5 * 255]);

  void _peca(Canvas canvas, Bloco b, PecaMontada x, Rect r) {
    final path = b.itens[x.item].artePath, im = path == null ? null : artes.de(path);
    if (im == null) {
      final falta = path == null ? 'SEM ARTE' : artes.falhou(path) ? 'NÃO ABRIU' : '';
      canvas.drawRect(r, Paint()..color = path == null ? Tema.superficie3 : Tema.linhaForte);
      final t = falta.isEmpty ? null : _texto(falta, 14, Tema.texto), f = t == null ? 0.0 : math.min(1.0, (r.width - 6) / t.width);
      if (t != null && f > .4 && r.height > t.height * f) {
        _escreve(canvas, t, r.center - Offset(t.width, t.height) * (f / 2), r.width - 6);
      }
    } else {
      final fonte = Rect.fromLTWH(0, 0, im.width.toDouble(), im.height.toDouble()), tinta = Paint()
        ..filterQuality = ui.FilterQuality.medium
        ..colorFilter = _bordaDura;
      if (x.girada) {
        // 90° no sentido do relógio, como no arquivo
        canvas.save();
        canvas.translate(r.right, r.top);
        canvas.rotate(math.pi / 2);
        canvas.drawImageRect(im, fonte, Rect.fromLTWH(0, 0, r.height, r.width), tinta);
        canvas.restore();
      } else {
        canvas.drawImageRect(im, fonte, r, tinta);
      }
    }
    if (x.estoque) {
      canvas.drawRect(
          r.inflate(1),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5
            ..color = Tema.ciano);
    }
  }

  @override
  bool shouldRepaint(_TrechoPainter o) => o.mapa != mapa || o.e != e || o.deMm != deMm || o.hoje ~/ kDiaMs != hoje ~/ kDiaMs;
}

/// Como ler o desenho.
class LegendaPrevia extends StatelessWidget {
  final Tira t;
  const LegendaPrevia(this.t, {super.key});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 4, bottom: 10),
        child: Text(
          'À esquerda, onde começa cada pedido. Linha tracejada: onde o arquivo é dividido.'
          '${t.blocos.any((b) => b.temEstoque) ? ' Contorno azul: peça de estoque.' : ''}',
          style: const TextStyle(fontSize: 14, color: Tema.textoFraco, height: 1.35),
        ),
      );
}
