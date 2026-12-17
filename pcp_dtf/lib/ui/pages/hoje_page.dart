// Tela simples do operador: o que fazer agora, a seguir e o que já foi feito hoje,
// com botões grandes de Iniciar/Concluir, progresso de peças e frases motivacionais.
import 'package:material_ui/material_ui.dart';

import '../../core/engine.dart' as eng;
import '../../core/estoque.dart' as est;
import '../../core/frases.dart';
import '../../core/models.dart';
import '../../core/util.dart';
import '../../main.dart';
import '../../state/app_state.dart';
import '../theme.dart';
import '../widgets/common.dart';

class HojePage extends StatelessWidget {
  const HojePage({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final now = agoraMs(), d0 = sod(now), d1 = addDays(d0, 1);
    bool ativoPed(Op o) {
      final p = s.ped(o.pedidoId);
      return p != null && p.status != 'cancelado';
    }

    final ops = s.ops.where((o) {
      if (!ativoPed(o)) return false;
      final f = o.fimReal ?? o.fim;
      return o.status == 'em_andamento' || (o.status == 'concluida' && f >= d0 && f < d1) || (o.status == 'planejada' && o.inicio < d1);
    }).toList()
      ..sort((a, b) => a.inicio.compareTo(b.inicio));
    final agora = ops.where((o) => o.status == 'em_andamento' || (o.status == 'planejada' && o.inicio <= now)).toList();
    final seguir = ops.where((o) => o.status == 'planejada' && o.inicio > now).toList();
    final feito = ops.where((o) => o.status == 'concluida').toList()..sort((a, b) => (b.fimReal ?? b.fim).compareTo(a.fimReal ?? a.fim));

    // meta do dia e frase
    final total = ops.length, nFeitas = feito.length;
    final pendentes = total - nFeitas;
    final minPend = ops.where((o) => o.status != 'concluida').fold<double>(0, (t, o) => t + o.duracaoMin);
    final turno = s.config.turno;
    var minTurno = hmToMin(turno.fim) - hmToMin(turno.inicio);
    for (final p in turno.pausas ?? <Pausa>[]) {
      minTurno -= (hmToMin(p.fim) - hmToMin(p.inicio)).clamp(0, 1440);
    }
    String cat;
    if (total == 0) {
      cat = 'vazio';
    } else if (nFeitas >= total) {
      cat = 'meta';
    } else if (minDoDia(now) >= hmToMin(turno.fim) - 120) {
      cat = 'tarde';
    } else if (pendentes >= 7 || (minTurno > 0 && minPend >= minTurno * 0.85)) {
      cat = 'pesado';
    } else {
      cat = 'inicio';
    }
    var prensadas = 0;
    for (final o in ops) {
      if (o.recursoTipo != 'prensa') continue;
      if (o.status == 'concluida') {
        prensadas += s.ped(o.pedidoId)?.pecas ?? 0;
      } else if (o.status == 'em_andamento') {
        prensadas += o.feitas ?? 0;
      }
    }
    final primeiro = s.nomeOperador.split(' ').first;
    final t = Theme.of(context).textTheme;

    return Pagina(maxW: 900, children: [
      Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.end, spacing: 8, children: [
        Text('${kDSL[dow(now)]}, ${dm(now)}', style: t.headlineMedium?.copyWith(fontWeight: FontWeight.w800)),
        Text(s.nomeOperador, style: t.titleMedium),
      ]),
      const SizedBox(height: 10),
      Card(
        color: Theme.of(context).colorScheme.primaryContainer,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${saudacao()}, $primeiro!', style: t.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            Text(frase(cat, s.nomeOperador), style: t.titleMedium),
            if (total > 0) ...[
              const SizedBox(height: 12),
              Row(children: [
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: LinearProgressIndicator(value: total == 0 ? 0 : nFeitas / total, minHeight: 12),
                  ),
                ),
                const SizedBox(width: 10),
                Text('$nFeitas de $total etapas', style: t.titleSmall),
              ]),
              if (prensadas > 0) Padding(padding: const EdgeInsets.only(top: 6), child: Text('$prensadas peças prensadas hoje')),
            ],
          ]),
        ),
      ),
      if (s.ops.isEmpty) Aviso.texto('Ainda não há nada programado. Os sócios programam na aba Programação.'),
      _Grupo(titulo: 'Agora', lista: agora, classe: 'agora', vazio: 'Nada para fazer agora.'),
      _Grupo(titulo: 'A seguir', lista: seguir, classe: 'seguir', vazio: 'Nada mais programado para hoje.'),
      _Grupo(titulo: 'Feito', lista: feito, classe: 'feito', vazio: 'Nada concluído hoje ainda.'),
    ]);
  }
}

class _Grupo extends StatelessWidget {
  final String titulo, classe, vazio;
  final List<Op> lista;
  const _Grupo({required this.titulo, required this.lista, required this.classe, required this.vazio});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 22),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Text(titulo, style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(width: 10),
            Tag('${lista.length}'),
          ]),
          const SizedBox(height: 10),
          if (lista.isEmpty) Text(vazio, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
          for (final o in lista) CartaoOp(op: o, classe: classe),
        ]),
      );
}

class CartaoOp extends StatelessWidget {
  final Op op;
  final String classe;
  const CartaoOp({super.key, required this.op, required this.classe});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final o = op;
    final p = s.ped(o.pedidoId);
    if (p == null) return const SizedBox.shrink();
    final et = s.etp(o.etapaId), m = s.maq(o.maquinaId);
    final cor = m != null ? corHex(m.cor) : Cores.manual;
    final dem = eng.demanda(p, s.config);
    final faltas = p.ativo ? est.faltasPedido(s.estado, p.id) : <est.Falta>[];
    final antes = s.opsDoPedido(p.id).where((x) => x.seq < o.seq && x.status != 'concluida').toList();
    final d0 = sod(agoraMs());
    final atrasada = o.status == 'planejada' && o.inicio < d0;
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final agora = classe == 'agora';

    Widget chip(String txt, {bool forte = false}) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(color: cs.surfaceContainerHighest, borderRadius: BorderRadius.circular(8)),
          child: Text(txt, style: TextStyle(fontSize: 17, fontWeight: forte ? FontWeight.w800 : FontWeight.w500)),
        );

    return Opacity(
      opacity: classe == 'feito' ? .7 : 1,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          border: Border(
            left: BorderSide(color: cor, width: 8),
            top: BorderSide(color: agora ? cs.onSurface : cs.outlineVariant, width: agora ? 2 : 1),
            right: BorderSide(color: agora ? cs.onSurface : cs.outlineVariant, width: agora ? 2 : 1),
            bottom: BorderSide(color: agora ? cs.onSurface : cs.outlineVariant, width: agora ? 2 : 1),
          ),
        ),
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
            Text('${atrasada ? '${dm(o.inicio)} ' : ''}${hm(o.inicio)} – ${hm(o.fim)}', style: t.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
            if (o.status == 'em_andamento') const Tag('fazendo', tipo: 'warn'),
            if (atrasada) const Tag('atrasada', tipo: 'bad'),
          ]),
          const SizedBox(height: 4),
          Row(children: [Bolinha(cor), Text(m?.nome ?? 'Manual', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 17))]),
          const SizedBox(height: 4),
          Text(et?.nome ?? o.etapaId, style: t.headlineMedium?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          Text.rich(TextSpan(children: [
            TextSpan(text: p.codigo, style: const TextStyle(fontWeight: FontWeight.w800)),
            TextSpan(text: ' · ${p.cliente}${p.descricao.isNotEmpty ? ' · ${p.descricao}' : ''}'),
          ]), style: const TextStyle(fontSize: 18)),
          const SizedBox(height: 8),
          Wrap(spacing: 6, runSpacing: 6, children: [
            chip('${p.pecas} peças', forte: true),
            for (final a in p.aplicacoes) chip('${a.local} ${nf(a.larguraCm, 1)}×${nf(a.alturaCm, 1)} cm'),
            if (o.recursoTipo == 'impressora' || o.etapaId == 'impressao') chip('${nf(dem.metrosFilme)} m de filme', forte: true),
            if (o.recursoTipo == 'prensa') chip('${dem.aplicacoesTotal} aplicações'),
          ]),
          if (p.obs.isNotEmpty)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(top: 8),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: Cores.warnBg, borderRadius: BorderRadius.circular(8)),
              child: Text(p.obs, style: const TextStyle(fontSize: 17, color: Color(0xFF3A2A00))),
            ),
          for (final f in faltas)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(top: 8),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: Cores.badBg, borderRadius: BorderRadius.circular(8)),
              child: Text(f.texto(), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: Cores.bad)),
            ),
          if (antes.isNotEmpty && o.status == 'planejada')
            Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text('Antes: ${antes.map((x) => s.etp(x.etapaId)?.nome ?? x.etapaId).join(', ')} ainda não terminou.',
                    style: TextStyle(color: cs.onSurfaceVariant, fontSize: 15))),
          if (o.status == 'concluida')
            Padding(padding: const EdgeInsets.only(top: 6), child: Text('Terminou às ${hm(o.fimReal ?? o.fim)}', style: TextStyle(color: cs.onSurfaceVariant))),
          if (o.status == 'em_andamento' && o.recursoTipo == 'prensa') _Progresso(op: o, s: s),
          const SizedBox(height: 10),
          if (o.status != 'concluida')
            Row(children: [
              Expanded(
                child: SizedBox(
                  height: 60,
                  child: o.status == 'planejada'
                      ? (agora
                          ? FilledButton(onPressed: () => s.iniciarOp(o.id), child: const Text('Iniciar', style: TextStyle(fontSize: 20)))
                          : OutlinedButton(onPressed: () => s.iniciarOp(o.id), child: const Text('Iniciar', style: TextStyle(fontSize: 20))))
                      : FilledButton(onPressed: () => s.concluirOp(o.id), child: const Text('Concluir', style: TextStyle(fontSize: 20))),
                ),
              ),
            ]),
        ]),
      ),
    );
  }
}

/// Contador de peças feitas numa prensagem em andamento.
class _Progresso extends StatelessWidget {
  final Op op;
  final AppState s;
  const _Progresso({required this.op, required this.s});
  @override
  Widget build(BuildContext context) {
    final tot = s.totalOp(op);
    if (tot <= 0) return const SizedBox.shrink();
    final f = (op.feitas ?? 0).clamp(0, tot);
    final falta = tot - f;
    final dica = falta == 0
        ? 'Fechou as $tot! Agora toca em Concluir.'
        : 'Faltam $falta. ${f / tot >= .75 ? 'Reta final, segura que é nossa!' : kFrasesProgresso[f % kFrasesProgresso.length]}';
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: Theme.of(context).colorScheme.surfaceContainerHigh, borderRadius: BorderRadius.circular(10)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          const Text('Feitas:', style: TextStyle(fontSize: 17)),
          const SizedBox(width: 8),
          IconButton.outlined(onPressed: f <= 0 ? null : () => s.setFeitas(op.id, (a, t) => a - 1), icon: const Icon(Icons.remove), tooltip: 'Uma a menos'),
          Expanded(child: Text('$f de $tot', textAlign: TextAlign.center, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800))),
          IconButton.outlined(onPressed: f >= tot ? null : () => s.setFeitas(op.id, (a, t) => a + 1), icon: const Icon(Icons.add), tooltip: 'Uma a mais'),
        ]),
        const SizedBox(height: 8),
        ClipRRect(borderRadius: BorderRadius.circular(5), child: LinearProgressIndicator(value: f / tot, minHeight: 10)),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(child: OutlinedButton(onPressed: f >= tot ? null : () => s.setFeitas(op.id, (a, t) => a + 5), child: const Text('+5'))),
          const SizedBox(width: 8),
          Expanded(child: OutlinedButton(onPressed: f >= tot ? null : () => s.setFeitas(op.id, (a, t) => t), child: const Text('Tudo'))),
        ]),
        const SizedBox(height: 6),
        Text(dica, style: TextStyle(color: falta == 0 ? Cores.ok : null, fontWeight: falta == 0 ? FontWeight.w700 : null)),
      ]),
    );
  }
}
