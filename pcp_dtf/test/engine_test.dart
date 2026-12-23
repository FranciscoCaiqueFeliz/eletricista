import 'package:flutter_test/flutter_test.dart';
import 'package:pcp_dtf/core/documentos.dart';
import 'package:pcp_dtf/core/datas_comerciais.dart';
import 'package:pcp_dtf/core/engine.dart';
import 'package:pcp_dtf/core/estoque.dart';
import 'package:pcp_dtf/core/financeiro_calc.dart';
import 'package:pcp_dtf/core/models.dart';
import 'package:pcp_dtf/core/util.dart';

void main() {
  // segunda-feira 04/01/2027, 07:00
  final agora = DateTime(2027, 1, 4, 7).millisecondsSinceEpoch;

  Estado base() {
    final e = estadoInicial();
    e.pedidos = exemplos(agora);
    return e;
  }

  test('demanda e duração seguem as fórmulas', () {
    final e = estadoInicial();
    final p = Pedido(id: 'x', codigo: 'P-1', pecas: 30, aplicacoes: [Aplicacao('Frente', 10, 10), Aplicacao('Costas', 25, 30)], criadoEm: 0);
    final d = demanda(p, e.config);
    expect(d.areaCm2, 30 * (100 + 750));
    expect(d.aplicacoesTotal, 60);
    // montagem em 58 cm úteis: 15 fileiras de 2 costas e 6 de 5 frentes, folga de 1 cm entre elas e faixa de 1,2 cm
    expect(d.metrosFilme, r2((15 * 30 + 6 * 10 + 20 * 1 + 1.2) / 100));
    // não cabe no filme: volta à estimativa por área, com 10% de perda
    expect(demanda(p.copy()..aplicacoes = [Aplicacao('Costas', 60, 70)], e.config).metrosFilme, r2(30 * 4200 / 5800 * 1.10));
    // impressora: setup 15 + 15 min/m × 5,31 m = 94,7 -> 95
    expect(duracaoEtapa(p, e.etapas[1], e.maquinas[0], e.config), 95);
    // prensa: setup 10 + 1 min × 60 aplicações = 70 -> 70 (múltiplo de 5)
    expect(duracaoEtapa(p, e.etapas[4], e.maquinas[1], e.config), 70);
  });

  test('programar encaixa todos os exemplos sem conflitos', () {
    final e = base();
    final r = programar(e, agora);
    final etapasPorPedido = {for (final p in e.pedidos) p.id: e.etapas.where((x) => !p.etapasPuladas.contains(x.id)).length};
    expect(r.ops.length, etapasPorPedido.values.reduce((a, b) => a + b));
    final v = validar(e.comOps(r.ops));
    expect(v, isEmpty, reason: v.map((c) => c.msg).join('\n'));
    // nada antes do início do turno (08:00) nem no almoço
    for (final o in r.ops) {
      final m = minDoDia(o.inicio);
      expect(m >= 8 * 60 && m < 17 * 60, isTrue);
      expect(m >= 12 * 60 && m < 13 * 60, isFalse);
    }
  });

  test('operação travada é respeitada e as outras desviam', () {
    final e = base();
    final r1 = programar(e, agora);
    final alvo = r1.ops.firstWhere((o) => o.recursoTipo == 'prensa').copy()
      ..travada = true
      ..inicio = DateTime(2027, 1, 6, 9).millisecondsSinceEpoch;
    alvo.fim = fimDe(e, alvo, alvo.inicio);
    final e2 = e.comOps([alvo]);
    final r2 = programar(e2, agora);
    final mantida = r2.ops.firstWhere((o) => o.id == alvo.id);
    expect(mantida.inicio, alvo.inicio);
    expect(validar(e2.comOps(r2.ops)).where((c) => c.tipo == 'sobreposicao'), isEmpty);
  });

  test('estoque: reserva, faltas e baixa', () {
    final e = base();
    final ex = estoqueExemplo(agora);
    e.itensEstoque = ex.itens;
    e.movimentos = ex.movimentos;
    final s = saldos(e);
    final filme = s.firstWhere((x) => x.item.id == 'it_filme_dtf_60');
    expect(filme.saldo, 82.5); // ajuste de inventário substitui o saldo
    expect(filme.reservado, greaterThan(0));
    final baixa = baixarPedido(e, 'p_ex1', agora);
    expect(baixa.single.itemId, 'it_filme_dtf_60');
    e.movimentos = [...e.movimentos, ...baixa];
    expect(baixarPedido(e, 'p_ex1', agora), isEmpty, reason: 'não duplica a baixa');
  });

  test('CPF/CNPJ (inclusive alfanumérico)', () {
    expect(validarCPF('529.982.247-25'), isTrue);
    expect(validarCPF('111.111.111-11'), isFalse);
    expect(validarCNPJ(gerarCNPJ('112233440001')), isTrue);
    expect(validarCNPJ('12.ABC.345/01DE-35'), isTrue);
    expect(formatarCampo('tel', '15991234567'), '(15) 99123-4567');
  });

  test('datas móveis', () {
    expect(pascoa(2027), '2027-03-28');
    expect(dataDaRegra(Regra(tipo: 'movel', chave: 'maes'), 2027), '2027-05-09');
    expect(dataDaRegra(Regra(tipo: 'movel', chave: 'blackfriday'), 2027), '2027-11-26');
  });

  test('financeiro: preço sugerido e retorno', () {
    final e = base();
    final f = FinCtx(e, [], [], [], FinParams());
    final c = calcular(f, pedidoReferencia());
    expect(c.precoUnit, isNotNull);
    expect(c.precoUnit!, greaterThan(c.base / c.pecas));
    final o = objetivo(f, linhasPedidos(f));
    expect(o.falta, greaterThan(0));
    expect(investimentoPago(f, '2027-02'), 6000); // 4 parcelas de 3.000 a partir de jan/27
  });

  test('produto preenche o pedido e troca a peça base', () {
    final camiseta = Produto(id: 'a', nome: 'Camiseta', pecaItemId: 'cam', aplicacoes: [Aplicacao('Frente', 10, 10)], precoVenda: 40, precoVenda50: 35);
    final bone = Produto(id: 'b', nome: 'Boné', pecaItemId: 'bone', aplicacoes: [Aplicacao('Frente', 10, 6)], etapasPuladas: ['prensagem']);
    final p = Pedido(id: 'p', codigo: 'P-1', cliente: 'x', pecas: 20, criadoEm: 0, materiais: [MaterialPedido('filme', 2)]);
    camiseta.aplicarEm(p);
    expect(p.descricao, 'Camiseta');
    expect(p.materiais.map((m) => m.itemId), ['cam', 'filme']);
    bone.aplicarEm(p, camiseta);
    expect(p.descricao, 'Boné');
    expect(p.materiais.map((m) => m.itemId), ['bone', 'filme']);
    expect(p.etapasPuladas, ['prensagem']);
    expect(camiseta.precoPara(49), 40);
    expect(camiseta.precoPara(50), 35);
  });
}
