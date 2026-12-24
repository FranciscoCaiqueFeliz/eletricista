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
import '../widgets/comemoracao.dart';
import '../widgets/common.dart';

class HojePage extends StatelessWidget {
  const HojePage({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final now = agoraMs(), d0 = sod(now), d1 = addDays(d0, 1);
    bool ativoPed(Op o) {
      final p = s.ped(o.pedidoId);
      return p != null && p.status != 'cancelado' && p.status != 'orcamento';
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
    final pct = total == 0 ? 0.0 : nFeitas / total;
    final larga = MediaQuery.sizeOf(context).width >= 600;

    return Pagina(maxW: 900, children: [
      const SizedBox(height: 8),
      Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.end, spacing: 8, runSpacing: 4, children: [
        Text('${kDSL[dow(now)]} ${dm(now)}'.toUpperCase(), style: Tema.titulo(larga ? 56 : 44)),
        Text(s.nomeOperador.toUpperCase(), style: Tema.rotulo(17)),
      ]),
      const SizedBox(height: 14),
      // meta do dia
      Container(
        decoration: BoxDecoration(
          color: Tema.superficie,
          borderRadius: BorderRadius.circular(Tema.raio),
          border: Border.all(color: Tema.linha),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const _FaixaTinta(),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${saudacao()}, $primeiro!'.toUpperCase(), style: Tema.titulo(26)),
              const SizedBox(height: 6),
              Text(frase(cat, s.nomeOperador), style: const TextStyle(fontSize: 19, height: 1.3, fontWeight: FontWeight.w500)),
              if (total > 0) ...[
                const SizedBox(height: 18),
                Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Text('$nFeitas', style: Tema.numero(larga ? 92 : 76, cor: nFeitas >= total ? Tema.ok : Tema.destaque)),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8, left: 6),
                    child: Text('/$total', style: Tema.numero(larga ? 44 : 36, cor: Tema.textoFraco)),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Text('ETAPAS\nFEITAS HOJE', style: Tema.rotulo(16, cor: Tema.texto)),
                    ),
                  ),
                  if (prensadas > 0)
                    Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                      Text('$prensadas', style: Tema.numero(larga ? 56 : 44, cor: Tema.magenta)),
                      Text('PEÇAS PRENSADAS', style: Tema.rotulo(13)),
                    ]),
                ]),
                const SizedBox(height: 12),
                BarraProgresso(valor: pct, altura: 14, cor: nFeitas >= total ? Tema.ok : Tema.destaque),
              ],
            ]),
          ),
        ]),
      ),
      if (s.ops.isEmpty) Aviso.texto('Ainda não há nada programado. Os sócios programam na aba Programação.'),
      _Grupo(titulo: 'Agora', lista: agora, classe: 'agora', vazio: 'Nada para fazer agora.'),
      _Grupo(titulo: 'A seguir', lista: seguir, classe: 'seguir', vazio: 'Nada mais programado para hoje.'),
      _Grupo(titulo: 'Feito', lista: feito, classe: 'feito', vazio: 'Nada concluído hoje ainda.'),
    ]);
  }
}

/// Faixa fina com as três cores da tinta.
class _FaixaTinta extends StatelessWidget {
  const _FaixaTinta();
  @override
  Widget build(BuildContext context) => const SizedBox(
        height: 5,
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(child: ColoredBox(color: Tema.ciano)),
          Expanded(child: ColoredBox(color: Tema.magenta)),
          Expanded(child: ColoredBox(color: Tema.amarelo)),
        ]),
      );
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
            Text(titulo.toUpperCase(), style: Tema.titulo(32, cor: classe == 'agora' ? Tema.texto : Tema.textoFraco)),
            const SizedBox(width: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2),
              color: classe == 'agora' && lista.isNotEmpty ? Tema.destaque : Tema.superficie3,
              child: Text('${lista.length}', style: Tema.numero(22, cor: classe == 'agora' && lista.isNotEmpty ? Tema.textoSobreDestaque : Tema.texto)),
            ),
          ]),
          const SizedBox(height: 12),
          if (lista.isEmpty) Text(vazio, style: const TextStyle(color: Tema.textoFraco, fontSize: 17)),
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
    final dem = eng.demanda(p, s.config), re = s.reimpressaoDaOp(o);
    final faltas = p.ativo ? est.faltasPedido(s.estado, p.id) : <est.Falta>[];
    final antes = s.opsDoPedido(p.id).where((x) => x.seq < o.seq && x.status != 'concluida').toList();
    final d0 = sod(agoraMs());
    final atrasada = o.status == 'planejada' && o.inicio < d0;
    final agora = classe == 'agora';
    final larga = MediaQuery.sizeOf(context).width >= 600;

    Widget chip(String txt, {bool forte = false}) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: forte ? Tema.texto : Tema.superficie3,
            borderRadius: BorderRadius.circular(4),
          ),
          child: Text(txt, style: TextStyle(fontSize: 17, fontWeight: forte ? FontWeight.w700 : FontWeight.w500, color: forte ? Tema.fundo : Tema.texto)),
        );

    final fazendo = o.status == 'em_andamento';
    return Opacity(
      opacity: classe == 'feito' ? .6 : 1,
      child: AnimatedContainer(
        duration: Tema.duracao,
        margin: const EdgeInsets.only(bottom: 14),
        decoration: BoxDecoration(
          color: Tema.superficie,
          borderRadius: BorderRadius.circular(Tema.raio),
          border: Border(
            left: BorderSide(color: cor, width: 10),
            top: BorderSide(color: fazendo ? Tema.destaque : agora ? Tema.linhaForte : Tema.linha, width: fazendo ? 2 : 1),
            right: BorderSide(color: fazendo ? Tema.destaque : agora ? Tema.linhaForte : Tema.linha, width: fazendo ? 2 : 1),
            bottom: BorderSide(color: fazendo ? Tema.destaque : agora ? Tema.linhaForte : Tema.linha, width: fazendo ? 2 : 1),
          ),
        ),
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Wrap(spacing: 10, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
            Text('${atrasada ? '${dm(o.inicio)} ' : ''}${hm(o.inicio)}–${hm(o.fim)}', style: Tema.numero(larga ? 40 : 34)),
            if (fazendo) const Tag('fazendo', tipo: 'warn'),
            if (atrasada) const Tag('atrasada', tipo: 'bad'),
          ]),
          const SizedBox(height: 8),
          Text((et?.nome ?? o.etapaId).toUpperCase(), style: Tema.titulo(larga ? 34 : 28)),
          const SizedBox(height: 6),
          Row(children: [Bolinha(cor, size: 14), Flexible(child: Text(m?.nome ?? 'Manual', style: Tema.rotulo(17, cor: Tema.texto)))]),
          const SizedBox(height: 8),
          Text.rich(TextSpan(children: [
            TextSpan(text: p.codigo, style: const TextStyle(fontWeight: FontWeight.w700, color: Tema.destaque)),
            TextSpan(text: '  ${p.cliente}${p.descricao.isNotEmpty ? ' · ${p.descricao}' : ''}'),
          ]), style: const TextStyle(fontSize: 18, height: 1.3)),
          const SizedBox(height: 8),
          Wrap(spacing: 6, runSpacing: 6, children: [
            chip(re == null ? '${p.pecas} peças' : 'Só ${re.$2.pecas} ${re.$2.pecas == 1 ? 'estampa' : 'estampas'} · tira ${re.$1.codigo}', forte: true),
            for (final a in p.aplicacoes) chip('${a.local} ${nf(a.larguraCm, 1)}×${nf(a.alturaCm, 1)} cm'),
            if (o.recursoTipo == 'impressora' || o.etapaId == 'impressao') chip('${nf(re == null ? dem.metrosFilme : re.$2.alturaMm / 1000)} m de filme', forte: true),
            if (o.recursoTipo == 'prensa') chip('${dem.aplicacoesTotal} aplicações'),
          ]),
          if (p.obs.isNotEmpty)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(top: 8),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: Cores.warnBg, borderRadius: BorderRadius.circular(4), border: const Border(left: BorderSide(color: Cores.warn, width: 4))),
              child: Text(p.obs, style: const TextStyle(fontSize: 17, color: Tema.texto)),
            ),
          for (final f in faltas)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(top: 8),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: Cores.badBg, borderRadius: BorderRadius.circular(4), border: const Border(left: BorderSide(color: Cores.bad, width: 4))),
              child: Text(f.texto(), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: Tema.texto)),
            ),
          if (antes.isNotEmpty && o.status == 'planejada')
            Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text('Antes: ${antes.map((x) => s.etp(x.etapaId)?.nome ?? x.etapaId).join(', ')} ainda não terminou.',
                    style: const TextStyle(color: Tema.textoFraco, fontSize: 15.5))),
          if (o.status == 'concluida')
            Padding(padding: const EdgeInsets.only(top: 6), child: Text('TERMINOU ÀS ${hm(o.fimReal ?? o.fim)}', style: Tema.rotulo(15, cor: Tema.ok))),
          if (o.status == 'em_andamento' && o.recursoTipo == 'prensa') _Progresso(op: o, s: s),
          const SizedBox(height: 14),
          if (o.status != 'concluida')
            SizedBox(
              width: double.infinity,
              height: 72,
              child: o.status == 'planejada'
                  ? (agora
                      ? FilledButton.icon(
                          onPressed: () => s.iniciarOp(o.id),
                          icon: const Icon(Icons.play_arrow_rounded, size: 34),
                          label: Text('INICIAR', style: Tema.titulo(28, cor: Tema.textoSobreDestaque)))
                      : OutlinedButton.icon(
                          onPressed: () => s.iniciarOp(o.id),
                          icon: const Icon(Icons.play_arrow_rounded, size: 30),
                          label: Text('INICIAR', style: Tema.titulo(26))))
                  : FilledButton.icon(
                      style: FilledButton.styleFrom(backgroundColor: Tema.ok, foregroundColor: Tema.textoSobreDestaque),
                      onPressed: () {
                        s.concluirOp(o.id);
                        comemorar(context, sub: '${et?.nome ?? ''} · ${p.codigo}');
                      },
                      icon: const Icon(Icons.check_rounded, size: 34),
                      label: Text('CONCLUIR', style: Tema.titulo(28, cor: Tema.textoSobreDestaque))),
            ),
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
      decoration: BoxDecoration(color: Tema.superficie2, borderRadius: BorderRadius.circular(Tema.raio)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Text('FEITAS', style: Tema.rotulo(16)),
          const SizedBox(width: 8),
          IconButton.outlined(onPressed: f <= 0 ? null : () => s.setFeitas(op.id, (a, t) => a - 1), icon: const Icon(Icons.remove, size: 28), tooltip: 'Uma a menos', style: IconButton.styleFrom(minimumSize: const Size(56, 56))),
          Expanded(child: Text.rich(TextSpan(children: [TextSpan(text: '$f', style: Tema.numero(40, cor: Tema.destaque)), TextSpan(text: ' / $tot', style: Tema.numero(24, cor: Tema.textoFraco))]), textAlign: TextAlign.center)),
          IconButton.outlined(onPressed: f >= tot ? null : () => s.setFeitas(op.id, (a, t) => a + 1), icon: const Icon(Icons.add, size: 28), tooltip: 'Uma a mais', style: IconButton.styleFrom(minimumSize: const Size(56, 56))),
        ]),
        const SizedBox(height: 8),
        BarraProgresso(valor: f / tot, altura: 12, cor: falta == 0 ? Tema.ok : Tema.destaque),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(child: SizedBox(height: 52, child: OutlinedButton(onPressed: f >= tot ? null : () => s.setFeitas(op.id, (a, t) => a + 5), child: Text('+5', style: Tema.titulo(22))))),
          const SizedBox(width: 8),
          Expanded(child: SizedBox(height: 52, child: OutlinedButton(onPressed: f >= tot ? null : () => s.setFeitas(op.id, (a, t) => t), child: Text('TUDO', style: Tema.titulo(22))))),
        ]),
        const SizedBox(height: 6),
        Text(dica, style: TextStyle(fontSize: 16, color: falta == 0 ? Cores.ok : Tema.texto, fontWeight: falta == 0 ? FontWeight.w700 : null)),
      ]),
    );
  }
}
