// WIP: onde cada pedido está agora (etapa atual), gargalo e o que ficou pronto.
import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../../core/util.dart';
import '../../main.dart';
import '../../state/app_state.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'buscar_page.dart' show abrirFicha;

class _Col {
  final String id, titulo;
  final String? sub;
  final List<(Pedido, Op?)> itens = [];
  double minutos = 0;
  _Col(this.id, this.titulo, [this.sub]);
}

class WipPage extends StatelessWidget {
  const WipPage({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final ctx = s.contexto();
    final semProg = _Col('sem', 'Sem programação', 'Aguardando entrar na agenda');
    final cols = {for (final e in s.etapas) e.id: _Col(e.id, e.nome)};
    final prontos = _Col('pronto', 'Prontos', 'Concluídos nos últimos 7 dias');
    final limite = addDays(sod(agoraMs()), -7);
    for (final p in s.pedidos) {
      if (p.status == 'concluido' && (p.concluidoEm ?? 0) >= limite) {
        prontos.itens.add((p, null));
        continue;
      }
      if (!p.ativo) continue;
      final ops = s.opsDoPedido(p.id);
      final atual = ops.where((o) => o.status != 'concluida').firstOrNull;
      if (atual == null) {
        semProg.itens.add((p, null));
        continue;
      }
      (cols[atual.etapaId] ??= _Col(atual.etapaId, atual.etapaId)).itens.add((p, atual));
      for (final o in ops.where((o) => o.status != 'concluida')) {
        cols[o.etapaId]?.minutos += o.status == 'em_andamento' ? (o.fim - agoraMs()).clamp(0, 1 << 40) / kMin : o.duracaoMin;
      }
    }
    final gargalo = cols.values.where((c) => c.minutos > 0).fold<_Col?>(null, (a, c) => a == null || c.minutos > a.minutos ? c : a);
    final todas = [semProg, ...cols.values, prontos];
    final ativos = s.pedidos.where((p) => p.ativo).length;
    final pecas = s.pedidos.where((p) => p.ativo).fold<int>(0, (a, p) => a + p.pecas);
    return Pagina(
      maxW: 1600,
      children: [
        Cabecalho('Produção em andamento (WIP)', sub: Text('$ativos pedidos em aberto · $pecas peças')),
        Grade(
          minLargura: 200,
          children: [
            NumCard(titulo: 'Em produção agora', valor: '${s.ops.where((o) => o.status == 'em_andamento').length}', nota: 'etapas iniciadas'),
            NumCard(titulo: 'Atrasados', valor: '${ctx.atrasa.length}', ruim: ctx.atrasa.isNotEmpty, nota: 'terminam depois do prazo'),
            NumCard(titulo: 'Falta material', valor: '${ctx.faltas.length}', ruim: ctx.faltas.isNotEmpty, nota: 'pedidos sem estoque suficiente'),
            NumCard(
              titulo: 'Gargalo',
              valor: gargalo?.titulo ?? '—',
              nota: gargalo == null ? 'nada na fila' : '${durTxt(gargalo.minutos)} de trabalho na fila',
              cor: gargalo == null ? null : Cores.warn,
            ),
          ],
        ),
        const SizedBox(height: 14),
        if (telaLarga(context))
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final c in todas)
                  SizedBox(
                    width: 250,
                    child: _Coluna(s: s, c: c, gargalo: c == gargalo, ctx: ctx),
                  ),
              ],
            ),
          )
        else
          for (final c in todas.where((c) => c.itens.isNotEmpty)) _Coluna(s: s, c: c, gargalo: c == gargalo, ctx: ctx),
      ],
    );
  }
}

class _Coluna extends StatelessWidget {
  final AppState s;
  final _Col c;
  final bool gargalo;
  final Contexto ctx;
  const _Coluna({required this.s, required this.c, required this.gargalo, required this.ctx});
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(right: 10, bottom: 12),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: cs.surfaceContainerLow,
        borderRadius: BorderRadius.circular(Tema.raio),
        border: gargalo ? Border.all(color: Cores.warn, width: 2) : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text(c.titulo.toUpperCase(), style: Tema.titulo(19))),
              Tag('${c.itens.length}', tipo: gargalo ? 'warn' : ''),
            ],
          ),
          if (c.sub != null || c.minutos > 0)
            Text(c.sub ?? '${durTxt(c.minutos)} na fila${gargalo ? ' · gargalo' : ''}', style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
          const SizedBox(height: 8),
          if (c.itens.isEmpty) Text('—', style: TextStyle(color: cs.outline)),
          for (final (p, o) in c.itens)
            Card(
              margin: const EdgeInsets.only(bottom: 6),
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => abrirFicha(context, s, p.id),
                child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      PrazoGrande(prazo: p.prazo, atrasa: ctx.atrasa.containsKey(p.id), concluido: p.status == 'concluido', tamanho: 24),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    '${p.codigo} ${p.cliente}',
                                    style: const TextStyle(fontWeight: FontWeight.w700),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                if (o?.status == 'em_andamento') const Tag('fazendo', tipo: 'warn'),
                              ],
                            ),
                            Text('${p.pecas} peças', style: const TextStyle(fontSize: 13)),
                            if (o != null)
                              Text(
                                '${o.status == 'em_andamento' ? 'Termina' : 'Começa'} ${dmhm(o.status == 'em_andamento' ? o.fim : o.inicio)}'
                                '${s.maq(o.maquinaId) != null ? ' · ${s.maq(o.maquinaId)!.nome}' : ''}',
                                style: const TextStyle(fontSize: 12),
                              ),
                            if (o != null && o.feitas != null) ...[
                              const SizedBox(height: 4),
                              BarraProgresso(valor: p.pecas == 0 ? 0 : (o.feitas! / p.pecas).clamp(0, 1).toDouble(), altura: 8),
                            ],
                            if (p.status == 'concluido') Text('Pronto ${dmhm(p.concluidoEm)}', style: const TextStyle(fontSize: 12, color: Cores.ok)),
                            Wrap(
                              spacing: 4,
                              runSpacing: 4,
                              children: [
                                if (ctx.atrasa.containsKey(p.id)) const Tag('atrasa', tipo: 'bad'),
                                if (ctx.faltas.containsKey(p.id)) const Tag('falta material', tipo: 'bad'),
                                if (p.prioridade == 1) const Tag('urgente', tipo: 'warn'),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
