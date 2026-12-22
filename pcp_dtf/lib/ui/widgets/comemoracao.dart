// Comemoração rápida quando o operador conclui uma etapa:
// um estouro de "gotas de tinta" ciano, magenta e amarelo e um FEITO! grande.
// Dura pouco mais de 1 segundo, não bloqueia toques e respeita "reduzir movimento".
import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../theme.dart';

void comemorar(BuildContext context, {String texto = 'FEITO!', String? sub}) {
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return;
  final semMov = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
  late OverlayEntry entrada;
  entrada = OverlayEntry(
    builder: (_) => _Comemoracao(texto: texto, sub: sub, semMovimento: semMov, aoTerminar: () => entrada.remove()),
  );
  overlay.insert(entrada);
}

class _Comemoracao extends StatefulWidget {
  final String texto;
  final String? sub;
  final bool semMovimento;
  final VoidCallback aoTerminar;
  const _Comemoracao({required this.texto, required this.sub, required this.semMovimento, required this.aoTerminar});
  @override
  State<_Comemoracao> createState() => _ComemoracaoState();
}

class _ComemoracaoState extends State<_Comemoracao> with SingleTickerProviderStateMixin {
  late final AnimationController c = AnimationController(
      vsync: this,
      animationBehavior: AnimationBehavior.preserve, // com "reduzir movimento" o Flutter encurtaria para um piscar; aqui o texto só fica parado
      duration: Duration(milliseconds: widget.semMovimento ? 900 : 1300));
  late final List<_Gota> gotas;

  @override
  void initState() {
    super.initState();
    final r = Random();
    const cores = [Tema.ciano, Tema.magenta, Tema.amarelo];
    gotas = widget.semMovimento
        ? const []
        : [
            for (var i = 0; i < 46; i++)
              _Gota(
                angulo: r.nextDouble() * 2 * pi,
                velocidade: .35 + r.nextDouble() * .55,
                tamanho: 6 + r.nextDouble() * 12,
                cor: cores[i % 3],
                giro: (r.nextDouble() - .5) * 8,
                quadrado: r.nextBool(),
              ),
          ];
    c.forward().whenComplete(widget.aoTerminar);
  }

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: AnimatedBuilder(
          animation: c,
          builder: (context, _) {
            final t = c.value;
            // texto: entra rápido, segura, some
            final escala = widget.semMovimento ? 1.0 : Curves.elasticOut.transform((t / .45).clamp(0, 1)) * .9 + .1;
            final opac = t < .75 ? 1.0 : (1 - (t - .75) / .25).clamp(0.0, 1.0);
            return Stack(children: [
              Positioned.fill(child: ColoredBox(color: Colors.black.withValues(alpha: .35 * opac))),
              Positioned.fill(child: CustomPaint(painter: _Pintor(gotas, t))),
              Center(
                child: Opacity(
                  opacity: opac,
                  child: Transform.scale(
                    scale: escala,
                    child: Transform.rotate(
                      angle: -.06,
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        Container(
                          padding: const EdgeInsets.fromLTRB(26, 10, 26, 14),
                          color: Tema.destaque,
                          child: FittedBox(
                            fit: BoxFit.scaleDown, // palavra comprida no celular encolhe em vez de quebrar
                            child: Text(widget.texto,
                                softWrap: false, style: Tema.titulo(76, cor: Tema.textoSobreDestaque).copyWith(decoration: TextDecoration.none)),
                          ),
                        ),
                        if (widget.sub != null)
                          Container(
                            margin: const EdgeInsets.only(top: 8),
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                            color: Tema.fundo,
                            child: Text(widget.sub!.toUpperCase(),
                                style: Tema.rotulo(20, cor: Tema.texto).copyWith(decoration: TextDecoration.none)),
                          ),
                      ]),
                    ),
                  ),
                ),
              ),
            ]);
          },
        ),
      );
}

class _Gota {
  final double angulo, velocidade, tamanho, giro;
  final Color cor;
  final bool quadrado;
  const _Gota({required this.angulo, required this.velocidade, required this.tamanho, required this.cor, required this.giro, required this.quadrado});
}

class _Pintor extends CustomPainter {
  final List<_Gota> gotas;
  final double t;
  _Pintor(this.gotas, this.t);

  @override
  void paint(Canvas canvas, Size size) {
    final centro = size.center(Offset.zero);
    final alcance = size.shortestSide * .75;
    final e = Curves.easeOutCubic.transform(t);
    final opac = t < .6 ? 1.0 : (1 - (t - .6) / .4).clamp(0.0, 1.0);
    for (final g in gotas) {
      final d = alcance * g.velocidade * e;
      final p = centro + Offset(cos(g.angulo) * d, sin(g.angulo) * d + 140 * t * t); // um pouco de gravidade
      final paint = Paint()..color = g.cor.withValues(alpha: opac);
      canvas.save();
      canvas.translate(p.dx, p.dy);
      canvas.rotate(g.giro * t);
      if (g.quadrado) {
        canvas.drawRect(Rect.fromCenter(center: Offset.zero, width: g.tamanho, height: g.tamanho * .6), paint);
      } else {
        canvas.drawCircle(Offset.zero, g.tamanho / 2, paint);
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_Pintor old) => old.t != t;
}
