// Contas do financeiro (só sócios): custo de um pedido, preço sugerido, resultado do mês,
// custo fixo, retorno do investimento e quantas peças precisa vender.
import 'dart:math';

import 'engine.dart';
import 'models.dart';
import 'util.dart';

String mesAtual() => ymd(agoraMs()).substring(0, 7);
int idxMes(String k) => int.parse(k.substring(0, 4)) * 12 + int.parse(k.substring(5, 7)) - 1;
String deIdx(int i) => '${i ~/ 12}-${pad(i % 12 + 1)}';
String addMes(String k, int n) => deIdx(idxMes(k) + n);
int entreMeses(String a, String b) => idxMes(b) - idxMes(a);
String nomeMes(String k) => '${kMeses[int.parse(k.substring(5, 7)) - 1]} de ${k.substring(0, 4)}';
String curtoMes(String k) => '${kMeses[int.parse(k.substring(5, 7)) - 1].substring(0, 3)}/${k.substring(2, 4)}';
String? mesDe(String? s) => s != null && RegExp(r'^\d{4}-\d{2}').hasMatch(s) ? s.substring(0, 7) : null;

/// Tudo que as contas precisam.
class FinCtx {
  final Estado e;
  final List<FinDespesa> despesas;
  final List<FinVenda> vendas;
  final List<FinCusto> custos;
  final FinParams pr;
  FinCtx(this.e, this.despesas, this.vendas, this.custos, this.pr);

  double? custoItem(String id) => custos.where((c) => c.id == id).firstOrNull?.custoUnit;
  FinVenda? venda(String pid) => vendas.where((v) => v.id == pid).firstOrNull;

  /// Horas úteis do mês (para o custo da hora do operador).
  double horasMes() {
    final h0 = pr.n('horasMes');
    if (h0 > 0) return h0;
    final t = e.config.turno;
    final pausas = (t.pausas ?? []).fold<int>(0, (s, x) => s + max(0, hmToMin(x.fim) - hmToMin(x.inicio)));
    final minDia = max(0, hmToMin(t.fim) - hmToMin(t.inicio) - pausas);
    final h = minDia / 60 * t.dias.length * 52 / 12;
    return h > 0 ? h : 176;
  }
}

class CustoPedido {
  final int pecas;
  final double metros, areaM2, filme, tinta, po, pecaBase, outros, minTotal, minOper, minImp, minPrensa;
  final double rh, hMes, maoObra, energia, embalagem, perda, variavel, base, div;
  final bool usaImp, temProduto;
  final String origemPeca; // item | padrao | cliente
  final List<ItemEstoque> semCusto;
  final double? precoTotal, precoUnit;
  CustoPedido({
    required this.pecas,
    required this.metros,
    required this.areaM2,
    required this.usaImp,
    required this.filme,
    required this.tinta,
    required this.po,
    required this.pecaBase,
    required this.outros,
    required this.origemPeca,
    required this.semCusto,
    required this.temProduto,
    required this.minTotal,
    required this.minOper,
    required this.minImp,
    required this.minPrensa,
    required this.rh,
    required this.hMes,
    required this.maoObra,
    required this.energia,
    required this.embalagem,
    required this.perda,
    required this.variavel,
    required this.base,
    required this.div,
    required this.precoTotal,
    required this.precoUnit,
  });
}

/// Custo do pedido. [pecaCusto] = custo da peça base forçado (0 = cliente traz a peça; null = conforme o pedido).
/// Custo variável = filme + tinta + pó + peça base + outros materiais + energia + embalagem + perdas.
/// Mão de obra = (salário ÷ horas do mês) × minutos de atenção do operador.
/// Preço sugerido = (variável + mão de obra) ÷ (1 − impostos − cartão − margem).
CustoPedido calcular(FinCtx f, Pedido p, {double? pecaCusto}) {
  final pr = f.pr, e = f.e;
  final pecas = max(0, p.pecas);
  final etapas = e.etapas.where((x) => !p.etapasPuladas.contains(x.id)).toList();
  final usaImp = etapas.isEmpty || etapas.any((x) => x.recursoTipo == 'impressora');
  final d = demanda(p, e.config);
  final areaM2 = d.areaCm2 / 10000;
  final filme = usaImp ? d.metrosFilme * pr.n('filmeRm') : 0.0;
  final tinta = usaImp ? areaM2 * pr.n('tintaMlM2') / 1000 * pr.n('tintaRL') : 0.0;
  final po = usaImp ? areaM2 * pr.n('poGM2') / 1000 * pr.n('poRKg') : 0.0;
  var pecaBase = 0.0, outros = 0.0;
  var temProduto = false;
  final semCusto = <ItemEstoque>[];
  for (final m in p.materiais) {
    final it = e.itensEstoque.where((x) => x.id == m.itemId).firstOrNull;
    if (it == null || it.auto == 'filme') continue;
    final cu = f.custoItem(it.id);
    if (cu == null) semCusto.add(it);
    final v = m.qtd * (cu ?? 0);
    if (it.categoria == 'produto') {
      temProduto = true;
      pecaBase += v;
    } else {
      outros += v;
    }
  }
  var origem = 'item';
  if (!temProduto) {
    final cp = pecaCusto ?? (p.clienteTrazPeca ? 0.0 : pr.n('custoPecaPadrao'));
    pecaBase = pecas * cp;
    origem = pecaCusto == 0 || (pecaCusto == null && p.clienteTrazPeca) ? 'cliente' : 'padrao';
  }
  var minTotal = 0.0, minOper = 0.0, minImp = 0.0, minPrensa = 0.0;
  for (final et in etapas) {
    Maquina? mq;
    if (et.recursoTipo != null) {
      mq = e.maquinas.where((m) => m.ativa && m.tipo == et.recursoTipo).firstOrNull ?? e.maquinas.where((m) => m.tipo == et.recursoTipo).firstOrNull;
      if (mq == null) continue;
    }
    final dur = duracaoEtapa(p, et, mq, e.config);
    final carga = et.recursoTipo != null ? mq!.cargaOperador : (et.cargaOperador ?? 1);
    minTotal += dur;
    minOper += dur * carga;
    if (et.recursoTipo == 'impressora') minImp += dur;
    if (et.recursoTipo == 'prensa') minPrensa += dur;
  }
  final hMes = f.horasMes(), rh = pr.salarioOperador / hMes;
  final maoObra = minOper / 60 * rh;
  final energia = minImp / 60 * pr.n('energiaImpH') + minPrensa / 60 * pr.n('energiaPrensaH');
  final embalagem = pecas * pr.n('embalagemPeca');
  final perda = (filme + tinta + po + pecaBase + outros) * pr.n('perdaPct') / 100;
  final variavel = filme + tinta + po + pecaBase + outros + energia + embalagem + perda;
  final base = variavel + maoObra;
  final div = 1 - (pr.n('impostosPct') + pr.n('cartaoPct') + pr.n('margemPct')) / 100;
  final precoTotal = div > 0.05 && pecas > 0 ? base / div : null;
  return CustoPedido(
    pecas: pecas,
    metros: d.metrosFilme,
    areaM2: areaM2,
    usaImp: usaImp,
    filme: filme,
    tinta: tinta,
    po: po,
    pecaBase: pecaBase,
    outros: outros,
    origemPeca: origem,
    semCusto: semCusto,
    temProduto: temProduto,
    minTotal: minTotal,
    minOper: minOper,
    minImp: minImp,
    minPrensa: minPrensa,
    rh: rh,
    hMes: hMes,
    maoObra: maoObra,
    energia: energia,
    embalagem: embalagem,
    perda: perda,
    variavel: variavel,
    base: base,
    div: div,
    precoTotal: precoTotal,
    precoUnit: precoTotal == null ? null : precoTotal / pecas,
  );
}

class ComPreco {
  final double taxas, custoVar, custoTotal, lucro, contrib;
  ComPreco(this.taxas, this.custoVar, this.custoTotal, this.lucro, this.contrib);
}

/// Custos e lucro com um preço de venda (receita do pedido, sem frete).
ComPreco comPreco(CustoPedido c, double receita, FinParams pr, bool cartao) {
  final taxas = receita * (pr.n('impostosPct') + (cartao ? pr.n('cartaoPct') : 0)) / 100;
  final custoVar = c.variavel + taxas;
  return ComPreco(taxas, custoVar, custoVar + c.maoObra, receita - custoVar - c.maoObra, receita - custoVar);
}

bool cartaoDe(FinVenda? v) => v == null || v.formaPagamento.isEmpty || v.formaPagamento == 'cartao';

Pedido pedidoReferencia() => Pedido(
    id: '_ref',
    codigo: 'REF',
    pecas: 30,
    aplicacoes: [Aplicacao('Frente', 10, 10), Aplicacao('Costas', 25, 30)],
    criadoEm: 0);

String? mesDoPedido(Pedido p) {
  if (p.status == 'concluido' && p.concluidoEm != null) return ymd(p.concluidoEm!).substring(0, 7);
  return mesDe(p.prazo) ?? (p.criadoEm > 0 ? ymd(p.criadoEm).substring(0, 7) : null);
}

class LinhaPedido {
  final Pedido p;
  final CustoPedido c;
  final FinVenda? v;
  final bool temPreco, concl, recebido;
  final double receita, frete;
  final ComPreco? r;
  final String? mes;
  LinhaPedido(this.p, this.c, this.v, this.temPreco, this.receita, this.frete, this.r, this.mes, this.concl, this.recebido);
}

/// Uma linha por pedido (todos menos cancelados e orçamentos ainda não aprovados).
List<LinhaPedido> linhasPedidos(FinCtx f) => f.e.pedidos.where((p) => p.status != 'cancelado' && p.status != 'orcamento').map((p) {
      final c = calcular(f, p), v = f.venda(p.id);
      final temPreco = v != null && v.precoUnit > 0;
      final receita = temPreco ? max(0.0, v.precoUnit * c.pecas - v.desconto) : 0.0;
      final r = temPreco ? comPreco(c, receita, f.pr, cartaoDe(v)) : null;
      return LinhaPedido(p, c, v, temPreco, receita, v?.frete ?? 0, r, mesDoPedido(p), p.status == 'concluido', v?.recebido ?? false);
    }).toList();

double valorNoMes(FinDespesa d, String m) {
  final ini = mesDe(d.data);
  if (ini == null) return 0;
  if (!d.recorrente) return ini == m ? d.valor : 0;
  return m.compareTo(ini) >= 0 && (d.ate == null || m.compareTo(d.ate!) <= 0) ? d.valor : 0;
}

class OcorrenciaDespesa {
  final FinDespesa? d;
  final bool auto;
  final double valor;
  final String cat, desc;
  OcorrenciaDespesa(this.d, this.valor, this.cat, this.desc, {this.auto = false});
}

/// Despesas do mês, com o salário automático do operador (quando ligado e não lançado).
List<OcorrenciaDespesa> despesasDoMes(FinCtx f, String m) {
  final out = <OcorrenciaDespesa>[];
  for (final d in f.despesas) {
    final v = valorNoMes(d, m);
    if (v != 0) out.add(OcorrenciaDespesa(d, v, d.categoria, d.descricao.isNotEmpty ? d.descricao : (kCatDespesa[d.categoria] ?? 'Despesa')));
  }
  final pr = f.pr;
  if (pr.salarioAuto && pr.salarioOperador > 0 && m.compareTo(pr.inicio) >= 0 && !out.any((x) => x.cat == 'salario')) {
    out.add(OcorrenciaDespesa(null, pr.salarioOperador, 'salario', 'Salário do operador (automático)', auto: true));
  }
  return out;
}

class ResumoMes {
  final String m;
  final double receita, custoVar, despesas, parcelas, resultado;
  final int pecas, semPreco;
  final List<OcorrenciaDespesa> desp;
  ResumoMes(this.m, this.receita, this.custoVar, this.despesas, this.parcelas, this.resultado, this.pecas, this.semPreco, this.desp);
}

ResumoMes resumoMes(FinCtx f, String m, List<LinhaPedido> linhas) {
  final ls = linhas.where((l) => l.concl && l.mes == m).toList();
  final comP = ls.where((l) => l.temPreco).toList();
  final receita = comP.fold<double>(0, (s, l) => s + l.receita);
  final custoVar = comP.fold<double>(0, (s, l) => s + l.r!.custoVar);
  final desp = despesasDoMes(f, m);
  final despesas = desp.where((x) => x.cat != 'parcela').fold<double>(0, (s, x) => s + x.valor);
  final parcelas = desp.where((x) => x.cat == 'parcela').fold<double>(0, (s, x) => s + x.valor);
  final pecas = comP.fold<int>(0, (s, l) => s + l.c.pecas);
  return ResumoMes(m, receita, custoVar, despesas, parcelas, receita - custoVar - despesas, pecas, ls.length - comP.length, desp);
}

/// Custo fixo do mês: salário + despesas recorrentes (sem as parcelas do investimento).
({double total, List<OcorrenciaDespesa> itens}) custoFixo(FinCtx f, String m) {
  final desp = despesasDoMes(f, m).where((x) => x.cat != 'parcela' && (x.auto || (x.d?.recorrente ?? false))).toList();
  final pr = f.pr;
  if (pr.salarioAuto && pr.salarioOperador > 0 && !desp.any((x) => x.cat == 'salario')) {
    desp.add(OcorrenciaDespesa(null, pr.salarioOperador, 'salario', 'Salário do operador (automático)', auto: true));
  }
  return (total: desp.fold<double>(0, (s, x) => s + x.valor), itens: desp);
}

/// Quanto do investimento já foi pago até o mês [ate].
double investimentoPago(FinCtx f, String ate) {
  final parc = f.despesas.where((d) => d.categoria == 'parcela').toList();
  if (parc.isNotEmpty) {
    var s = 0.0;
    for (final d in parc) {
      final ini = mesDe(d.data);
      if (ini == null) continue;
      if (!d.recorrente) {
        if (ini.compareTo(ate) <= 0) s += d.valor;
        continue;
      }
      for (var k = ini; k.compareTo(ate) <= 0 && (d.ate == null || k.compareTo(d.ate!) <= 0); k = addMes(k, 1)) {
        s += d.valor;
      }
    }
    return s;
  }
  final pr = f.pr;
  if (ate.compareTo(pr.inicio) < 0) return 0;
  if (pr.invForma == 'avista') return pr.investimento;
  final n = pr.invParcelas;
  return pr.investimento / n * min(n, entreMeses(pr.inicio, ate) + 1);
}

class ContribPeca {
  final double valor;
  final bool real;
  final double? margem, precoMedio;
  final int pecas;
  ContribPeca(this.valor, this.real, this.margem, this.pecas, this.precoMedio);
}

/// Quanto cada peça deixa para pagar as despesas: dos pedidos concluídos com preço; se não houver, estimado.
ContribPeca contribPorPeca(FinCtx f, List<LinhaPedido> linhas) {
  final ls = linhas.where((l) => l.concl && l.temPreco).toList();
  final pecas = ls.fold<int>(0, (s, l) => s + l.c.pecas);
  if (pecas > 0) {
    final rec = ls.fold<double>(0, (s, l) => s + l.receita), con = ls.fold<double>(0, (s, l) => s + l.r!.contrib);
    return ContribPeca(con / pecas, true, rec > 0 ? con / rec * 100 : null, pecas, rec / pecas);
  }
  final c = calcular(f, pedidoReferencia());
  if (c.precoTotal == null) return ContribPeca(0, false, null, 0, null);
  final r = comPreco(c, c.precoTotal!, f.pr, true);
  return ContribPeca(r.contrib / c.pecas, false, r.contrib / c.precoTotal! * 100, 0, c.precoUnit);
}

class Objetivo {
  final String hoje;
  final bool comecou;
  final List<ResumoMes> meses;
  final double recuperado, falta, pctRec, lucroNec, pago;
  final double? media, base;
  final String? fonte, retorno; // retorno: 'ja' ou YYYY-MM
  final int? nMeses, pecasMes, equilibrio;
  final ({double total, List<OcorrenciaDespesa> itens}) cf;
  final ContribPeca cp;
  final int n, restantes;
  final String fimMeta;
  Objetivo({
    required this.hoje,
    required this.comecou,
    required this.meses,
    required this.recuperado,
    required this.falta,
    required this.pctRec,
    required this.media,
    required this.base,
    required this.fonte,
    required this.retorno,
    required this.nMeses,
    required this.cf,
    required this.cp,
    required this.n,
    required this.restantes,
    required this.lucroNec,
    required this.pecasMes,
    required this.equilibrio,
    required this.fimMeta,
    required this.pago,
  });
}

/// Retorno do investimento: quanto já voltou, previsão e peças por mês necessárias.
Objetivo objetivo(FinCtx f, List<LinhaPedido> linhas) {
  final pr = f.pr;
  final hoje = mesAtual(), comecou = hoje.compareTo(pr.inicio) >= 0;
  final meses = <ResumoMes>[];
  if (comecou) {
    for (var k = pr.inicio; k.compareTo(hoje) <= 0; k = addMes(k, 1)) {
      meses.add(resumoMes(f, k, linhas));
    }
  }
  final recuperado = meses.fold<double>(0, (s, x) => s + x.resultado);
  final falta = max(0.0, pr.investimento - recuperado);
  final pctRec = pr.investimento > 0 ? (recuperado / pr.investimento * 100).clamp(0, 100).toDouble() : 100.0;
  final ult = meses.length > 3 ? meses.sublist(meses.length - 3) : meses;
  final media = ult.isNotEmpty ? ult.fold<double>(0, (s, x) => s + x.resultado) / ult.length : null;
  final base = media ?? (pr.metaLucroMensal > 0 ? pr.metaLucroMensal : null);
  final fonte = media != null ? 'media' : base != null ? 'meta' : null;
  String? retorno;
  int? nMeses;
  if (falta <= 0) {
    retorno = 'ja';
  } else if (base != null && base > 0) {
    nMeses = (falta / base - 1e-9).ceil();
    retorno = comecou ? addMes(hoje, nMeses) : addMes(pr.inicio, nMeses - 1);
  }
  final cf = custoFixo(f, comecou ? hoje : pr.inicio);
  final cp = contribPorPeca(f, linhas);
  final n = pr.metaMeses;
  final decorridos = comecou ? entreMeses(pr.inicio, hoje) + 1 : 0;
  final restantes = max(1, n - decorridos);
  final lucroNec = falta / restantes;
  return Objetivo(
    hoje: hoje,
    comecou: comecou,
    meses: meses,
    recuperado: recuperado,
    falta: falta,
    pctRec: pctRec,
    media: media,
    base: base,
    fonte: fonte,
    retorno: retorno,
    nMeses: nMeses,
    cf: cf,
    cp: cp,
    n: n,
    restantes: restantes,
    lucroNec: lucroNec,
    pecasMes: cp.valor > 0 ? ((cf.total + lucroNec) / cp.valor).ceil() : null,
    equilibrio: cp.valor > 0 ? (cf.total / cp.valor).ceil() : null,
    fimMeta: addMes(pr.inicio, n - 1),
    pago: investimentoPago(f, hoje),
  );
}

/// Faixa de preço de mercado por peça (pedidos de 50+ peças têm outra faixa).
(double, double) faixaMercado(FinParams pr, int pecas) =>
    pecas >= 50 ? (pr.n('mercadoMin50'), pr.n('mercadoMax50')) : (pr.n('mercadoMin'), pr.n('mercadoMax'));
