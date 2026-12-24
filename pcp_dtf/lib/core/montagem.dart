// Montagem do filme DTF: do pedido aprovado à tira que vai para o RIP. Dart puro, sem tela e determinístico.
// Medidas em milímetros inteiros. A conversão de cm acontece uma vez só, em itensDoPedido.
//
// Tira, de cima para baixo: margem, teste de bicos, um bloco por pedido (faixa com o código + fileiras) e margem.
// Fileira atravessa a largura útil inteira: entre fileiras sempre dá para cortar reto de borda a borda.
import 'dart:math';

import 'engine.dart' show Estado;
import 'mockup.dart';
import 'models.dart';
import 'util.dart';

// ---------------------------------------------------------------- itens
enum AvisoDpi { ok, amarelo, vermelho } // 250+, 200 a 249, abaixo de 200

/// Aviso da montagem, sobre o DPI calculado por dpiDe (o mesmo do mockup). Usa o valor arredondado que aparece na tela.
AvisoDpi avisoDpi(double dpi) => dpi.round() < 200 ? AvisoDpi.vermelho : dpi.round() < 250 ? AvisoDpi.amarelo : AvisoDpi.ok;

/// Uma estampa num tamanho. Todas as peças do item ficam na mesma posição (em pé ou deitadas).
class ItemMontagem {
  final String nome; // "Frente · PP e P"
  final String chave; // a estampa no pedido: "Frente", ou "Frente#2" se o nome repete
  final Map<String, int> tamanhos; // quantas de cada tamanho; vazio = pedido sem grade
  final String? artePath;
  final int larguraMm, alturaMm, qtd, pxLargura, pxAltura;
  const ItemMontagem({required this.nome, this.chave = '', this.tamanhos = const {}, this.artePath, required this.larguraMm, required this.alturaMm, required this.qtd, this.pxLargura = 0, this.pxAltura = 0});
  bool get semArte => artePath == null;
  int get areaMm2 => larguraMm * alturaMm;
  double get dpi => dpiDe(pxLargura, larguraMm / 10);
  AvisoDpi get aviso => semArte || pxLargura <= 0 ? AvisoDpi.ok : avisoDpi(dpi);
  factory ItemMontagem.fromJson(Map<String, dynamic> j) => ItemMontagem(
      nome: toS(j['nome']),
      chave: toS(j['chave']),
      tamanhos: {if (j['tamanhos'] is Map) for (final e in (j['tamanhos'] as Map).entries) e.key.toString(): toI(e.value)},
      artePath: toSn(j['artePath']),
      larguraMm: toI(j['larguraMm']),
      alturaMm: toI(j['alturaMm']),
      qtd: toI(j['qtd']),
      pxLargura: toI(j['pxLargura']),
      pxAltura: toI(j['pxAltura']));
  Map<String, dynamic> toJson() =>
      {'nome': nome, 'chave': chave, 'tamanhos': tamanhos, 'artePath': artePath, 'larguraMm': larguraMm, 'alturaMm': alturaMm, 'qtd': qtd, 'pxLargura': pxLargura, 'pxAltura': pxAltura};
}

/// Cada logo vira um item por faixa de tamanho: no tamanho em que não cabe, sai na largura máxima daquele tamanho.
/// O pedido manda no tamanho e na quantidade; o [m] só completa a arte que faltar no pedido.
/// Sem grade, ou com a grade diferente do total de peças, todas saem na largura do pedido.
List<ItemMontagem> itensDoPedido(Pedido p, Mockup? m, Config c) {
  final grade = p.grade.isNotEmpty ? p.grade : (m?.grade ?? const <String, int>{});
  final usaGrade = grade.isNotEmpty && grade.values.fold(0, (s, n) => s + n) == p.pecas;
  final out = <ItemMontagem>[], vistos = <String, int>{};
  for (final a in p.aplicacoes) {
    final vez = vistos[a.local] = (vistos[a.local] ?? 0) + 1;
    var path = a.artePath, pw = a.pxLargura, ph = a.pxAltura;
    if (path == null) {
      final l = m?.logos.where((l) => kNomeFace[l.face] == a.local).firstOrNull;
      if (l?.tratadoPath != null) (path, pw, ph) = (l!.tratadoPath, l.pxLargura, l.pxAltura);
    }
    final w0 = (a.larguraCm * 10).round(), h0 = (a.alturaCm * 10).round();
    if (w0 <= 0 || p.pecas <= 0) continue;
    // PNG rente à tinta: a altura vem da proporção dele, para a estampa não sair esticada
    int altura(int w) => max(1, pw > 0 && ph > 0 ? (w * ph / pw).round() : w == w0 ? h0 : (h0 * w / w0).round());
    final faixas = <int, List<String>>{}; // largura -> tamanhos
    if (usaGrade) {
      for (final t in kTamanhos) {
        if ((grade[t] ?? 0) > 0) faixas.putIfAbsent(min(w0, (c.montagem.maxCm(t) * 10).round()), () => []).add(t);
      }
    }
    if (faixas.isEmpty) faixas[w0] = const [];
    for (final MapEntry(key: w, value: ts) in faixas.entries) {
      out.add(ItemMontagem(
          nome: _nomeItem(a.local, ts),
          chave: vez == 1 ? a.local : '${a.local}#$vez',
          tamanhos: {for (final t in ts) t: grade[t]!},
          artePath: path,
          larguraMm: w,
          alturaMm: altura(w),
          qtd: ts.isEmpty ? p.pecas : ts.fold(0, (s, t) => s + grade[t]!),
          pxLargura: pw,
          pxAltura: ph));
    }
  }
  return out;
}

/// Estampas do [b] que já têm arte, para trocar o PNG: (posição no pedido, nome). Uma por estampa, não por tamanho.
/// [menos] = itens do bloco que não contam (os que já tiveram o logo trocado).
List<(int, String)> estampasComArte(Pedido p, Bloco b, [Set<int> menos = const {}]) {
  final out = <(int, String)>[], vistos = <String, int>{};
  for (final (i, a) in p.aplicacoes.indexed) {
    final vez = vistos[a.local] = (vistos[a.local] ?? 0) + 1, nome = a.local.isEmpty ? 'Estampa' : a.local;
    final chave = vez == 1 ? a.local : '${a.local}#$vez';
    if (b.itens.indexed.any((x) => !menos.contains(x.$1) && x.$2.chave == chave && x.$2.qtd > 0 && !x.$2.semArte)) out.add((i, vez == 1 ? nome : '$nome $vez'));
  }
  return out;
}

String _nomeItem(String local, Iterable<String> ts) => [local.isEmpty ? 'Estampa' : local, if (ts.isNotEmpty) ts.join(', ')].join(' · ');

/// Itens do bloco enviado cujo logo foi trocado no pedido depois: a estampa que saiu tem a arte velha e não serve mais.
/// [agora] = os itens do pedido hoje. Sem arte hoje, não dá para saber: fica como estava.
Set<int> itensComLogoVelho(Bloco b, List<ItemMontagem> agora) {
  final arte = {for (final i in agora) if (i.artePath != null) i.chave: i.artePath};
  return {for (final (k, i) in b.itens.indexed) if (i.qtd > 0 && i.artePath != null && arte[i.chave] != null && arte[i.chave] != i.artePath) k};
}

/// O que ainda precisa ir para o filme: o pedido inteiro menos as estampas boas das tiras já enviadas. Pedido que
/// cresceu e estampa com defeito aparecem aqui. Conta por estampa e tamanho da camiseta, não pela largura: mudar o
/// limite de largura nos ajustes não faz reimprimir o que já saiu.
List<ItemMontagem> itensFaltando(Pedido p, Mockup? m, Config c, Iterable<Tira> tiras) {
  final itens = itensDoPedido(p, m, c), boas = <String, Map<String, int>>{}; // estampa -> tamanho ('' = sem grade) -> quantas
  void soma(String chave, String t, int n) => (boas[chave] ??= {})[t] = (boas[chave]![t] ?? 0) + n;
  var enviado = false;
  for (final t in tiras.where((t) => t.enviada && !t.reimpressao)) {
    for (final b in t.blocos.where((b) => b.pedidoId == p.id)) {
      enviado = true;
      final velhos = itensComLogoVelho(b, itens);
      for (final (i, it) in b.itens.indexed) {
        if (velhos.contains(i)) continue;
        var ruins = t.defeitosDe(p.id, i);
        for (final e in (it.tamanhos.isEmpty ? {'': it.qtd} : it.tamanhos).entries) {
          final r = min(ruins, e.value);
          ruins -= r;
          soma(it.chave, e.key, e.value - r);
        }
      }
    }
  }
  if (!enviado) return itens;
  final falta = [for (final i in itens) {...(i.tamanhos.isEmpty ? {'': i.qtd} : i.tamanhos)}];
  // primeiro o mesmo tamanho; depois, sem grade de um dos lados, qualquer um serve
  for (final igual in [true, false]) {
    for (final (k, i) in itens.indexed) {
      final tem = boas[i.chave];
      if (tem == null) continue;
      for (final t in falta[k].keys) {
        for (final x in tem.keys) {
          if (igual ? x != t : x.isNotEmpty && t.isNotEmpty) continue;
          final n = min(tem[x]!, falta[k][t]!);
          tem[x] = tem[x]! - n;
          falta[k][t] = falta[k][t]! - n;
        }
      }
    }
  }
  return [
    for (final (k, i) in itens.indexed)
      if (falta[k].values.fold(0, (s, n) => s + n) case final n when n > 0)
        () {
          final ts = {for (final e in falta[k].entries) if (e.key.isNotEmpty && e.value > 0) e.key: e.value};
          return ItemMontagem(
              nome: _nomeItem(i.chave.replaceFirst(RegExp(r'#\d+$'), ''), ts.keys), chave: i.chave, tamanhos: ts, artePath: i.artePath, larguraMm: i.larguraMm, alturaMm: i.alturaMm, qtd: n, pxLargura: i.pxLargura, pxAltura: i.pxAltura);
        }()
  ];
}

/// Estampas que ainda faltam de um pedido que já foi para o RIP. 0 = nada falta, ou ele nunca foi.
int faltaReimprimir(Pedido p, Mockup? m, Config c, Iterable<Tira> tiras) =>
    tiras.any((t) => t.enviada && !t.reimpressao && t.tem(p.id)) ? itensFaltando(p, m, c, tiras).fold(0, (s, i) => s + i.qtd) : 0;

// ---------------------------------------------------------------- parâmetros
/// Tudo que muda o desenho da tira. Vai salvo dentro dela, para o arquivo sair igual depois.
class ParamsMontagem {
  final int larguraMm, folgaMm, faixaMm, margemMm, testeBicosMm;
  final FormatoSaida saida;
  const ParamsMontagem({required this.larguraMm, required this.folgaMm, required this.faixaMm, required this.margemMm, required this.testeBicosMm, required this.saida});
  factory ParamsMontagem.de(Config c) {
    final m = c.montagem, util = c.filme.larguraUtilCm;
    return ParamsMontagem(
        larguraMm: util > 0 ? (util * 10).round() : 580,
        folgaMm: m.folgaMm,
        faixaMm: m.faixaMm,
        margemMm: m.margemMm,
        testeBicosMm: m.testeBicosMm,
        saida: FormatoSaida.fromJson(m.saida.toJson()));
  }

  /// Fileira mais alta que ainda cabe num pedaço, mesmo sendo a primeira ou a última da tira.
  int get alturaMaxFileira => saida.pedacoMaxMm - 2 * margemMm - testeBicosMm - faixaMm - folgaMm;
  factory ParamsMontagem.fromJson(Map<String, dynamic> j) => ParamsMontagem(
      larguraMm: toI(j['larguraMm'], 580),
      folgaMm: toI(j['folgaMm'], 10),
      faixaMm: toI(j['faixaMm'], 12),
      margemMm: toI(j['margemMm'], 20),
      testeBicosMm: toI(j['testeBicosMm'], 10),
      saida: FormatoSaida.fromJson(j['saida'] is Map ? Map<String, dynamic>.from(j['saida']) : {}));
  Map<String, dynamic> toJson() => {
        'larguraMm': larguraMm,
        'folgaMm': folgaMm,
        'faixaMm': faixaMm,
        'margemMm': margemMm,
        'testeBicosMm': testeBicosMm,
        'saida': saida.toJson(),
      };
}

// ---------------------------------------------------------------- bloco
/// Peça na fileira. [xMm] a partir da borda útil esquerda; o topo é sempre o da fileira.
/// [item] = índice em Bloco.itens; [larguraMm] e [alturaMm] já contam o giro.
class PecaMontada {
  final int item, xMm, larguraMm, alturaMm;
  final bool girada, estoque; // estoque = peça fixa que ocupa sobra: não conta na separação
  const PecaMontada(this.item, this.xMm, this.larguraMm, this.alturaMm, {this.girada = false, this.estoque = false});
  factory PecaMontada.fromJson(Map<String, dynamic> j) =>
      PecaMontada(toI(j['i']), toI(j['x']), toI(j['w']), toI(j['h']), girada: toB(j['g']), estoque: toB(j['e']));
  Map<String, dynamic> toJson() => {'i': item, 'x': xMm, 'w': larguraMm, 'h': alturaMm, if (girada) 'g': true, if (estoque) 'e': true};
}

class Fileira {
  final int yMm, alturaMm; // yMm a partir do começo do bloco (a faixa vem antes)
  final List<PecaMontada> pecas;
  const Fileira(this.yMm, this.alturaMm, this.pecas);
  int get fimMm => yMm + alturaMm;
  factory Fileira.fromJson(Map<String, dynamic> j) => Fileira(toI(j['y']), toI(j['h']), toListMap(j['p']).map(PecaMontada.fromJson).toList());
  Map<String, dynamic> toJson() => {'y': yMm, 'h': alturaMm, 'p': pecas.map((p) => p.toJson()).toList()};
}

/// Um pedido na tira: a faixa de identificação e as fileiras dele. Nunca tem peça de outro pedido.
class Bloco {
  final String pedidoId, codigo, cliente, assinatura;
  final String? prazo;
  final int bandeja; // 0 = ainda não numerada (só ao enviar)
  final int alturaMm; // com a faixa
  final List<ItemMontagem> itens; // os do pedido e, no fim, as peças de estoque aprovadas
  final List<Fileira> fileiras;
  final List<String> problemas; // com algum, a tira não gera arquivo
  const Bloco(
      {required this.pedidoId, required this.codigo, this.cliente = '', this.prazo, this.bandeja = 0, required this.assinatura, required this.alturaMm, required this.itens, required this.fileiras, this.problemas = const []});
  bool get semArte => itens.any((i) => i.semArte);
  bool get temEstoque => fileiras.any((f) => f.pecas.any((p) => p.estoque));

  /// Peças do pedido neste bloco (sem as de estoque).
  int get pecas => fileiras.fold(0, (s, f) => s + f.pecas.where((p) => !p.estoque).length);
  int get areaMm2 => fileiras.fold(0, (s, f) => s + f.pecas.fold(0, (t, p) => t + p.larguraMm * p.alturaMm));
  bool vencido(int agora) => prazo != null && prazo!.compareTo(ymd(agora)) < 0;

  Bloco com({String? codigo, String? cliente, String? prazo, int? bandeja, int? alturaMm, List<ItemMontagem>? itens, List<Fileira>? fileiras}) => Bloco(
      pedidoId: pedidoId,
      codigo: codigo ?? this.codigo,
      cliente: cliente ?? this.cliente,
      prazo: prazo ?? this.prazo,
      bandeja: bandeja ?? this.bandeja,
      assinatura: assinatura,
      alturaMm: alturaMm ?? this.alturaMm,
      itens: itens ?? this.itens,
      fileiras: fileiras ?? this.fileiras,
      problemas: problemas);
  factory Bloco.fromJson(Map<String, dynamic> j) => Bloco(
      pedidoId: toS(j['pedidoId']),
      codigo: toS(j['codigo']),
      cliente: toS(j['cliente']),
      prazo: toSn(j['prazo']),
      bandeja: toI(j['bandeja']),
      assinatura: toS(j['assinatura']),
      alturaMm: toI(j['alturaMm']),
      itens: toListMap(j['itens']).map(ItemMontagem.fromJson).toList(),
      fileiras: toListMap(j['fileiras']).map(Fileira.fromJson).toList(),
      problemas: [if (j['problemas'] is List) for (final x in j['problemas'] as List) x.toString()]);
  Map<String, dynamic> toJson() => {
        'pedidoId': pedidoId,
        'codigo': codigo,
        'cliente': cliente,
        'prazo': prazo,
        'bandeja': bandeja,
        'assinatura': assinatura,
        'alturaMm': alturaMm,
        'itens': itens.map((i) => i.toJson()).toList(),
        'fileiras': fileiras.map((f) => f.toJson()).toList(),
        'problemas': problemas,
      };
}

/// Em pé ou deitada, a que gasta menos filme sozinha; empate fica em pé. null = não cabe de jeito nenhum.
bool? _giroSozinho(ItemMontagem i, ParamsMontagem c) {
  int? gasto(int w, int h) {
    if (!_cabe(w, h, c)) return null;
    final porFileira = (c.larguraMm + c.folgaMm) ~/ (w + c.folgaMm);
    return (i.qtd + porFileira - 1) ~/ porFileira * (h + c.folgaMm);
  }

  final pe = gasto(i.larguraMm, i.alturaMm), deitada = gasto(i.alturaMm, i.larguraMm);
  if (pe == null) return deitada == null ? null : true;
  return deitada != null && deitada < pe;
}

bool _cabe(int w, int h, ParamsMontagem c) => w <= c.larguraMm && h <= c.alturaMaxFileira;

/// Prateleira: peças na [ordem], uma fileira aberta por vez; fecha quando a próxima não cabe.
(List<Fileira>, int) _prateleira(List<ItemMontagem> itens, List<int> ordem, List<bool> giro, ParamsMontagem c) {
  final fileiras = <Fileira>[];
  var y = c.faixaMm, x = 0, alt = 0;
  var pecas = <PecaMontada>[];
  void fecha() {
    if (pecas.isEmpty) return;
    fileiras.add(Fileira(y, alt, pecas));
    y += alt + c.folgaMm;
    x = 0;
    alt = 0;
    pecas = [];
  }

  for (final i in ordem) {
    final it = itens[i], w = giro[i] ? it.alturaMm : it.larguraMm, h = giro[i] ? it.larguraMm : it.alturaMm;
    for (var n = 0; n < it.qtd; n++) {
      if (x + w > c.larguraMm) fecha();
      pecas.add(PecaMontada(i, x, w, h, girada: giro[i]));
      x += w + c.folgaMm;
      alt = max(alt, h);
    }
  }
  fecha();
  return (fileiras, fileiras.isEmpty ? c.faixaMm : fileiras.last.fimMm);
}

/// Fileiras do bloco mais curto entre os candidatos (empate: o primeiro testado) e os itens que não cabem no filme.
/// Candidatos: giro livre por tipo de arte e cada um dos até 4 tipos de maior área travado em pé e deitado, em 4 ordens.
/// O giro é sempre do tipo inteiro, nunca peça a peça. Altura com a faixa.
({List<Fileira> fileiras, int alturaMm, List<int> naoCabem}) montarBloco(List<ItemMontagem> itens, ParamsMontagem c) {
  final livre = [for (final i in itens) _giroSozinho(i, c)];
  final cabem = [for (var i = 0; i < itens.length; i++) if (livre[i] != null && itens[i].qtd > 0) i];
  final base = [for (final g in livre) g ?? false];
  int porArea(int a, int b) => itens[b].areaMm2 != itens[a].areaMm2 ? itens[b].areaMm2.compareTo(itens[a].areaMm2) : a.compareTo(b);
  final giros = <List<bool>>[base];
  for (final i in ([...cabem]..sort(porArea)).take(4)) {
    for (final g in [false, true]) {
      final it = itens[i];
      if (_cabe(g ? it.alturaMm : it.larguraMm, g ? it.larguraMm : it.alturaMm, c)) giros.add([...base]..[i] = g);
    }
  }
  (List<Fileira>, int)? melhor;
  for (final giro in giros) {
    int alt(int i) => giro[i] ? itens[i].larguraMm : itens[i].alturaMm;
    int larg(int i) => giro[i] ? itens[i].alturaMm : itens[i].larguraMm;
    for (final chave in <int Function(int)>[(i) => itens[i].areaMm2, alt, larg, (i) => max(alt(i), larg(i))]) {
      final ordem = [...cabem]..sort((a, b) => chave(b) != chave(a) ? chave(b).compareTo(chave(a)) : porArea(a, b));
      final r = _prateleira(itens, ordem, giro, c);
      if (melhor == null || r.$2 < melhor.$2) melhor = r;
    }
  }
  return (fileiras: melhor!.$1, alturaMm: melhor.$2, naoCabem: [for (var i = 0; i < itens.length; i++) if (livre[i] == null) i]);
}

String _assinatura(List<ItemMontagem> itens, ParamsMontagem c) => [
      c.larguraMm, c.folgaMm, c.faixaMm, c.alturaMaxFileira, //
      for (final i in itens) '${i.nome}|${i.artePath}|${i.larguraMm}x${i.alturaMm}|${i.qtd}|${i.tamanhos}|${i.pxLargura}x${i.pxAltura}',
    ].join(';');

/// O bloco do pedido, só com o que ainda não saiu nas [tiras] enviadas.
Bloco blocoDoPedido(Pedido p, Mockup? m, Config c, [Iterable<Tira> tiras = const []]) {
  final itens = itensFaltando(p, m, c, tiras), pr = ParamsMontagem.de(c), r = montarBloco(itens, pr);
  return Bloco(
    pedidoId: p.id,
    codigo: p.codigo,
    cliente: p.cliente,
    prazo: p.prazo,
    assinatura: _assinatura(itens, pr),
    alturaMm: r.alturaMm,
    itens: itens,
    fileiras: r.fileiras,
    problemas: [
      if (itens.isEmpty) 'Sem estampa com tamanho cadastrado.',
      for (final i in r.naoCabem) '${itens[i].nome} (${nf(itens[i].larguraMm / 10, 1)} x ${nf(itens[i].alturaMm / 10, 1)} cm) não cabe no filme.',
    ],
  );
}

final _metros = <String, double?>{};

/// Metros do pedido na montagem, com a faixa. null = alguma estampa não cabe no filme ou não há estampa.
/// Guarda os últimos resultados: a programação pergunta muitas vezes pelo mesmo pedido.
double? metrosMontagem(Pedido p, Config c) {
  final itens = itensDoPedido(p, null, c), pr = ParamsMontagem.de(c);
  if (itens.isEmpty) return null;
  final k = _assinatura(itens, pr);
  if (!_metros.containsKey(k)) {
    if (_metros.length > 500) _metros.clear();
    final r = montarBloco(itens, pr);
    _metros[k] = r.naoCabem.isEmpty ? r2(r.alturaMm / 1000) : null;
  }
  return _metros[k];
}

// ---------------------------------------------------------------- sobras com peças de estoque
/// Peças de estoque que cabem nos vãos à direita das fileiras, sem aumentar o filme. A maior primeiro.
Bloco comEstoque(Bloco b, List<PecaEstoque> estoque, ParamsMontagem c) {
  if (b.temEstoque) return b;
  final itens = [...b.itens], tipos = <(int, int, int)>[];
  for (final e in estoque.where((e) => e.pronta)) {
    final w = (e.larguraCm * 10).round(), h = max(1, (w * e.pxAltura / e.pxLargura).round());
    tipos.add((itens.length, w, h));
    itens.add(ItemMontagem(nome: 'Estoque: ${e.nome}', artePath: e.artePath, larguraMm: w, alturaMm: h, qtd: 0, pxLargura: e.pxLargura, pxAltura: e.pxAltura));
  }
  tipos.sort((a, b) => b.$2 * b.$3 != a.$2 * a.$3 ? (b.$2 * b.$3).compareTo(a.$2 * a.$3) : a.$1.compareTo(b.$1));
  final fileiras = [
    for (final f in b.fileiras)
      () {
        final ps = [...f.pecas];
        var x = ps.last.xMm + ps.last.larguraMm + c.folgaMm;
        for (final (i, w, h) in tipos) {
          while (h <= f.alturaMm && x + w <= c.larguraMm) {
            ps.add(PecaMontada(i, x, w, h, estoque: true));
            x += w + c.folgaMm;
          }
        }
        return Fileira(f.yMm, f.alturaMm, ps);
      }(),
  ];
  return b.com(itens: itens, fileiras: fileiras);
}

/// O bloco como era antes das peças de estoque.
Bloco semEstoque(Bloco b) => b.com(
    itens: b.itens.where((i) => i.qtd > 0).toList(), fileiras: [for (final f in b.fileiras) Fileira(f.yMm, f.alturaMm, f.pecas.where((p) => !p.estoque).toList())]);

// ---------------------------------------------------------------- fila
/// Quem entra na tira: pedido aprovado e aberto, que imprime e ainda não foi impresso. O que já foi em tira enviada
/// só volta se faltar estampa (o pedido cresceu ou saiu com defeito).
/// Prazo mais perto primeiro (os vencidos ficam no topo), empate pelo código; sem prazo no fim.
List<Pedido> filaMontagem(Estado e, List<Tira> tiras, [Mockup? Function(String id)? mockup]) {
  final enviados = {for (final t in tiras) if (t.enviada && !t.reimpressao) for (final b in t.blocos) b.pedidoId};
  final etapas = {for (final x in e.etapas) if (x.recursoTipo == 'impressora') x.id};
  final impressos = {for (final o in e.ops) if (etapas.contains(o.etapaId) && o.status != 'planejada') o.pedidoId};
  final l = [
    for (final p in e.pedidos)
      if (p.ativo && !p.orcamentoPendente && p.pecas > 0 && (enviados.contains(p.id) ? faltaReimprimir(p, mockup?.call(p.id), e.config, tiras) > 0 : !impressos.contains(p.id)) && (etapas.isEmpty || etapas.any((x) => !p.etapasPuladas.contains(x)))) p
  ];
  return l
    ..sort((a, b) {
      final c = (a.prazo ?? '9999').compareTo(b.prazo ?? '9999');
      if (c != 0) return c;
      final d = a.codigo.compareTo(b.codigo);
      return d != 0 ? d : a.id.compareTo(b.id);
    });
}

// ---------------------------------------------------------------- tira
/// Arquivo que vai para o RIP. [nome] sem a extensão; vai de [deMm] a [ateMm] na tira.
class Pedaco {
  final String nome;
  final int deMm, ateMm;
  const Pedaco(this.nome, this.deMm, this.ateMm);
  factory Pedaco.fromJson(Map<String, dynamic> j) => Pedaco(toS(j['nome']), toI(j['de']), toI(j['ate']));
  Map<String, dynamic> toJson() => {'nome': nome, 'de': deMm, 'ate': ateMm};
}

const kRascunho = 'rascunho'; // id da única tira aberta

class Tira implements Doc {
  @override
  final String id;
  final String codigo; // "20261222-1"; vazio no rascunho
  final String status; // rascunho | enviada | impressa
  final int versao; // sobe a cada Aplicar; trava ao enviar
  final ParamsMontagem params;
  final List<Bloco> blocos;
  final List<Pedaco> pedacos; // só depois de enviar
  final Map<String, String> hashes; // arte -> SHA-256 do arquivo no envio
  final List<String> adiados; // pedidos deixados para a próxima tira (só no rascunho)
  final String? origemId, origemPedaco; // reimpressão do "Falhou aqui"
  final int? enviadaEm, impressaEm;
  final Map<String, int> separadas; // pedido -> peças já separadas (na tira original)
  final Map<String, List<int>> defeitos; // pedido -> estampas estragadas de cada item do bloco: saem de novo na próxima tira
  final List<String> avancados; // pedidos que já seguiram para a próxima etapa
  // previsto x real, guardados desde o primeiro dia (a tela fica para a v2)
  final int previstoMm;
  final double previstoMin;
  final int? realMm;
  const Tira({
    required this.id,
    this.codigo = '',
    this.status = 'rascunho',
    this.versao = 0,
    required this.params,
    this.blocos = const [],
    this.pedacos = const [],
    this.hashes = const {},
    this.adiados = const [],
    this.origemId,
    this.origemPedaco,
    this.enviadaEm,
    this.impressaEm,
    this.separadas = const {},
    this.defeitos = const {},
    this.avancados = const [],
    this.previstoMm = 0,
    this.previstoMin = 0,
    this.realMm,
  });
  bool get enviada => status != 'rascunho';
  bool get impressa => status == 'impressa';
  bool get reimpressao => origemId != null;
  int get inicioBlocosMm => params.margemMm + params.testeBicosMm;
  int get alturaMm => inicioBlocosMm + blocos.fold<int>(0, (s, b) => s + b.alturaMm) + params.margemMm;
  int get pecas => blocos.fold(0, (s, b) => s + b.pecas);
  bool tem(String pid) => blocos.any((b) => b.pedidoId == pid);
  int defeitosDe(String pid, int item) => defeitos[pid]?.elementAtOrNull(item) ?? 0;
  int totalDefeitos(String pid) => defeitos[pid]?.fold<int>(0, (s, n) => s + n) ?? 0;

  /// Estampas do pedido que dá para separar nesta tira: todas menos as estragadas.
  int boas(String pid) => blocos.where((b) => b.pedidoId == pid).fold(0, (s, b) => s + b.pecas) - totalDefeitos(pid);

  /// Onde começa cada bloco (a faixa dele).
  List<int> get iniciosMm {
    var y = inicioBlocosMm;
    return [for (final b in blocos) (y += b.alturaMm) - b.alturaMm];
  }

  /// % da área útil do filme coberta por estampa, contando margens e faixas como perda.
  double get aproveitamentoPct => blocos.isEmpty ? 0 : 100 * blocos.fold(0, (s, b) => s + b.areaMm2) / (params.larguraMm * alturaMm);

  /// Por que não dá para gerar o arquivo (vazio = pode).
  List<String> get travas => [
        if (blocos.isEmpty) 'Nenhum pedido na tira.',
        for (final b in blocos) ...[if (b.semArte) '${b.codigo}: SEM ARTE.', for (final p in b.problemas) '${b.codigo}: $p'],
      ];

  Tira com({
    String? id,
    String? codigo,
    String? status,
    int? versao,
    ParamsMontagem? params,
    List<Bloco>? blocos,
    List<Pedaco>? pedacos,
    Map<String, String>? hashes,
    List<String>? adiados,
    String? origemId,
    String? origemPedaco,
    int? enviadaEm,
    int? impressaEm,
    Map<String, int>? separadas,
    Map<String, List<int>>? defeitos,
    List<String>? avancados,
    int? previstoMm,
    double? previstoMin,
    int? realMm,
  }) =>
      Tira(
        id: id ?? this.id,
        codigo: codigo ?? this.codigo,
        status: status ?? this.status,
        versao: versao ?? this.versao,
        params: params ?? this.params,
        blocos: blocos ?? this.blocos,
        pedacos: pedacos ?? this.pedacos,
        hashes: hashes ?? this.hashes,
        adiados: adiados ?? this.adiados,
        origemId: origemId ?? this.origemId,
        origemPedaco: origemPedaco ?? this.origemPedaco,
        enviadaEm: enviadaEm ?? this.enviadaEm,
        impressaEm: impressaEm ?? this.impressaEm,
        separadas: separadas ?? this.separadas,
        defeitos: defeitos ?? this.defeitos,
        avancados: avancados ?? this.avancados,
        previstoMm: previstoMm ?? this.previstoMm,
        previstoMin: previstoMin ?? this.previstoMin,
        realMm: realMm ?? this.realMm,
      );

  factory Tira.fromJson(Map<String, dynamic> j) => Tira(
        id: toS(j['id']),
        codigo: toS(j['codigo']),
        status: toS(j['status'], 'rascunho'),
        versao: toI(j['versao']),
        params: ParamsMontagem.fromJson(j['params'] is Map ? Map<String, dynamic>.from(j['params']) : {}),
        blocos: toListMap(j['blocos']).map(Bloco.fromJson).toList(),
        pedacos: toListMap(j['pedacos']).map(Pedaco.fromJson).toList(),
        hashes: {if (j['hashes'] is Map) for (final e in (j['hashes'] as Map).entries) e.key.toString(): e.value.toString()},
        adiados: [if (j['adiados'] is List) for (final x in j['adiados'] as List) x.toString()],
        origemId: toSn(j['origemId']),
        origemPedaco: toSn(j['origemPedaco']),
        enviadaEm: toIn(j['enviadaEm']),
        impressaEm: toIn(j['impressaEm']),
        separadas: {if (j['separadas'] is Map) for (final e in (j['separadas'] as Map).entries) e.key.toString(): toI(e.value)},
        defeitos: {if (j['defeitos'] is Map) for (final e in (j['defeitos'] as Map).entries) e.key.toString(): [if (e.value is List) for (final n in e.value as List) toI(n)]},
        avancados: [if (j['avancados'] is List) for (final x in j['avancados'] as List) x.toString()],
        previstoMm: toI(j['previstoMm']),
        previstoMin: toD(j['previstoMin']),
        realMm: toIn(j['realMm']),
      );
  @override
  Map<String, dynamic> toJson() => {
        'id': id,
        'codigo': codigo,
        'status': status,
        'versao': versao,
        'params': params.toJson(),
        'blocos': blocos.map((b) => b.toJson()).toList(),
        'pedacos': pedacos.map((p) => p.toJson()).toList(),
        'hashes': hashes,
        'adiados': adiados,
        'origemId': origemId,
        'origemPedaco': origemPedaco,
        'enviadaEm': enviadaEm,
        'impressaEm': impressaEm,
        'separadas': separadas,
        'defeitos': defeitos,
        'avancados': avancados,
        'previstoMm': previstoMm,
        'previstoMin': previstoMin,
        'realMm': realMm,
      };
}

// ---------------------------------------------------------------- proposta e diferença
enum TipoMudanca { entrou, mudou, saiu, mudouDeLugar }

class MudancaBloco {
  final TipoMudanca tipo;
  final String pedidoId, codigo;
  final int antesMm, depoisMm;
  const MudancaBloco(this.tipo, this.pedidoId, this.codigo, this.antesMm, this.depoisMm);
}

class PropostaTira {
  final Tira atual, nova; // a salva e a que vale se Aplicar
  final List<MudancaBloco> mudancas;
  final bool ajustesMudaram;
  const PropostaTira(this.atual, this.nova, this.mudancas, this.ajustesMudaram);
  bool get temMudanca => mudancas.isNotEmpty || ajustesMudaram;
}

/// Compara o rascunho salvo com a fila de agora. O bloco que não mudou é reaproveitado como está (com as peças de
/// estoque já aprovadas); só o que mudou é montado de novo.
PropostaTira proporTira(Tira? salvo, List<Pedido> fila, Mockup? Function(String id) mockup, Config c, {List<Tira> enviadas = const []}) {
  final pr = ParamsMontagem.de(c), atual = salvo ?? Tira(id: kRascunho, params: pr);
  final antes = {for (final b in atual.blocos) b.pedidoId: b};
  final adiados = [for (final p in fila) if (atual.adiados.contains(p.id)) p.id];
  final blocos = <Bloco>[], mud = <MudancaBloco>[];
  for (final p in fila) {
    if (adiados.contains(p.id)) continue;
    final b = antes[p.id], igual = b != null && b.assinatura == _assinatura(itensFaltando(p, mockup(p.id), c, enviadas), pr);
    final n = igual
        ? Bloco(pedidoId: b.pedidoId, codigo: p.codigo, cliente: p.cliente, prazo: p.prazo, assinatura: b.assinatura, alturaMm: b.alturaMm, itens: b.itens, fileiras: b.fileiras, problemas: b.problemas)
        : blocoDoPedido(p, mockup(p.id), c, enviadas);
    blocos.add(n);
    if (b == null) {
      mud.add(MudancaBloco(TipoMudanca.entrou, p.id, p.codigo, 0, n.alturaMm));
    } else if (!igual || b.codigo != p.codigo) {
      mud.add(MudancaBloco(TipoMudanca.mudou, p.id, p.codigo, b.alturaMm, n.alturaMm));
    }
  }
  final ids = {for (final b in blocos) b.pedidoId};
  for (final b in atual.blocos) {
    if (!ids.contains(b.pedidoId)) mud.add(MudancaBloco(TipoMudanca.saiu, b.pedidoId, b.codigo, b.alturaMm, 0));
  }
  // mudou de lugar: a ordem entre os que já estavam ficou diferente
  final velhos = [for (final b in atual.blocos) if (ids.contains(b.pedidoId)) b.pedidoId];
  final novos = [for (final b in blocos) if (antes.containsKey(b.pedidoId)) b];
  for (var i = 0; i < novos.length; i++) {
    final b = novos[i];
    if (b.pedidoId != velhos[i] && !mud.any((m) => m.pedidoId == b.pedidoId)) mud.add(MudancaBloco(TipoMudanca.mudouDeLugar, b.pedidoId, b.codigo, b.alturaMm, b.alturaMm));
  }
  return PropostaTira(atual, atual.com(params: pr, blocos: blocos, adiados: adiados, versao: atual.versao + 1), mud,
      atual.blocos.isNotEmpty && atual.params.toJson().toString() != pr.toJson().toString());
}

// ---------------------------------------------------------------- envio
/// Linhas em que dá para cortar reto sem encostar em estampa: começo e fim da tira, começo de cada bloco
/// e o meio da folga entre fileiras.
List<int> linhasDeCorte(Tira t) {
  final ys = t.iniciosMm;
  return [
    0,
    for (var k = 0; k < t.blocos.length; k++) ...[
      if (k > 0) ys[k],
      for (var i = 1; i < t.blocos[k].fileiras.length; i++) ys[k] + (t.blocos[k].fileiras[i - 1].fimMm + t.blocos[k].fileiras[i].yMm) ~/ 2,
    ],
    t.alturaMm,
  ];
}

/// Divide a tira em pedaços do maior tamanho possível, até o máximo do formato de saída.
List<Pedaco> dividirEmPedacos(Tira t) {
  final cortes = linhasDeCorte(t), mx = t.params.saida.pedacoMaxMm, fins = <int>[];
  var de = 0;
  while (de < cortes.last) {
    final ate = cortes.lastWhere((y) => y > de && y - de <= mx, orElse: () => throw StateError('Fileira maior que o pedaço máximo.'));
    fins.add(ate);
    de = ate;
  }
  return [
    for (var i = 0; i < fins.length; i++)
      Pedaco('${t.params.saida.prefixo}${t.codigo}_V${t.versao}_P${pad(i + 1)}de${pad(fins.length)}', i == 0 ? 0 : fins[i - 1], fins[i]),
  ];
}

/// Trava o rascunho: dá código, numera as bandejas (sequência do dia) e divide em pedaços. Não muda posição nenhuma.
Tira fecharTira(Tira r, List<Tira> todas, {required String id, required int agora, required Map<String, String> hashes, double previstoMin = 0}) {
  if (r.travas.isNotEmpty) throw StateError(r.travas.first);
  final dia = ymd(agora), doDia = todas.where((t) => t.enviadaEm != null && ymd(t.enviadaEm!) == dia).toList();
  var bandeja = doDia.expand((t) => t.blocos).fold(0, (m, b) => max(m, b.bandeja));
  var n = 0;
  for (final t in doDia) {
    n = max(n, int.tryParse(t.codigo.split('-').last) ?? 0);
  }
  final t = r.com(
    id: id,
    codigo: '${dia.replaceAll('-', '')}-${n + 1}',
    status: 'enviada',
    blocos: [for (final b in r.blocos) b.com(bandeja: b.bandeja > 0 ? b.bandeja : ++bandeja)],
    hashes: hashes,
    adiados: const [],
    enviadaEm: agora,
    previstoMm: r.alturaMm,
    previstoMin: previstoMin,
  );
  return t.com(pedacos: dividirEmPedacos(t));
}

/// Artes que o arquivo usa (caminhos, sem repetir).
Set<String> artesDaTira(Tira t) => {for (final b in t.blocos) for (final f in b.fileiras) for (final p in f.pecas) ?b.itens[p.item].artePath};

/// Texto da faixa do bloco [i]. Só letras sem acento: a fonte da faixa é a mais simples possível.
String textoFaixa(Tira t, int i) {
  final b = t.blocos[i], cm = (t.iniciosMm[i] + 5) ~/ 10; // arredonda como na tela
  return semAcentoMaiuscula('PEDIDO ${b.codigo}   BANDEJA ${b.bandeja}   TIRA ${t.codigo} V${t.versao}   METRO ${cm ~/ 100},${pad(cm % 100)}');
}

String semAcentoMaiuscula(String s) => semAcento(s).toUpperCase();

/// "Falhou aqui": tira nova só com as fileiras do pedaço [nome] em diante, nas posições que já estavam salvas.
/// Sai com a mesma bandeja, pronta para fecharTira.
Tira refazerDesde(Tira t, String nome) {
  final p = t.pedacos.firstWhere((p) => p.nome == nome), ys = t.iniciosMm;
  final blocos = <Bloco>[];
  for (var k = 0; k < t.blocos.length; k++) {
    final b = t.blocos[k], fs = b.fileiras.where((f) => ys[k] + f.yMm >= p.deMm).toList();
    if (fs.isEmpty) continue;
    final sobe = fs.first.yMm - t.params.faixaMm;
    blocos.add(b.com(alturaMm: b.alturaMm - sobe, fileiras: [for (final f in fs) Fileira(f.yMm - sobe, f.alturaMm, f.pecas)]));
  }
  return Tira(id: kRascunho, versao: t.versao, params: t.params, blocos: blocos, origemId: t.origemId ?? t.id, origemPedaco: nome);
}

// ---------------------------------------------------------------- separação e histórico
/// A separação do pedido nesta tira, já sem as estampas de logo trocado ([velhas], que vão para o lixo).
/// Sem saber quais das contadas eram velhas, conta como se fossem todas: nunca dá por separada uma que não foi.
({int total, int separadas, int velhas}) contagem(Tira t, String pid, Pedido? p, Mockup? m, Config c) {
  final b = t.blocos.where((b) => b.pedidoId == pid).firstOrNull;
  final velhas = b == null || p == null || !p.ativo ? 0 : itensComLogoVelho(b, itensDoPedido(p, m, c)).fold(0, (s, i) => s + b.itens[i].qtd - t.defeitosDe(pid, i));
  final total = max(0, t.boas(pid) - velhas);
  return (total: total, separadas: ((t.separadas[pid] ?? 0) - velhas).clamp(0, total), velhas: velhas);
}

/// Todas as tiras do pedido impressas (as reimpressões também), as estampas separadas e nenhuma faltando: ele pode ir
/// para a próxima etapa. false também quando ele já foi.
bool prontoParaAvancar(Pedido p, Mockup? m, Config c, List<Tira> tiras) {
  final minhas = tiras.where((t) => t.enviada && t.tem(p.id)), originais = minhas.where((t) => !t.reimpressao);
  return originais.any((t) => !t.avancados.contains(p.id)) && minhas.every((t) => t.impressa) && originais.every((t) {
    final n = contagem(t, p.id, p, m, c);
    return n.separadas >= n.total;
  }) && faltaReimprimir(p, m, c, tiras) == 0;
}

/// Número da próxima tira enviada, para o id dela: dois aparelhos com a mesma lista chegam ao mesmo número, e o banco
/// só aceita o primeiro. Não usa a data: os relógios podem estar diferentes.
String idProximaTira(Iterable<Tira> tiras) => 'tira-${tiras.fold(0, (m, t) => max(m, int.tryParse(t.id.startsWith('tira-') ? t.id.substring(5) : '') ?? 0)) + 1}';

class SemanaMontagem {
  final int inicio; // segunda-feira, 00:00
  final List<Tira> tiras; // mais nova primeiro
  const SemanaMontagem(this.inicio, this.tiras);
  Iterable<Tira> get _originais => tiras.where((t) => !t.reimpressao);
  int get pedidos => {for (final t in _originais) for (final b in t.blocos) b.pedidoId}.length;
  int get pecas => _originais.fold(0, (s, t) => s + t.pecas);
  int get defeitos => _originais.fold(0, (s, t) => s + t.defeitos.keys.fold(0, (x, pid) => x + t.totalDefeitos(pid)));
  int get previstoMm => _originais.fold(0, (s, t) => s + t.previstoMm);
  int get reimpressoMm => tiras.where((t) => t.reimpressao).fold(0, (s, t) => s + t.previstoMm);
}

List<SemanaMontagem> historicoSemanal(List<Tira> tiras) {
  final m = <int, List<Tira>>{};
  for (final t in tiras.where((t) => t.enviadaEm != null).toList()..sort((a, b) => b.enviadaEm!.compareTo(a.enviadaEm!))) {
    final d = sod(t.enviadaEm!);
    m.putIfAbsent(addDays(d, -((dow(d) + 6) % 7)), () => []).add(t);
  }
  return [for (final e in m.entries) SemanaMontagem(e.key, e.value)];
}
