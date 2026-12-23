// Histórico da montagem: o que foi para o RIP em cada semana.
import 'package:material_ui/material_ui.dart';

import '../../core/montagem.dart';
import '../../core/util.dart';
import '../../state/app_state.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'comum.dart';

class HistoricoMontagem extends StatelessWidget {
  final AppState s;
  const HistoricoMontagem({super.key, required this.s});
  @override
  Widget build(BuildContext context) {
    final semanas = historicoSemanal(s.tiras), agora = agoraMs();
    if (semanas.isEmpty) return const Vazio(titulo: 'Sem histórico', texto: 'As semanas aparecem aqui depois da primeira tira enviada.');
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 80),
      itemCount: semanas.length,
      itemBuilder: (c, i) {
        final x = semanas[i], fim = addDays(x.inicio, 7);
        final esta = agora >= x.inicio && agora < fim;
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Secao(esta ? 'Esta semana' : '${dm(x.inicio)} a ${dm(addDays(x.inicio, 6))}'),
          Grade(minLargura: 150, children: [
            NumCard(titulo: 'Filme', valor: metros(x.previstoMm)),
            NumCard(titulo: 'Reimpresso', valor: metros(x.reimpressoMm), cor: x.reimpressoMm > 0 ? Tema.aviso : null),
            NumCard(titulo: 'Pedidos', valor: '${x.pedidos}'),
            NumCard(titulo: 'Estampas', valor: '${x.pecas}'),
            if (x.defeitos > 0) NumCard(titulo: 'Com defeito', valor: '${x.defeitos}', cor: Tema.aviso),
          ]),
        ]);
      },
    );
  }
}
