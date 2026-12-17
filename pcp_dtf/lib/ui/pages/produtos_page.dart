// Produtos (só sócios): o catálogo do que a estamparia vende — peça base, estampas padrão e preço.
// No pedido, escolher o produto preenche descrição, estampas, peça do estoque e etapas.
import 'package:material_ui/material_ui.dart';

import '../../core/financeiro_calc.dart';
import '../../core/models.dart';
import '../../core/util.dart';
import '../../data/repo.dart';
import '../../main.dart';
import '../../state/app_state.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'estoque_page.dart' show abrirItem;
import 'financeiro_page.dart' show finCtx;
import 'pedidos_page.dart' show kPresets;

const _semPeca = '_sem';

/// Custo e preço sugerido por peça do produto num pedido de [pecas] peças.
({double custo, double? sugerido}) custoProduto(AppState s, Produto pr, [int pecas = 30]) {
  final p = Pedido(id: '_prod', codigo: 'PROD', pecas: pecas, criadoEm: 0);
  pr.aplicarEm(p);
  final c = calcular(finCtx(s), p, pecaCusto: pr.pecaItemId == null ? 0 : null);
  return (custo: c.pecas == 0 ? 0 : c.base / c.pecas, sugerido: c.precoUnit);
}

List<Produto> produtosExemplo() {
  Aplicacao a(String l, double w, double h) => Aplicacao(l, w, h);
  return [
    Produto(id: 'pr_cam_pre_fc', nome: 'Camiseta preta – frente e costas', pecaItemId: 'it_cam_pre_m', aplicacoes: [a('Frente', 10, 10), a('Costas', 25, 30)], precoVenda: 45, precoVenda50: 38),
    Produto(id: 'pr_cam_bra_f', nome: 'Camiseta branca – logo no peito', pecaItemId: 'it_cam_bra_m', aplicacoes: [a('Frente', 10, 10)], precoVenda: 35, precoVenda50: 29),
    Produto(id: 'pr_cam_bra_g', nome: 'Camiseta branca – estampa grande', pecaItemId: 'it_cam_bra_m', aplicacoes: [a('Frente', 28, 35)], precoVenda: 42, precoVenda50: 36),
    Produto(id: 'pr_bone', nome: 'Boné trucker com logo', categoria: 'bone', pecaItemId: 'it_bone_trucker_pre', aplicacoes: [a('Frente', 10, 6)], precoVenda: 45, precoVenda50: 39),
    Produto(id: 'pr_xicara', nome: 'Xícara personalizada', categoria: 'caneca', pecaItemId: 'it_xicara_bra_325', aplicacoes: [a('Lateral', 20, 8)], precoVenda: 35, precoVenda50: 30),
    Produto(id: 'pr_cliente', nome: 'Estampa na peça do cliente', categoria: 'outro', aplicacoes: [a('Costas', 25, 30)], precoVenda: 18, precoVenda50: 15, obs: 'O cliente traz a camiseta'),
    Produto(id: 'pr_transfer', nome: 'Transfer DTF avulso (só o filme)', categoria: 'estampa', aplicacoes: [a('Estampa', 25, 30)], etapasPuladas: ['prensagem'], precoVenda: 25, precoVenda50: 20, obs: 'Vendido por estampa, sem prensar'),
  ];
}

class ProdutosPage extends StatefulWidget {
  const ProdutosPage({super.key});
  @override
  State<ProdutosPage> createState() => _ProdutosPageState();
}

class _ProdutosPageState extends State<ProdutosPage> {
  String busca = '';
  bool inativos = false;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final q = semAcento(busca.trim());
    final todos = s.produtos;
    final ls = todos.where((p) => p.ativo != inativos && (q.isEmpty || semAcento('${p.nome} ${kCatProduto[p.categoria]}').contains(q))).toList();
    final usos = <String, int>{};
    for (final p in s.pedidos) {
      if (p.produtoId != null) usos[p.produtoId!] = (usos[p.produtoId!] ?? 0) + p.pecas;
    }
    return Pagina(children: [
      if (s.carregado.contains(Col.produtos) && todos.isEmpty)
        Aviso(
          child: Wrap(spacing: 10, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
            const Text('Cadastre aqui o que vocês vendem (camiseta com logo, boné, xícara…). No pedido, é só escolher o produto que o resto se preenche.'),
            OutlinedButton(
              onPressed: () {
                for (final p in produtosExemplo()) {
                  if (p.pecaItemId != null && s.itemE(p.pecaItemId) == null) p.pecaItemId = null;
                  s.put(Col.produtos, p);
                }
                s.toast('Produtos de exemplo carregados.');
              },
              child: const Text('Carregar produtos de exemplo'),
            ),
          ]),
        ),
      Cabecalho('Produtos',
          sub: Text('${todos.where((p) => p.ativo).length} produtos à venda · custo e preço sugerido calculados para 30 peças'),
          acoes: [FilledButton.icon(onPressed: () => abrirProduto(context, s, null), icon: const Icon(Icons.add), label: const Text('Novo produto'))]),
      TextField(decoration: const InputDecoration(labelText: 'Buscar produto', prefixIcon: Icon(Icons.search)), onChanged: (v) => setState(() => busca = v)),
      const SizedBox(height: 8),
      FilterChip(label: const Text('Mostrar inativos'), selected: inativos, onSelected: (v) => setState(() => inativos = v)),
      const SizedBox(height: 10),
      if (ls.isEmpty) Text(todos.isEmpty ? 'Nenhum produto cadastrado ainda.' : 'Nenhum produto com esse filtro.'),
      Grade(minLargura: 300, children: [
        for (final p in ls)
          Builder(builder: (context) {
            final c = custoProduto(s, p);
            final lucro = p.precoVenda > 0 ? p.precoVenda * (1 - (s.finParams.n('impostosPct') + s.finParams.n('cartaoPct')) / 100) - c.custo : null;
            final base = s.itemE(p.pecaItemId);
            return Card(
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => abrirProduto(context, s, p.id),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Expanded(child: Text(p.nome, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16))),
                      Tag(kCatProduto[p.categoria] ?? p.categoria),
                    ]),
                    const SizedBox(height: 4),
                    Text(base != null ? 'Peça: ${base.nome}' : (p.categoria == 'estampa' ? 'Sem peça (só a estampa)' : 'Cliente traz a peça'),
                        style: const TextStyle(fontSize: 13)),
                    Text(p.aplicacoes.isEmpty ? 'Sem estampa cadastrada' : p.aplicacoes.map((a) => '${a.local} ${nf(a.larguraCm)}×${nf(a.alturaCm)}').join(' · '),
                        style: const TextStyle(fontSize: 13)),
                    const SizedBox(height: 8),
                    Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                      Expanded(
                        child: Text(p.precoVenda > 0 ? brl(p.precoVenda) : 'sem preço',
                            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: p.precoVenda > 0 ? Theme.of(context).colorScheme.primary : Cores.warn)),
                      ),
                      if (p.precoVenda50 > 0) Text('50+: ${brl(p.precoVenda50)}', style: const TextStyle(fontSize: 13)),
                    ]),
                    Text('Custo ${brl(c.custo)}/peça · sugerido ${c.sugerido == null ? '—' : brl(c.sugerido)}', style: const TextStyle(fontSize: 13)),
                    if (lucro != null)
                      Text('Sobra ${brl(lucro)} por peça', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: lucro < 0 ? Cores.bad : Cores.ok)),
                    if (usos[p.id] != null) Text('${usos[p.id]} peças vendidas em pedidos', style: const TextStyle(fontSize: 12)),
                  ]),
                ),
              ),
            );
          }),
      ]),
    ]);
  }
}

Future<Produto?> abrirProduto(BuildContext context, AppState s, String? id) {
  final p = id != null ? s.produto(id)!.copy() : Produto(id: uid('prod'), nome: '', aplicacoes: [Aplicacao('Frente', 10, 10)]);
  return abrirPainel<Produto>(context, (c) => _PainelProduto(s: s, p: p, novo: id == null));
}

class _PainelProduto extends StatefulWidget {
  final AppState s;
  final Produto p;
  final bool novo;
  const _PainelProduto({required this.s, required this.p, required this.novo});
  @override
  State<_PainelProduto> createState() => _PainelProdutoState();
}

class _PainelProdutoState extends State<_PainelProduto> {
  late final Produto p = widget.p;
  String? erro;
  int _k = 0;

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final pecas = s.itensEstoque.where((i) => (i.ativo && i.categoria == 'produto') || i.id == p.pecaItemId).toList()
      ..sort((a, b) => semAcento(a.nome).compareTo(semAcento(b.nome)));
    final c30 = custoProduto(s, p), c50 = custoProduto(s, p, 50);
    final usado = s.pedidos.any((x) => x.produtoId == p.id);
    return Painel(titulo: widget.novo ? 'Novo produto' : p.nome, rodape: [
      FilledButton(
        onPressed: () {
          p.nome = p.nome.trim();
          if (p.nome.isEmpty) return setState(() => erro = 'Dê um nome ao produto. Ex.: Camiseta preta com logo no peito');
          if (s.produtos.any((x) => x.id != p.id && semAcento(x.nome) == semAcento(p.nome))) return setState(() => erro = 'Já existe um produto com esse nome.');
          p.aplicacoes = p.aplicacoes.where((a) => a.larguraCm > 0 && a.alturaCm > 0).toList();
          s.put(Col.produtos, p);
          s.toast('Produto salvo: ${p.nome}');
          Navigator.pop(context, p);
        },
        child: const Text('Salvar'),
      ),
      if (!widget.novo)
        OutlinedButton(
          style: OutlinedButton.styleFrom(foregroundColor: Cores.bad),
          onPressed: () async {
            if (usado) {
              if (await confirmar(context, 'Este produto já foi usado em pedidos. Ele será desativado (sai da lista do pedido, mas o histórico fica).',
                  sim: 'Desativar', perigo: false)) {
                s.put(Col.produtos, p..ativo = false);
                if (context.mounted) Navigator.pop(context);
              }
            } else if (await confirmar(context, 'Excluir ${p.nome}?', sim: 'Excluir')) {
              s.del(Col.produtos, p.id);
              if (context.mounted) Navigator.pop(context);
            }
          },
          child: const Text('Excluir'),
        ),
    ], children: [
      CampoTexto(rotulo: 'Nome do produto', valor: p.nome, dica: 'Ex.: Camiseta preta – frente e costas', autofoco: widget.novo, onChanged: (v) => p.nome = v),
      CampoEscolha<String>(rotulo: 'Tipo', valor: p.categoria, opcoes: kCatProduto, onChanged: (v) => setState(() => p.categoria = v ?? 'outro')),
      Grupo('Peça base (sai do estoque a cada pedido)', children: [
        CampoEscolha<String>(
          rotulo: 'Peça',
          valor: p.pecaItemId ?? _semPeca,
          opcoes: {_semPeca: 'Nenhuma: o cliente traz a peça ou é só a estampa', for (final i in pecas) i.id: i.nome},
          onChanged: (v) => setState(() => p.pecaItemId = v == _semPeca ? null : v),
        ),
        TextButton.icon(
          onPressed: () async {
            final novo = await abrirItem(context, s, null);
            if (novo != null) setState(() => p.pecaItemId = novo.id);
          },
          icon: const Icon(Icons.add),
          label: const Text('A peça não está na lista? Cadastrar no estoque'),
        ),
        const Text('Cada tamanho ou cor que tem estoque próprio (P, M, G…) é um item do estoque. No pedido dá para trocar a peça.', style: TextStyle(fontSize: 13)),
      ]),
      Grupo('Estampas padrão (por peça)', children: [
        for (var i = 0; i < p.aplicacoes.length; i++)
          Row(key: ValueKey('pa$i-$_k'), children: [
            Expanded(flex: 2, child: CampoTexto(rotulo: 'Local', valor: p.aplicacoes[i].local, onChanged: (v) => p.aplicacoes[i].local = v)),
            const SizedBox(width: 8),
            Expanded(child: CampoNum(rotulo: 'Largura', sufixo: 'cm', valor: p.aplicacoes[i].larguraCm, onChanged: (v) => setState(() => p.aplicacoes[i].larguraCm = v ?? 0))),
            const SizedBox(width: 8),
            Expanded(child: CampoNum(rotulo: 'Altura', sufixo: 'cm', valor: p.aplicacoes[i].alturaCm, onChanged: (v) => setState(() => p.aplicacoes[i].alturaCm = v ?? 0))),
            IconButton(
                tooltip: 'Remover',
                icon: const Icon(Icons.delete_outline),
                onPressed: () => setState(() {
                      p.aplicacoes.removeAt(i);
                      _k++;
                    })),
          ]),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final (l, w, h) in kPresets)
            ActionChip(label: Text('+ $l ${nf(w)}×${nf(h)}'), onPressed: () => setState(() => p.aplicacoes.add(Aplicacao(l, w, h)))),
        ]),
      ]),
      Grupo('Etapas que este produto pula', children: [
        Wrap(spacing: 4, runSpacing: 4, children: [
          for (final et in s.etapas)
            FilterChip(
              label: Text(et.nome),
              selected: p.etapasPuladas.contains(et.id),
              onSelected: (v) => setState(() => v ? p.etapasPuladas.add(et.id) : p.etapasPuladas.remove(et.id)),
            ),
        ]),
        const Text('Ex.: transfer avulso não passa na prensa.', style: TextStyle(fontSize: 13)),
      ]),
      Grupo('Preço de venda por peça', children: [
        Linha(children: [
          CampoNum(rotulo: 'Preço', sufixo: 'R\$', valor: p.precoVenda == 0 ? null : p.precoVenda, onChanged: (v) => setState(() => p.precoVenda = v ?? 0)),
          CampoNum(
              rotulo: 'Preço para 50+ peças (opcional)',
              sufixo: 'R\$',
              valor: p.precoVenda50 == 0 ? null : p.precoVenda50,
              onChanged: (v) => setState(() => p.precoVenda50 = v ?? 0)),
        ]),
        Text('Custo por peça: ${brl(c30.custo)} (30 peças) · ${brl(c50.custo)} (50 peças)'),
        Text('Preço sugerido pela margem de ${pctTxt(s.finParams.n('margemPct'))}: '
            '${c30.sugerido == null ? '—' : brl(c30.sugerido)} (30 peças) · ${c50.sugerido == null ? '—' : brl(c50.sugerido)} (50 peças)'),
        if (p.pecaItemId != null && !s.finCustos.any((x) => x.id == p.pecaItemId))
          const Text('A peça base ainda não tem custo: cadastre em Financeiro → Parâmetros e custos.', style: TextStyle(color: Cores.warn)),
        const Text('O preço é preenchido sozinho na venda do pedido (dá para mudar lá).', style: TextStyle(fontSize: 13)),
      ]),
      CampoTexto(rotulo: 'Observação', valor: p.obs, maxLinhas: 2, onChanged: (v) => p.obs = v),
      if (!widget.novo)
        SwitchListTile(contentPadding: EdgeInsets.zero, value: p.ativo, title: const Text('À venda (aparece no pedido)'), onChanged: (v) => setState(() => p.ativo = v)),
      if (erro != null) Text(erro!, style: const TextStyle(color: Cores.bad, fontWeight: FontWeight.w600)),
    ]);
  }
}
