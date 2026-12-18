// Dados de exemplo com 1 mês de história (só para a versão de demonstração "com histórico").
// Gera pedidos já produzidos nos últimos 30 dias, estoque com entradas e baixas, clientes,
// vendas, despesas, marcos e os pedidos em aberto já programados.
import 'dart:math';

import '../core/datas_comerciais.dart';
import '../core/engine.dart' as eng;
import '../core/estoque.dart' as est;
import '../core/models.dart';
import '../core/util.dart';
import '../ui/pages/clientes_page.dart' show clientesExemplo;
import '../ui/pages/produtos_page.dart' show produtosExemplo;
import 'repo.dart';

/// Avança [t] para o próximo minuto de expediente (seg–sex 08–12 e 13–17).
int _util(int t) {
  while (true) {
    final d = dt(t);
    final m = d.hour * 60 + d.minute;
    final dia = sod(t);
    if (d.weekday >= 6) {
      t = atMin(addDays(dia, 1), 8 * 60);
      continue;
    }
    if (m < 8 * 60) return atMin(dia, 8 * 60);
    if (m >= 12 * 60 && m < 13 * 60) return atMin(dia, 13 * 60);
    if (m >= 17 * 60) {
      t = atMin(addDays(dia, 1), 8 * 60);
      continue;
    }
    return t;
  }
}

/// Consome [min] minutos de expediente a partir de [t]; devolve o fim.
int _consome(int t, double min) {
  var resta = min;
  t = _util(t);
  while (resta > 0.001) {
    final d = dt(t);
    final m = d.hour * 60 + d.minute;
    final limite = m < 12 * 60 ? 12 * 60 : 17 * 60;
    final cabe = (limite - m).toDouble();
    if (resta <= cabe) return t + (resta * kMin).round();
    resta -= cabe;
    t = _util(atMin(sod(t), limite));
  }
  return t;
}

Map<String, List<Doc>> historicoExemplo(int agora) {
  final rnd = Random(7);
  final ini = eng.estadoInicial();
  final config = ini.config;
  final hoje = sod(agora);
  final inicio = addDays(hoje, -31);

  // ---- clientes (os de exemplo + alguns a mais)
  final clientes = clientesExemplo();
  Cliente cli(String id, String tipo, String nome, String cidade, String whats, String aniv) =>
      Cliente(id: id, tipo: tipo, nome: nome, cidade: cidade, whatsapp: whats, aniversario: aniv, criadoEm: inicio);
  clientes.addAll([
    cli('cli_ex7', 'PJ', 'Igreja Matriz São Roque', 'Boituva', '15991230707', '1951-08-16'),
    cli('cli_ex8', 'PF', 'Equipe de Paraquedismo Céu Azul', 'Boituva', '15991230808', '2010-${pad(dt(addDays(hoje, 4)).month)}-${pad(dt(addDays(hoje, 4)).day)}'),
    cli('cli_ex9', 'PF', 'Mariana Souza (formatura)', 'Tatuí', '15991230909', '2001-${pad(dt(addDays(hoje, 12)).month)}-${pad(dt(addDays(hoje, 12)).day)}'),
    cli('cli_ex10', 'PJ', 'Rodeio Clube Boituva', 'Boituva', '15991231010', '1998-09-06'),
  ]);
  for (final c in clientes) {
    c.criadoEm = inicio;
  }
  String nomeCli(Cliente c) => '${c.nome} (${c.cidade})';

  // ---- estoque: itens de exemplo + uma compra grande no começo do mês
  final ex = est.estoqueExemplo(agora);
  final itens = ex.itens;
  final movs = <Movimento>[...ex.movimentos];
  var nm = 0;
  void entrada(String item, double q, int quando, String obs) =>
      movs.add(Movimento(id: 'm_h${(++nm).toString().padLeft(3, '0')}', itemId: item, tipo: 'entrada', qtd: q, data: quando, obs: obs));
  final d0 = _util(atMin(inicio, 9 * 60));
  for (final (it, q) in [
    ('it_cam_pre_p', 30.0), ('it_cam_pre_m', 60.0), ('it_cam_pre_g', 60.0),
    ('it_cam_bra_p', 30.0), ('it_cam_bra_m', 60.0), ('it_cam_bra_g', 50.0),
    ('it_bone_trucker_pre', 20.0), ('it_xicara_bra_325', 24.0),
  ]) {
    entrada(it, q, d0, 'NF 9981 – compra do mês (malharia Sorocaba)');
  }
  entrada('it_filme_dtf_60', 100, d0, 'NF 4710 – rolo filme DTF 60 cm × 100 m');
  entrada('it_po_dtf', 2, d0, 'NF 4710 – pó DTF');
  entrada('it_tinta_bra_dtf', 1, d0, 'NF 4710 – tinta branca');

  // ---- pedidos já produzidos no último mês
  Aplicacao a(String l, double w, double h) => Aplicacao(l, w, h);
  final modelos = [
    ('Camiseta preta uniforme', 'it_cam_pre_m', [a('Frente', 10, 10), a('Costas', 25, 30)]),
    ('Camiseta branca evento', 'it_cam_bra_m', [a('Frente', 25, 30)]),
    ('Camiseta branca logo peito', 'it_cam_bra_g', [a('Frente', 10, 10)]),
    ('Boné trucker bordado DTF', 'it_bone_trucker_pre', [a('Frente', 8, 6)]),
    ('Camiseta preta equipe', 'it_cam_pre_g', [a('Frente', 10, 10), a('Manga', 7, 7)]),
    ('Xícara personalizada', 'it_xicara_bra_325', [a('Lateral', 8, 8)]),
    ('Camiseta do cliente (cliente trouxe as peças)', null, [a('Costas', 25, 30)]),
  ];
  const produtoDo = {
    'Camiseta preta uniforme': 'pr_cam_pre_fc',
    'Camiseta branca evento': 'pr_cam_bra_g',
    'Camiseta branca logo peito': 'pr_cam_bra_f',
    'Boné trucker bordado DTF': 'pr_bone',
    'Xícara personalizada': 'pr_xicara',
    'Camiseta do cliente (cliente trouxe as peças)': 'pr_cliente',
  };
  final pedidos = <Pedido>[];
  final ops = <Op>[];
  final vendas = <FinVenda>[];
  var cursor = d0 + 30 * kMin;
  var n = 0, nop = 0;
  var prensa = 0;
  while (true) {
    final c = clientes[rnd.nextInt(clientes.length)];
    final (desc, item, apls) = modelos[rnd.nextInt(modelos.length)];
    final pecas = item == 'it_bone_trucker_pre' || item == 'it_xicara_bra_325' ? 6 + rnd.nextInt(8) : 10 + rnd.nextInt(26);
    final criado = _util(cursor - (1 + rnd.nextInt(2)) * kDiaMs);
    final p = Pedido(
      id: 'p_h${n + 1}',
      codigo: 'P-${(n + 1).toString().padLeft(4, '0')}',
      cliente: nomeCli(c),
      clienteId: c.id,
      descricao: desc,
      produtoId: produtoDo[desc],
      pecas: pecas,
      aplicacoes: apls.map((x) => Aplicacao(x.local, x.larguraCm, x.alturaCm)).toList(),
      prioridade: rnd.nextInt(5) == 0 ? 1 : 2,
      materiais: item == null ? [] : [MaterialPedido(item, pecas.toDouble())],
      criadoEm: criado < inicio ? inicio : criado,
      status: 'concluido',
    );
    var t = cursor;
    var seq = 0;
    for (final e in ini.etapas) {
      Maquina? m;
      if (e.recursoTipo == 'impressora') m = ini.maquinas.firstWhere((x) => x.id == 'imp1');
      if (e.recursoTipo == 'prensa') {
        final idP = prensa.isEven ? 'pr1' : 'pr2';
        prensa++;
        m = ini.maquinas.firstWhere((x) => x.id == idP);
      }
      final dur = eng.duracaoEtapa(p, e, m, config) * (0.9 + rnd.nextDouble() * 0.25);
      final s = _util(t), f = _consome(s, dur);
      ops.add(Op(
        id: 'o_h${++nop}',
        pedidoId: p.id,
        etapaId: e.id,
        seq: seq++,
        recursoTipo: e.recursoTipo,
        maquinaId: m?.id,
        inicio: s,
        fim: f,
        duracaoMin: dur.roundToDouble(),
        cargaOperador: m?.cargaOperador ?? (e.cargaOperador ?? 1),
        status: 'concluida',
        inicioReal: s,
        fimReal: f,
        feitas: p.pecas,
        travada: true,
      ));
      t = f;
    }
    if (t >= agora - 3 * 3600000) {
      ops.removeWhere((o) => o.pedidoId == p.id);
      break;
    }
    p.concluidoEm = t;
    final atraso = n == 4; // um pedido entregue com 1 dia de atraso, para ver como aparece
    p.prazo = ymd(addDays(sod(t), atraso ? -1 : 1 + rnd.nextInt(3)));
    pedidos.add(p);
    final preco = item == 'it_xicara_bra_325' ? 35.0 : (item == 'it_bone_trucker_pre' ? 45.0 : (item == null ? 18.0 : 38.0 + rnd.nextInt(9)));
    vendas.add(FinVenda(
      id: p.id,
      precoUnit: preco,
      desconto: pecas >= 25 ? 20 : 0,
      frete: c.cidade == 'Boituva' ? 0 : 25,
      formaPagamento: ['pix', 'pix', 'cartao', 'dinheiro', 'boleto'][rnd.nextInt(5)],
      recebido: t < agora - 4 * kDiaMs,
      recebidoEm: t < agora - 4 * kDiaMs ? ymd(addDays(t, 1)) : null,
    ));
    n++;
    cursor = _consome(t, (3 + rnd.nextInt(7)) * 60.0); // tempo livre entre pedidos (orçamentos, arte, atendimento)
  }

  // baixa do estoque de cada pedido pronto, na hora em que ficou pronto
  var e = eng.Estado(
      config: config, operadores: ini.operadores, maquinas: ini.maquinas, etapas: ini.etapas, pedidos: pedidos, ops: ops, itensEstoque: itens, movimentos: movs);
  for (final p in pedidos) {
    e.movimentos.addAll(est.baixarPedido(e, p.id, p.concluidoEm!));
  }
  // reposição no meio do mês
  entrada('it_cam_pre_m', 40, _util(atMin(addDays(hoje, -12), 10 * 60)), 'NF 10512 – reposição camisetas');
  entrada('it_cam_bra_m', 40, _util(atMin(addDays(hoje, -12), 10 * 60)), 'NF 10512 – reposição camisetas');
  entrada('it_cam_pre_g', 30, _util(atMin(addDays(hoje, -12), 10 * 60)), 'NF 10512 – reposição camisetas');
  entrada('it_bone_trucker_pre', 20, _util(atMin(addDays(hoje, -12), 10 * 60)), 'NF 2331 – bonés trucker');

  // ---- pedidos em aberto (os de exemplo, renumerados depois dos antigos) + programação
  final abertos = eng.exemplos(agora);
  for (final (i, p) in abertos.indexed) {
    p.codigo = 'P-${(n + i + 1).toString().padLeft(4, '0')}';
    p.clienteId = clientes[i].id;
    p.criadoEm = agora - (abertos.length - i) * 6 * 3600000;
  }
  abertos[0].materiais = [MaterialPedido('it_cam_pre_m', 20)];
  abertos[0].produtoId = 'pr_cam_pre_fc';
  abertos[1].produtoId = 'pr_cam_bra_g';
  abertos[1].materiais = [MaterialPedido('it_cam_bra_m', 30)];
  abertos[1].marcos = [MarcoPedido(id: 'mk_h1', tipoId: 'entrega', data: abertos[1].prazo!, hora: '10:00', obs: 'Entregar na padaria antes do almoço')];
  abertos[4].marcos = [MarcoPedido(id: 'mk_h2', tipoId: 'transporte', data: ymd(eng.fimPrevisto(e, abertos[4].id) ?? addDays(hoje, 8)), hora: '16:00')];
  pedidos.addAll(abertos);
  e = e.comPedidos(pedidos);
  final r = eng.programar(e, agora);
  final comOp = r.ops.map((o) => o.pedidoId).toSet();
  for (final p in abertos) {
    if (comOp.contains(p.id)) p.status = 'programado';
    final f = r.ops.where((o) => o.pedidoId == p.id).fold<int>(0, (m, o) => max(m, o.fim));
    if (p.id == abertos[4].id && f > 0) p.marcos.first.data = ymd(addDays(sod(f), 1));
  }
  vendas.add(FinVenda(id: abertos[0].id, precoUnit: 42, formaPagamento: 'pix'));
  vendas.add(FinVenda(id: abertos[1].id, precoUnit: 39, desconto: 30, formaPagamento: 'boleto'));
  vendas.add(FinVenda(id: abertos[3].id, precoUnit: 44, formaPagamento: 'cartao'));

  // ---- marcos soltos: coleta da transportadora toda sexta
  final marcos = <Marco>[];
  for (var i = 0; i < 3; i++) {
    var d = addDays(hoje, i * 7);
    while (dow(d) != 5) {
      d = addDays(d, 1);
    }
    marcos.add(Marco(id: 'mk_col$i', tipoId: 'transporte', titulo: 'Coleta da transportadora', data: ymd(d), hora: '15:00', obs: 'Deixar as caixas na recepção'));
  }

  // ---- financeiro
  final mesIni = ymd(inicio).substring(0, 7);
  final pr = FinParams({'inicio': mesIni});
  final despesas = <FinDespesa>[
    FinDespesa(id: 'd_aluguel', data: '$mesIni-05', descricao: 'Aluguel da sala', categoria: 'aluguel', valor: 900, recorrente: true, forma: 'pix', pago: true),
    FinDespesa(id: 'd_internet', data: '$mesIni-10', descricao: 'Internet', categoria: 'outros', valor: 110, recorrente: true, forma: 'boleto', pago: true),
    FinDespesa(id: 'd_mei', data: '$mesIni-20', descricao: 'Contador', categoria: 'impostos', valor: 150, recorrente: true, forma: 'pix', pago: true),
    FinDespesa(id: 'd_insta', data: ymd(addDays(inicio, 3)), descricao: 'Anúncio no Instagram', categoria: 'marketing', valor: 120, forma: 'cartao', pago: true),
    FinDespesa(id: 'd_luz1', data: ymd(addDays(hoje, -6)), descricao: 'Conta de luz', categoria: 'energia', valor: 238.40, forma: 'boleto', pago: true),
    FinDespesa(id: 'd_manut', data: ymd(addDays(hoje, -9)), descricao: 'Limpeza da cabeça de impressão', categoria: 'manutencao', valor: 85, forma: 'pix', pago: true),
  ];
  final custos = <FinCusto>[
    for (final (id, v) in [
      ('it_cam_pre_p', 16.5), ('it_cam_pre_m', 16.5), ('it_cam_pre_g', 17.5),
      ('it_cam_bra_p', 15.0), ('it_cam_bra_m', 15.0), ('it_cam_bra_g', 16.0),
      ('it_bone_trucker_pre', 14.0), ('it_xicara_bra_325', 9.5),
      ('it_filme_dtf_60', 14.0), ('it_po_dtf', 90.0), ('it_tinta_bra_dtf', 120.0),
      ('it_est_padaria_frente', 1.2), ('it_est_auto_center_costas', 3.5),
    ])
      FinCusto(id: id, custoUnit: v),
  ];

  return {
    Col.config: [config],
    Col.operadores: ini.operadores,
    Col.maquinas: ini.maquinas,
    Col.etapas: ini.etapas,
    Col.pedidos: pedidos,
    Col.ops: r.ops,
    Col.itensEstoque: itens,
    Col.movimentos: e.movimentos,
    Col.marcos: marcos,
    Col.clientes: clientes,
    Col.produtos: produtosExemplo(),
    Col.datasComerciais: [for (final d in kDatasPadrao) DataComercial.fromJson(d.toJson())],
    Col.finDespesas: despesas,
    Col.finVendas: vendas,
    Col.finCustos: custos,
    Col.finConfig: [pr],
  };
}
