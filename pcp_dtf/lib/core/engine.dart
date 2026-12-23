// Motor de programação (scheduling) do PCP DTF.
// Funções puras: não alteram o estado recebido (trabalham em cópias).
// Grade de slots de [Config.slotMin] minutos; cada máquina faz uma coisa por vez,
// e a soma da "atenção do operador" pedida ao mesmo tempo não passa do nº de operadores.
import 'dart:math';
import 'dart:typed_data';

import 'models.dart';
import 'montagem.dart';
import 'util.dart';

const double _eps = 1e-9;

/// O que o motor precisa para programar.
class Estado {
  Config config;
  List<Operador> operadores;
  List<Maquina> maquinas;
  List<Etapa> etapas;
  List<Pedido> pedidos;
  List<Op> ops;
  List<ItemEstoque> itensEstoque;
  List<Movimento> movimentos;
  Estado({
    required this.config,
    required this.operadores,
    required this.maquinas,
    required this.etapas,
    required this.pedidos,
    required this.ops,
    required this.itensEstoque,
    required this.movimentos,
  });

  Estado comOps(List<Op> novas) => Estado(
      config: config,
      operadores: operadores,
      maquinas: maquinas,
      etapas: etapas,
      pedidos: pedidos,
      ops: novas,
      itensEstoque: itensEstoque,
      movimentos: movimentos);

  Estado comPedidos(List<Pedido> novos) => Estado(
      config: config,
      operadores: operadores,
      maquinas: maquinas,
      etapas: etapas,
      pedidos: novos,
      ops: ops,
      itensEstoque: itensEstoque,
      movimentos: movimentos);
}

// ---------------------------------------------------------------- estado inicial
/// Configuração padrão: 1 Epson SureColor T3170 (bobina 60 cm, adaptada para DTF), 2 prensas, operador Murilo Couto, turno 08–17.
Estado estadoInicial() => Estado(
      config: Config.padrao(),
      operadores: [Operador(id: 'op1', nome: 'Murilo Couto')],
      maquinas: [
        Maquina(id: 'imp1', nome: 'Epson SureColor T3170 – bobina 24" (DTF)', tipo: 'impressora', cor: '#1f6feb', cargaOperador: 0.2, tempos: Tempos(setupMin: 15, porMetroMin: 15)),
        Maquina(id: 'pr1', nome: 'Prensa 1', tipo: 'prensa', cor: '#d9480f', cargaOperador: 0.5, tempos: Tempos(setupMin: 10, porAplicacaoMin: 1.0)),
        Maquina(id: 'pr2', nome: 'Prensa 2', tipo: 'prensa', cor: '#2f9e44', cargaOperador: 0.5, tempos: Tempos(setupMin: 10, porAplicacaoMin: 1.0)),
      ],
      etapas: [
        Etapa(id: 'arte', nome: 'Arte e montagem do filme', cargaOperador: 1, tempos: Tempos(fixoMin: 15)),
        Etapa(id: 'impressao', nome: 'Impressão do filme', recursoTipo: 'impressora', tempos: Tempos()),
        Etapa(id: 'cura', nome: 'Pó e cura', cargaOperador: 1, tempos: Tempos(fixoMin: 5, porMetroMin: 10)),
        Etapa(id: 'recorte', nome: 'Recorte das estampas', cargaOperador: 1, tempos: Tempos(porAplicacaoMin: 0.3)),
        Etapa(id: 'prensagem', nome: 'Prensagem', recursoTipo: 'prensa', tempos: Tempos()),
        Etapa(id: 'conferencia', nome: 'Conferência e embalagem', cargaOperador: 1, tempos: Tempos(fixoMin: 5, porPecaMin: 0.3)),
      ],
      pedidos: [],
      ops: [],
      itensEstoque: [],
      movimentos: [],
    ).._numerar();

extension on Estado {
  void _numerar() {
    for (var i = 0; i < maquinas.length; i++) {
      maquinas[i].ordem = i;
    }
    for (var i = 0; i < etapas.length; i++) {
      etapas[i].ordem = i;
    }
  }
}

// ---------------------------------------------------------------- fórmulas
class Demanda {
  final double areaCm2, metrosFilme;
  final int aplicacoesTotal;
  const Demanda(this.areaCm2, this.metrosFilme, this.aplicacoesTotal);
}

/// Área, metros de filme e nº total de aplicações de um pedido.
/// Os metros são os da montagem de verdade. Só quando ela não fecha (estampa sem tamanho ou que não cabe no filme)
/// vale a estimativa por área com perda.
Demanda demanda(Pedido p, Config config) {
  final pecas = p.pecas;
  final soma = p.aplicacoes.fold<double>(0, (s, a) => s + a.larguraCm * a.alturaCm);
  final area = pecas * soma;
  final largura = config.filme.larguraUtilCm > 0 ? config.filme.larguraUtilCm : 58;
  final metros = metrosMontagem(p, config) ?? r2(area / (largura * 100) * (1 + config.filme.perdaPct / 100));
  return Demanda(area, metros, pecas * p.aplicacoes.length);
}

int _slot(Config c) => c.slotMin > 0 ? c.slotMin : 5;

double arredondaSlot(double min, Config config) {
  final s = _slot(config);
  final n = (min / s - _eps).ceil();
  return (max(1, n) * s).toDouble();
}

/// Duração (min) da etapa para o pedido. Etapa de máquina usa os tempos da máquina;
/// etapa manual usa fixo + por peça + por aplicação + por metro.
double duracaoEtapa(Pedido p, Etapa e, Maquina? m, Config config) {
  final d = demanda(p, config);
  if (e.recursoTipo != null) {
    final t = m?.tempos ?? Tempos();
    final bruto = t.setupMin + t.porMetroMin * d.metrosFilme + t.porAplicacaoMin * d.aplicacoesTotal + t.porPecaMin * p.pecas;
    return arredondaSlot(bruto, config);
  }
  final t = e.tempos;
  final bruto = t.fixoMin + t.porPecaMin * p.pecas + t.porAplicacaoMin * d.aplicacoesTotal + t.porMetroMin * d.metrosFilme;
  return arredondaSlot(bruto, config);
}

// ---------------------------------------------------------------- janelas
List<List<int>> intervalosDia(Janela jan) {
  final ini = hmToMin(jan.inicio), fim = hmToMin(jan.fim);
  var base = fim > ini
      ? [
          [ini, fim]
        ]
      : [
          [ini, 1440],
          [0, fim]
        ];
  for (final p in jan.pausas ?? <Pausa>[]) {
    final pa = hmToMin(p.inicio), pb = hmToMin(p.fim);
    final novo = <List<int>>[];
    for (final ab in base) {
      final a = ab[0], b = ab[1];
      if (pb <= a || pa >= b) {
        novo.add([a, b]);
        continue;
      }
      if (pa > a) novo.add([a, pa]);
      if (pb < b) novo.add([pb, b]);
    }
    base = novo;
  }
  return base.where((x) => x[1] > x[0]).toList();
}

/// Minutos úteis da janela entre dois instantes.
double minutosUteis(Janela? jan, int de, int ate) {
  if (jan == null || ate <= de) return 0;
  final ints = intervalosDia(jan);
  final dias = jan.dias.toSet();
  var total = 0.0;
  final d0 = dt(sod(de));
  for (var i = 0;; i++) {
    final dia = DateTime(d0.year, d0.month, d0.day + i);
    final ms0 = dia.millisecondsSinceEpoch;
    if (ms0 >= ate) break;
    if (!dias.contains(dia.weekday % 7)) continue;
    for (final ab in ints) {
      final ia = DateTime(dia.year, dia.month, dia.day, 0, ab[0]).millisecondsSinceEpoch;
      final ib = DateTime(dia.year, dia.month, dia.day, 0, ab[1]).millisecondsSinceEpoch;
      final x = max(ia, de), y = min(ib, ate);
      if (y > x) total += (y - x) / kMin;
    }
  }
  return r1(total);
}

/// Janela efetiva da máquina: própria (herdando as pausas do turno) ou o turno.
Janela janelaMaquina(Maquina? m, Janela turno) {
  if (m == null || m.janela == null) return turno;
  final j = m.janela!;
  return Janela(
    dias: j.dias.isNotEmpty ? j.dias : turno.dias,
    inicio: j.inicio.isNotEmpty ? j.inicio : turno.inicio,
    fim: j.fim.isNotEmpty ? j.fim : turno.fim,
    pausas: j.pausas ?? (turno.pausas ?? []),
  );
}

// ---------------------------------------------------------------- grade de slots
class _Grade {
  final int slot, slotMs, spd, nDias, n;
  final List<int> dayStart, dow;
  final Map<String, Uint8List> cache = {};
  _Grade(this.slot, this.spd, this.nDias, this.dayStart, this.dow)
      : slotMs = slot * kMin,
        n = nDias * spd;
}

_Grade _criarGrade(Config config, int baseMs, int nDias) {
  final slot = _slot(config);
  final spd = 1440 ~/ slot;
  final b = dt(sod(baseMs));
  final dayStart = <int>[], dw = <int>[];
  for (var i = 0; i <= nDias; i++) {
    final d = DateTime(b.year, b.month, b.day + i);
    dayStart.add(d.millisecondsSinceEpoch);
    dw.add(d.weekday % 7);
  }
  return _Grade(slot, spd, nDias, dayStart, dw);
}

int _msDoSlot(_Grade g, int s) {
  if (s < 0) return g.dayStart[0] + s * g.slotMs;
  if (s >= g.n) return g.dayStart[g.nDias] + (s - g.n) * g.slotMs;
  final day = s ~/ g.spd;
  return g.dayStart[day] + (s - day * g.spd) * g.slotMs;
}

int _fimDoSlot(_Grade g, int s) => _msDoSlot(g, s) + g.slotMs;

int _slotDe(_Grade g, int ms) {
  if (ms < g.dayStart[0]) return ((ms - g.dayStart[0]) / g.slotMs).floor();
  if (ms >= g.dayStart[g.nDias]) return g.n + ((ms - g.dayStart[g.nDias]) / g.slotMs).floor();
  var lo = 0, hi = g.nDias - 1;
  while (lo < hi) {
    final mid = (lo + hi + 1) >> 1;
    if (g.dayStart[mid] <= ms) {
      lo = mid;
    } else {
      hi = mid - 1;
    }
  }
  final k = min(g.spd - 1, ((ms - g.dayStart[lo]) / g.slotMs).floor());
  return lo * g.spd + k;
}

int _slotTeto(_Grade g, int ms) {
  final s = _slotDe(g, ms);
  return _msDoSlot(g, s) < ms ? s + 1 : s;
}

Uint8List _mascaraJanela(_Grade g, Janela jan) {
  final key = 'J${jan.dias}|${jan.inicio}|${jan.fim}|${(jan.pausas ?? []).map((p) => '${p.inicio}-${p.fim}').join(',')}';
  final c = g.cache[key];
  if (c != null) return c;
  final ini = hmToMin(jan.inicio), fim = hmToMin(jan.fim);
  final pausas = (jan.pausas ?? []).map((p) => [hmToMin(p.inicio), hmToMin(p.fim)]).toList();
  final pat = Uint8List(g.spd);
  for (var k = 0; k < g.spd; k++) {
    final m0 = k * g.slot, m1 = m0 + g.slot;
    final dentro = fim > ini ? (m0 >= ini && m1 <= fim) : ((m0 >= ini && m1 <= 1440) || m1 <= fim);
    pat[k] = (dentro && !pausas.any((ab) => m0 < ab[1] && m1 > ab[0])) ? 1 : 0;
  }
  final dias = jan.dias.toSet();
  final arr = Uint8List(g.n);
  for (var d = 0; d < g.nDias; d++) {
    if (dias.contains(g.dow[d])) arr.setRange(d * g.spd, (d + 1) * g.spd, pat);
  }
  g.cache[key] = arr;
  return arr;
}

class _Ctx {
  final Estado estado;
  final Config config;
  final Janela turno;
  final _Grade g;
  final Map<String, Maquina> maqs;
  final Uint8List turnoMask;
  _Ctx(this.estado, this.config, this.turno, this.g, this.maqs, this.turnoMask);

  /// Máscara de slots úteis. Máquina com janela própria que exige operador só roda dentro do turno também.
  Uint8List mascara(String? maquinaId, double carga) {
    if (maquinaId == null || !maqs.containsKey(maquinaId)) return turnoMask;
    final m = maqs[maquinaId]!;
    final jm = _mascaraJanela(g, janelaMaquina(m, turno));
    if (!(carga > 0) || m.janela == null) return jm;
    final key = 'X$maquinaId';
    final c = g.cache[key];
    if (c != null) return c;
    final arr = Uint8List(g.n);
    for (var i = 0; i < g.n; i++) {
      arr[i] = jm[i] & turnoMask[i];
    }
    g.cache[key] = arr;
    return arr;
  }

  /// Máximo de slots por dia na máquina (limite de horas por dia).
  num capDia(String? maquinaId) {
    final m = maquinaId == null ? null : maqs[maquinaId];
    if (m == null || m.limiteHorasDia == null) return double.infinity;
    return max(1, (m.limiteHorasDia! * 60 / g.slot + _eps).floor());
  }
}

_Ctx _criarContexto(Estado e, int baseMs, int nDias) {
  final config = e.config;
  final turno = config.turno;
  final g = _criarGrade(config, baseMs, nDias);
  return _Ctx(e, config, turno, g, {for (final m in e.maquinas) m.id: m}, _mascaraJanela(g, turno));
}

double _cargaDaOp(Op op, _Ctx ctx) => op.cargaOperador;
int _nSlots(double dur, _Grade g) => max(1, (dur / g.slot - _eps).ceil());

List<int>? _slotsDaOp(_Ctx ctx, Uint8List mask, num cap, int s0, int? n, int? ateExcl) {
  final g = ctx.g;
  final out = <int>[];
  var t = max(0, s0), dia = -1, own = 0;
  final limite = ateExcl == null ? g.n : min(g.n, ateExcl);
  while (t < limite && (n == null || out.length < n)) {
    if (mask[t] == 1) {
      final d = t ~/ g.spd;
      if (d != dia) {
        dia = d;
        own = 0;
      }
      if (own >= cap) {
        t = (d + 1) * g.spd;
        continue;
      }
      out.add(t);
      own++;
    }
    t++;
  }
  if (n != null && out.length < n) return null;
  return out;
}

/// Fim da operação se começar em [inicioMs], respeitando turno, pausas e limite diário.
int fimDe(Estado e, Op op, int inicioMs) {
  final config = e.config;
  final slot = _slot(config);
  final dur = op.duracaoMin > 0 ? op.duracaoMin : slot.toDouble();
  final nDias = config.horizonteDias + (dur / 60).ceil() + 14;
  final ctx = _criarContexto(e, inicioMs, nDias);
  final mask = ctx.mascara(op.maquinaId, _cargaDaOp(op, ctx));
  final slots = _slotsDaOp(ctx, mask, ctx.capDia(op.maquinaId), _slotDe(ctx.g, inicioMs), _nSlots(dur, ctx.g), null);
  if (slots == null || slots.isEmpty) return inicioMs + (dur * kMin).round();
  return _fimDoSlot(ctx.g, slots.last);
}

// ---------------------------------------------------------------- programar
String nomePedido(Pedido p) => (p.codigo.isNotEmpty ? p.codigo : p.id) + (p.cliente.isNotEmpty ? ' (${p.cliente})' : '');

List<Pedido> ordemPedidos(List<Pedido> pedidos) {
  final l = pedidos.toList();
  l.sort((a, b) {
    var c = a.prioridade.compareTo(b.prioridade);
    if (c != 0) return c;
    final pa = parseYmd(a.prazo) ?? 1 << 52, pb = parseYmd(b.prazo) ?? 1 << 52;
    c = pa.compareTo(pb);
    if (c != 0) return c;
    c = a.criadoEm.compareTo(b.criadoEm);
    if (c != 0) return c;
    return a.id.compareTo(b.id);
  });
  return l;
}

bool _opFixa(Op o) => o.status == 'concluida' || o.status == 'em_andamento' || o.travada;

String _fmt(int ms) => '${kDS[dow(ms)]} ${dm(ms)} ${hm(ms)}';

class Atraso {
  final String pedidoId;
  final int fimPrevisto;
  final String prazo;
  Atraso(this.pedidoId, this.fimPrevisto, this.prazo);
}

class ResultadoProgramacao {
  final List<Op> ops;
  final List<String> avisos;
  final List<Atraso> atrasados;
  ResultadoProgramacao(this.ops, this.avisos, this.atrasados);
}

/// Programa todos os pedidos em aberto a partir de [agora]. Mantém as operações
/// concluídas, em andamento e travadas; o resto é refeito.
ResultadoProgramacao programar(Estado e, int agora) {
  final config = e.config;
  final horizonte = config.horizonteDias;
  final etapas = e.etapas;
  final maquinas = e.maquinas;
  final pedMap = {for (final p in e.pedidos) p.id: p};
  final avisos = <String>[];
  final capOp = e.operadores.where((o) => o.ativo).length;

  // 1) ops fixas
  final fixas = e.ops.where((o) => pedMap.containsKey(o.pedidoId) && pedMap[o.pedidoId]!.status != 'orcamento' && _opFixa(o)).map((o) => o.copy()).toList();

  // 2) grade
  final hoje0 = sod(agora);
  var base = hoje0;
  for (final f in fixas) {
    if (f.fim > hoje0 && f.inicio < base) base = max(sod(f.inicio), hoje0 - 30 * kDiaMs);
  }
  final nDias = ((hoje0 - base) / kDiaMs).round() + horizonte + 1;
  final ctx = _criarContexto(e, base, nDias);
  final g = ctx.g;
  final agoraSlot = _slotTeto(g, agora);

  final occ = <String, Uint8List>{}, diaMin = <String, Uint16List>{};
  for (final m in maquinas) {
    occ[m.id] = Uint8List(g.n);
    diaMin[m.id] = Uint16List(g.nDias);
  }
  final carga = Float64List(g.n);

  bool marcar(Op op, List<int> slots) {
    final o = op.maquinaId != null ? occ[op.maquinaId] : null;
    final dmn = op.maquinaId != null ? diaMin[op.maquinaId] : null;
    final c = _cargaDaOp(op, ctx);
    var conflito = false;
    for (final t in slots) {
      if (t < 0 || t >= g.n) continue;
      if (o != null) {
        if (o[t] == 1) conflito = true;
        o[t] = 1;
      }
      if (dmn != null) dmn[t ~/ g.spd]++;
      if (c > 0) carga[t] += c;
    }
    return conflito;
  }

  for (final op in fixas) {
    final c = _cargaDaOp(op, ctx);
    final mask = ctx.mascara(op.maquinaId, c);
    final cap = ctx.capDia(op.maquinaId);
    final p = pedMap[op.pedidoId]!;
    final et = etapas.where((x) => x.id == op.etapaId).firstOrNull;
    final nomeEt = et?.nome ?? op.etapaId;
    if (op.status == 'concluida') {
      // mantém o fim registrado
    } else if (op.status == 'em_andamento') {
      var f = op.fim > agora ? op.fim : fimDe(e, op, op.inicio);
      if (f <= agora) {
        f = _msDoSlot(g, agoraSlot);
        if (f <= agora) f += g.slotMs;
        avisos.add('${nomePedido(p)}: a etapa "$nomeEt" está em andamento além do tempo previsto.');
      }
      op.fim = f;
    } else {
      op.fim = fimDe(e, op, op.inicio);
    }
    final slots = _slotsDaOp(ctx, mask, cap, _slotDe(g, op.inicio), null, _slotTeto(g, op.fim))!;
    if (marcar(op, slots) && op.status != 'concluida') {
      final m = ctx.maqs[op.maquinaId];
      avisos.add('${nomePedido(p)}: a etapa travada "$nomeEt" bate com outra operação na ${m?.nome ?? op.maquinaId}.');
    }
  }

  List<int>? buscar(Maquina? maquina, double c, double dur, int sIni) {
    final mid = maquina?.id;
    final mask = ctx.mascara(mid, c);
    final cap = ctx.capDia(mid);
    final o = mid != null ? occ[mid] : null;
    final dmn = mid != null ? diaMin[mid] : null;
    final nN = _nSlots(dur, g);
    var s = max(0, sIni);
    while (s < g.n) {
      while (s < g.n && mask[s] == 0) {
        s++;
      }
      if (s >= g.n) return null;
      final slots = <int>[];
      var t = s, dia = -1, own = 0, falha = -1;
      var falhaLim = false;
      while (slots.length < nN) {
        if (t >= g.n) return null;
        if (mask[t] == 1) {
          final d = t ~/ g.spd;
          if (d != dia) {
            dia = d;
            own = 0;
          }
          if (own >= cap) {
            t = (d + 1) * g.spd;
            continue;
          }
          if (o != null && o[t] == 1) {
            falha = t;
            break;
          }
          if (c > 0 && carga[t] + c > capOp + _eps) {
            falha = t;
            break;
          }
          if (dmn != null && dmn[d] + own + 1 > cap) {
            falhaLim = true;
            break;
          }
          slots.add(t);
          own++;
        }
        t++;
      }
      if (falha < 0 && !falhaLim) return slots;
      s = falhaLim ? s + 1 : falha + 1;
    }
    return null;
  }

  // 3) pedidos em ordem
  final novas = <Op>[];
  for (final p in ordemPedidos(e.pedidos)) {
    if (!p.ativo) continue; // concluído, cancelado ou ainda orçamento
    final puladas = p.etapasPuladas.toSet();
    // a mesma etapa pode ter mais de uma operação (reimpressão): vale a que termina por último
    final fixasDoPedido = <String, Op>{};
    for (final f in fixas.where((f) => f.pedidoId == p.id)) {
      if (f.fim >= (fixasDoPedido[f.etapaId]?.fim ?? f.fim)) fixasDoPedido[f.etapaId] = f;
    }
    final liberado = parseYmd(p.liberadoEm);
    int? prevFim;
    for (var i = 0; i < etapas.length; i++) {
      final et = etapas[i];
      if (puladas.contains(et.id)) continue;
      final fx = fixasDoPedido[et.id];
      if (fx != null) {
        prevFim = max(prevFim ?? fx.fim, fx.fim);
        continue;
      }
      var candidatas = <Maquina?>[null];
      if (et.recursoTipo != null) {
        candidatas = maquinas.where((m) => m.ativa && m.tipo == et.recursoTipo).toList();
        if (candidatas.isEmpty) {
          avisos.add('${nomePedido(p)}: não há ${et.recursoTipo} ativa para a etapa "${et.nome}". O pedido não foi programado a partir dessa etapa.');
          break;
        }
      }
      var sIni = agoraSlot;
      if (prevFim != null) sIni = max(sIni, _slotTeto(g, prevFim));
      if (liberado != null) sIni = max(sIni, _slotTeto(g, liberado));
      ({Maquina? m, double dur, double c, List<int> slots})? melhor;
      for (final m in candidatas) {
        final dur = duracaoEtapa(p, et, m, config);
        final c = et.cargaOperador ?? (m != null ? m.cargaOperador : 1.0);
        if (c > 0 && capOp == 0) continue;
        final slots = buscar(m, c, dur, sIni);
        if (slots != null && (melhor == null || slots.last < melhor.slots.last)) {
          melhor = (m: m, dur: dur, c: c, slots: slots);
        }
      }
      if (melhor == null) {
        avisos.add(capOp == 0
            ? '${nomePedido(p)}: não há operador ativo para a etapa "${et.nome}".'
            : '${nomePedido(p)}: a etapa "${et.nome}" não coube na programação dos próximos $horizonte dias.');
        break;
      }
      final op = Op(
        id: '${p.id}:${et.id}',
        pedidoId: p.id,
        etapaId: et.id,
        seq: i,
        recursoTipo: et.recursoTipo,
        maquinaId: melhor.m?.id,
        inicio: _msDoSlot(g, melhor.slots.first),
        fim: _fimDoSlot(g, melhor.slots.last),
        duracaoMin: melhor.dur,
        cargaOperador: melhor.c,
      );
      marcar(op, melhor.slots);
      novas.add(op);
      prevFim = op.fim;
    }
  }

  final ops = [...fixas, ...novas]..sort((a, b) {
      final c = a.inicio.compareTo(b.inicio);
      if (c != 0) return c;
      final c2 = a.fim.compareTo(b.fim);
      return c2 != 0 ? c2 : a.id.compareTo(b.id);
    });

  // 4) atrasos
  final atrasados = <Atraso>[];
  for (final p in ordemPedidos(e.pedidos)) {
    if (!p.ativo) continue; // concluído, cancelado ou ainda orçamento
    final lim = parseYmd(p.prazo, 23, 59);
    if (lim == null) continue;
    int? fimP;
    for (final o in ops) {
      if (o.pedidoId == p.id && (fimP == null || o.fim > fimP)) fimP = o.fim;
    }
    if (fimP != null && fimP > lim) {
      atrasados.add(Atraso(p.id, fimP, p.prazo!));
      avisos.add('${nomePedido(p)} vai atrasar: termina ${_fmt(fimP)}, prazo ${dm(lim)}.');
    }
  }
  return ResultadoProgramacao(ops, avisos, atrasados);
}

// ---------------------------------------------------------------- validar
class Conflito {
  final String opId, tipo, msg;
  Conflito(this.opId, this.tipo, this.msg);
}

_Ctx _contextoParaOps(Estado e, List<Op> ops, [int? deMs, int? ateMs]) {
  var ini = deMs ?? (1 << 62), fim = ateMs ?? -(1 << 62);
  for (final o in ops) {
    if (o.inicio < ini) ini = o.inicio;
    if (o.fim > fim) fim = o.fim;
  }
  if (ini == (1 << 62)) ini = agoraMs();
  if (fim < ini) fim = ini;
  final nDias = min(800, ((sod(fim) - sod(ini)) / kDiaMs).ceil() + 2);
  return _criarContexto(e, ini, nDias);
}

List<int> _slotsDeOpExistente(_Ctx ctx, Op op) =>
    _slotsDaOp(ctx, ctx.mascara(op.maquinaId, _cargaDaOp(op, ctx)), ctx.capDia(op.maquinaId), _slotDe(ctx.g, op.inicio), null,
        _slotTeto(ctx.g, op.fim))!;

/// Confere a programação: fora do horário, sobreposição, sobrecarga do operador, ordem das etapas e limite diário.
List<Conflito> validar(Estado e) {
  final ops = e.ops;
  final res = <Conflito>[];
  if (ops.isEmpty) return res;
  final vistos = <String>{};
  void add(Op op, String tipo, String msg) {
    if (op.status == 'concluida') return;
    if (!vistos.add('${op.id}|$tipo')) return;
    res.add(Conflito(op.id, tipo, msg));
  }

  final ctx = _contextoParaOps(e, ops);
  final g = ctx.g;
  final pedMap = {for (final p in e.pedidos) p.id: p};
  final etIdx = {for (var i = 0; i < e.etapas.length; i++) e.etapas[i].id: i};
  final etMap = {for (final x in e.etapas) x.id: x};
  String desc(Op op) {
    final p = pedMap[op.pedidoId];
    return '"${etMap[op.etapaId]?.nome ?? op.etapaId}" do pedido ${p != null ? nomePedido(p) : op.pedidoId}';
  }

  String nomeMaq(String id) => ctx.maqs[id]?.nome ?? id;
  final slotsPorOp = {for (final op in ops) op.id: _slotsDeOpExistente(ctx, op)};

  for (final op in ops) {
    if (op.maquinaId != null && !ctx.maqs.containsKey(op.maquinaId)) {
      add(op, 'fora_janela', '${desc(op)} está numa máquina que não existe mais.');
      continue;
    }
    final m = op.maquinaId != null ? ctx.maqs[op.maquinaId] : null;
    if (m != null && !m.ativa) {
      add(op, 'fora_janela', '${desc(op)} está na ${m.nome}, que está desligada (inativa).');
      continue;
    }
    final mask = ctx.mascara(op.maquinaId, _cargaDaOp(op, ctx));
    final s = _slotDe(g, op.inicio);
    if (s < 0 || s >= g.n || mask[s] == 0) {
      add(op, 'fora_janela', '${desc(op)} começa ${_fmt(op.inicio)}, fora do horário de trabalho${m != null ? ' da ${m.nome}' : ' do turno'}.');
    }
  }

  final porMaq = <String, List<Op>>{};
  for (final op in ops) {
    if (op.maquinaId != null) porMaq.putIfAbsent(op.maquinaId!, () => []).add(op);
  }
  porMaq.forEach((mid, lista) {
    lista.sort((a, b) => a.inicio != b.inicio ? a.inicio.compareTo(b.inicio) : a.id.compareTo(b.id));
    for (var i = 0; i < lista.length; i++) {
      for (var j = i + 1; j < lista.length; j++) {
        final a = lista[i], b = lista[j];
        if (b.inicio >= a.fim) break;
        final msg = '${nomeMaq(mid)}: ${desc(b)} e ${desc(a)} estão no mesmo horário (${_fmt(max(a.inicio, b.inicio))}). A máquina só faz uma coisa por vez.';
        if (b.status != 'concluida') {
          add(b, 'sobreposicao', msg);
        } else {
          add(a, 'sobreposicao', msg);
        }
      }
    }
  });

  final ativos = e.operadores.where((o) => o.ativo).toList();
  final capOp = ativos.length;
  final carga = Float64List(g.n);
  for (final op in ops) {
    final c = _cargaDaOp(op, ctx);
    if (c > 0) {
      for (final t in slotsPorOp[op.id]!) {
        if (t >= 0 && t < g.n) carga[t] += c;
      }
    }
  }
  final quem = ativos.length == 1 ? ativos[0].nome : (ativos.isNotEmpty ? 'A equipe' : 'Ninguém (sem operador ativo)');
  for (final op in ops) {
    if (!(_cargaDaOp(op, ctx) > 0)) continue;
    final t = slotsPorOp[op.id]!.where((x) => x >= 0 && x < g.n && carga[x] > capOp + _eps).firstOrNull;
    if (t != null) {
      final pct = capOp > 0 ? (carga[t] / capOp * 100).round() : 100;
      add(op, 'operador', '$quem fica sobrecarregado em ${_fmt(_msDoSlot(g, t))} ($pct% de ocupação) com ${desc(op)} rodando junto com outras tarefas.');
    }
  }

  final porPed = <String, List<Op>>{};
  for (final op in ops) {
    porPed.putIfAbsent(op.pedidoId, () => []).add(op);
  }
  porPed.forEach((_, lista) {
    lista.sort((a, b) => a.seq != b.seq ? a.seq.compareTo(b.seq) : a.inicio.compareTo(b.inicio));
    int? maxFim;
    Op? anterior;
    for (final op in lista) {
      if (maxFim != null && op.inicio < maxFim) {
        add(op, 'precedencia',
            '${desc(op)} começa ${_fmt(op.inicio)}, antes de terminar a etapa anterior ("${etMap[anterior!.etapaId]?.nome ?? anterior.etapaId}" termina ${_fmt(maxFim)}).');
      }
      if (maxFim == null || op.fim > maxFim) {
        maxFim = op.fim;
        anterior = op;
      }
    }
  });
  etIdx.length; // (mantido para ordem futura por índice)

  porMaq.forEach((mid, lista) {
    final cap = ctx.capDia(mid);
    if (cap == double.infinity) return;
    final porDia = <int, ({int n, Set<Op> ops})>{};
    for (final op in lista) {
      for (final t in slotsPorOp[op.id]!) {
        final d = t ~/ g.spd;
        final x = porDia[d] ?? (n: 0, ops: <Op>{});
        x.ops.add(op);
        porDia[d] = (n: x.n + 1, ops: x.ops);
      }
    }
    final lim = ctx.maqs[mid]!.limiteHorasDia;
    porDia.forEach((d, x) {
      if (x.n > cap) {
        final horas = r1(x.n * g.slot / 60);
        for (final op in x.ops) {
          add(op, 'limite_dia',
              '${nomeMaq(mid)} passa do limite de ${nf(lim)} h no dia ${d >= 0 && d < g.dayStart.length ? dm(g.dayStart[d]) : '?'} (programado ${nf(horas, 1)} h). Ajuste ${desc(op)}.');
        }
      }
    });
  });
  return res;
}

// ---------------------------------------------------------------- ocupação
class OcupacaoItem {
  final String id, nome;
  final double disponivelMin, programadoMin;
  final int pct;
  OcupacaoItem(this.id, this.nome, this.disponivelMin, this.programadoMin, this.pct);
}

class Ocupacao {
  final List<OcupacaoItem> maquinas;
  final OcupacaoItem operador;
  Ocupacao(this.maquinas, this.operador);
}

/// Ocupação das máquinas e do operador entre dois instantes.
Ocupacao ocupacao(Estado e, int deMs, int ateMs) {
  final turno = e.config.turno;
  final ops = e.ops.where((o) => o.inicio < ateMs && o.fim > deMs).toList();
  final ctx = _contextoParaOps(e, ops, deMs, ateMs);
  final g = ctx.g;
  double minDentro(Op op) {
    var tot = 0.0;
    for (final t in _slotsDeOpExistente(ctx, op)) {
      final a = _msDoSlot(g, t), b = a + g.slotMs;
      final x = max(a, deMs), y = min(b, ateMs);
      if (y > x) tot += (y - x) / kMin;
    }
    return tot;
  }

  final minOp = {for (final o in ops) o.id: minDentro(o)};
  final maquinas = e.maquinas.map((m) {
    final jan = janelaMaquina(m, turno);
    var disp = 0.0;
    if (m.limiteHorasDia != null) {
      final lim = m.limiteHorasDia! * 60;
      final d0 = dt(sod(deMs));
      for (var i = 0;; i++) {
        final a = DateTime(d0.year, d0.month, d0.day + i).millisecondsSinceEpoch;
        if (a >= ateMs) break;
        final b = DateTime(d0.year, d0.month, d0.day + i + 1).millisecondsSinceEpoch;
        disp += min(lim, minutosUteis(jan, max(a, deMs), min(b, ateMs)));
      }
    } else {
      disp = minutosUteis(jan, deMs, ateMs);
    }
    final prog = ops.where((o) => o.maquinaId == m.id).fold<double>(0, (s, o) => s + minOp[o.id]!);
    return OcupacaoItem(m.id, m.nome, r1(disp), r1(prog), disp > 0 ? (prog / disp * 100).round() : 0);
  }).toList();
  final nOp = e.operadores.where((o) => o.ativo).length;
  final dispOp = minutosUteis(turno, deMs, ateMs) * nOp;
  final progOp = ops.fold<double>(0, (s, o) => o.cargaOperador > 0 ? s + minOp[o.id]! * o.cargaOperador : s);
  return Ocupacao(maquinas, OcupacaoItem('operador', 'Operador', r1(dispOp), r1(progOp), dispOp > 0 ? (progOp / dispOp * 100).round() : 0));
}

int? fimPrevisto(Estado e, String pedidoId) {
  int? f;
  for (final o in e.ops) {
    if (o.pedidoId == pedidoId && (f == null || o.fim > f)) f = o.fim;
  }
  return f;
}

// ---------------------------------------------------------------- exemplos
int _somaDiasUteis(int ms, int n) {
  var d = dt(sod(ms));
  var k = 0;
  while (k < n) {
    d = DateTime(d.year, d.month, d.day + 1);
    if (d.weekday != DateTime.saturday && d.weekday != DateTime.sunday) k++;
  }
  return d.millisecondsSinceEpoch;
}

/// Pedidos de exemplo de clientes de Boituva e região.
List<Pedido> exemplos(int hoje) {
  final h0 = sod(hoje);
  Aplicacao a(String l, double w, double h) => Aplicacao(l, w, h);
  final base = [
    ('Auto Center Castelinho (Boituva)', 'Camiseta preta uniforme da oficina', 20, [a('Frente', 10, 10), a('Manga', 7, 7)], 3, 1, <String>[], 'Logo no peito esquerdo, manga direita'),
    ('Padaria Pão de Ouro (Boituva)', 'Camiseta branca atendimento', 30, [a('Frente', 10, 10), a('Costas', 25, 30)], 6, 2, <String>[], ''),
    ('Pet Shop Patinhas (Boituva)', 'Camiseta azul banho e tosa', 12, [a('Frente', 10, 10), a('Costas', 20, 20)], 4, 1, <String>[], 'Cliente busca na loja'),
    ('Academia Corpo em Forma (Iperó)', 'Regata dry fit professores', 15, [a('Costas', 25, 30)], 7, 2, <String>[], ''),
    ('Construtora Horizonte (Sorocaba)', 'Camiseta cinza obra', 25, [a('Frente', 10, 10), a('Costas', 25, 30), a('Manga', 7, 7)], 9, 2, <String>[], 'Tamanhos P a GG'),
    ('Escola Pequenos Passos (Tatuí)', 'Camiseta branca uniforme escolar', 40, [a('Frente', 10, 10)], 10, 3, ['arte'], 'Arte reaproveitada do pedido do ano passado'),
  ];
  return [
    for (var i = 0; i < base.length; i++)
      Pedido(
        id: 'p_ex${i + 1}',
        codigo: 'P-${(i + 1).toString().padLeft(4, '0')}',
        cliente: base[i].$1,
        descricao: base[i].$2,
        pecas: base[i].$3,
        aplicacoes: base[i].$4,
        prazo: ymd(_somaDiasUteis(h0, base[i].$5)),
        prioridade: base[i].$6,
        etapasPuladas: base[i].$7,
        obs: base[i].$8,
        criadoEm: h0 - (base.length - i) * 3600000,
      ),
  ];
}
