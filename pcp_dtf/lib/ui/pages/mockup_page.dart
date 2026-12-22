// Mockup: camiseta na tela com a área de impressão em tamanho real, para mostrar ao cliente.
import 'package:material_ui/material_ui.dart';

import '../../core/mockup.dart';
import '../../core/util.dart';
import '../mockup/camiseta.dart';
import '../mockup/filme.dart';
import '../mockup/palco.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// Cores oferecidas na tela.
const _kCoresNaTela = ['preto', 'branco'];

class MockupPage extends StatefulWidget {
  const MockupPage({super.key});
  @override
  State<MockupPage> createState() => _MockupPageState();
}

class _MockupPageState extends State<MockupPage> {
  Face face = Face.frente;
  String corId = _kCoresNaTela.first;

  @override
  Widget build(BuildContext context) {
    final cor = corCamiseta(corId);
    final semMov = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final palco = AnimatedSwitcher(
      duration: semMov ? Duration.zero : const Duration(milliseconds: 150),
      child: PalcoCamiseta(key: ValueKey((corId, face)), cor: cor, face: face),
    );

    if (telaLarga(context)) {
      return Padding(
        padding: const EdgeInsets.all(20),
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(child: _quadro(palco)),
          const SizedBox(width: 24),
          SizedBox(
            width: 300,
            child: SingleChildScrollView(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                const Cabecalho('Mockup'),
                ..._controles(),
              ]),
            ),
          ),
        ]),
      );
    }
    return Pagina(maxW: 640, children: [
      const Cabecalho('Mockup'),
      AspectRatio(aspectRatio: kQuadroCamiseta.width / (kQuadroCamiseta.height + 2), child: _quadro(palco)),
      const SizedBox(height: 14),
      ..._controles(),
    ]);
  }

  Widget _quadro(Widget palco) => ClipRRect(
        borderRadius: BorderRadius.circular(Tema.raio),
        child: Column(children: [Expanded(child: SizedBox(width: double.infinity, child: palco)), const FaixaTintas()]),
      );

  List<Widget> _controles() {
    final a = AreaImpressao.de(face);
    return [
      SegmentedButton<Face>(
        showSelectedIcon: false,
        expandedInsets: EdgeInsets.zero,
        style: const ButtonStyle(visualDensity: VisualDensity.standard, padding: WidgetStatePropertyAll(EdgeInsets.symmetric(vertical: 16)), tapTargetSize: MaterialTapTargetSize.padded),
        segments: [for (final f in Face.values) ButtonSegment(value: f, label: Text(kNomeFace[f]!))],
        selected: {face},
        onSelectionChanged: (s) => setState(() => face = s.first),
      ),
      const SizedBox(height: 14),
      Wrap(spacing: 18, runSpacing: 10, children: [
        for (final id in _kCoresNaTela) _BolinhaMalha(cor: corCamiseta(id), escolhida: id == corId, onTap: () => setState(() => corId = id)),
      ]),
      const SizedBox(height: 14),
      Text(
        'A impressão ocupa até ${nf(a.larguraCm)} × ${nf(a.alturaCm)} cm e começa ${nf(a.yCm)} cm abaixo do ombro, na camiseta M.',
        style: const TextStyle(color: Tema.textoFraco, height: 1.4),
      ),
    ];
  }
}

/// Bolinha de cor da malha, com 48 px de toque e o nome ao lado.
class _BolinhaMalha extends StatelessWidget {
  final CorCamiseta cor;
  final bool escolhida;
  final VoidCallback onTap;
  const _BolinhaMalha({required this.cor, required this.escolhida, required this.onTap});
  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        selected: escolhida,
        label: 'Camiseta ${cor.nome}',
        excludeSemantics: true,
        onTap: onTap,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(24),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Container(
              width: 48,
              height: 48,
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: escolhida ? Tema.destaque : Colors.transparent, width: 3)),
              child: DecoratedBox(decoration: BoxDecoration(shape: BoxShape.circle, color: corHex(cor.hex), border: Border.all(color: Tema.linhaForte))),
            ),
            const SizedBox(width: 8),
            Text(cor.nome, style: Tema.rotulo(16, cor: escolhida ? Tema.texto : Tema.textoFraco)),
            const SizedBox(width: 8),
          ]),
        ),
      );
}
