// Estoque: saldo, reservas dos pedidos em aberto, faltas, baixa automática e exemplos.
import 'engine.dart';
import 'models.dart';
import 'util.dart';

bool _usaImpressao(Estado e, Pedido p) {
  if (p.etapasPuladas.contains('impressao')) return false;
  if (e.etapas.isNotEmpty && !e.etapas.any((x) => x.id == 'impressao')) return false;
  return true;
}

class Consumo {
  final String itemId;
  final double qtd;
  Consumo(this.itemId, this.qtd);
}

/// Consumo total do pedido: materiais + itens de filme com baixa automática (se o pedido imprime).
List<Consumo> consumoPedido(Estado e, Pedido p) {
  final acc = <String, double>{};
  void add(String id, double q) {
    if (id.isEmpty || q <= 0) return;
    acc[id] = (acc[id] ?? 0) + q;
  }

  for (final m in p.materiais) {
    add(m.itemId, m.qtd);
  }
  if (_usaImpressao(e, p)) {
    final autos = e.itensEstoque.where((it) => it.auto == 'filme' && it.ativo);
    if (autos.isNotEmpty) {
      final metros = demanda(p, e.config).metrosFilme;
      for (final it in autos) {
        add(it.id, metros);
      }
    }
  }
  return acc.entries.map((x) => Consumo(x.key, r2(x.value))).toList();
}

Map<String, double> _saldoPorItem(Estado e, [int? ateMs]) {
  final lista = e.movimentos.asMap().entries.where((x) => ateMs == null || x.value.data <= ateMs).toList()
    ..sort((a, b) => a.value.data != b.value.data ? a.value.data.compareTo(b.value.data) : a.key.compareTo(b.key));
  final saldo = <String, double>{};
  for (final x in lista) {
    final m = x.value;
    final atual = saldo[m.itemId] ?? 0;
    if (m.tipo == 'entrada') {
      saldo[m.itemId] = atual + m.qtd;
    } else if (m.tipo == 'saida') {
      saldo[m.itemId] = atual - m.qtd;
    } else if (m.tipo == 'ajuste') {
      saldo[m.itemId] = m.qtd;
    }
  }
  return saldo;
}

Set<String> _baixasFeitas(Estado e) =>
    {for (final m in e.movimentos) if (m.tipo == 'saida' && m.pedidoId != null) '${m.pedidoId}|${m.itemId}'};

class _Reserva {
  final Pedido pedido;
  final double qtd;
  _Reserva(this.pedido, this.qtd);
}

Map<String, List<_Reserva>> _reservasPorItem(Estado e) {
  final feitas = _baixasFeitas(e);
  final abertos = ordemPedidos(e.pedidos.where((p) => p.ativo).toList());
  final res = <String, List<_Reserva>>{};
  for (final p in abertos) {
    for (final c in consumoPedido(e, p)) {
      if (feitas.contains('${p.id}|${c.itemId}')) continue;
      res.putIfAbsent(c.itemId, () => []).add(_Reserva(p, c.qtd));
    }
  }
  return res;
}

class Saldo {
  final ItemEstoque item;
  final double saldo, reservado, disponivel, falta;
  final bool abaixoMinimo;
  Saldo(this.item, this.saldo, this.reservado, this.disponivel, this.falta, this.abaixoMinimo);
}

/// Saldo, reservado (pedidos em aberto) e disponível de cada item.
List<Saldo> saldos(Estado e) {
  final saldo = _saldoPorItem(e);
  final reservas = _reservasPorItem(e);
  return e.itensEstoque.map((it) {
    final s = r2(saldo[it.id] ?? 0);
    final reservado = r2((reservas[it.id] ?? []).fold<double>(0, (t, r) => t + r.qtd));
    final disp = r2(s - reservado);
    return Saldo(it, s, reservado, disp, r2(disp < 0 ? -disp : 0), disp < it.minimo);
  }).toList();
}

class Falta {
  final String itemId, nome, unidade;
  final double precisa, disponivel, falta;
  Falta(this.itemId, this.nome, this.unidade, this.precisa, this.disponivel, this.falta);
  String texto([Pedido? p]) => 'Falta ${nf(falta)} $unidade de $nome${p != null ? ' para ${p.codigo}' : ''}';
}

/// O que falta para o pedido, distribuindo o saldo entre os pedidos em aberto por prioridade e prazo.
List<Falta> faltasPedido(Estado e, String pedidoId) {
  final pedido = e.pedidos.where((p) => p.id == pedidoId).firstOrNull;
  if (pedido == null || !pedido.ativo) return [];
  final saldo = _saldoPorItem(e);
  final reservas = _reservasPorItem(e);
  final itens = {for (final it in e.itensEstoque) it.id: it};
  final out = <Falta>[];
  reservas.forEach((itemId, fila) {
    var restante = saldo[itemId] ?? 0;
    for (final r in fila) {
      if (r.pedido.id == pedidoId) {
        final disp = r2(restante < 0 ? 0 : restante);
        final falta = r2(r.qtd - disp < 0 ? 0 : r.qtd - disp);
        if (falta > 0) {
          final it = itens[itemId];
          out.add(Falta(itemId, it?.nome ?? itemId, it?.unidade ?? 'un', r.qtd, disp, falta));
        }
        break;
      }
      restante -= r.qtd;
    }
  });
  return out;
}

/// Saídas de baixa do pedido concluído (não duplica baixas já feitas).
List<Movimento> baixarPedido(Estado e, String pedidoId, int agora) {
  final pedido = e.pedidos.where((p) => p.id == pedidoId).firstOrNull;
  if (pedido == null) return [];
  final feitas = _baixasFeitas(e);
  final ref = pedido.codigo.isNotEmpty ? pedido.codigo : pedido.id;
  return consumoPedido(e, pedido)
      .where((c) => !feitas.contains('${pedido.id}|${c.itemId}'))
      .map((c) => Movimento(id: uid('m'), itemId: c.itemId, tipo: 'saida', qtd: c.qtd, data: agora, pedidoId: pedido.id, obs: 'Baixa do pedido $ref'))
      .toList();
}

/// Valida e cria um movimento manual. Lança [FormatException] com a mensagem para o usuário.
Movimento novoMovimento({required String itemId, required String tipo, required double? qtd, required int data, String obs = ''}) {
  if (itemId.isEmpty) throw const FormatException('Escolha o item do estoque.');
  if (!kTiposMov.containsKey(tipo)) throw const FormatException('Tipo de movimento inválido.');
  if (qtd == null || !qtd.isFinite) throw const FormatException('Informe a quantidade em número.');
  if (qtd < 0) throw const FormatException('A quantidade não pode ser negativa.');
  if (qtd == 0 && tipo != 'ajuste') {
    throw FormatException('A quantidade de ${tipo == 'entrada' ? 'entrada' : 'saída'} precisa ser maior que zero.');
  }
  return Movimento(id: uid('m'), itemId: itemId, tipo: tipo, qtd: r2(qtd), data: data, obs: obs);
}

/// Estoque de exemplo de uma estamparia pequena de Boituva.
({List<ItemEstoque> itens, List<Movimento> movimentos}) estoqueExemplo(int agora) {
  final b = dt(agora);
  int dia(int atras, int hora) => DateTime(b.year, b.month, b.day - atras, hora).millisecondsSinceEpoch;
  ItemEstoque item(String id, String nome, String cat, String un, double min, [String? auto, String obs = '']) =>
      ItemEstoque(id: id, nome: nome, categoria: cat, unidade: un, minimo: min, auto: auto, obs: obs);
  final itens = [
    item('it_cam_pre_p', 'Camiseta algodão preta P', 'produto', 'un', 10),
    item('it_cam_pre_m', 'Camiseta algodão preta M', 'produto', 'un', 15),
    item('it_cam_pre_g', 'Camiseta algodão preta G', 'produto', 'un', 15),
    item('it_cam_bra_p', 'Camiseta algodão branca P', 'produto', 'un', 10),
    item('it_cam_bra_m', 'Camiseta algodão branca M', 'produto', 'un', 15),
    item('it_cam_bra_g', 'Camiseta algodão branca G', 'produto', 'un', 15),
    item('it_bone_trucker_pre', 'Boné trucker preto', 'produto', 'un', 10),
    item('it_xicara_bra_325', 'Xícara branca 325 ml', 'produto', 'un', 12),
    item('it_filme_dtf_60', 'Filme DTF 60 cm', 'insumo', 'm', 20, 'filme', 'Rolo 60 cm × 100 m'),
    item('it_po_dtf', 'Pó DTF (hot melt)', 'insumo', 'kg', 1),
    item('it_tinta_bra_dtf', 'Tinta branca DTF', 'insumo', 'L', 0.5),
    item('it_est_padaria_frente', 'Estampa logo Padaria – frente 10×10', 'estampa', 'un', 0),
    item('it_est_auto_center_costas', 'Estampa Auto Center – costas 25×30', 'estampa', 'un', 0),
  ];
  var n = 0;
  Movimento mov(String itemId, String tipo, double qtd, int data, String obs) {
    n++;
    return Movimento(id: 'm_ex_${n.toString().padLeft(2, '0')}', itemId: itemId, tipo: tipo, qtd: qtd, data: data, obs: obs);
  }

  final movs = [
    mov('it_filme_dtf_60', 'entrada', 100, dia(14, 10), 'NF 4821 – rolo filme DTF 60 cm × 100 m'),
    mov('it_po_dtf', 'entrada', 2, dia(14, 10), 'NF 4821 – pó DTF 1 kg × 2'),
    mov('it_tinta_bra_dtf', 'entrada', 1, dia(14, 10), 'NF 4821 – tinta branca 1 L'),
    mov('it_cam_pre_p', 'entrada', 20, dia(12, 14), 'NF 10377 – malharia Sorocaba'),
    mov('it_cam_pre_m', 'entrada', 40, dia(12, 14), 'NF 10377 – malharia Sorocaba'),
    mov('it_cam_pre_g', 'entrada', 40, dia(12, 14), 'NF 10377 – malharia Sorocaba'),
    mov('it_cam_bra_p', 'entrada', 15, dia(12, 14), 'NF 10377 – malharia Sorocaba'),
    mov('it_cam_bra_m', 'entrada', 30, dia(12, 14), 'NF 10377 – malharia Sorocaba'),
    mov('it_cam_bra_g', 'entrada', 25, dia(12, 14), 'NF 10377 – malharia Sorocaba'),
    mov('it_bone_trucker_pre', 'entrada', 30, dia(9, 11), 'NF 2290 – bonés trucker'),
    mov('it_xicara_bra_325', 'entrada', 36, dia(9, 11), 'NF 7715 – 3 caixas com 12 xícaras'),
    mov('it_est_padaria_frente', 'entrada', 40, dia(7, 16), 'Sobra impressa do pedido anterior da padaria'),
    mov('it_est_auto_center_costas', 'entrada', 25, dia(5, 15), 'Filme impresso antecipado – Auto Center'),
    mov('it_cam_pre_m', 'saida', 4, dia(4, 10), 'Peças com defeito devolvidas ao fornecedor'),
    mov('it_filme_dtf_60', 'ajuste', 82.5, dia(3, 17), 'Inventário: medição do rolo'),
    mov('it_po_dtf', 'entrada', 1, dia(2, 9), 'NF 4902 – pó DTF 1 kg'),
  ];
  return (itens: itens, movimentos: movs);
}
