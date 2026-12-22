// Busca de produções: encontra qualquer pedido (aberto ou antigo) e mostra a ficha completa.
import 'package:material_ui/material_ui.dart';

import '../../core/engine.dart' as eng;
import '../../core/marcos.dart';
import '../../core/models.dart';
import '../../core/util.dart';
import '../../main.dart';
import '../../state/app_state.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'pedidos_page.dart' show abrirPedido;
import 'programacao_page.dart' show abrirOp;

class BuscarPage extends StatefulWidget {
  const BuscarPage({super.key});
  @override
  State<BuscarPage> createState() => _BuscarPageState();
}

class _BuscarPageState extends State<BuscarPage> {
  String q = '', status = 'todos';

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final t = semAcento(q.trim());
    final termos = t.split(RegExp(r'\s+')).where((x) => x.isNotEmpty).toList();
    // orçamento ainda não é produção: só os sócios veem
    final pedidos = s.socio ? s.pedidos : s.pedidos.where((p) => p.status != 'orcamento').toList();
    final ls = pedidos.where((p) {
      if (status == 'abertos' && !p.ativo) return false;
      if (status != 'todos' && status != 'abertos' && p.status != status) return false;
      if (termos.isEmpty) return true;
      final txt = semAcento([
        p.codigo,
        p.cliente,
        p.descricao,
        p.obs,
        kStatusPedido[p.status] ?? '',
        for (final a in p.aplicacoes) a.local,
        if (p.prazo != null) dmYmd(p.prazo),
        s.cliente(p.clienteId)?.razaoSocial ?? '',
      ].join(' | '));
      return termos.every(txt.contains);
    }).toList()
      ..sort((a, b) => b.criadoEm.compareTo(a.criadoEm));
    final ctx = s.contexto();
    return Pagina(children: [
      Cabecalho('Buscar produções', sub: Text('${pedidos.length} pedidos no histórico')),
      TextField(
        autofocus: telaLarga(context),
        decoration: const InputDecoration(labelText: 'Buscar', hintText: 'Código, cliente, descrição, local da estampa…', prefixIcon: Icon(Icons.search)),
        onChanged: (v) => setState(() => q = v),
      ),
      const SizedBox(height: 10),
      Segmentos<String>(
        valor: status,
        opcoes: [('todos', 'Todos'), ('abertos', 'Em aberto'), for (final e in kStatusPedido.entries) if (s.socio || e.key != 'orcamento') (e.key, e.value)],
        onChanged: (v) => setState(() => status = v),
      ),
      const SizedBox(height: 12),
      if (ls.isEmpty) const Text('Nada encontrado.'),
      for (final p in ls.take(100))
        Card(
          margin: const EdgeInsets.only(bottom: 8),
          child: ListTile(
            onTap: () => abrirFicha(context, s, p.id),
            title: Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
              Text('${p.codigo} · ${p.cliente}', style: const TextStyle(fontWeight: FontWeight.w700)),
              tagStatusPedido(p.status, kStatusPedido[p.status] ?? p.status),
              if (ctx.atrasa.containsKey(p.id)) const Tag('atrasa', tipo: 'bad'),
            ]),
            subtitle: Text('${p.pecas} peças${p.descricao.isNotEmpty ? ' · ${p.descricao}' : ''}\n${_situacao(s, p)}'),
            isThreeLine: true,
          ),
        ),
      if (ls.length > 100) Text('Mostrando 100 de ${ls.length}. Refine a busca.'),
    ]);
  }
}

String _situacao(AppState s, Pedido p) {
  final ops = s.opsDoPedido(p.id);
  final feitas = ops.where((o) => o.status == 'concluida').length;
  if (p.status == 'concluido') return 'Pronto em ${dmhm(p.concluidoEm)} · prazo ${dmYmd(p.prazo)}';
  if (p.status == 'cancelado') return 'Cancelado';
  if (p.status == 'orcamento') return 'Orçamento, aguardando aprovação · prazo ${dmYmd(p.prazo)}';
  if (ops.isEmpty) return 'Sem programação · prazo ${dmYmd(p.prazo)}';
  final atual = ops.where((o) => o.status != 'concluida').firstOrNull;
  return '$feitas de ${ops.length} etapas feitas · agora: ${s.etp(atual?.etapaId)?.nome ?? '—'} · fim previsto ${dmhm(s.contexto().fim[p.id])} · prazo ${dmYmd(p.prazo)}';
}

/// Ficha do pedido (leitura): dados, etapas com horários, marcos e materiais.
Future<void> abrirFicha(BuildContext context, AppState s, String id) => abrirPainel(context, (c) {
      final st = AppScope.of(c);
      final p = st.ped(id);
      if (p == null) return const Painel(titulo: 'Pedido', children: [Text('Pedido não encontrado (pode ter sido excluído).')]);
      final ops = st.opsDoPedido(p.id);
      final d = eng.demanda(p, st.config);
      final ctx = st.contexto();
      final cli = st.cliente(p.clienteId);
      final marcos = todosMarcos([p], st.marcos.where((m) => m.pedidoId == p.id).toList());
      return Painel(titulo: '${p.codigo} · ${p.cliente}', rodape: [
        if (st.socio)
          FilledButton.icon(
            onPressed: () {
              Navigator.pop(c);
              abrirPedido(context, st, p.id);
            },
            icon: const Icon(Icons.edit),
            label: Text(p.status == 'orcamento' ? 'Abrir no Mockup' : 'Editar pedido'),
          ),
      ], children: [
        Wrap(spacing: 8, runSpacing: 6, children: [
          tagStatusPedido(p.status, kStatusPedido[p.status] ?? p.status),
          Tag('prioridade ${kPrioridade[p.prioridade]?.toLowerCase() ?? p.prioridade}', tipo: p.prioridade == 1 ? 'warn' : ''),
          if (ctx.atrasa.containsKey(p.id)) Tag('termina ${dmhm(ctx.atrasa[p.id])}, depois do prazo', tipo: 'bad'),
        ]),
        if (ctx.faltas[p.id] != null) for (final f in ctx.faltas[p.id]!) Aviso(tipo: 'bad', child: Text(f.texto())),
        Grupo('Pedido', children: [
          if (p.descricao.isNotEmpty) Text(p.descricao, style: const TextStyle(fontWeight: FontWeight.w600)),
          Text('${p.pecas} peças · ${p.aplicacoes.length} estampa(s) por peça · ${nf(d.metrosFilme)} m de filme'),
          for (final a in p.aplicacoes) Text('• ${a.local.isEmpty ? 'Estampa' : a.local}: ${nf(a.larguraCm)} × ${nf(a.alturaCm)} cm'),
          Text('Prazo: ${dmYmd(p.prazo)}${p.liberadoEm != null ? ' · liberado para produzir em ${dmYmd(p.liberadoEm)}' : ''}'),
          Text('Criado em ${dmhm(p.criadoEm)}${p.concluidoEm != null ? ' · pronto em ${dmhm(p.concluidoEm)}' : ''}'),
          if (st.produto(p.produtoId) case final pr?) Text('Produto: ${pr.nome}'),
          if (st.socio && cli != null) Text('Cliente: ${cli.nomeExibicao}${cli.contatoNome.isNotEmpty ? ' (falar com ${cli.contatoNome})' : ''}'),
          if (p.obs.isNotEmpty) Text('Obs.: ${p.obs}'),
        ]),
        Grupo('Etapas', children: [
          if (ops.isEmpty) Text(p.status == 'orcamento' ? 'Só entra na programação depois de aprovado.' : 'Ainda não programado.'),
          for (final o in ops)
            ListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              leading: Icon(
                o.status == 'concluida' ? Icons.check_circle : (o.status == 'em_andamento' ? Icons.play_circle : Icons.radio_button_unchecked),
                color: o.status == 'concluida' ? Cores.ok : (o.status == 'em_andamento' ? Cores.warn : null),
              ),
              title: Text('${st.etp(o.etapaId)?.nome ?? o.etapaId}${st.maq(o.maquinaId) != null ? ' · ${st.maq(o.maquinaId)!.nome}' : ''}'),
              subtitle: Text(o.status == 'concluida'
                  ? 'Feito ${dmhm(o.inicioReal ?? o.inicio)} → ${hm(o.fimReal ?? o.fim)}'
                  : '${dmhm(o.inicio)} → ${hm(o.fim)} · ${durTxt(o.duracaoMin)}${o.travada ? ' · travada' : ''}'),
              onTap: () => abrirOp(c, st, o),
            ),
        ]),
        if (marcos.isNotEmpty)
          Grupo('Marcos', children: [
            for (final mk in marcos)
              Builder(builder: (_) {
                final r = avaliarMarco(mk, p, ops, st.etapas, agoraMs());
                return ListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  leading: Bolinha(corHex(tipoMarco(mk.tipoId).cor)),
                  title: Text('${nomeMarco(mk, null)} · ${quando(mk.t)}'),
                  subtitle: r != null ? Text(r, style: const TextStyle(color: Cores.bad)) : null,
                );
              }),
          ]),
        if (p.materiais.isNotEmpty)
          Grupo('Materiais', children: [
            for (final m in p.materiais) Text('• ${nf(m.qtd)} ${st.itemE(m.itemId)?.unidade ?? ''} de ${st.itemE(m.itemId)?.nome ?? '(item apagado)'}'),
          ]),
      ]);
    });
