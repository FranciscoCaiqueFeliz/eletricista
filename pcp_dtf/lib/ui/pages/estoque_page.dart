// Estoque: saldos por item (estampas, camisas, bonés, insumos), entradas/saídas/ajustes e histórico.
import 'package:material_ui/material_ui.dart';

import '../../core/estoque.dart' as est;
import '../../core/models.dart';
import '../../core/util.dart';
import '../../data/repo.dart';
import '../../main.dart';
import '../../state/app_state.dart';
import '../theme.dart';
import '../widgets/common.dart';

const kUnidades = {'un': 'unidade', 'm': 'metro', 'kg': 'quilo', 'L': 'litro', 'cx': 'caixa', 'pct': 'pacote', 'rolo': 'rolo'};

String qtdTxt(double q, String un) => '${nf(q)} $un';

class EstoquePage extends StatefulWidget {
  const EstoquePage({super.key});
  @override
  State<EstoquePage> createState() => _EstoquePageState();
}

class _EstoquePageState extends State<EstoquePage> {
  String cat = 'todos', busca = '';
  bool soAlerta = false;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final todos = s.saldos();
    final q = semAcento(busca.trim());
    final ls = todos
        .where((x) => x.item.ativo && (cat == 'todos' || x.item.categoria == cat))
        .where((x) => q.isEmpty || semAcento(x.item.nome).contains(q))
        .where((x) => !soAlerta || x.abaixoMinimo || x.falta > 0)
        .toList()
      ..sort((a, b) => semAcento(a.item.nome).compareTo(semAcento(b.item.nome)));
    final nFalta = todos.where((x) => x.falta > 0).length;
    final nMin = todos.where((x) => x.abaixoMinimo).length;
    final movs = [...s.movimentos]..sort((a, b) => b.data.compareTo(a.data));
    return Pagina(children: [
      Cabecalho('Estoque', sub: Text('${todos.where((x) => x.item.ativo).length} itens · ${movs.length} movimentos'), acoes: [
        FilledButton.icon(onPressed: () => abrirMovimento(context, s), icon: const Icon(Icons.add), label: const Text('Lançar entrada')),
        OutlinedButton.icon(onPressed: () => abrirMovimento(context, s, tipo: 'saida'), icon: const Icon(Icons.remove), label: const Text('Saída / ajuste')),
        OutlinedButton.icon(onPressed: () => abrirItem(context, s, null), icon: const Icon(Icons.inventory_2), label: const Text('Novo item')),
      ]),
      if (nFalta > 0) Aviso(tipo: 'bad', child: Text('$nFalta item(ns) não dão para os pedidos em aberto. Veja os marcados como "falta".')),
      if (nMin > 0) Aviso(tipo: 'warn', child: Text('$nMin item(ns) abaixo do estoque mínimo: hora de comprar.')),
      Grade(minLargura: 180, children: [
        for (final (k, v) in [('produto', 'Produtos'), ('estampa', 'Estampas prontas'), ('insumo', 'Insumos')])
          NumCard(
            titulo: v,
            valor: '${todos.where((x) => x.item.ativo && x.item.categoria == k).length}',
            nota: '${todos.where((x) => x.item.ativo && x.item.categoria == k && (x.abaixoMinimo || x.falta > 0)).length} em alerta',
          ),
      ]),
      const SizedBox(height: 12),
      TextField(
        decoration: const InputDecoration(labelText: 'Buscar item', prefixIcon: Icon(Icons.search)),
        onChanged: (v) => setState(() => busca = v),
      ),
      const SizedBox(height: 10),
      Wrap(spacing: 10, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
        Segmentos<String>(
          valor: cat,
          opcoes: [('todos', 'Todos'), for (final e in kCategorias.entries) (e.key, e.value)],
          onChanged: (v) => setState(() => cat = v),
        ),
        FilterChip(label: const Text('Só alertas'), selected: soAlerta, onSelected: (v) => setState(() => soAlerta = v)),
      ]),
      const SizedBox(height: 12),
      if (ls.isEmpty) const Text('Nenhum item com esse filtro.'),
      for (final x in ls) _CartaoSaldo(s: s, x: x),
      const SizedBox(height: 18),
      Text('Últimos movimentos', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
      const SizedBox(height: 8),
      if (movs.isEmpty) const Text('Nenhum movimento ainda.'),
      Card(
        child: Column(children: [
          for (final m in movs.take(40)) _LinhaMov(s: s, m: m, mostrarItem: true),
        ]),
      ),
    ]);
  }
}

class _CartaoSaldo extends StatelessWidget {
  final AppState s;
  final est.Saldo x;
  const _CartaoSaldo({required this.s, required this.x});
  @override
  Widget build(BuildContext context) {
    final it = x.item;
    final un = it.unidade;
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        onTap: () => abrirItem(context, s, it.id),
        title: Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
          Text(it.nome, style: const TextStyle(fontWeight: FontWeight.w700)),
          Tag(kCategorias[it.categoria] ?? it.categoria),
          if (x.falta > 0) Tag('falta ${qtdTxt(x.falta, un)}', tipo: 'bad'),
          if (x.abaixoMinimo) const Tag('abaixo do mínimo', tipo: 'warn'),
          if (it.auto == 'filme') const Tag('baixa pelos metros', tipo: 'manual'),
        ]),
        subtitle: Text('Saldo ${qtdTxt(x.saldo, un)}'
            '${x.reservado > 0 ? ' · reservado p/ pedidos ${qtdTxt(x.reservado, un)} · livre ${qtdTxt(x.disponivel, un)}' : ''}'
            '${it.minimo > 0 ? ' · mínimo ${qtdTxt(it.minimo, un)}' : ''}'),
        trailing: Text(nf(x.saldo),
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: x.falta > 0 ? Cores.bad : (x.abaixoMinimo ? Cores.warn : null))),
      ),
    );
  }
}

class _LinhaMov extends StatelessWidget {
  final AppState s;
  final Movimento m;
  final bool mostrarItem;
  const _LinhaMov({required this.s, required this.m, this.mostrarItem = false});
  @override
  Widget build(BuildContext context) {
    final it = s.itemE(m.itemId);
    final un = it?.unidade ?? '';
    final (ic, cor, sinal) = switch (m.tipo) {
      'entrada' => (Icons.south_west, Cores.ok, '+'),
      'saida' => (Icons.north_east, Cores.bad, '−'),
      _ => (Icons.tune, Cores.manual, '='),
    };
    return ListTile(
      dense: true,
      leading: Icon(ic, color: cor),
      title: Text('${mostrarItem ? '${it?.nome ?? '(item apagado)'} · ' : ''}$sinal${qtdTxt(m.qtd, un)}'),
      subtitle: Text('${kTiposMov[m.tipo]} · ${dmhm(m.data)}${m.obs.isNotEmpty ? ' · ${m.obs}' : ''}'),
      trailing: m.pedidoId == null
          ? IconButton(
              tooltip: 'Apagar movimento',
              icon: const Icon(Icons.delete_outline, size: 20),
              onPressed: () async {
                if (await confirmar(context, 'Apagar este movimento? O saldo será recalculado.', sim: 'Apagar')) s.del(Col.movimentos, m.id);
              },
            )
          : const Tooltip(message: 'Baixa automática de pedido', child: Icon(Icons.lock_outline, size: 18)),
    );
  }
}

// ---------------------------------------------------------------- movimento
Future<void> abrirMovimento(BuildContext context, AppState s, {String tipo = 'entrada', String? itemId}) =>
    abrirPainel(context, (c) => _PainelMov(s: s, tipo: tipo, itemId: itemId));

class _PainelMov extends StatefulWidget {
  final AppState s;
  final String tipo;
  final String? itemId;
  const _PainelMov({required this.s, required this.tipo, this.itemId});
  @override
  State<_PainelMov> createState() => _PainelMovState();
}

class _PainelMovState extends State<_PainelMov> {
  late String tipo = widget.tipo;
  late String itemId = widget.itemId ?? '';
  double? qtd;
  String obs = '', data = ymd(agoraMs()), hora = hm(agoraMs());
  String? erro;

  void _salvar() {
    try {
      final d = parseYmd(data, hmToMin(hora) ~/ 60, hmToMin(hora) % 60) ?? agoraMs();
      final m = est.novoMovimento(itemId: itemId, tipo: tipo, qtd: qtd, data: d, obs: obs.trim());
      widget.s.put(Col.movimentos, m);
      widget.s.toast('${kTiposMov[tipo]} lançada: ${widget.s.itemE(itemId)?.nome}');
      Navigator.pop(context);
    } on FormatException catch (e) {
      setState(() => erro = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final itens = s.itensEstoque.where((i) => i.ativo || i.id == itemId).toList()..sort((a, b) => semAcento(a.nome).compareTo(semAcento(b.nome)));
    final it = s.itemE(itemId);
    final sal = s.saldos().where((x) => x.item.id == itemId).firstOrNull;
    return Painel(titulo: 'Movimento de estoque', rodape: [
      FilledButton(onPressed: _salvar, child: const Text('Salvar')),
    ], children: [
      Segmentos<String>(valor: tipo, opcoes: [for (final e in kTiposMov.entries) (e.key, e.value)], onChanged: (v) => setState(() => tipo = v)),
      Text(
          switch (tipo) {
            'entrada' => 'Chegou mercadoria: soma ao saldo (ex.: compra de camisetas, filme impresso, rolo de filme).',
            'saida' => 'Saiu do estoque fora de um pedido (defeito, perda, amostra, uso interno).',
            _ => 'Inventário: o saldo passa a ser exatamente a quantidade contada.',
          },
          style: const TextStyle(fontSize: 13)),
      CampoEscolha<String>(
        rotulo: 'Item',
        valor: itemId.isEmpty ? null : itemId,
        opcoes: {for (final i in itens) i.id: '${i.nome} (${kCategorias[i.categoria] ?? i.categoria})'},
        onChanged: (v) => setState(() => itemId = v ?? ''),
      ),
      if (sal != null) Text('Saldo atual: ${qtdTxt(sal.saldo, it!.unidade)}'),
      Linha(children: [
        CampoNum(rotulo: tipo == 'ajuste' ? 'Quantidade contada' : 'Quantidade', valor: qtd, sufixo: it?.unidade, onChanged: (v) => qtd = v),
        CampoData(rotulo: 'Data', valor: data, limpar: false, onChanged: (v) => setState(() => data = v ?? data)),
        CampoHora(rotulo: 'Hora', valor: hora, onChanged: (v) => setState(() => hora = v)),
      ]),
      CampoTexto(rotulo: 'Observação', valor: obs, dica: 'Ex.: NF 1234 – fornecedor', onChanged: (v) => obs = v),
      TextButton.icon(
        onPressed: () async {
          final novo = await abrirItem(context, s, null);
          if (novo != null) setState(() => itemId = novo.id);
        },
        icon: const Icon(Icons.add),
        label: const Text('Item não está na lista? Cadastrar novo'),
      ),
      if (erro != null) Text(erro!, style: const TextStyle(color: Cores.bad, fontWeight: FontWeight.w600)),
    ]);
  }
}

// ---------------------------------------------------------------- item
Future<ItemEstoque?> abrirItem(BuildContext context, AppState s, String? id) {
  final it = id != null ? s.itemE(id)!.copy() : ItemEstoque(id: uid('it'), nome: '');
  return abrirPainel<ItemEstoque>(context, (c) => _PainelItem(s: s, it: it, novo: id == null));
}

class _PainelItem extends StatefulWidget {
  final AppState s;
  final ItemEstoque it;
  final bool novo;
  const _PainelItem({required this.s, required this.it, required this.novo});
  @override
  State<_PainelItem> createState() => _PainelItemState();
}

class _PainelItemState extends State<_PainelItem> {
  late final ItemEstoque it = widget.it;
  late double? minimo = it.minimo == 0 ? null : it.minimo;
  String? erro;

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final movs = s.movimentos.where((m) => m.itemId == it.id).toList()..sort((a, b) => b.data.compareTo(a.data));
    final usado = s.pedidos.where((p) => p.materiais.any((m) => m.itemId == it.id)).toList();
    final sal = s.saldos().where((x) => x.item.id == it.id).firstOrNull;
    final units = {...kUnidades.keys, it.unidade};
    return Painel(titulo: widget.novo ? 'Novo item de estoque' : it.nome, rodape: [
      FilledButton(
        onPressed: () {
          it.nome = it.nome.trim();
          if (it.nome.isEmpty) return setState(() => erro = 'Dê um nome ao item. Ex.: Camiseta algodão preta M');
          if (s.itensEstoque.any((x) => x.id != it.id && semAcento(x.nome) == semAcento(it.nome))) {
            return setState(() => erro = 'Já existe um item com esse nome.');
          }
          final mn = minimo ?? 0.0;
          if (mn < 0) return setState(() => erro = 'Estoque mínimo precisa ser um número (0 se não quiser alerta).');
          it.minimo = mn;
          s.put(Col.itensEstoque, it);
          Navigator.pop(context, it);
        },
        child: const Text('Salvar'),
      ),
      if (!widget.novo) ...[
        OutlinedButton(onPressed: () => abrirMovimento(context, s, itemId: it.id), child: const Text('Lançar movimento')),
        OutlinedButton(
          style: OutlinedButton.styleFrom(foregroundColor: Cores.bad),
          onPressed: () async {
            if (movs.isNotEmpty || usado.isNotEmpty) {
              if (await confirmar(context, 'Este item tem histórico. Em vez de excluir, ele será desativado (some das listas, mas o histórico fica).',
                  sim: 'Desativar', perigo: false)) {
                s.put(Col.itensEstoque, it..ativo = false);
                if (context.mounted) Navigator.pop(context);
              }
            } else if (await confirmar(context, 'Excluir ${it.nome}?', sim: 'Excluir')) {
              s.del(Col.itensEstoque, it.id);
              if (context.mounted) Navigator.pop(context);
            }
          },
          child: const Text('Excluir'),
        ),
      ],
    ], children: [
      CampoTexto(rotulo: 'Nome', valor: it.nome, dica: 'Ex.: Boné trucker preto; Estampa logo X 10×10', autofoco: widget.novo, onChanged: (v) => it.nome = v),
      Linha(children: [
        CampoEscolha<String>(rotulo: 'Categoria', valor: it.categoria, opcoes: kCategorias, onChanged: (v) => setState(() => it.categoria = v ?? 'produto')),
        CampoEscolha<String>(
            rotulo: 'Unidade', valor: it.unidade, opcoes: {for (final u in units) u: '$u (${kUnidades[u] ?? u})'}, onChanged: (v) => setState(() => it.unidade = v ?? 'un')),
        CampoNum(rotulo: 'Estoque mínimo', valor: minimo, sufixo: it.unidade, dica: 'Avisa quando ficar abaixo', onChanged: (v) => minimo = v),
      ]),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        value: it.auto == 'filme',
        title: const Text('É o filme DTF (baixa automática pelos metros impressos)'),
        onChanged: (v) => setState(() => it.auto = v ? 'filme' : null),
      ),
      CampoTexto(rotulo: 'Observação', valor: it.obs, onChanged: (v) => it.obs = v),
      if (!widget.novo)
        SwitchListTile(contentPadding: EdgeInsets.zero, value: it.ativo, title: const Text('Item ativo'), onChanged: (v) => setState(() => it.ativo = v)),
      if (sal != null)
        Grupo('Situação', children: [
          Text('Saldo: ${qtdTxt(sal.saldo, it.unidade)}  ·  Reservado: ${qtdTxt(sal.reservado, it.unidade)}  ·  Livre: ${qtdTxt(sal.disponivel, it.unidade)}'),
          if (usado.isNotEmpty) Text('Usado em: ${usado.map((p) => p.codigo).join(', ')}', style: const TextStyle(fontSize: 13)),
        ]),
      if (movs.isNotEmpty)
        Grupo('Histórico (${movs.length})', children: [for (final m in movs) _LinhaMov(s: s, m: m)]),
      if (erro != null) Text(erro!, style: const TextStyle(color: Cores.bad, fontWeight: FontWeight.w600)),
    ]);
  }
}
