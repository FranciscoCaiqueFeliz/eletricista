// Programação: botão de programar automaticamente, indicadores, conflitos e o Gantt por máquina.
import 'dart:math';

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
import '../widgets/gantt.dart';

class ProgramacaoPage extends StatefulWidget {
  const ProgramacaoPage({super.key});
  @override
  State<ProgramacaoPage> createState() => _ProgramacaoPageState();
}

class _ProgramacaoPageState extends State<ProgramacaoPage> {
  int zoom = MediaQueryData.fromView(WidgetsBinding.instance.platformDispatcher.views.first).size.width < 600 ? 1 : 3;
  int dia = sod(agoraMs());

  (int, int) _faixaHoras(AppState s) {
    final c = s.config;
    var a = hmToMin(c.turno.inicio), b = hmToMin(c.turno.fim);
    for (final m in s.maqAtivas()) {
      if (m.janela != null) {
        a = min(a, hmToMin(m.janela!.inicio));
        b = max(b, hmToMin(m.janela!.fim));
      }
    }
    a = max(0, (a ~/ 60) * 60 - 60);
    b = min(1440, ((b + 59) ~/ 60) * 60 + 60);
    if (b <= a) return (0, 1440);
    return (a, b);
  }

  /// Marcos para o Gantt: marcos dos pedidos/soltos + prazos sem marco de entrega.
  List<GMarco> _marcos(AppState s) {
    final todos = todosMarcos(s.pedidos, s.marcos);
    final out = <GMarco>[];
    for (final mk in todos) {
      final tp = tipoMarco(mk.tipoId);
      final p = s.ped(mk.pedidoId);
      String? linha = mk.maquinaId;
      if (linha == null && mk.etapaId != null && p != null) {
        final op = s.opsDoPedido(p.id).where((o) => o.etapaId == mk.etapaId).firstOrNull;
        linha = op?.maquinaId;
      }
      final rot = mk.origem == 'solto' && mk.titulo.isNotEmpty ? mk.titulo : '${tp.nome.split(' ').first} ${p?.codigo ?? ''}'.trim();
      out.add(GMarco(mk.t, rot, corHex(tp.cor), linha));
    }
    final comEntrega = todos.where((m) => m.tipoId == 'entrega' && m.pedidoId != null).map((m) => m.pedidoId).toSet();
    for (final p in s.pedidos) {
      if (!p.ativo || comEntrega.contains(p.id)) continue;
      final t = parseYmd(p.prazo, 23, 59);
      if (t != null) out.add(GMarco(t, 'Prazo ${p.codigo}', corHex(kCorPrazo)));
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final (a, b) = _faixaHoras(s);
    final g = GJanela(dia, zoom, a, b);
    final ctx = s.contexto();
    final conflitos = s.conflitos();
    final marcos = _marcos(s);
    final now = agoraMs();
    final avisosMarcos = <String>[];
    for (final mk in todosMarcos(s.pedidos, s.marcos)) {
      final m = avaliarMarco(mk, s.ped(mk.pedidoId), mk.pedidoId == null ? const [] : s.opsDoPedido(mk.pedidoId!), s.etapas, now);
      if (m != null) avisosMarcos.add(m);
    }

    final linhas = <GLinha>[];
    for (final m in s.maquinas) {
      final ops = s.ops.where((o) => o.maquinaId == m.id).toList();
      if (!m.ativa && !ops.any((o) => o.fim > g.ini && o.inicio < g.fim)) continue;
      linhas.add(GLinha(m.id, m.nome + (m.ativa ? '' : ' (inativa)'), m.tipo, corHex(m.cor), eng.janelaMaquina(m, s.config.turno), ops));
    }
    linhas.add(GLinha('_manual', '${s.nomeOperador.split(' ').first} (manual)', 'manual', Cores.manual, s.config.turno, s.ops.where((o) => o.maquinaId == null).toList()));

    final periodo = zoom == 1 ? '${kDSL[dow(dia)]}, ${dm(dia)}' : '${dm(dia)} a ${dm(addDays(dia, zoom - 1))}';
    final r = s.resultado;

    return Pagina(maxW: 1600, children: [
      if (s.socio && s.pedidos.isEmpty && s.itensEstoque.isEmpty && s.carregado.contains(Col.pedidos))
        Aviso(
          child: Wrap(spacing: 10, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
            const Text('Ainda não há pedidos nem estoque. Quer ver o sistema funcionando com dados de exemplo?'),
            OutlinedButton(onPressed: s.carregarExemplos, child: const Text('Carregar pedidos e estoque de exemplo')),
          ]),
        ),
      Wrap(spacing: 10, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: [
        if (s.socio) FilledButton.icon(onPressed: () => s.programar(), icon: const Icon(Icons.auto_mode), label: const Text('Programar automaticamente')),
        Segmentos<int>(valor: zoom, opcoes: const [(1, 'Dia'), (3, '3 dias'), (7, 'Semana')], onChanged: (v) => setState(() => zoom = v)),
        Row(mainAxisSize: MainAxisSize.min, children: [
          IconButton.outlined(onPressed: () => setState(() => dia = addDays(dia, -zoom)), icon: const Icon(Icons.chevron_left), tooltip: 'Período anterior'),
          const SizedBox(width: 4),
          OutlinedButton(onPressed: () => setState(() => dia = sod(agoraMs())), child: const Text('Hoje')),
          const SizedBox(width: 4),
          IconButton.outlined(onPressed: () => setState(() => dia = addDays(dia, zoom)), icon: const Icon(Icons.chevron_right), tooltip: 'Próximo período'),
        ]),
        Text(periodo, style: const TextStyle(fontWeight: FontWeight.w600)),
      ]),
      const SizedBox(height: 12),
      _Indicadores(s: s, ini: dia, ctx: ctx),
      if (r != null)
        Aviso(
          tipo: r.atrasados.isNotEmpty ? 'warn' : '',
          onFechar: () => setState(() => s.resultado = null),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Programação feita às ${hm(s.resultadoQuando ?? now)}: ${r.ops.length} operações.', style: const TextStyle(fontWeight: FontWeight.w700)),
            for (final x in r.avisos) Text('• $x'),
          ]),
        ),
      if (s.ultimoMov != null) Aviso.texto(s.ultimoMov!, onFechar: () => setState(() => s.ultimoMov = null)),
      if (conflitos.isNotEmpty)
        Aviso(
          tipo: 'bad',
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Conflitos na programação (${conflitos.length})', style: const TextStyle(fontWeight: FontWeight.w700)),
            for (final c in conflitos.take(12))
              InkWell(
                onTap: () {
                  final o = s.ops.where((x) => x.id == c.opId).firstOrNull;
                  if (o != null) abrirOp(context, s, o);
                },
                child: Padding(padding: const EdgeInsets.symmetric(vertical: 3), child: Text('• ${c.msg}')),
              ),
            if (conflitos.length > 12) Text('e mais ${conflitos.length - 12}…'),
          ]),
        ),
      if (s.ops.isEmpty && s.pedidos.any((p) => p.ativo))
        Aviso.texto(s.socio ? 'Há pedidos em aberto sem programação. Toque em Programar automaticamente.' : 'Há pedidos em aberto ainda sem programação.'),
      if (avisosMarcos.isNotEmpty)
        Aviso(
          tipo: 'warn',
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Prazos e marcos', style: TextStyle(fontWeight: FontWeight.w700)),
            for (final x in avisosMarcos.take(12)) Text('• $x'),
          ]),
        ),
      const SizedBox(height: 8),
      Gantt(
        s: s,
        g: g,
        linhas: linhas,
        marcos: marcos,
        atrasa: ctx.atrasa.keys.toSet(),
        conflito: conflitos.map((c) => c.opId).toSet(),
        podeMover: s.socio,
        onTap: (o) => abrirOp(context, s, o),
      ),
      const SizedBox(height: 8),
      Wrap(spacing: 16, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
        for (final m in s.maqAtivas()) Row(mainAxisSize: MainAxisSize.min, children: [Bolinha(corHex(m.cor)), Text(m.nome)]),
        const Row(mainAxisSize: MainAxisSize.min, children: [Bolinha(Cores.manual), Text('Manual')]),
        const Row(mainAxisSize: MainAxisSize.min, children: [Icon(Icons.flag, size: 14, color: Color(0xFF7048E8)), Text(' Marco (prazo, entrega, transporte)')]),
        const Row(mainAxisSize: MainAxisSize.min, children: [Icon(Icons.check, size: 14), Text(' Concluída')]),
        Row(mainAxisSize: MainAxisSize.min, children: [
          Container(width: 22, height: 12, decoration: BoxDecoration(border: Border.all(color: Cores.bad, width: 2), borderRadius: BorderRadius.circular(3))),
          const Text(' Pedido vai atrasar'),
        ]),
        const Row(mainAxisSize: MainAxisSize.min, children: [Icon(Icons.lock, size: 14), Text(' Travada (posição feita à mão)')]),
        if (s.socio) const Text('Arraste uma barra (no celular: segure e arraste) para mudar o horário ou a máquina.'),
      ]),
    ]);
  }
}

class _Indicadores extends StatelessWidget {
  final AppState s;
  final int ini;
  final Contexto ctx;
  const _Indicadores({required this.s, required this.ini, required this.ctx});

  Widget _linhaOc(BuildContext c, String nome, Color cor, int pct, double prog, double disp) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [Bolinha(cor), Expanded(child: Text(nome)), Text('$pct%', style: const TextStyle(fontWeight: FontWeight.w700))]),
          const SizedBox(height: 3),
          ClipRRect(
            borderRadius: BorderRadius.circular(5),
            child: LinearProgressIndicator(value: (pct / 100).clamp(0, 1).toDouble(), minHeight: 10, color: pct > 100 ? Cores.bad : cor),
          ),
          Text('${durTxt(prog)} de ${durTxt(disp)} disponíveis', style: TextStyle(fontSize: 13, color: Theme.of(c).colorScheme.onSurfaceVariant)),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final wIni = addDays(ini, -((dow(ini) + 6) % 7)), wFim = addDays(wIni, 7);
    final oc = eng.ocupacao(s.estado, wIni, wFim);
    final nAtr = ctx.atrasa.length, nFalta = ctx.faltas.length;
    final t = Theme.of(context).textTheme;
    return Grade(minLargura: 260, children: [
      Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('Ocupação da semana ${dm(wIni)}–${dm(addDays(wFim, -1))}', style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            for (final x in oc.maquinas)
              if (s.maq(x.id)?.ativa ?? false) _linhaOc(context, x.nome, corHex(s.maq(x.id)!.cor), x.pct, x.programadoMin, x.disponivelMin),
          ]),
        ),
      ),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('Carga do operador', style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            _linhaOc(context, s.nomeOperador, Cores.manual, oc.operador.pct, oc.operador.programadoMin, oc.operador.disponivelMin),
            Text('Soma do tempo de atenção que as máquinas e as etapas manuais pedem.', style: t.bodySmall),
          ]),
        ),
      ),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Pedidos', style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            Wrap(spacing: 22, runSpacing: 8, children: [
              _num(context, '$nAtr', 'vão atrasar', nAtr > 0),
              _num(context, '$nFalta', 'com falta de material', false),
              _num(context, '${s.pedidos.where((p) => p.ativo).length}', 'em aberto', false),
            ]),
            for (final id in ctx.atrasa.keys)
              if (s.ped(id) != null)
                Text('• ${s.ped(id)!.codigo} ${s.ped(id)!.cliente}: fica pronto ${dmhm(ctx.atrasa[id])}, prazo ${dmYmd(s.ped(id)!.prazo)}', style: const TextStyle(fontSize: 14)),
          ]),
        ),
      ),
    ]);
  }

  Widget _num(BuildContext c, String n, String rot, bool ruim) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(n, style: Theme.of(c).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w800, color: ruim ? Cores.bad : null)),
        Text(rot, style: TextStyle(color: Theme.of(c).colorScheme.onSurfaceVariant)),
      ]);
}

/// Painel da operação: detalhes e, para os sócios, mudar de lugar / destravar.
Future<void> abrirOp(BuildContext context, AppState s, Op o) => abrirPainel(context, (c) => _PainelOp(s: s, opId: o.id));

class _PainelOp extends StatefulWidget {
  final AppState s;
  final String opId;
  const _PainelOp({required this.s, required this.opId});
  @override
  State<_PainelOp> createState() => _PainelOpState();
}

class _PainelOpState extends State<_PainelOp> {
  String? maqId;
  String? dia;
  String hora = '';

  @override
  void initState() {
    super.initState();
    final o = widget.s.ops.firstWhere((x) => x.id == widget.opId);
    maqId = o.maquinaId;
    dia = ymd(o.inicio);
    hora = hm(o.inicio);
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final o = s.ops.where((x) => x.id == widget.opId).firstOrNull;
    if (o == null) return const Painel(titulo: 'Operação', children: [Text('Operação não encontrada.')]);
    final p = s.ped(o.pedidoId), et = s.etp(o.etapaId), m = s.maq(o.maquinaId);
    final st = {'planejada': 'Planejada', 'em_andamento': 'Em andamento', 'concluida': 'Concluída'}[o.status] ?? o.status;
    final opts = o.recursoTipo != null ? [...s.maqAtivas(o.recursoTipo), if (m != null && !m.ativa) m] : <Maquina>[];
    Widget det(String k, String v) => Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(width: 130, child: Text(k, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant))),
            Expanded(child: Text(v, style: const TextStyle(fontWeight: FontWeight.w600))),
          ]),
        );
    return Painel(
      titulo: '${p?.codigo ?? ''} · ${et?.nome ?? o.etapaId}',
      rodape: !s.socio || o.status == 'concluida'
          ? []
          : [
              FilledButton(
                onPressed: () {
                  final d = parseYmd(dia);
                  if (d == null) return;
                  s.moverOp(o.id, maqId, atMin(d, hmToMin(hora)));
                  Navigator.pop(context);
                },
                child: const Text('Travar aqui'),
              ),
              if (o.travada)
                OutlinedButton(
                    onPressed: () {
                      s.destravar(o.id);
                      Navigator.pop(context);
                    },
                    child: const Text('Destravar')),
              if (o.travada)
                OutlinedButton(
                    onPressed: () {
                      s.destravar(o.id, reprogramar: true);
                      Navigator.pop(context);
                    },
                    child: const Text('Voltar para automático')),
            ],
      children: [
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          det('Cliente', p?.cliente ?? ''),
          det('Pedido', '${p?.descricao ?? ''} · ${p?.pecas ?? 0} peças'),
          det('Máquina', m?.nome ?? 'Manual (${s.nomeOperador})'),
          det('Previsto', '${dmhm(o.inicio)} até ${dmhm(o.fim)}'),
          det('Duração', '${durTxt(o.duracaoMin)} de trabalho'),
          det('Situação', '$st${o.travada ? ' · travada à mão' : ' · automática'}'),
          if (o.inicioReal != null) det('Começou', dmhm(o.inicioReal)),
          if (o.fimReal != null) det('Terminou', dmhm(o.fimReal)),
          if (p?.prazo != null) det('Prazo do pedido', dmYmd(p!.prazo)),
        ]),
        if (o.status == 'concluida') const Text('Operação concluída: não muda mais de lugar.'),
        if (s.socio && o.status != 'concluida')
          Grupo('Mudar de lugar', children: [
            if (o.recursoTipo != null)
              CampoEscolha<String>(
                  rotulo: 'Máquina', valor: maqId, opcoes: {for (final x in opts) x.id: x.nome}, onChanged: (v) => setState(() => maqId = v)),
            Linha(children: [
              CampoData(rotulo: 'Dia', valor: dia, limpar: false, onChanged: (v) => setState(() => dia = v)),
              CampoHora(rotulo: 'Hora de início', valor: hora, onChanged: (v) => setState(() => hora = v)),
            ]),
            const Text('O fim é recalculado pelo turno e pelas pausas.', style: TextStyle(fontSize: 13)),
          ]),
        if (o.travada && s.socio)
          const Text('Destravar deixa a barra onde está até a próxima programação. Voltar para automático destrava e já programa tudo de novo.',
              style: TextStyle(fontSize: 13)),
      ],
    );
  }
}
