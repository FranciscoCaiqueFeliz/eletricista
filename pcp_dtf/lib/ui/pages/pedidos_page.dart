// Pedidos: lista com busca e filtro, e o formulário do pedido com prévia de tempos e materiais.
import 'package:material_ui/material_ui.dart';

import '../../core/engine.dart' as eng;
import '../../core/estoque.dart' as est;
import '../../core/marcos.dart';
import '../../core/models.dart';
import '../../core/util.dart';
import '../../data/repo.dart' show Col;
import '../../main.dart';
import '../../state/app_state.dart';
import '../mockup/rascunho.dart' show abrirNoMockup;
import '../theme.dart';
import '../widgets/comemoracao.dart';
import '../widgets/common.dart';
import 'produtos_page.dart' show abrirProduto;
import 'clientes_page.dart' show abrirCliente;

const kPresets = [('Frente', 10.0, 10.0), ('Costas', 25.0, 30.0), ('Manga', 7.0, 7.0), ('Boné', 10.0, 6.0), ('Xícara', 20.0, 8.0)];

class PedidosPage extends StatefulWidget {
  const PedidosPage({super.key});
  @override
  State<PedidosPage> createState() => _PedidosPageState();
}

class _PedidosPageState extends State<PedidosPage> {
  String busca = '', filtro = 'ativos';

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final ctx = s.contexto();
    final q = semAcento(busca.trim());
    var lista = s.pedidos.where((p) => filtro == 'todos' ? true : filtro == 'ativos' ? p.ativo : p.status == filtro).toList();
    if (q.isNotEmpty) lista = lista.where((p) => semAcento('${p.codigo} ${p.cliente} ${p.descricao}').contains(q)).toList();
    lista.sort((a, b) {
      if (a.ativo != b.ativo) return a.ativo ? -1 : 1;
      final c = (a.prazo ?? '9').compareTo(b.prazo ?? '9');
      return c != 0 ? c : a.codigo.compareTo(b.codigo);
    });
    final orcamentos = s.pedidos.where((p) => p.status == 'orcamento').length;
    return Pagina(children: [
      Cabecalho('Pedidos', acoes: [FilledButton.icon(onPressed: () => abrirPedido(context, s, null), icon: const Icon(Icons.add), label: const Text('Novo pedido'))]),
      Linha(min: 220, children: [
        TextField(decoration: const InputDecoration(labelText: 'Buscar', hintText: 'Cliente, código ou descrição', prefixIcon: Icon(Icons.search)), onChanged: (v) => setState(() => busca = v)),
        CampoEscolha<String>(
          rotulo: 'Situação',
          valor: filtro,
          opcoes: {'ativos': 'Em aberto', 'todos': 'Todos', ...kStatusPedido, 'orcamento': 'Orçamentos ($orcamentos)'},
          onChanged: (v) => setState(() => filtro = v ?? 'ativos'),
        ),
      ]),
      if (orcamentos > 0 || filtro == 'orcamento') ...[
        const SizedBox(height: 10),
        Align(
          alignment: Alignment.centerLeft,
          child: FilterChip(
            label: Text('Orçamentos ($orcamentos)'),
            materialTapTargetSize: MaterialTapTargetSize.padded,
            selected: filtro == 'orcamento',
            onSelected: (v) => setState(() => filtro = v ? 'orcamento' : 'ativos'),
          ),
        ),
      ],
      const SizedBox(height: 12),
      if (lista.isEmpty) Text('Nenhum pedido ${q.isNotEmpty || filtro != 'todos' ? 'com esse filtro.' : 'cadastrado.'}'),
      for (final p in lista)
        Card(
          margin: const EdgeInsets.only(bottom: 10),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => abrirPedido(context, s, p.id),
            child: IntrinsicHeight(
              child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Container(
                  color: Tema.superficie2,
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
                  alignment: Alignment.center,
                  child: PrazoGrande(prazo: p.prazo, atrasa: ctx.atrasa.containsKey(p.id), concluido: p.status == 'concluido', tamanho: 36),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
                      Wrap(spacing: 8, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
                        Text(p.codigo, style: Tema.titulo(22, cor: Tema.destaque)),
                        tagStatusPedido(p.status, kStatusPedido[p.status] ?? p.status),
                        if (ctx.atrasa.containsKey(p.id)) const Tag('atrasa', tipo: 'bad'),
                        if (ctx.faltas.containsKey(p.id)) const Tag('falta material', tipo: 'warn'),
                        if (p.prioridade == 1) const Tag('prioridade alta', tipo: 'warn'),
                      ]),
                      const SizedBox(height: 6),
                      Text('${p.cliente}${p.descricao.isNotEmpty ? ' · ${p.descricao}' : ''}', style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w600)),
                      const SizedBox(height: 2),
                      Text('${p.pecas} peças${ctx.fim[p.id] != null ? ' · fica pronto ${dmhm(ctx.fim[p.id])}' : ''}',
                          style: const TextStyle(fontSize: 14.5, color: Tema.textoFraco)),
                      if (p.status == 'orcamento') _RespostaOrcamento(s: s, p: p),
                    ]),
                  ),
                ),
                const Padding(padding: EdgeInsets.only(right: 8), child: Icon(Icons.chevron_right, color: Tema.textoFraco)),
              ]),
            ),
          ),
        ),
    ]);
  }
}

/// Aprovar ou recusar, no cartão do orçamento.
class _RespostaOrcamento extends StatelessWidget {
  final AppState s;
  final Pedido p;
  const _RespostaOrcamento({required this.s, required this.p});
  @override
  Widget build(BuildContext context) {
    final m = s.mockup(p.id);
    if (m == null) {
      return Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Text(
            !s.socio
                ? 'Esperando a resposta do cliente.'
                : s.falhouAoLer(Col.mockups)
                    ? 'Não foi possível ler o mockup. Confira a internet e abra o app de novo.'
                    : s.leu(Col.mockups)
                        ? 'O mockup deste orçamento não foi encontrado. Refaça o orçamento na aba Mockup.'
                        : 'Carregando o mockup…',
            style: const TextStyle(fontSize: 14.5, color: Tema.textoFraco)),
      );
    }
    final o = s.orcamentoDe(m);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const SizedBox(height: 10),
      Text(brl(o.total), style: Tema.numero(24)),
      const SizedBox(height: 4),
      Text('${brl(o.precoUnit)} por peça', style: const TextStyle(fontSize: 14.5, color: Tema.textoFraco)),
      const SizedBox(height: 10),
      Wrap(spacing: 10, runSpacing: 8, children: [
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
          onPressed: () async {
            // o cartão some da lista ao aprovar: a comemoração usa o contexto da página
            final pagina = context.findAncestorStateOfType<_PedidosPageState>()!;
            final ok = await s.aprovarOrcamento(p.id);
            if (ok && pagina.mounted) comemorar(pagina.context, texto: 'APROVADO!');
          },
          child: const Text('Aprovar'),
        ),
        OutlinedButton(
          style: OutlinedButton.styleFrom(minimumSize: const Size(48, 48)),
          onPressed: () async {
            if (await confirmar(context, 'Recusar o orçamento ${p.codigo} de ${p.cliente}? Ele vai para os cancelados e pode ser reaberto.', sim: 'Recusar', nao: 'Voltar')) s.recusarOrcamento(p.id);
          },
          child: const Text('Recusar'),
        ),
      ]),
    ]);
  }
}

/// Orçamento abre na aba Mockup; o resto, no formulário.
Future<void> abrirPedido(BuildContext context, AppState s, String? id, {Pedido? rascunho}) {
  if (id != null && s.socio && s.ped(id)?.status == 'orcamento' && s.mockup(id) != null) return abrirNoMockup(context, s, id);
  final d = rascunho ??
      (id != null
          ? s.ped(id)!.copy()
          : Pedido(
              id: uid('p'),
              codigo: s.proxCodigo(),
              aplicacoes: [Aplicacao('Frente', 10, 10)],
              prazo: ymd(addDays(agoraMs(), 7)),
              criadoEm: agoraMs(),
            ));
  return abrirPainel(context, (c) => PedidoForm(s: s, draft: d, novo: id == null));
}

class PedidoForm extends StatefulWidget {
  final AppState s;
  final Pedido draft;
  final bool novo;
  const PedidoForm({super.key, required this.s, required this.draft, required this.novo});
  @override
  State<PedidoForm> createState() => _PedidoFormState();
}

class _PedidoFormState extends State<PedidoForm> {
  late Pedido d = widget.draft;
  String? erro;
  int _k = 0; // força recriar campos de linhas removidas

  AppState get s => widget.s;

  void _salvar() {
    d.cliente = d.cliente.trim();
    if (d.cliente.isEmpty) return setState(() => erro = 'Informe o cliente.');
    if (d.pecas <= 0) return setState(() => erro = 'Informe quantas peças.');
    d.aplicacoes = d.aplicacoes.where((a) => a.larguraCm > 0 && a.alturaCm > 0).toList();
    d.materiais = d.materiais.where((m) => m.itemId.isNotEmpty && m.qtd > 0).toList();
    if (s.salvarPedido(d)) Navigator.pop(context);
  }

  /// O produto troca os tamanhos; a arte que já estava no mesmo local continua.
  void _usarProduto(Produto novo, Produto? atual) {
    final antes = [...d.aplicacoes];
    novo.aplicarEm(d, atual);
    for (final a in d.aplicacoes) {
      final v = antes.where((x) => x.artePath != null && x.local == a.local).firstOrNull;
      if (v == null) continue;
      antes.remove(v);
      a
        ..artePath = v.artePath
        ..pxLargura = v.pxLargura
        ..pxAltura = v.pxAltura;
    }
    _k++;
  }

  Widget _campoProduto() {
    final lista = s.produtos.where((x) => x.ativo || x.id == d.produtoId).toList();
    final atual = s.produto(d.produtoId);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Expanded(
          child: CampoEscolha<String>(
            rotulo: 'Produto',
            valor: d.produtoId ?? '',
            opcoes: {
              '': lista.isEmpty ? '— nenhum produto cadastrado —' : '— escolher (preenche estampas, peça e etapas) —',
              for (final x in lista) x.id: '${x.nome}${x.precoVenda > 0 ? ' · ${brl(x.precoPara(d.pecas))}' : ''}',
            },
            onChanged: (v) => setState(() {
              final novo = s.produto(v);
              if (novo == null) {
                d.produtoId = null;
                return;
              }
              _usarProduto(novo, atual);
            }),
          ),
        ),
        IconButton(
          tooltip: 'Cadastrar novo produto',
          icon: const Icon(Icons.add_box_outlined),
          onPressed: () async {
            final novo = await abrirProduto(context, s, null);
            if (novo != null) {
              setState(() => _usarProduto(novo, atual));
            }
          },
        ),
      ]),
      if (atual != null && atual.obs.isNotEmpty) Text(atual.obs, style: const TextStyle(fontSize: 13)),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final cancelavel = !widget.novo && d.ativo;
    // só o Aprovar põe um orçamento em produção: aqui não se salva nem se copia
    final orcamento = !widget.novo && d.orcamentoPendente;
    return Painel(
      titulo: widget.novo ? 'Novo pedido ${d.codigo}' : 'Pedido ${d.codigo}',
      rodape: [
        if (!orcamento) FilledButton(onPressed: _salvar, child: const Text('Salvar')),
        if (!widget.novo && !orcamento)
          OutlinedButton(
            onPressed: () {
              final novo = s.copiaDoPedido(d);
              if (novo == null) return;
              Navigator.pop(context);
              abrirPedido(context, s, null, rascunho: novo);
              s.toast('Cópia criada. Ajuste e salve.');
            },
            child: const Text('Duplicar'),
          ),
        if (cancelavel)
          OutlinedButton(
              onPressed: () async {
                if (await confirmar(context, 'Cancelar o pedido ${d.codigo}? As etapas ainda não feitas saem da programação.', sim: 'Cancelar pedido')) {
                  s.cancelarPedido(d.id);
                  if (context.mounted) Navigator.pop(context);
                }
              },
              child: const Text('Cancelar pedido')),
        if (!widget.novo && d.status == 'cancelado')
          OutlinedButton(
              onPressed: () {
                s.reabrirPedido(d.id);
                Navigator.pop(context);
              },
              child: Text(orcamento ? 'Reabrir orçamento' : 'Reabrir')),
        if (!widget.novo)
          OutlinedButton(
            style: OutlinedButton.styleFrom(foregroundColor: Cores.bad),
            onPressed: () async {
              if (await confirmar(context, 'Excluir ${d.codigo} e toda a programação dele? Isso não pode ser desfeito.', sim: 'Sim, excluir')) {
                s.excluirPedido(d.id);
                if (context.mounted) Navigator.pop(context);
              }
            },
            child: const Text('Excluir'),
          ),
      ],
      children: [
        _campoCliente(),
        _campoProduto(),
        Linha(children: [
          CampoTexto(
              rotulo: 'Peças',
              valor: '${d.pecas}',
              teclado: TextInputType.number,
              onChanged: (v) => setState(() {
                    final antes = d.pecas;
                    d.pecas = int.tryParse(v) ?? 0;
                    // a peça base do produto acompanha a quantidade
                    final base = s.produto(d.produtoId)?.pecaItemId;
                    for (final m in d.materiais) {
                      if (m.itemId == base && m.qtd == antes) m.qtd = d.pecas.toDouble();
                    }
                  })),
          CampoEscolha<int>(rotulo: 'Prioridade', valor: d.prioridade, opcoes: kPrioridade, onChanged: (v) => setState(() => d.prioridade = v ?? 2)),
        ]),
        if (d.grade.isNotEmpty && d.pecas > 0 && d.grade.values.fold(0, (s, n) => s + n) != d.pecas)
          Aviso.texto('Os tamanhos deste pedido somam ${d.grade.values.fold(0, (s, n) => s + n)} peças. Com outra quantidade, todas saem na largura do pedido, sem reduzir em PP e P.', tipo: 'warn'),
        CampoTexto(key: ValueKey('desc$_k'), rotulo: 'Descrição', valor: d.descricao, dica: 'Ex.: camiseta preta uniforme', onChanged: (v) => d.descricao = v),
        Grupo('Aplicações (por peça)', children: [
          for (var i = 0; i < d.aplicacoes.length; i++)
            Row(key: ValueKey('ap$i-$_k'), children: [
              Expanded(flex: 3, child: CampoTexto(rotulo: 'Local', valor: d.aplicacoes[i].local, onChanged: (v) => d.aplicacoes[i].local = v)),
              const SizedBox(width: 6),
              Expanded(flex: 2, child: CampoNum(rotulo: 'Larg. cm', valor: d.aplicacoes[i].larguraCm, onChanged: (v) => setState(() => d.aplicacoes[i].larguraCm = v ?? 0))),
              const SizedBox(width: 6),
              Expanded(flex: 2, child: CampoNum(rotulo: 'Alt. cm', valor: d.aplicacoes[i].alturaCm, onChanged: (v) => setState(() => d.aplicacoes[i].alturaCm = v ?? 0))),
              IconButton(
                  tooltip: 'Remover aplicação',
                  onPressed: () => setState(() {
                        d.aplicacoes.removeAt(i);
                        _k++;
                      }),
                  icon: const Icon(Icons.close)),
            ]),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final (l, w, h) in kPresets)
              ActionChip(label: Text('+ $l ${nf(w)}×${nf(h)}'), onPressed: () => setState(() => d.aplicacoes.add(Aplicacao(l, w, h)))),
            ActionChip(label: const Text('+ Outra'), onPressed: () => setState(() => d.aplicacoes.add(Aplicacao('', 0, 0)))),
          ]),
        ]),
        Linha(children: [
          CampoData(rotulo: 'Prazo', valor: d.prazo, onChanged: (v) => setState(() => d.prazo = v)),
          CampoData(rotulo: 'Liberado a partir de', valor: d.liberadoEm, onChanged: (v) => setState(() => d.liberadoEm = v)),
        ]),
        Grupo('Etapas que este pedido pula', children: [
          Wrap(spacing: 4, children: [
            for (final et in s.etapas)
              FilterChip(
                label: Text(et.nome),
                selected: d.etapasPuladas.contains(et.id),
                onSelected: (v) => setState(() => v ? d.etapasPuladas.add(et.id) : d.etapasPuladas.remove(et.id)),
              ),
          ]),
          const Text('Usando estampa pronta do estoque? Marque arte, impressão e cura.', style: TextStyle(fontSize: 13)),
        ]),
        Grupo('Materiais do estoque (total do pedido)', children: [
          for (var i = 0; i < d.materiais.length; i++)
            Row(key: ValueKey('mt$i-$_k'), children: [
              Expanded(
                flex: 3,
                child: CampoEscolha<String>(
                  rotulo: 'Item do estoque',
                  valor: d.materiais[i].itemId,
                  opcoes: {
                    for (final it in s.itensEstoque.where((x) => x.ativo || x.id == d.materiais[i].itemId))
                      it.id: '${kCategorias[it.categoria] ?? ''}: ${it.nome} (${it.unidade})'
                  },
                  onChanged: (v) => setState(() => d.materiais[i].itemId = v ?? ''),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(flex: 2, child: CampoNum(rotulo: 'Quantidade', valor: d.materiais[i].qtd, onChanged: (v) => setState(() => d.materiais[i].qtd = v ?? 0))),
              IconButton(
                  tooltip: 'Remover material',
                  onPressed: () => setState(() {
                        d.materiais.removeAt(i);
                        _k++;
                      }),
                  icon: const Icon(Icons.close)),
            ]),
          Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton(onPressed: () => setState(() => d.materiais.add(MaterialPedido('', d.pecas.toDouble()))), child: const Text('+ Material'))),
          if (s.itensEstoque.any((i) => i.auto == 'filme'))
            const Text('O filme DTF é calculado sozinho pelos metros do pedido.', style: TextStyle(fontSize: 13)),
        ]),
        Grupo('Marcos do pedido (entrega, transporte, fim de máquina)', children: [
          for (var i = 0; i < d.marcos.length; i++)
            Column(key: ValueKey('mk$i-$_k'), children: [
              Row(children: [
                Expanded(
                  child: CampoEscolha<String>(
                    rotulo: 'Tipo',
                    valor: d.marcos[i].tipoId,
                    opcoes: {for (final t in kTiposMarco.where((t) => t.id != 'outro')) t.id: t.nome},
                    onChanged: (v) => setState(() => d.marcos[i].tipoId = v ?? 'entrega'),
                  ),
                ),
                IconButton(
                    tooltip: 'Remover marco',
                    onPressed: () => setState(() {
                          d.marcos.removeAt(i);
                          _k++;
                        }),
                    icon: const Icon(Icons.close)),
              ]),
              const SizedBox(height: 6),
              Linha(children: [
                CampoData(rotulo: 'Dia', valor: d.marcos[i].data, limpar: false, onChanged: (v) => setState(() => d.marcos[i].data = v ?? d.marcos[i].data)),
                CampoHora(rotulo: 'Hora (vazio = fim do dia)', valor: d.marcos[i].hora, onChanged: (v) => setState(() => d.marcos[i].hora = v)),
              ]),
            ]),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton(
              onPressed: () => setState(() => d.marcos.add(MarcoPedido(id: uid('mk'), tipoId: 'entrega', data: d.prazo ?? ymd(agoraMs()), hora: '17:00'))),
              child: const Text('+ Marco'),
            ),
          ),
        ]),
        CampoTexto(rotulo: 'Observação', valor: d.obs, dica: 'Ex.: cliente busca às 17h', maxLinhas: 3, onChanged: (v) => d.obs = v),
        _Previa(s: s, d: d),
        if (erro != null) Text(erro!, style: const TextStyle(color: Cores.bad, fontWeight: FontWeight.w600)),
      ],
    );
  }

  Widget _campoCliente() {
    if (!s.socio) {
      return CampoTexto(rotulo: 'Cliente', valor: d.cliente, onChanged: (v) => d.cliente = v);
    }
    final clientes = s.clientes.where((c) => c.ativo).toList();
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Expanded(
        child: Autocomplete<Cliente>(
          initialValue: TextEditingValue(text: d.cliente),
          displayStringForOption: (c) => c.nomeExibicao,
          optionsBuilder: (v) {
            final q = semAcento(v.text);
            if (q.isEmpty) return const [];
            return clientes.where((c) => semAcento('${c.nome} ${c.razaoSocial}').contains(q)).take(8);
          },
          onSelected: (c) => setState(() {
            d.cliente = c.nomeExibicao;
            d.clienteId = c.id;
          }),
          fieldViewBuilder: (c, ctrl, foco, onSub) => TextField(
            controller: ctrl,
            focusNode: foco,
            decoration: InputDecoration(
              labelText: 'Cliente',
              helperText: d.clienteId != null && s.cliente(d.clienteId) != null ? 'Ligado à ficha do cliente' : 'Digite para buscar no cadastro',
            ),
            onChanged: (v) {
              d.cliente = v;
              final lig = s.cliente(d.clienteId);
              if (lig != null && lig.nomeExibicao != v) setState(() => d.clienteId = null);
            },
          ),
        ),
      ),
      const SizedBox(width: 6),
      Padding(
        padding: const EdgeInsets.only(top: 4),
        child: IconButton.outlined(
          tooltip: 'Cadastrar cliente',
          onPressed: () async {
            final novo = await abrirCliente(context, s, null, nomeInicial: d.cliente);
            if (novo != null) {
              setState(() {
                d.cliente = novo.nomeExibicao;
                d.clienteId = novo.id;
              });
            }
          },
          icon: const Icon(Icons.person_add),
        ),
      ),
    ]);
  }
}

class _Previa extends StatelessWidget {
  final AppState s;
  final Pedido d;
  const _Previa({required this.s, required this.d});
  @override
  Widget build(BuildContext context) {
    final c = s.config;
    final dem = eng.demanda(d, c);
    var total = 0.0;
    final tempos = <(String, String, bool)>[];
    for (final et in s.etapas.where((et) => !d.etapasPuladas.contains(et.id))) {
      final m = et.recursoTipo != null ? s.maqAtivas(et.recursoTipo).firstOrNull : null;
      if (et.recursoTipo != null && m == null) {
        tempos.add((et.nome, 'sem máquina ativa', true));
        continue;
      }
      final min = d.pecas > 0 ? eng.duracaoEtapa(d, et, m, c) : 0.0;
      total += min;
      tempos.add(('${et.nome}${m != null ? ' (${m.nome})' : ''}', durTxt(min), false));
    }
    final st = d.ativo ? d.status : 'novo';
    final tmp = s.estado.comPedidos([...s.pedidos.where((p) => p.id != d.id), Pedido.fromJson({...d.toJson(), 'status': st})]);
    final cons = est.consumoPedido(tmp, d);
    final fl = d.status == 'concluido' || d.status == 'cancelado' ? <est.Falta>[] : est.faltasPedido(tmp, d.id);
    Widget linha(String a, String b, {bool ruim = false, bool forte = false}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 1),
          child: Row(children: [
            Expanded(child: Text(a, style: TextStyle(fontWeight: forte ? FontWeight.w700 : null))),
            Text(b, style: TextStyle(fontWeight: FontWeight.w600, color: ruim ? Cores.bad : null)),
          ]),
        );
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: Theme.of(context).colorScheme.surfaceContainerHigh, borderRadius: BorderRadius.circular(10)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Text('Resumo', style: TextStyle(fontWeight: FontWeight.w800)),
        linha('Metros de filme', '${nf(dem.metrosFilme)} m'),
        linha('Aplicações no total', '${dem.aplicacoesTotal}'),
        const SizedBox(height: 8),
        const Text('Tempo estimado', style: TextStyle(fontWeight: FontWeight.w800)),
        for (final (a, b, r) in tempos) linha(a, b, ruim: r),
        linha('Total de trabalho', durTxt(total), forte: true),
        if (cons.isNotEmpty) ...[
          const SizedBox(height: 8),
          const Text('Consumo de material', style: TextStyle(fontWeight: FontWeight.w800)),
          for (final x in cons) linha(s.itemE(x.itemId)?.nome ?? x.itemId, '${nf(x.qtd)} ${s.itemE(x.itemId)?.unidade ?? ''}'),
        ],
        if (fl.isNotEmpty) Aviso(tipo: 'bad', child: Text(fl.map((f) => f.texto()).join('\n'))),
        if (fl.isEmpty && cons.isNotEmpty) const Text('Material suficiente no estoque.'),
      ]),
    );
  }
}
