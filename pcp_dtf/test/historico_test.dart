import 'package:flutter_test/flutter_test.dart';
import 'package:pcp_dtf/core/engine.dart' as eng;
import 'package:pcp_dtf/core/estoque.dart' as est;
import 'package:pcp_dtf/core/financeiro_calc.dart';
import 'package:pcp_dtf/core/models.dart';
import 'package:pcp_dtf/data/demo_historico.dart';
import 'package:pcp_dtf/data/repo.dart';

void main() {
  test('demonstração com 1 mês de histórico', () {
    final agora = DateTime(2026, 12, 17, 10).millisecondsSinceEpoch;
    final h = historicoExemplo(agora);
    final peds = h[Col.pedidos]!.cast<Pedido>();
    final e = eng.Estado(
      config: h[Col.config]!.first as Config,
      operadores: h[Col.operadores]!.cast(),
      maquinas: h[Col.maquinas]!.cast(),
      etapas: h[Col.etapas]!.cast(),
      pedidos: peds,
      ops: h[Col.ops]!.cast(),
      itensEstoque: h[Col.itensEstoque]!.cast(),
      movimentos: h[Col.movimentos]!.cast(),
    );
    final concl = peds.where((p) => p.status == 'concluido').length;
    final negativos = est.saldos(e).where((s) => s.saldo < 0).map((s) => s.item.nome).toList();
    // ignore: avoid_print
    print('pedidos ${peds.length} (concluídos $concl), ops ${e.ops.length}, movimentos ${e.movimentos.length}, conflitos ${eng.validar(e).map((c) => c.msg).take(3).toList()}, negativos $negativos');
    final f = FinCtx(e, h[Col.finDespesas]!.cast(), h[Col.finVendas]!.cast(), h[Col.finCustos]!.cast(), h[Col.finConfig]!.first as FinParams);
    final o = objetivo(f, linhasPedidos(f));
    // ignore: avoid_print
    print('peça deixa ${o.cp.valor.toStringAsFixed(2)}, recuperado ${o.recuperado.toStringAsFixed(0)}, retorno ${o.retorno}');
    expect(o.cp.valor, greaterThan(8));
    expect(concl, greaterThan(10));
    expect(negativos, isEmpty);
    expect(eng.validar(e), isEmpty);
  });
}
