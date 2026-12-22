// Palco: camiseta no fundo de estúdio, com a área de impressão e o logo no lugar certo.
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../core/mockup.dart';
import '../theme.dart';
import 'camiseta.dart';
import 'filme.dart';
import 'logo.dart';

/// Recorte usado para posicionar no celular: tronco inteiro, sem as mangas.
const kQuadroEditor = Rect.fromLTRB(-3, -3, 55, 55);

class PalcoCamiseta extends StatelessWidget {
  final CorCamiseta cor;
  final Face face;
  final LogoMockup? logo;
  final ui.Image? imagem;
  final Rect quadro;
  final Animation<double> cola;

  /// Troca de cor: a nova malha abre em círculo a partir de [origemCor] (posição na tela), sobre a anterior.
  final CorCamiseta? corAnterior;
  final Animation<double> revelacao;
  final Offset? origemCor;

  /// Nulos = só mostra, sem editar.
  final ValueChanged<LogoMockup>? onMudou;
  final ValueChanged<bool>? onGesto;
  final bool emGesto;

  /// Só camiseta e logo, sem fundo, filme nem medidas: é o que o cliente recebe.
  final bool limpo;

  const PalcoCamiseta({
    super.key,
    required this.cor,
    required this.face,
    this.logo,
    this.imagem,
    this.quadro = kQuadroCamiseta,
    this.cola = kAlwaysCompleteAnimation,
    this.corAnterior,
    this.revelacao = kAlwaysCompleteAnimation,
    this.origemCor,
    this.onMudou,
    this.onGesto,
    this.emGesto = false,
    this.limpo = false,
  });

  @override
  Widget build(BuildContext context) {
    final area = areaImpressaoCm(face);
    final l = logo, im = imagem;
    Widget fundo(Widget child) => limpo ? child : FundoEstudio(child: child);
    return fundo(
      ClipRect(
        clipBehavior: limpo ? Clip.none : Clip.hardEdge, // na imagem do cliente a sombra desce até o rodapé
        child: Padding(
          padding: const EdgeInsets.all(6),
          child: LayoutBuilder(builder: (c, k) {
            final escala = EscalaCamiseta(k.biggest, quadro: quadro);
            // malha e filme juntos: as marcas do filme mudam de tinta conforme a malha
            List<Widget> malha(CorCamiseta x) => [
                  Positioned.fromRect(rect: escala.retParaPx(kQuadroCamiseta), child: CamisetaBase(cor: x, face: face)),
                  if (!limpo)
                    Positioned.fromRect(
                      rect: escala.retParaPx(area),
                      child: FilmeDtf(
                        larguraCm: area.width,
                        alturaCm: area.height,
                        escura: x.escura,
                        reflexo: corHex(x.hex).computeLuminance() > .8 ? 1 : .4,
                        mostrarTamanho: l == null,
                      ),
                    ),
                ];
            // As camadas têm chave porque a guia entra e sai no meio do arraste: sem ela, o editor
            // seria recriado e o gesto morreria.
            return Stack(clipBehavior: Clip.none, children: [
              if (corAnterior != null && corAnterior!.id != cor.id)
                Positioned.fill(key: const ValueKey('anterior'), child: ExcludeSemantics(child: Stack(clipBehavior: Clip.none, children: malha(corAnterior!)))),
              Positioned.fill(
                key: const ValueKey('malha'),
                child: ClipPath(
                  clipBehavior: revelacao.value < 1 ? Clip.antiAlias : Clip.none,
                  clipper: _Circulo(revelacao, () => (c.findRenderObject() as RenderBox?)?.globalToLocal(origemCor ?? Offset.zero), origemCor != null),
                  child: Stack(clipBehavior: Clip.none, children: malha(cor)),
                ),
              ),
              if (l != null && im != null) Positioned.fill(key: const ValueKey('logo'), child: CamadaLogo(logo: l, imagem: im, cor: cor, escala: escala, cola: cola, solto: emGesto)),
              if (l != null && im == null)
                Positioned.fromRect(key: const ValueKey('abrindo'), rect: escala.retParaPx(area), child: const Center(child: SizedBox.square(dimension: 28, child: CircularProgressIndicator(strokeWidth: 3)))),
              if (l != null && emGesto && _noCentro(l)) _guia(escala, area),
              if (l != null && !limpo) _medida(escala, l, k.biggest),
              if (l != null && im != null && onMudou != null) Positioned.fill(key: const ValueKey('editor'), child: EditorLogo(logo: l, escala: escala, onMudou: onMudou!, onGesto: onGesto ?? (_) {})),
            ]);
          }),
        ),
      ),
    );
  }

  bool _noCentro(LogoMockup l) => (l.xCm + l.larguraCm / 2 - AreaImpressao.de(l.face).centroX).abs() < .02;

  /// Linha do centro da área, visível só enquanto o logo está alinhado a ela.
  Widget _guia(EscalaCamiseta escala, Rect area) {
    final r = escala.retParaPx(area);
    return Positioned(
      key: const ValueKey('guia'),
      left: r.center.dx - 1,
      top: r.top - 10,
      width: 2,
      height: r.height + 20,
      child: const IgnorePointer(child: ColoredBox(color: Tema.magenta)),
    );
  }

  /// Tamanho em Anton, abaixo do logo (acima, se não couber).
  Widget _medida(EscalaCamiseta escala, LogoMockup l, Size s) {
    final r = escala.retParaPx(retanguloDoLogo(l));
    const alt = 26.0, folga = 14.0;
    final embaixo = r.bottom + folga + alt <= s.height;
    return Positioned(
      key: const ValueKey('medida'),
      left: r.center.dx - 90,
      width: 180,
      top: embaixo ? r.bottom + folga : math.max(0, r.top - folga - alt),
      height: alt,
      child: IgnorePointer(
        child: Center(
          child: ExcludeSemantics(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(color: Tema.fundo.withValues(alpha: .86), borderRadius: BorderRadius.circular(3)),
              child: Text(tamanhoDoLogo(l), style: Tema.numero(16)),
            ),
          ),
        ),
      ),
    );
  }
}

class _Circulo extends CustomClipper<Path> {
  final Animation<double> v;
  final Offset? Function() origem;
  final bool temOrigem;
  _Circulo(this.v, this.origem, this.temOrigem) : super(reclip: v);
  @override
  Path getClip(Size size) {
    if (v.value >= 1) return Path()..addRect(const Rect.fromLTRB(-5000, -5000, 5000, 5000));
    final bruta = temOrigem ? origem() ?? size.center(Offset.zero) : size.center(Offset.zero);
    // a bolinha fica fora do palco: o círculo nasce no ponto da borda mais perto dela
    final o = Offset(bruta.dx.clamp(0, size.width), bruta.dy.clamp(0, size.height));
    final raio = [size.topLeft(Offset.zero), size.topRight(Offset.zero), size.bottomLeft(Offset.zero), size.bottomRight(Offset.zero)].map((c) => (c - o).distance).reduce(math.max);
    return Path()..addOval(Rect.fromCircle(center: o, radius: raio * 1.05 * Curves.easeOutCubic.transform(v.value)));
  }

  @override
  bool shouldReclip(_Circulo old) => true;
}
