// Palco: camiseta no fundo de estúdio com a área de impressão no lugar certo.
import 'package:material_ui/material_ui.dart';

import '../../core/mockup.dart';
import 'camiseta.dart';
import 'filme.dart';

class PalcoCamiseta extends StatelessWidget {
  final CorCamiseta cor;
  final Face face;
  const PalcoCamiseta({super.key, required this.cor, required this.face});

  @override
  Widget build(BuildContext context) {
    final area = areaImpressaoCm(face);
    return FundoEstudio(
      child: Padding(
        padding: const EdgeInsets.all(6),
        child: LayoutBuilder(builder: (c, k) {
          final escala = EscalaCamiseta(k.biggest);
          return Stack(children: [
            Positioned.fill(child: CamisetaBase(cor: cor, face: face)),
            Positioned.fromRect(
              rect: escala.retParaPx(area),
              child: FilmeDtf(larguraCm: area.width, alturaCm: area.height, escura: cor.escura),
            ),
          ]);
        }),
      ),
    );
  }
}
