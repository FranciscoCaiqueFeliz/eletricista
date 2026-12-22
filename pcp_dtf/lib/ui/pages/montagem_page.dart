// Montagem do filme: a tira de agora, as enviadas ao RIP e o histórico por semana.
import 'package:material_ui/material_ui.dart';

import '../../data/repo.dart' show Col;
import '../../main.dart';
import '../montagem/comum.dart';
import '../montagem/enviadas.dart';
import '../montagem/historico.dart';
import '../montagem/tira_agora.dart';
import '../theme.dart';
import '../widgets/common.dart';

class MontagemPage extends StatefulWidget {
  const MontagemPage({super.key});
  @override
  State<MontagemPage> createState() => _MontagemPageState();
}

class _MontagemPageState extends State<MontagemPage> {
  int parte = 0;
  String? abrir;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    const cols = [Col.pedidos, Col.tiras];
    final Widget corpo;
    if (cols.any(s.falhouAoLer)) {
      corpo = const Vazio(titulo: 'A montagem não abriu', texto: 'Não foi possível ler os pedidos e as tiras. Confira a internet e abra o app de novo.');
    } else if (!cols.every(s.leu)) {
      corpo = const Center(child: CircularProgressIndicator());
    } else {
      corpo = switch (parte) {
        0 => TiraDeAgora(
            s: s,
            onEnviada: (t) => setState(() {
                  parte = 1;
                  abrir = t.id;
                })),
        1 => TirasEnviadas(key: ValueKey(abrir), s: s, abrir: abrir),
        _ => HistoricoMontagem(s: s),
      };
    }
    return ValueListenableBuilder(
      valueListenable: ocupadoMontagem,
      builder: (c, ocupado, tela) => Stack(fit: StackFit.expand, children: [
        AbsorbPointer(absorbing: ocupado != null, child: tela),
        if (ocupado != null)
          ColoredBox(
            color: Tema.fundo.withValues(alpha: .8),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                const CircularProgressIndicator(),
                const SizedBox(height: 20),
                Semantics(liveRegion: true, child: Text(ocupado, textAlign: TextAlign.center, style: Tema.titulo(24))),
              ]),
            ),
          ),
      ]),
      child: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: SegmentedButton<int>(
                showSelectedIcon: false,
                expandedInsets: EdgeInsets.zero,
                style: const ButtonStyle(
                    visualDensity: VisualDensity.standard, minimumSize: WidgetStatePropertyAll(Size(48, 48)), padding: WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 6))),
                segments: const [
                  ButtonSegment(value: 0, label: Text('Tira de agora')),
                  ButtonSegment(value: 1, label: Text('Enviadas')),
                  ButtonSegment(value: 2, label: Text('Histórico')),
                ],
                selected: {parte},
                onSelectionChanged: (v) => setState(() {
                  parte = v.first;
                  abrir = null;
                }),
              ),
            ),
          ),
        ),
        Expanded(child: corpo),
      ]),
    );
  }
}
