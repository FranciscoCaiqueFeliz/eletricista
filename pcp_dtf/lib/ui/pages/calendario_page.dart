// Calendário de prazos e marcos: entregas, envio ao transporte, fim de cada máquina e o que termina em cada dia.
import 'package:material_ui/material_ui.dart';

import '../../core/engine.dart' as eng;
import '../../core/marcos.dart';
import '../../core/models.dart';
import '../../core/util.dart';
import '../../data/repo.dart';
import '../../main.dart';
import '../../state/app_state.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'pedidos_page.dart' show abrirPedido;
import 'programacao_page.dart' show abrirOp;

/// Um evento do dia no calendário.
class EvCal {
  final int t;
  final String titulo, cor;
  final String? sub, risco, pedidoId, marcoSoltoId;
  final Op? op;
  final IconData icone;
  EvCal({required this.t, required this.titulo, required this.cor, required this.icone, this.sub, this.risco, this.pedidoId, this.marcoSoltoId, this.op});
}

Map<String, List<EvCal>> eventosCalendario(AppState s, {bool fimMaquinas = true}) {
  final out = <String, List<EvCal>>{};
  void add(EvCal e) => (out[ymd(e.t)] ??= []).add(e);
  final now = agoraMs();
  final ctx = s.contexto();
  for (final p in s.pedidos.where((p) => p.ativo)) {
    final t = p.prazo == null ? null : parseYmd(p.prazo, 23, 59);
    if (t != null) {
      final f = ctx.atrasa[p.id];
      add(EvCal(
        t: t,
        titulo: 'Prazo ${p.codigo} ${p.cliente}',
        sub: '${p.pecas} peças · fim previsto ${dmhm(ctx.fim[p.id])}',
        cor: kCorPrazo,
        icone: Icons.flag,
        risco: f != null ? 'Termina ${dmhm(f)}, depois do prazo.' : null,
        pedidoId: p.id,
      ));
    }
  }
  for (final mk in todosMarcos(s.pedidos, s.marcos)) {
    final p = s.ped(mk.pedidoId);
    final tp = tipoMarco(mk.tipoId);
    add(EvCal(
      t: mk.t,
      titulo: nomeMarco(mk, p),
      sub: [if (mk.hora.isNotEmpty) hm(mk.t), if (mk.maquinaId != null) s.maq(mk.maquinaId)?.nome ?? '', if (mk.obs.isNotEmpty) mk.obs].where((x) => x.isNotEmpty).join(' · '),
      cor: tp.cor,
      icone: switch (tp.id) { 'entrega' => Icons.local_shipping, 'transporte' => Icons.outbox, 'outro' => Icons.push_pin, _ => Icons.precision_manufacturing },
      risco: avaliarMarco(mk, p, p == null ? [] : s.opsDoPedido(p.id), s.etapas, now),
      pedidoId: mk.origem == 'pedido' ? mk.pedidoId : null,
      marcoSoltoId: mk.origem == 'solto' ? mk.marcoId : null,
    ));
  }
  if (fimMaquinas) {
    // Fim de cada máquina: a última produção de cada máquina em cada pedido.
    final ult = <String, Op>{};
    for (final o in s.ops) {
      if (o.maquinaId == null || o.status == 'concluida') continue;
      final p = s.ped(o.pedidoId);
      if (p == null || !p.ativo) continue;
      final k = '${o.pedidoId}|${o.maquinaId}';
      if ((ult[k]?.fim ?? 0) < o.fim) ult[k] = o;
    }
    for (final o in ult.values) {
      final m = s.maq(o.maquinaId)!;
      final p = s.ped(o.pedidoId)!;
      add(EvCal(t: o.fim, titulo: 'Fim ${m.nome} — ${p.codigo}', sub: '${s.etp(o.etapaId)?.nome ?? o.etapaId} · ${p.cliente}', cor: m.cor, icone: Icons.check_circle_outline, op: o));
    }
  }
  for (final l in out.values) {
    l.sort((a, b) => a.t.compareTo(b.t));
  }
  return out;
}

class CalendarioPage extends StatefulWidget {
  const CalendarioPage({super.key});
  @override
  State<CalendarioPage> createState() => _CalendarioPageState();
}

class _CalendarioPageState extends State<CalendarioPage> {
  late int mes = _inicioMes(agoraMs());
  bool lista = false, fimMaquinas = true;

  static int _inicioMes(int ms) {
    final d = dt(ms);
    return DateTime(d.year, d.month, 1).millisecondsSinceEpoch;
  }

  int _mesMais(int n) {
    final d = dt(mes);
    return DateTime(d.year, d.month + n, 1).millisecondsSinceEpoch;
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final ev = eventosCalendario(s, fimMaquinas: fimMaquinas);
    final d = dt(mes);
    final hoje = ymd(agoraMs());
    final riscos = ev.values.expand((l) => l).where((e) => e.risco != null && e.t >= sod(agoraMs())).toList()..sort((a, b) => a.t.compareTo(b.t));
    final usarLista = lista || !telaLarga(context);
    return Pagina(children: [
      Cabecalho('Calendário de prazos', sub: const Text('Prazos, entregas, envio ao transporte e fim de cada máquina.'), acoes: [
        FilledButton.icon(onPressed: () => abrirMarco(context, s, null, data: hoje), icon: const Icon(Icons.add), label: const Text('Novo marco')),
      ]),
      for (final r in riscos.take(5)) Aviso(tipo: 'bad', child: Text(r.risco!)),
      Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
        IconButton.outlined(onPressed: () => setState(() => mes = _mesMais(-1)), icon: const Icon(Icons.chevron_left), tooltip: 'Mês anterior'),
        SizedBox(
            width: 170,
            child: Text('${kMeses[d.month - 1]} ${d.year}', textAlign: TextAlign.center, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800))),
        IconButton.outlined(onPressed: () => setState(() => mes = _mesMais(1)), icon: const Icon(Icons.chevron_right), tooltip: 'Próximo mês'),
        TextButton(onPressed: () => setState(() => mes = _inicioMes(agoraMs())), child: const Text('Hoje')),
        FilterChip(label: const Text('Fim de cada máquina'), selected: fimMaquinas, onSelected: (v) => setState(() => fimMaquinas = v)),
        if (telaLarga(context)) FilterChip(label: const Text('Ver em lista'), selected: lista, onSelected: (v) => setState(() => lista = v)),
      ]),
      const SizedBox(height: 8),
      Wrap(spacing: 14, runSpacing: 4, children: [
        _Leg(kCorPrazo, 'Prazo do pedido'),
        for (final t in kTiposMarco) _Leg(t.cor, t.nome),
      ]),
      const SizedBox(height: 12),
      if (usarLista) _Lista(s: s, ev: ev, mes: mes) else _Grade(s: s, ev: ev, mes: mes),
    ]);
  }
}

class _Leg extends StatelessWidget {
  final String cor, t;
  const _Leg(this.cor, this.t);
  @override
  Widget build(BuildContext context) =>
      Row(mainAxisSize: MainAxisSize.min, children: [Bolinha(corHex(cor), size: 10), const SizedBox(width: 5), Text(t, style: const TextStyle(fontSize: 12))]);
}

class _Grade extends StatelessWidget {
  final AppState s;
  final Map<String, List<EvCal>> ev;
  final int mes;
  const _Grade({required this.s, required this.ev, required this.mes});
  @override
  Widget build(BuildContext context) {
    final d = dt(mes);
    final ini = addDays(mes, -dow(mes));
    final ultimo = DateTime(d.year, d.month + 1, 0).millisecondsSinceEpoch;
    final semanas = ((ymd(ultimo).compareTo(ymd(addDays(ini, 35))) >= 0) ? 6 : 5);
    final hoje = ymd(agoraMs());
    final cs = Theme.of(context).colorScheme;
    return Column(children: [
      Row(children: [for (final n in kDS) Expanded(child: Center(child: Text(n, style: const TextStyle(fontWeight: FontWeight.w700))))]),
      const SizedBox(height: 4),
      for (var w = 0; w < semanas; w++)
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (var i = 0; i < 7; i++)
            Builder(builder: (context) {
              final dia = addDays(ini, w * 7 + i);
              final k = ymd(dia);
              final l = ev[k] ?? const <EvCal>[];
              final fora = dt(dia).month != d.month;
              final oc = fora ? null : eng.ocupacao(s.estado, dia, addDays(dia, 1)).operador;
              return Expanded(
                child: InkWell(
                  onTap: () => abrirDia(context, s, dia),
                  child: Container(
                    height: 128,
                    margin: const EdgeInsets.all(2),
                    padding: const EdgeInsets.all(5),
                    decoration: BoxDecoration(
                      color: fora ? cs.surfaceContainerLowest : cs.surface,
                      border: Border.all(color: k == hoje ? cs.primary : cs.outlineVariant, width: k == hoje ? 2 : 1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        Text('${dt(dia).day}', style: TextStyle(fontWeight: FontWeight.w800, color: fora ? cs.outline : null)),
                        const Spacer(),
                        if (oc != null && oc.disponivelMin > 0 && oc.pct > 0)
                          Text('${oc.pct}%', style: TextStyle(fontSize: 11, color: oc.pct > 90 ? Cores.bad : cs.onSurfaceVariant)),
                      ]),
                      for (final e in l.take(4))
                        Container(
                          margin: const EdgeInsets.only(top: 2),
                          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                          width: double.infinity,
                          decoration: BoxDecoration(
                            color: corHex(e.cor).withValues(alpha: .16),
                            border: Border(left: BorderSide(color: e.risco != null ? Cores.bad : corHex(e.cor), width: 3)),
                          ),
                          child: Text(e.titulo, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11)),
                        ),
                      if (l.length > 4) Text('+${l.length - 4}', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                    ]),
                  ),
                ),
              );
            }),
        ]),
    ]);
  }
}

class _Lista extends StatelessWidget {
  final AppState s;
  final Map<String, List<EvCal>> ev;
  final int mes;
  const _Lista({required this.s, required this.ev, required this.mes});
  @override
  Widget build(BuildContext context) {
    final d = dt(mes);
    final dias = ev.keys.where((k) => k.startsWith('${d.year}-${pad(d.month)}')).toList()..sort();
    if (dias.isEmpty) return const Text('Nada marcado neste mês.');
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final k in dias) ...[
        Padding(
          padding: const EdgeInsets.only(top: 10, bottom: 4),
          child: Text(dataLonga(parseYmd(k)!), style: const TextStyle(fontWeight: FontWeight.w800)),
        ),
        Card(child: Column(children: [for (final e in ev[k]!) TileEvento(s: s, e: e)])),
      ],
    ]);
  }
}

class TileEvento extends StatelessWidget {
  final AppState s;
  final EvCal e;
  const TileEvento({super.key, required this.s, required this.e});
  @override
  Widget build(BuildContext context) => ListTile(
        leading: Icon(e.icone, color: corHex(e.cor)),
        title: Text(e.titulo, style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text([if (e.sub != null && e.sub!.isNotEmpty) e.sub!, if (e.risco != null) '⚠ ${e.risco}'].join('\n'),
            style: TextStyle(color: e.risco != null ? Cores.bad : null)),
        trailing: Text(hm(e.t) == '23:59' ? '' : hm(e.t)),
        onTap: () {
          if (e.op != null) {
            abrirOp(context, s, e.op!);
          } else if (e.marcoSoltoId != null) {
            abrirMarco(context, s, e.marcoSoltoId);
          } else if (e.pedidoId != null && s.socio) {
            abrirPedido(context, s, e.pedidoId!);
          }
        },
      );
}

/// Painel com tudo o que acontece num dia: eventos e produções programadas.
Future<void> abrirDia(BuildContext context, AppState s, int dia) => abrirPainel(context, (c) {
      final st = AppScope.of(c);
      final ev = eventosCalendario(st)[ymd(dia)] ?? const <EvCal>[];
      final ops = st.ops.where((o) => o.inicio < addDays(dia, 1) && o.fim > dia).toList()..sort((a, b) => a.inicio.compareTo(b.inicio));
      final oc = eng.ocupacao(st.estado, dia, addDays(dia, 1));
      return Painel(titulo: dataLonga(dia), rodape: [
        FilledButton.icon(onPressed: () => abrirMarco(c, st, null, data: ymd(dia)), icon: const Icon(Icons.add), label: const Text('Novo marco neste dia')),
      ], children: [
        if (oc.operador.disponivelMin > 0)
          Text('Operador ocupado ${oc.operador.pct}% · ${oc.maquinas.map((m) => '${m.nome} ${m.pct}%').join(' · ')}')
        else
          const Text('Dia sem expediente.'),
        Grupo('Prazos e marcos', children: [
          if (ev.isEmpty) const Text('Nada marcado.'),
          for (final e in ev) TileEvento(s: st, e: e),
        ]),
        Grupo('Produção programada (${ops.length})', children: [
          if (ops.isEmpty) const Text('Nenhuma produção neste dia.'),
          for (final o in ops)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Bolinha(corHex(st.maq(o.maquinaId)?.cor ?? '#868e96')),
              title: Text(st.nomeOp(o)),
              subtitle: Text('${hm(o.inicio)}–${hm(o.fim)} · ${st.maq(o.maquinaId)?.nome ?? 'manual'}${o.status == 'concluida' ? ' · feita' : ''}'),
              onTap: () => abrirOp(c, st, o),
            ),
        ]),
      ]);
    });

/// Marco solto (não ligado a um pedido em edição): ex. "Transportadora passa às 15h".
Future<void> abrirMarco(BuildContext context, AppState s, String? id, {String? data}) {
  final orig = id == null ? null : s.marcos.where((m) => m.id == id).firstOrNull;
  final m = orig != null ? Marco.fromJson(orig.toJson()) : Marco(id: uid('mk'), tipoId: 'transporte', data: data ?? ymd(agoraMs()), hora: '15:00');
  String? erro;
  return abrirPainel(context, (c) {
    return StatefulBuilder(
      builder: (c, set) => Painel(titulo: orig == null ? 'Novo marco' : 'Marco', rodape: [
        FilledButton(
          onPressed: () {
            if (m.tipoId == 'outro' && m.titulo.trim().isEmpty) return set(() => erro = 'Dê um nome ao marco.');
            m.titulo = m.titulo.trim();
            s.put(Col.marcos, m);
            Navigator.pop(c);
          },
          child: const Text('Salvar'),
        ),
        if (orig != null)
          OutlinedButton(
            style: OutlinedButton.styleFrom(foregroundColor: Cores.bad),
            onPressed: () {
              s.del(Col.marcos, m.id);
              Navigator.pop(c);
            },
            child: const Text('Excluir'),
          ),
      ], children: [
        CampoEscolha<String>(rotulo: 'Tipo', valor: m.tipoId, opcoes: {for (final t in kTiposMarco) t.id: t.nome}, onChanged: (v) => set(() => m.tipoId = v ?? 'outro')),
        CampoTexto(rotulo: 'Título', valor: m.titulo, dica: 'Ex.: Coleta da transportadora', onChanged: (v) => m.titulo = v),
        Linha(children: [
          CampoData(rotulo: 'Data', valor: m.data, limpar: false, onChanged: (v) => set(() => m.data = v ?? m.data)),
          CampoHora(rotulo: 'Hora', valor: m.hora, onChanged: (v) => set(() => m.hora = v)),
        ]),
        CampoEscolha<String>(
          rotulo: 'Pedido (opcional)',
          valor: m.pedidoId ?? '',
          opcoes: {'': '— nenhum —', for (final p in s.pedidos.where((p) => p.ativo || p.id == m.pedidoId)) p.id: '${p.codigo} ${p.cliente}'},
          onChanged: (v) => set(() => m.pedidoId = (v == null || v.isEmpty) ? null : v),
        ),
        CampoEscolha<String>(
          rotulo: 'Máquina (opcional)',
          valor: m.maquinaId ?? '',
          opcoes: {'': '— nenhuma —', for (final x in s.maquinas) x.id: x.nome},
          onChanged: (v) => set(() => m.maquinaId = (v == null || v.isEmpty) ? null : v),
        ),
        CampoTexto(rotulo: 'Observação', valor: m.obs, onChanged: (v) => m.obs = v),
        if (m.pedidoId != null) const Text('Se o pedido não ficar pronto até esse momento, o app avisa na programação e aqui.', style: TextStyle(fontSize: 13)),
        if (erro != null) Text(erro!, style: const TextStyle(color: Cores.bad)),
      ]),
    );
  });
}
