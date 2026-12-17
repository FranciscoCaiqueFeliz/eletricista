// Gráfico Gantt da programação: uma linha por máquina + linha manual + carga do operador.
// Arraste uma barra (mouse) ou toque e segure e arraste (celular) para mudar o horário ou a máquina.
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/engine.dart' as eng;
import '../../core/models.dart';
import '../../core/util.dart';
import '../../state/app_state.dart';
import '../theme.dart';

/// Janela visível: [ini] (meia-noite do 1º dia), [n] dias, de [a] a [b] minutos do dia.
class GJanela {
  final int ini, n, a, b;
  GJanela(this.ini, this.n, this.a, this.b);
  int get fim => addDays(ini, n);

  double tFrac(int t) {
    final di = ((sod(t) - ini) / kDiaMs).round();
    if (di < 0) return 0;
    if (di >= n) return 1;
    final w = ((minDoDia(t) - a) / (b - a)).clamp(0.0, 1.0);
    return (di + w) / n;
  }

  int fracT(double f) {
    f = f.clamp(0.0, 0.99999);
    final x = f * n;
    final di = x.floor();
    return atMin(addDays(ini, di), a + (x - di) * (b - a));
  }

  /// Pedaços [esq, largura] (frações) de um intervalo, um por dia visível.
  /// Com [jan], corta os dias sem expediente e as horas fora do expediente.
  List<(double, double)> segmentos(int s, int f, [Janela? jan]) {
    final out = <(double, double)>[];
    final iv = jan == null ? null : eng.intervalosDia(jan);
    for (var di = 0; di < n; di++) {
      final dia = addDays(ini, di), vs = atMin(dia, a), ve = atMin(dia, b);
      var s2 = max(s, vs), f2 = min(f, ve);
      if (jan != null && iv!.isNotEmpty && iv.first[0] < iv.last[1]) {
        if (!jan.dias.contains(dow(dia))) continue;
        s2 = max(s2, atMin(dia, iv.first[0]));
        f2 = min(f2, atMin(dia, iv.last[1]));
      }
      if (f2 > s2) out.add(((di + (s2 - vs) / (ve - vs)) / n, (f2 - s2) / (ve - vs) / n));
    }
    return out;
  }
}

class GMarco {
  final int t;
  final String rotulo;
  final Color cor;
  final String? linha; // id da máquina, '_manual' ou null (todas)
  GMarco(this.t, this.rotulo, this.cor, [this.linha]);
}

class GLinha {
  final String id, nome, tipo;
  final Color cor;
  final Janela jan;
  final List<Op> ops;
  GLinha(this.id, this.nome, this.tipo, this.cor, this.jan, this.ops);
}

int snap5(int t) {
  final d = dt(t);
  final m = ((d.hour * 60 + d.minute + d.second / 60) / 5).round() * 5;
  return DateTime(d.year, d.month, d.day).millisecondsSinceEpoch + m * kMin;
}

class Gantt extends StatefulWidget {
  final AppState s;
  final GJanela g;
  final List<GLinha> linhas;
  final List<GMarco> marcos;
  final Set<String> atrasa, conflito;
  final bool podeMover;
  final void Function(Op) onTap;
  const Gantt({
    super.key,
    required this.s,
    required this.g,
    required this.linhas,
    required this.marcos,
    required this.atrasa,
    required this.conflito,
    required this.podeMover,
    required this.onTap,
  });
  @override
  State<Gantt> createState() => _GanttState();
}

class _GanttState extends State<Gantt> {
  static const hHead = 44.0, hMarcos = 26.0, hLinha = 58.0, hCarga = 30.0;
  final scroll = ScrollController();
  String? dragId;
  Offset drag = Offset.zero;
  double largura = 1;

  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  void _inicio(Op o) {
    if (!widget.podeMover || o.status == 'concluida') return;
    setState(() {
      dragId = o.id;
      drag = Offset.zero;
    });
  }

  void _mover(Offset delta) {
    if (dragId == null) return;
    setState(() => drag += delta);
  }

  void _fim(Op o, int linhaIdx) {
    if (dragId == null) return;
    final d = drag;
    setState(() => dragId = null);
    if (d.distance < 6) return;
    final g = widget.g;
    final novoIni = snap5(g.fracT(g.tFrac(o.inicio) + d.dx / largura));
    var maqId = o.maquinaId;
    final alvo = linhaIdx + (d.dy / hLinha).round();
    if (o.recursoTipo != null && alvo >= 0 && alvo < widget.linhas.length) {
      final l = widget.linhas[alvo];
      if (l.tipo == o.recursoTipo) maqId = l.id;
    }
    widget.s.moverOp(o.id, maqId, novoIni);
  }

  @override
  Widget build(BuildContext context) {
    final g = widget.g;
    final cs = Theme.of(context).colorScheme;
    final estreito = MediaQuery.sizeOf(context).width < 600;
    final nameW = estreito ? 84.0 : 118.0;
    final minW = g.n == 1 ? 640.0 : g.n == 3 ? 980.0 : 1300.0;
    final linhaBorda = BorderSide(color: cs.outlineVariant);
    final turno = widget.s.config.turno;

    Widget nome(String txt, double h, {Color? cor, bool fraco = false}) => Container(
          height: h,
          width: nameW,
          padding: const EdgeInsets.symmetric(horizontal: 6),
          decoration: BoxDecoration(border: Border(right: linhaBorda, bottom: linhaBorda)),
          alignment: Alignment.centerLeft,
          child: Row(children: [
            if (cor != null) Container(width: 10, height: 10, margin: const EdgeInsets.only(right: 4), decoration: BoxDecoration(color: cor, borderRadius: BorderRadius.circular(3))),
            Expanded(
                child: Text(txt,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: estreito ? 11.5 : 13, fontWeight: fraco ? FontWeight.w500 : FontWeight.w600, color: fraco ? cs.onSurfaceVariant : null))),
          ]),
        );

    return Container(
      decoration: BoxDecoration(border: Border.all(color: cs.outlineVariant), borderRadius: BorderRadius.circular(12)),
      clipBehavior: Clip.antiAlias,
      child: LayoutBuilder(builder: (c, k) {
        largura = max(k.maxWidth - nameW, minW);
        final W = largura;
        return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Column(children: [
            nome(g.n == 1 ? kDSL[dow(g.ini)] : '', hHead),
            if (widget.marcos.isNotEmpty) nome('Marcos', hMarcos, fraco: true),
            for (final l in widget.linhas) nome(l.nome, hLinha, cor: l.cor),
            nome('Carga de ${widget.s.nomeOperador.split(' ').first}', hCarga, fraco: true),
          ]),
          Expanded(
            child: Scrollbar(
              controller: scroll,
              child: SingleChildScrollView(
                controller: scroll,
                scrollDirection: Axis.horizontal,
                child: SizedBox(
                  width: W,
                  child: Column(children: [
                    _trilha(hHead, CustomPaint(size: Size(W, hHead), painter: _Cabecalho(g, cs))),
                    if (widget.marcos.isNotEmpty)
                      _trilha(hMarcos, Stack(clipBehavior: Clip.none, children: [
                        for (final mk in widget.marcos.where((m) => m.t >= g.ini && m.t < g.fim))
                          Positioned(
                            left: g.tFrac(mk.t) * W,
                            top: 3,
                            child: Tooltip(
                              message: '${mk.rotulo} — ${dmhm(mk.t)}',
                              child: Container(
                                constraints: const BoxConstraints(maxWidth: 160),
                                padding: const EdgeInsets.fromLTRB(5, 3, 6, 3),
                                decoration: BoxDecoration(color: mk.cor, borderRadius: const BorderRadius.horizontal(right: Radius.circular(4))),
                                child: Text(mk.rotulo, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11, color: tintaPara(mk.cor))),
                              ),
                            ),
                          ),
                      ])),
                    for (var i = 0; i < widget.linhas.length; i++) _linha(i, W, turno),
                    _trilha(hCarga, CustomPaint(size: Size(W, hCarga), painter: _Carga(widget.s, g, turno, cs))),
                  ]),
                ),
              ),
            ),
          ),
        ]);
      }),
    );
  }

  Widget _trilha(double h, Widget child) => Container(
        height: h,
        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: Theme.of(context).colorScheme.outlineVariant))),
        child: child,
      );

  Widget _linha(int idx, double W, Janela turno) {
    final l = widget.linhas[idx];
    final g = widget.g;
    final cs = Theme.of(context).colorScheme;
    final barras = <Widget>[];
    for (final o in l.ops) {
      if (!(o.fim > g.ini && o.inicio < g.fim)) continue;
      final m = widget.s.maq(o.maquinaId);
      final cor = m != null ? corHex(m.cor) : Cores.manual;
      final rot = widget.s.nomeOp(o);
      final tit = '$rot — ${dmhm(o.inicio)} a ${hm(o.fim)} (${durTxt(o.duracaoMin)})${o.travada ? ', travada' : ''}'
          '${o.status == 'concluida' ? ', concluída' : o.status == 'em_andamento' ? ', em andamento' : ''}';
      final atrasa = widget.atrasa.contains(o.pedidoId) && o.status != 'concluida';
      final conf = widget.conflito.contains(o.id);
      final arrastando = dragId == o.id;
      for (final (esq, larg) in g.segmentos(o.inicio, o.fim, l.jan)) {
        Widget bar = Container(
          height: 42,
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          decoration: BoxDecoration(
            color: cor.withValues(alpha: o.status == 'concluida' ? .55 : 1),
            borderRadius: BorderRadius.circular(6),
            border: atrasa || conf ? Border.all(color: Cores.bad, width: 2.5) : null,
            boxShadow: arrastando ? const [BoxShadow(blurRadius: 12, color: Colors.black26, offset: Offset(0, 4))] : null,
          ),
          child: Row(children: [
            if (o.travada) Icon(Icons.lock, size: 12, color: tintaPara(cor)),
            if (o.status == 'concluida') Icon(Icons.check, size: 12, color: tintaPara(cor)),
            Expanded(
              child: Text(rot,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, height: 1.2, color: tintaPara(cor))),
            ),
          ]),
        );
        if (o.status == 'em_andamento') {
          bar = Stack(children: [bar, Positioned(left: 0, right: 0, bottom: 0, child: Container(height: 4, color: Colors.black38))]);
        }
        bar = Tooltip(message: tit, waitDuration: const Duration(milliseconds: 500), child: bar);
        // mouse: arrasta direto; toque: segura e arrasta
        bar = GestureDetector(
          onTap: () => widget.onTap(o),
          onLongPressStart: (_) => _inicio(o),
          onLongPressMoveUpdate: (d) {
            if (dragId == o.id) setState(() => drag = d.offsetFromOrigin);
          },
          onLongPressEnd: (_) => _fim(o, idx),
          child: GestureDetector(
            supportedDevices: const {PointerDeviceKind.mouse, PointerDeviceKind.trackpad},
            onPanStart: (_) => _inicio(o),
            onPanUpdate: (d) => _mover(d.delta),
            onPanEnd: (_) => _fim(o, idx),
            child: MouseRegion(cursor: widget.podeMover && o.status != 'concluida' ? SystemMouseCursors.grab : SystemMouseCursors.click, child: bar),
          ),
        );
        if (arrastando) bar = Transform.translate(offset: drag, child: bar);
        barras.add(Positioned(left: esq * W, width: max(larg * W, 4), top: 8, child: bar));
      }
    }
    final linhasMarco = widget.marcos.where((mk) => (mk.linha == null || mk.linha == l.id) && mk.t >= g.ini && mk.t < g.fim);
    return _trilha(
      hLinha,
      Stack(clipBehavior: Clip.none, children: [
        Positioned.fill(child: CustomPaint(painter: _Fundo(g, l.jan, cs))),
        for (final mk in linhasMarco) Positioned(left: g.tFrac(mk.t) * W, top: 0, bottom: 0, child: CustomPaint(size: const Size(2, hLinha), painter: _Tracejado(mk.cor))),
        ...barras.where((b) => true),
      ]),
    );
  }
}

class _Fundo extends CustomPainter {
  final GJanela g;
  final Janela jan;
  final ColorScheme cs;
  _Fundo(this.g, this.jan, this.cs);
  @override
  void paint(Canvas c, Size s) {
    final off = Paint()..color = cs.onSurface.withValues(alpha: .07);
    double x(int di, num m) => (di + (m - g.a) / (g.b - g.a)) / g.n * s.width;
    for (var di = 0; di < g.n; di++) {
      final dw = dow(addDays(g.ini, di));
      if (!jan.dias.contains(dw)) {
        c.drawRect(Rect.fromLTRB(x(di, g.a), 0, x(di, g.b), s.height), off);
        continue;
      }
      final ini = hmToMin(jan.inicio), fim = hmToMin(jan.fim);
      if (ini > g.a) c.drawRect(Rect.fromLTRB(x(di, g.a), 0, x(di, min(ini, g.b)), s.height), off);
      if (fim < g.b) c.drawRect(Rect.fromLTRB(x(di, max(fim, g.a)), 0, x(di, g.b), s.height), off);
      for (final p in jan.pausas ?? <Pausa>[]) {
        final a = max(g.a, hmToMin(p.inicio)), b = min(g.b, hmToMin(p.fim));
        if (b > a) c.drawRect(Rect.fromLTRB(x(di, a), 0, x(di, b), s.height), off);
      }
    }
    final sep = Paint()..color = cs.outline;
    for (var di = 1; di < g.n; di++) {
      c.drawLine(Offset(di / g.n * s.width, 0), Offset(di / g.n * s.width, s.height), sep);
    }
    final passo = g.n == 1 ? 60 : g.n == 3 ? 120 : 0;
    if (passo > 0) {
      final tick = Paint()..color = cs.outlineVariant;
      for (var di = 0; di < g.n; di++) {
        for (var m = g.a + passo; m < g.b; m += passo) {
          final xx = x(di, m);
          for (var y = 0.0; y < s.height; y += 4) {
            c.drawLine(Offset(xx, y), Offset(xx, y + 1.5), tick);
          }
        }
      }
    }
    final now = agoraMs(), mn = minDoDia(now);
    if (now >= g.ini && now < g.fim && mn >= g.a && mn < g.b) {
      final xx = g.tFrac(now) * s.width;
      c.drawLine(Offset(xx, 0), Offset(xx, s.height), Paint()
        ..color = cs.primary
        ..strokeWidth = 2);
    }
  }

  @override
  bool shouldRepaint(_Fundo o) => true;
}

class _Tracejado extends CustomPainter {
  final Color cor;
  _Tracejado(this.cor);
  @override
  void paint(Canvas c, Size s) {
    final p = Paint()
      ..color = cor
      ..strokeWidth = 2;
    for (var y = 0.0; y < s.height; y += 6) {
      c.drawLine(Offset(0, y), Offset(0, y + 3), p);
    }
  }

  @override
  bool shouldRepaint(_Tracejado o) => o.cor != cor;
}

class _Cabecalho extends CustomPainter {
  final GJanela g;
  final ColorScheme cs;
  _Cabecalho(this.g, this.cs);
  void _txt(Canvas c, String t, Offset o, {double size = 13, FontWeight w = FontWeight.w700, Color? cor, bool centro = false}) {
    final pb = ui.ParagraphBuilder(ui.ParagraphStyle(fontSize: size, fontWeight: w))
      ..pushStyle(ui.TextStyle(color: cor ?? cs.onSurface))
      ..addText(t);
    final p = pb.build()..layout(const ui.ParagraphConstraints(width: 200));
    c.drawParagraph(p, centro ? o - Offset(p.maxIntrinsicWidth / 2, 0) : o);
  }

  @override
  void paint(Canvas c, Size s) {
    final hoje = ymd(agoraMs());
    final passo = g.n == 1 ? 60 : g.n == 3 ? 120 : 0;
    for (var di = 0; di < g.n; di++) {
      final d = addDays(g.ini, di);
      final x0 = di / g.n * s.width;
      _txt(c, '${kDS[dow(d)]} ${dm(d)}${ymd(d) == hoje ? ' · hoje' : ''}', Offset(x0 + 6, 3), cor: ymd(d) == hoje ? cs.primary : null);
      if (di > 0) c.drawLine(Offset(x0, 0), Offset(x0, s.height), Paint()..color = cs.outline);
      if (passo > 0) {
        for (var m = g.a + passo; m < g.b; m += passo) {
          final x = (di + (m - g.a) / (g.b - g.a)) / g.n * s.width;
          _txt(c, '${pad(m ~/ 60)}h', Offset(x, s.height - 16), size: 11, w: FontWeight.w400, cor: cs.onSurfaceVariant, centro: true);
        }
      }
    }
  }

  @override
  bool shouldRepaint(_Cabecalho o) => true;
}

/// Barras de carga do operador por hora (vermelho = passou de 100%).
class _Carga extends CustomPainter {
  final AppState s;
  final GJanela g;
  final Janela turno;
  final ColorScheme cs;
  _Carga(this.s, this.g, this.turno, this.cs);
  @override
  void paint(Canvas c, Size sz) {
    final cap = s.nOperadores;
    final ops = s.ops.where((o) => o.cargaOperador > 0 && o.fim > g.ini && o.inicio < g.fim).toList();
    final off = Paint()..color = cs.onSurface.withValues(alpha: .07);
    for (var di = 0; di < g.n; di++) {
      if (!turno.dias.contains(dow(addDays(g.ini, di)))) {
        c.drawRect(Rect.fromLTWH(di / g.n * sz.width, 0, sz.width / g.n, sz.height), off);
      }
    }
    for (var di = 0; di < g.n; di++) {
      final dia = addDays(g.ini, di);
      for (var m = g.a; m < g.b; m += 60) {
        final t0 = atMin(dia, m), t1 = atMin(dia, m + 60);
        var carga = 0.0;
        for (final o in ops) {
          final a = max(o.inicio, t0), b = min(o.fim, t1);
          if (b <= a) continue;
          final mins = min((b - a) / kMin, eng.minutosUteis(turno, a, b));
          carga += mins * o.cargaOperador;
        }
        if (carga <= 0) continue;
        final pct = carga / (60 * cap) * 100;
        final l = (di + (m - g.a) / (g.b - g.a)) / g.n * sz.width, w = 60 / (g.b - g.a) / g.n * sz.width;
        final h = (pct / 1.5).clamp(8, 100) / 100 * sz.height;
        c.drawRRect(
            RRect.fromRectAndCorners(Rect.fromLTWH(l + 1, sz.height - h, max(1, w - 2), h), topLeft: const Radius.circular(2), topRight: const Radius.circular(2)),
            Paint()..color = pct > 100.5 ? Cores.bad : cs.outline);
      }
    }
  }

  @override
  bool shouldRepaint(_Carga o) => true;
}
