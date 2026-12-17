// Financeiro (só os sócios): resumo do mês, retorno do investimento, precificação, lucro por pedido, despesas e parâmetros.
import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../../core/financeiro_calc.dart';
import '../../core/models.dart';
import '../../core/util.dart';
import '../../data/repo.dart';
import '../../main.dart';
import '../../state/app_state.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'buscar_page.dart' show abrirFicha;

FinCtx finCtx(AppState s) => FinCtx(s.estado, s.finDespesas, s.finVendas, s.finCustos, s.finParams);

class FinanceiroPage extends StatefulWidget {
  const FinanceiroPage({super.key});
  @override
  State<FinanceiroPage> createState() => _FinanceiroPageState();
}

class _FinanceiroPageState extends State<FinanceiroPage> {
  String aba = 'resumo';
  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    if (!s.socio) return const Vazio(titulo: 'Área dos sócios', texto: 'O financeiro só aparece para os sócios.');
    final f = finCtx(s);
    final linhas = linhasPedidos(f);
    return Pagina(children: [
      Cabecalho('Financeiro', sub: const Text('Visível só para os sócios.')),
      Segmentos<String>(
        valor: aba,
        opcoes: const [
          ('resumo', 'Resumo do mês'),
          ('objetivo', 'Objetivo e retorno'),
          ('preco', 'Precificação'),
          ('pedidos', 'Pedidos e lucro'),
          ('despesas', 'Despesas'),
          ('params', 'Parâmetros e custos'),
        ],
        onChanged: (v) => setState(() => aba = v),
      ),
      const SizedBox(height: 14),
      switch (aba) {
        'objetivo' => _Objetivo(s: s, f: f, linhas: linhas),
        'preco' => _Precificacao(s: s, f: f),
        'pedidos' => _Pedidos(s: s, f: f, linhas: linhas),
        'despesas' => _Despesas(s: s, f: f),
        'params' => _Parametros(s: s),
        _ => _Resumo(s: s, f: f, linhas: linhas),
      },
    ]);
  }
}

// ---------------------------------------------------------------- resumo
class _Resumo extends StatefulWidget {
  final AppState s;
  final FinCtx f;
  final List<LinhaPedido> linhas;
  const _Resumo({required this.s, required this.f, required this.linhas});
  @override
  State<_Resumo> createState() => _ResumoState();
}

class _ResumoState extends State<_Resumo> {
  String m = mesAtual();
  @override
  Widget build(BuildContext context) {
    final r = resumoMes(widget.f, m, widget.linhas);
    final aReceber = widget.linhas.where((l) => l.concl && l.temPreco && !l.recebido).fold<double>(0, (a, l) => a + l.receita + l.frete);
    final semPrecoAbertos = widget.linhas.where((l) => !l.temPreco && l.p.ativo).length;
    final hist = [for (var i = 5; i >= 0; i--) resumoMes(widget.f, addMes(m, -i), widget.linhas)];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _SeletorMes(m: m, onChanged: (v) => setState(() => m = v)),
      const SizedBox(height: 10),
      if (r.semPreco > 0) Aviso(tipo: 'warn', child: Text('${r.semPreco} pedido(s) concluídos neste mês estão sem preço de venda e não entram no resultado. Veja em "Pedidos e lucro".')),
      if (semPrecoAbertos > 0) Aviso(child: Text('$semPrecoAbertos pedido(s) em aberto ainda sem preço.')),
      Grade(children: [
        NumCard(titulo: 'Receita', valor: brl(r.receita), nota: '${r.pecas} peças vendidas'),
        NumCard(titulo: 'Custos dos pedidos', valor: brl(r.custoVar), nota: 'materiais, energia, taxas'),
        NumCard(titulo: 'Despesas do mês', valor: brl(r.despesas), nota: 'aluguel, salário, etc.'),
        NumCard(titulo: 'Resultado', valor: brl(r.resultado), ruim: r.resultado < 0, cor: r.resultado >= 0 ? Cores.ok : null, nota: 'antes das parcelas do investimento'),
        NumCard(titulo: 'Parcela do investimento', valor: brl(r.parcelas), nota: 'paga neste mês'),
        NumCard(titulo: 'A receber', valor: brl(aReceber), nota: 'pedidos prontos não recebidos'),
      ]),
      const SizedBox(height: 16),
      Text('Resultado dos últimos 6 meses', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
      const SizedBox(height: 8),
      _Barras(valores: [for (final h in hist) (curtoMes(h.m), h.resultado)]),
      const SizedBox(height: 16),
      Grupo('Despesas de ${nomeMes(m)}', children: [
        if (r.desp.isEmpty) const Text('Nenhuma despesa.'),
        for (final d in r.desp)
          Row(children: [
            Expanded(child: Text('${d.desc} · ${kCatDespesa[d.cat] ?? d.cat}${d.auto ? ' (automático)' : ''}')),
            Text(brl(d.valor), style: const TextStyle(fontWeight: FontWeight.w600)),
          ]),
      ]),
    ]);
  }
}

class _SeletorMes extends StatelessWidget {
  final String m;
  final ValueChanged<String> onChanged;
  const _SeletorMes({required this.m, required this.onChanged});
  @override
  Widget build(BuildContext context) => Row(children: [
        IconButton.outlined(onPressed: () => onChanged(addMes(m, -1)), icon: const Icon(Icons.chevron_left), tooltip: 'Mês anterior'),
        Expanded(child: Text(nomeMes(m), textAlign: TextAlign.center, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800))),
        IconButton.outlined(onPressed: () => onChanged(addMes(m, 1)), icon: const Icon(Icons.chevron_right), tooltip: 'Próximo mês'),
      ]);
}

/// Gráfico de barras simples (positivos em verde, negativos em vermelho).
class _Barras extends StatelessWidget {
  final List<(String, double)> valores;
  final double altura;
  const _Barras({required this.valores}) : altura = 160;
  @override
  Widget build(BuildContext context) {
    final mx = valores.fold<double>(1, (a, v) => max(a, v.$2.abs()));
    final temNeg = valores.any((v) => v.$2 < 0);
    final h = temNeg ? altura / 2 : altura;
    return SizedBox(
      height: altura + 40,
      child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        for (final (rot, v) in valores)
          Expanded(
            child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
              Text(brl0(v), style: const TextStyle(fontSize: 11)),
              SizedBox(
                height: altura,
                child: Column(children: [
                  SizedBox(
                    height: h,
                    child: Align(
                      alignment: Alignment.bottomCenter,
                      child: Container(width: 28, height: v > 0 ? h * v / mx : 0, decoration: BoxDecoration(color: Cores.ok, borderRadius: BorderRadius.circular(4))),
                    ),
                  ),
                  if (temNeg)
                    SizedBox(
                      height: h,
                      child: Align(
                        alignment: Alignment.topCenter,
                        child: Container(width: 28, height: v < 0 ? h * -v / mx : 0, decoration: BoxDecoration(color: Cores.bad, borderRadius: BorderRadius.circular(4))),
                      ),
                    ),
                ]),
              ),
              const SizedBox(height: 4),
              Text(rot, style: const TextStyle(fontSize: 12)),
            ]),
          ),
      ]),
    );
  }
}

// ---------------------------------------------------------------- objetivo
class _Objetivo extends StatelessWidget {
  final AppState s;
  final FinCtx f;
  final List<LinhaPedido> linhas;
  const _Objetivo({required this.s, required this.f, required this.linhas});
  @override
  Widget build(BuildContext context) {
    final o = objetivo(f, linhas);
    final pr = f.pr;
    var acum = 0.0;
    final curva = [for (final m in o.meses) (curtoMes(m.m), acum += m.resultado)];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Investimento de ${brl0(pr.investimento)}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            Text(pr.invForma == 'avista' ? 'Pago à vista' : '${pr.invParcelas} parcelas de ${brl(pr.investimento / pr.invParcelas)} a partir de ${nomeMes(pr.inicio)}'),
            const SizedBox(height: 12),
            LinearProgressIndicator(value: o.pctRec / 100, minHeight: 14, borderRadius: BorderRadius.circular(7), color: Cores.ok),
            const SizedBox(height: 6),
            Text('${pctTxt(o.pctRec)} recuperado · ${brl(o.recuperado)} de ${brl(pr.investimento)} · falta ${brl(o.falta)}'),
            Text('Parcelas pagas até agora: ${brl(o.pago)}', style: const TextStyle(fontSize: 13)),
            const SizedBox(height: 10),
            Text(
              switch (o.retorno) {
                'ja' => 'O investimento já voltou. 🎉',
                null => 'Ainda não dá para prever o retorno: lance pedidos com preço ou defina uma meta de lucro mensal em Parâmetros.',
                final r => 'Previsão de retorno: ${nomeMes(r)} '
                    '(${o.fonte == 'media' ? 'pela média de ${brl(o.media)} de lucro dos últimos meses' : 'pela meta de ${brl(o.base)} por mês'}).',
              },
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
            ),
            if (!o.comecou) Text('A contagem começa em ${nomeMes(pr.inicio)} (mude em Parâmetros).', style: const TextStyle(fontSize: 13)),
          ]),
        ),
      ),
      const SizedBox(height: 12),
      Grade(children: [
        NumCard(titulo: 'Custo fixo por mês', valor: brl(o.cf.total), nota: o.cf.itens.map((x) => x.desc).join(', ')),
        NumCard(
            titulo: 'Cada peça deixa',
            valor: brl(o.cp.valor),
            nota: o.cp.real ? 'média real de ${o.cp.pecas} peças vendidas' : 'estimado pelo preço sugerido (sem vendas ainda)'),
        NumCard(titulo: 'Peças/mês para empatar', valor: o.equilibrio == null ? '—' : '${o.equilibrio}', nota: 'só para pagar o custo fixo'),
        NumCard(
            titulo: 'Peças/mês para a meta',
            valor: o.pecasMes == null ? '—' : '${o.pecasMes}',
            nota: 'para recuperar ${brl0(o.falta)} até ${nomeMes(o.fimMeta)} (${o.restantes} meses, ${brl(o.lucroNec)}/mês)'),
      ]),
      const SizedBox(height: 10),
      Text(
          'Conta: salário do operador (${brl(pr.salarioOperador)}) + despesas fixas = custo fixo. '
          'Cada peça vendida deixa o preço menos materiais, energia e taxas. '
          'Peças para a meta = (custo fixo + lucro necessário) ÷ quanto cada peça deixa.',
          style: const TextStyle(fontSize: 13)),
      if (curva.isNotEmpty) ...[
        const SizedBox(height: 16),
        Text('Lucro acumulado desde ${nomeMes(pr.inicio)}', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        _Barras(valores: curva.length > 12 ? curva.sublist(curva.length - 12) : curva),
      ],
    ]);
  }
}

// ---------------------------------------------------------------- precificação
class _Precificacao extends StatefulWidget {
  final AppState s;
  final FinCtx f;
  const _Precificacao({required this.s, required this.f});
  @override
  State<_Precificacao> createState() => _PrecificacaoState();
}

class _PrecificacaoState extends State<_Precificacao> {
  int pecas = 30;
  List<Aplicacao> apls = [Aplicacao('Frente', 10, 10), Aplicacao('Costas', 25, 30)];
  String peca = 'padrao'; // padrao | cliente | valor
  double? pecaValor;
  bool soPrensa = false;

  @override
  Widget build(BuildContext context) {
    final f = widget.f;
    final pr = f.pr;
    final p = Pedido(
        id: '_sim',
        codigo: 'SIM',
        pecas: pecas,
        aplicacoes: apls,
        criadoEm: 0,
        etapasPuladas: soPrensa ? f.e.etapas.where((e) => e.recursoTipo == 'impressora' || e.id == 'cura' || e.id == 'arte').map((e) => e.id).toList() : null);
    final c = calcular(f, p, pecaCusto: peca == 'cliente' ? 0 : (peca == 'valor' ? (pecaValor ?? 0) : null));
    final (mn, mx) = faixaMercado(pr, pecas);
    final r = c.precoTotal == null ? null : comPreco(c, c.precoTotal!, pr, true);
    Widget lin(String a, double v, [String? nota]) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Row(children: [
            Expanded(child: Text(a + (nota != null ? '  ($nota)' : ''))),
            Text(brl(v), style: const TextStyle(fontWeight: FontWeight.w600)),
          ]),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Grupo('Simular um pedido', children: [
        Linha(children: [
          CampoNum(rotulo: 'Peças', valor: pecas, onChanged: (v) => setState(() => pecas = max(1, (v ?? 1).round()))),
          CampoEscolha<String>(
            rotulo: 'Peça (camiseta, boné…)',
            valor: peca,
            opcoes: {'padrao': 'Nós compramos (${brl(pr.n('custoPecaPadrao'))})', 'cliente': 'Cliente traz a peça', 'valor': 'Outro custo por peça'},
            onChanged: (v) => setState(() => peca = v ?? 'padrao'),
          ),
          if (peca == 'valor') CampoNum(rotulo: 'Custo da peça', sufixo: 'R\$', valor: pecaValor, onChanged: (v) => setState(() => pecaValor = v)),
        ]),
        for (final (i, a) in apls.indexed)
          Row(children: [
            Expanded(flex: 2, child: CampoTexto(key: ValueKey('l$i${apls.length}'), rotulo: 'Local', valor: a.local, onChanged: (v) => a.local = v)),
            const SizedBox(width: 8),
            Expanded(child: CampoNum(key: ValueKey('w$i${apls.length}'), rotulo: 'Largura', sufixo: 'cm', valor: a.larguraCm, onChanged: (v) => setState(() => a.larguraCm = v ?? 0))),
            const SizedBox(width: 8),
            Expanded(child: CampoNum(key: ValueKey('h$i${apls.length}'), rotulo: 'Altura', sufixo: 'cm', valor: a.alturaCm, onChanged: (v) => setState(() => a.alturaCm = v ?? 0))),
            IconButton(onPressed: apls.length > 1 ? () => setState(() => apls.removeAt(i)) : null, icon: const Icon(Icons.delete_outline), tooltip: 'Remover'),
          ]),
        Wrap(spacing: 8, children: [
          ActionChip(label: const Text('+ Estampa'), onPressed: () => setState(() => apls.add(Aplicacao('Manga', 8, 8)))),
          FilterChip(label: const Text('Estampa já impressa (só prensar)'), selected: soPrensa, onSelected: (v) => setState(() => soPrensa = v)),
        ]),
      ]),
      const SizedBox(height: 12),
      Grade(children: [
        NumCard(
          titulo: 'Preço sugerido por peça',
          valor: c.precoUnit == null ? '—' : brl(c.precoUnit),
          cor: Theme.of(context).colorScheme.primary,
          nota: c.precoTotal == null ? 'Impostos + cartão + margem passam de 95%: ajuste em Parâmetros.' : 'Total ${brl(c.precoTotal)} · margem ${pctTxt(pr.n('margemPct'))}',
        ),
        NumCard(titulo: 'Custo por peça', valor: brl(c.pecas == 0 ? 0 : c.base / c.pecas), nota: 'materiais + mão de obra + energia'),
        NumCard(
          titulo: 'Mercado (${pecas >= 50 ? '50+ peças' : 'até 49 peças'})',
          valor: '${brl0(mn)} a ${brl0(mx)}',
          nota: c.precoUnit == null ? null : (c.precoUnit! < mn ? 'Sugerido abaixo do mercado: dá para cobrar mais.' : (c.precoUnit! > mx ? 'Sugerido acima do mercado: revise custos ou margem.' : 'Sugerido dentro do mercado.')),
        ),
        if (r != null) NumCard(titulo: 'Lucro do pedido', valor: brl(r.lucro), nota: 'depois de taxas e mão de obra'),
      ]),
      const SizedBox(height: 12),
      Grupo('De onde vem o custo (pedido inteiro)', children: [
        if (c.usaImp) ...[
          lin('Filme DTF', c.filme, '${nf(c.metros)} m'),
          lin('Tinta', c.tinta, '${nf(c.areaM2)} m² de estampa'),
          lin('Pó', c.po),
        ],
        lin('Peças', c.pecaBase, switch (c.origemPeca) { 'cliente' => 'cliente traz', 'item' => 'do estoque', _ => 'custo padrão' }),
        if (c.outros > 0) lin('Outros materiais', c.outros),
        lin('Energia', c.energia, '${durTxt(c.minImp)} de impressora, ${durTxt(c.minPrensa)} de prensa'),
        lin('Embalagem', c.embalagem),
        lin('Perdas', c.perda, pctTxt(pr.n('perdaPct'))),
        lin('Mão de obra', c.maoObra, '${durTxt(c.minOper)} do operador a ${brl(c.rh)}/h'),
        const Divider(),
        lin('Custo total', c.base),
        if (r != null) ...[
          lin('Impostos e cartão', r.taxas),
          lin('Lucro', r.lucro),
        ],
        Text('Tempo de produção: ${durTxt(c.minTotal)}', style: const TextStyle(fontSize: 13)),
      ]),
    ]);
  }
}

// ---------------------------------------------------------------- pedidos e lucro
class _Pedidos extends StatefulWidget {
  final AppState s;
  final FinCtx f;
  final List<LinhaPedido> linhas;
  const _Pedidos({required this.s, required this.f, required this.linhas});
  @override
  State<_Pedidos> createState() => _PedidosState();
}

class _PedidosState extends State<_Pedidos> {
  String filtro = 'todos';
  @override
  Widget build(BuildContext context) {
    final ls = widget.linhas.where((l) => switch (filtro) {
          'sempreco' => !l.temPreco,
          'receber' => l.concl && l.temPreco && !l.recebido,
          'abertos' => l.p.ativo,
          _ => true,
        }).toList()
      ..sort((a, b) => b.p.criadoEm.compareTo(a.p.criadoEm));
    final comP = ls.where((l) => l.temPreco).toList();
    final lucro = comP.fold<double>(0, (a, l) => a + l.r!.lucro), rec = comP.fold<double>(0, (a, l) => a + l.receita);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Segmentos<String>(
        valor: filtro,
        opcoes: const [('todos', 'Todos'), ('abertos', 'Em aberto'), ('sempreco', 'Sem preço'), ('receber', 'A receber')],
        onChanged: (v) => setState(() => filtro = v),
      ),
      const SizedBox(height: 8),
      Text('${ls.length} pedidos · receita ${brl(rec)} · lucro ${brl(lucro)}${rec > 0 ? ' (${pctTxt(lucro / rec * 100)})' : ''}'),
      const SizedBox(height: 8),
      for (final l in ls)
        Card(
          margin: const EdgeInsets.only(bottom: 8),
          child: ListTile(
            onTap: () => abrirVenda(context, widget.s, l.p.id),
            title: Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
              Text('${l.p.codigo} · ${l.p.cliente}', style: const TextStyle(fontWeight: FontWeight.w700)),
              tagStatusPedido(l.p.status, kStatusPedido[l.p.status] ?? l.p.status),
              if (!l.temPreco) const Tag('sem preço', tipo: 'warn'),
              if (l.temPreco && l.concl) Tag(l.recebido ? 'recebido' : 'a receber', tipo: l.recebido ? 'ok' : 'warn'),
            ]),
            subtitle: Text(l.temPreco
                ? '${l.c.pecas} peças × ${brl(l.v!.precoUnit)} = ${brl(l.receita)} · custo ${brl(l.r!.custoTotal)} · lucro ${brl(l.r!.lucro)} (${pctTxt(l.receita > 0 ? l.r!.lucro / l.receita * 100 : 0)})'
                : '${l.c.pecas} peças · preço sugerido ${l.c.precoUnit == null ? '—' : '${brl(l.c.precoUnit)}/peça'} · custo ${brl(l.c.base)}'),
            trailing: Text(l.temPreco ? brl0(l.r!.lucro) : '', style: TextStyle(fontWeight: FontWeight.w800, color: (l.r?.lucro ?? 0) < 0 ? Cores.bad : Cores.ok)),
          ),
        ),
    ]);
  }
}

/// Preço de venda de um pedido (fica numa tabela que o operador não lê).
Future<void> abrirVenda(BuildContext context, AppState s, String pedidoId) {
  final p = s.ped(pedidoId)!;
  final orig = s.finVendas.where((v) => v.id == pedidoId).firstOrNull;
  final v = orig != null ? FinVenda.fromJson(orig.toJson()) : FinVenda(id: pedidoId);
  final f = finCtx(s);
  final c = calcular(f, p);
  final prod = s.produto(p.produtoId);
  if (orig == null) {
    if (prod != null && prod.precoPara(p.pecas) > 0) {
      v.precoUnit = prod.precoPara(p.pecas);
    } else if (c.precoUnit != null) {
      v.precoUnit = r2(c.precoUnit!);
    }
  }
  return abrirPainel(context, (ctx) => StatefulBuilder(builder: (ctx, set) {
        final receita = max(0.0, v.precoUnit * p.pecas - v.desconto);
        final r = comPreco(c, receita, f.pr, cartaoDe(v));
        final (mn, mx) = faixaMercado(f.pr, p.pecas);
        return Painel(titulo: 'Venda ${p.codigo} · ${p.cliente}', rodape: [
          FilledButton(
            onPressed: () {
              s.put(Col.finVendas, v);
              Navigator.pop(ctx);
            },
            child: const Text('Salvar'),
          ),
          OutlinedButton(
            onPressed: () {
              Navigator.pop(ctx);
              abrirFicha(context, s, p.id);
            },
            child: const Text('Ver pedido'),
          ),
        ], children: [
          Text('${p.pecas} peças · custo ${brl(c.base)} (${brl(c.pecas == 0 ? 0 : c.base / c.pecas)}/peça) · '
              'sugerido ${c.precoUnit == null ? '—' : brl(c.precoUnit)}/peça · mercado ${brl0(mn)}–${brl0(mx)}'),
          if (c.semCusto.isNotEmpty)
            Aviso(tipo: 'warn', child: Text('Sem custo cadastrado: ${c.semCusto.map((i) => i.nome).join(', ')}. Cadastre em "Parâmetros e custos".')),
          Linha(children: [
            CampoNum(rotulo: 'Preço por peça', sufixo: 'R\$', valor: v.precoUnit, onChanged: (x) => set(() => v.precoUnit = x ?? 0)),
            CampoNum(rotulo: 'Desconto no total', sufixo: 'R\$', valor: v.desconto, onChanged: (x) => set(() => v.desconto = x ?? 0)),
            CampoNum(rotulo: 'Frete cobrado', sufixo: 'R\$', valor: v.frete, onChanged: (x) => set(() => v.frete = x ?? 0)),
          ]),
          CampoEscolha<String>(rotulo: 'Forma de pagamento', valor: v.formaPagamento, opcoes: kFormasPgto, onChanged: (x) => set(() => v.formaPagamento = x ?? '')),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: v.recebido,
            title: const Text('Já recebido'),
            onChanged: (x) => set(() {
              v.recebido = x;
              v.recebidoEm = x ? (v.recebidoEm ?? ymd(agoraMs())) : null;
            }),
          ),
          if (v.recebido) CampoData(rotulo: 'Recebido em', valor: v.recebidoEm, onChanged: (x) => set(() => v.recebidoEm = x)),
          CampoTexto(rotulo: 'Observação', valor: v.obs, onChanged: (x) => v.obs = x),
          Grupo('Resultado', children: [
            Text('Receita ${brl(receita)} · taxas ${brl(r.taxas)} · custos ${brl(r.custoTotal)}'),
            Text('Lucro ${brl(r.lucro)}${receita > 0 ? ' (${pctTxt(r.lucro / receita * 100)})' : ''}',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: r.lucro < 0 ? Cores.bad : Cores.ok)),
          ]),
        ]);
      }));
}

// ---------------------------------------------------------------- despesas
class _Despesas extends StatefulWidget {
  final AppState s;
  final FinCtx f;
  const _Despesas({required this.s, required this.f});
  @override
  State<_Despesas> createState() => _DespesasState();
}

class _DespesasState extends State<_Despesas> {
  String m = mesAtual();
  @override
  Widget build(BuildContext context) {
    final oc = despesasDoMes(widget.f, m);
    final tot = oc.fold<double>(0, (a, x) => a + x.valor);
    final todas = [...widget.s.finDespesas]..sort((a, b) => b.data.compareTo(a.data));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Expanded(child: _SeletorMes(m: m, onChanged: (v) => setState(() => m = v))),
        const SizedBox(width: 10),
        FilledButton.icon(onPressed: () => abrirDespesa(context, widget.s, null, mes: m), icon: const Icon(Icons.add), label: const Text('Despesa')),
      ]),
      const SizedBox(height: 10),
      Text('Total de ${nomeMes(m)}: ${brl(tot)}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
      const SizedBox(height: 6),
      Card(
        child: Column(children: [
          if (oc.isEmpty) const ListTile(title: Text('Nenhuma despesa neste mês.')),
          for (final x in oc)
            ListTile(
              title: Text(x.desc),
              subtitle: Text([
                kCatDespesa[x.cat] ?? x.cat,
                if (x.auto) 'automático (desligue em Parâmetros ou lance o salário como despesa)',
                if (x.d?.recorrente ?? false) 'todo mês${x.d!.ate != null ? ' até ${curtoMes(x.d!.ate!)}' : ''}',
                if (x.d != null && x.d!.pago) 'pago',
              ].join(' · ')),
              trailing: Text(brl(x.valor), style: const TextStyle(fontWeight: FontWeight.w700)),
              onTap: x.d == null ? null : () => abrirDespesa(context, widget.s, x.d!.id),
            ),
        ]),
      ),
      const SizedBox(height: 16),
      Text('Todas as despesas lançadas (${todas.length})', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
      const SizedBox(height: 6),
      Card(
        child: Column(children: [
          for (final d in todas)
            ListTile(
              dense: true,
              title: Text(d.descricao.isEmpty ? (kCatDespesa[d.categoria] ?? 'Despesa') : d.descricao),
              subtitle: Text('${dmYmd(d.data)} · ${kCatDespesa[d.categoria] ?? d.categoria}${d.recorrente ? ' · todo mês' : ''}'),
              trailing: Text(brl(d.valor)),
              onTap: () => abrirDespesa(context, widget.s, d.id),
            ),
        ]),
      ),
    ]);
  }
}

Future<void> abrirDespesa(BuildContext context, AppState s, String? id, {String? mes}) {
  final orig = id == null ? null : s.finDespesas.where((d) => d.id == id).firstOrNull;
  final hoje = ymd(agoraMs());
  final d = orig != null
      ? FinDespesa.fromJson(orig.toJson())
      : FinDespesa(id: uid('desp'), data: mes == null || hoje.startsWith(mes) ? hoje : '$mes-05', valor: 0);
  String? erro;
  return abrirPainel(context, (c) => StatefulBuilder(
        builder: (c, set) => Painel(titulo: orig == null ? 'Nova despesa' : 'Despesa', rodape: [
          FilledButton(
            onPressed: () {
              if (d.valor <= 0) return set(() => erro = 'Informe o valor.');
              if (parseYmd(d.data) == null) return set(() => erro = 'Escolha a data.');
              s.put(Col.finDespesas, d);
              Navigator.pop(c);
            },
            child: const Text('Salvar'),
          ),
          if (orig != null)
            OutlinedButton(
              style: OutlinedButton.styleFrom(foregroundColor: Cores.bad),
              onPressed: () async {
                if (await confirmar(c, 'Excluir esta despesa?', sim: 'Excluir')) {
                  s.del(Col.finDespesas, d.id);
                  if (c.mounted) Navigator.pop(c);
                }
              },
              child: const Text('Excluir'),
            ),
        ], children: [
          CampoTexto(rotulo: 'Descrição', valor: d.descricao, dica: 'Ex.: Aluguel do galpão', onChanged: (v) => d.descricao = v),
          Linha(children: [
            CampoNum(rotulo: 'Valor', sufixo: 'R\$', valor: d.valor == 0 ? null : d.valor, onChanged: (v) => d.valor = v ?? 0),
            CampoEscolha<String>(rotulo: 'Categoria', valor: d.categoria, opcoes: kCatDespesa, onChanged: (v) => set(() => d.categoria = v ?? 'outros')),
          ]),
          Linha(children: [
            CampoData(rotulo: d.recorrente ? 'A partir de' : 'Data', valor: d.data, limpar: false, onChanged: (v) => set(() => d.data = v ?? d.data)),
            CampoEscolha<String>(rotulo: 'Forma de pagamento', valor: d.forma, opcoes: kFormasPgto, onChanged: (v) => set(() => d.forma = v ?? '')),
          ]),
          SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: d.recorrente,
              title: const Text('Repete todo mês'),
              subtitle: const Text('Ex.: aluguel, internet, parcela'),
              onChanged: (v) => set(() => d.recorrente = v)),
          if (d.recorrente)
            CampoData(
                rotulo: 'Até (opcional)',
                valor: d.ate == null ? null : '${d.ate}-01',
                onChanged: (v) => set(() => d.ate = v?.substring(0, 7))),
          SwitchListTile(contentPadding: EdgeInsets.zero, value: d.pago, title: const Text('Já pago'), onChanged: (v) => set(() => d.pago = v)),
          if (d.categoria == 'salario') const Text('Com o salário lançado aqui, o salário automático do operador deixa de ser somado nesse mês.', style: TextStyle(fontSize: 13)),
          if (d.categoria == 'parcela')
            const Text('Lançando parcelas aqui, o app passa a usar elas (e não o plano de parcelas dos Parâmetros) para saber quanto do investimento já foi pago.',
                style: TextStyle(fontSize: 13)),
          CampoTexto(rotulo: 'Observação', valor: d.obs, onChanged: (v) => d.obs = v),
          if (erro != null) Text(erro!, style: const TextStyle(color: Cores.bad)),
        ]),
      ));
}

// ---------------------------------------------------------------- parâmetros
const _kGrupos = <(String, List<(String, String, String)>)>[
  ('Investimento e meta', [
    ('investimento', 'Investimento inicial', 'R\$'),
    ('invParcelas', 'Nº de parcelas', 'x'),
    ('metaMeses', 'Recuperar em quantos meses', 'meses'),
    ('metaLucroMensal', 'Meta de lucro por mês (opcional)', 'R\$'),
  ]),
  ('Operador', [
    ('salarioOperador', 'Salário do operador', 'R\$/mês'),
    ('horasMes', 'Horas por mês (0 = calcula pelo turno)', 'h'),
  ]),
  ('Materiais', [
    ('filmeRm', 'Filme DTF', 'R\$/m'),
    ('tintaMlM2', 'Tinta gasta', 'ml/m²'),
    ('tintaRL', 'Preço da tinta', 'R\$/L'),
    ('poGM2', 'Pó gasto', 'g/m²'),
    ('poRKg', 'Preço do pó', 'R\$/kg'),
    ('custoPecaPadrao', 'Custo padrão da peça (camiseta)', 'R\$'),
    ('embalagemPeca', 'Embalagem por peça', 'R\$'),
    ('perdaPct', 'Perdas', '%'),
  ]),
  ('Energia', [
    ('energiaImpH', 'Impressora + cura', 'R\$/h'),
    ('energiaPrensaH', 'Prensa', 'R\$/h'),
  ]),
  ('Preço', [
    ('impostosPct', 'Impostos (Simples/MEI)', '%'),
    ('cartaoPct', 'Taxa do cartão', '%'),
    ('margemPct', 'Margem desejada', '%'),
    ('mercadoMin', 'Mercado: mínimo por peça (até 49)', 'R\$'),
    ('mercadoMax', 'Mercado: máximo por peça (até 49)', 'R\$'),
    ('mercadoMin50', 'Mercado: mínimo por peça (50+)', 'R\$'),
    ('mercadoMax50', 'Mercado: máximo por peça (50+)', 'R\$'),
  ]),
];

class _Parametros extends StatefulWidget {
  final AppState s;
  const _Parametros({required this.s});
  @override
  State<_Parametros> createState() => _ParametrosState();
}

class _ParametrosState extends State<_Parametros> {
  late Map<String, dynamic> v = Map.of(widget.s.finParams.v);
  bool mudou = false;
  int gen = 0;
  void _set(String k, dynamic x) => setState(() {
        v[k] = x;
        mudou = true;
      });

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final itens = s.itensEstoque.where((i) => i.ativo && i.auto != 'filme').toList()..sort((a, b) => semAcento(a.nome).compareTo(semAcento(b.nome)));
    final inicio = toS(v['inicio'], '2027-01');
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (mudou)
        Aviso(
          tipo: 'warn',
          child: Wrap(spacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: [
            const Text('Há alterações não salvas.'),
            FilledButton(
                onPressed: () {
                  s.putFinParams(FinParams(v));
                  setState(() => mudou = false);
                  s.toast('Parâmetros salvos.');
                },
                child: const Text('Salvar parâmetros')),
            TextButton(onPressed: () => setState(() {
                      v = Map.of(s.finParams.v);
                      mudou = false;
                      gen++;
                    }), child: const Text('Desfazer')),
          ]),
        ),
      Grupo('Investimento', children: [
        Linha(children: [
          CampoEscolha<String>(
              rotulo: 'Forma de pagamento', valor: toS(v['invForma']), opcoes: const {'parcelado': 'Parcelado', 'avista': 'À vista'}, onChanged: (x) => _set('invForma', x)),
          CampoData(rotulo: 'Começa em (mês)', valor: '$inicio-01', limpar: false, onChanged: (x) => _set('inicio', (x ?? '$inicio-01').substring(0, 7))),
        ]),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: v['salarioAuto'] == true,
          title: const Text('Somar o salário do operador todo mês automaticamente'),
          onChanged: (x) => _set('salarioAuto', x),
        ),
      ]),
      for (final (titulo, campos) in _kGrupos)
        Grupo(titulo, children: [
          Linha(min: 200, children: [
            for (final (k, rot, suf) in campos) CampoNum(key: ValueKey('fp_$k$gen'), rotulo: rot, sufixo: suf, valor: toD(v[k]), onChanged: (x) => _set(k, x ?? 0)),
          ]),
        ]),
      Grupo('Custo dos itens do estoque', children: [
        const Text('Quanto vocês pagam por unidade de cada item. Entra no custo dos pedidos que usam o item.', style: TextStyle(fontSize: 13)),
        if (itens.isEmpty) const Text('Nenhum item no estoque ainda.'),
        for (final it in itens)
          Row(children: [
            Expanded(child: Text('${it.nome} (${it.unidade})')),
            SizedBox(
              width: 140,
              child: CampoNum(
                key: ValueKey('cu_${it.id}'),
                rotulo: 'R\$ por ${it.unidade}',
                valor: s.finCustos.where((c) => c.id == it.id).firstOrNull?.custoUnit,
                onChanged: (x) {
                  if (x == null) return;
                  s.put(Col.finCustos, FinCusto(id: it.id, custoUnit: x));
                },
              ),
            ),
          ]),
      ]),
    ]);
  }
}
