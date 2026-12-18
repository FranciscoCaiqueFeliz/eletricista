// Navegação: barra lateral no computador, barra inferior + "Mais" no celular.
// O operador vê uma navegação enxuta; abas marcadas soSocios só aparecem para os sócios.
import 'package:material_ui/material_ui.dart';

import '../brand.dart';
import '../main.dart';
import 'pages/buscar_page.dart';
import 'pages/calendario_page.dart';
import 'pages/clientes_page.dart';
import 'pages/datas_page.dart';
import 'pages/estoque_page.dart';
import 'pages/financeiro_page.dart';
import 'pages/hoje_page.dart';
import 'pages/maquinas_page.dart';
import 'pages/pedidos_page.dart';
import 'pages/produtos_page.dart';
import 'pages/programacao_page.dart';
import 'pages/wip_page.dart';
import 'widgets/common.dart';

class Aba {
  final String id, titulo;
  final IconData icone;
  final bool soSocios;
  final Widget Function() tela;
  const Aba(this.id, this.titulo, this.icone, this.tela, {this.soSocios = false});
}

final List<Aba> kAbas = [
  Aba('hoje', 'Hoje', Icons.today, () => const HojePage()),
  Aba('programacao', 'Programação', Icons.view_timeline, () => const ProgramacaoPage()),
  Aba('calendario', 'Calendário', Icons.event, () => const CalendarioPage()),
  Aba('wip', 'WIP', Icons.view_kanban, () => const WipPage()),
  Aba('buscar', 'Buscar', Icons.search, () => const BuscarPage()),
  Aba('pedidos', 'Pedidos', Icons.receipt_long, () => const PedidosPage(), soSocios: true),
  Aba('produtos', 'Produtos', Icons.checkroom, () => const ProdutosPage(), soSocios: true),
  Aba('clientes', 'Clientes', Icons.people, () => const ClientesPage(), soSocios: true),
  Aba('estoque', 'Estoque', Icons.inventory_2, () => const EstoquePage()),
  Aba('datas', 'Datas', Icons.celebration, () => const DatasPage(), soSocios: true),
  Aba('financeiro', 'Financeiro', Icons.payments, () => const FinanceiroPage(), soSocios: true),
  Aba('maquinas', 'Máquinas e tempos', Icons.precision_manufacturing, () => const MaquinasPage(), soSocios: true),
];

/// Permite que qualquer tela troque de aba: `Navegacao.of(context).ir('pedidos')`.
class Navegacao extends InheritedWidget {
  final void Function(String id) ir;
  const Navegacao({super.key, required this.ir, required super.child});
  static Navegacao? of(BuildContext c) => c.dependOnInheritedWidgetOfExactType<Navegacao>();
  @override
  bool updateShouldNotify(Navegacao old) => false;
}

class AppShell extends StatefulWidget {
  const AppShell({super.key});
  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  String? atual;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final abas = kAbas.where((a) => !a.soSocios || s.socio).toList();
    atual ??= s.socio ? 'programacao' : 'hoje';
    if (!abas.any((a) => a.id == atual)) atual = abas.first.id;
    final idx = abas.indexWhere((a) => a.id == atual);
    final larga = telaLarga(context);

    Widget corpo;
    if (!s.pronto) {
      corpo = const Center(child: CircularProgressIndicator());
    } else if (s.maquinas.isEmpty) {
      corpo = Vazio(
        titulo: 'Vamos começar',
        texto: s.socio
            ? 'Ainda não há máquinas cadastradas. Use a configuração padrão (1 Epson SureColor T3170 de bobina 60 cm para DTF, 2 prensas, operador Murilo Couto, '
                'turno 08:00–17:00). Depois dá para ajustar tudo em Máquinas e tempos.'
            : 'Os sócios ainda não configuraram as máquinas. Peça para um deles entrar e fazer a configuração inicial.',
        acao: s.socio ? FilledButton(onPressed: s.seed, child: const Text('Começar com a configuração padrão')) : null,
      );
    } else {
      corpo = KeyedSubtree(key: ValueKey(atual), child: abas[idx].tela());
    }

    final titulo = Row(mainAxisSize: MainAxisSize.min, children: [
      const BrandLogo(size: 30),
      const SizedBox(width: 10),
      Flexible(
        child: Text.rich(
          TextSpan(children: [
            if (Brand.prefixo.isNotEmpty) TextSpan(text: '${Brand.prefixo} '),
            TextSpan(text: Brand.nome, style: const TextStyle(color: Brand.corPrimaria)),
          ]),
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
    ]);
    final menuUsuario = PopupMenuButton<String>(
      tooltip: 'Conta',
      icon: const Icon(Icons.account_circle),
      itemBuilder: (c) => [
        PopupMenuItem(enabled: false, child: Text('${s.usuario?.nome ?? ''}\n${s.socio ? 'Sócio' : 'Operador'}')),
        if (!s.repo.nuvem) const PopupMenuItem(enabled: false, child: Text('Modo demonstração: dados só neste aparelho')),
        const PopupMenuItem(value: 'sair', child: Text('Sair')),
      ],
      onSelected: (v) {
        if (v == 'sair') s.sair();
      },
    );

    final appBar = AppBar(
      title: titulo,
      actions: [
        if (!larga)
          Padding(
            padding: const EdgeInsets.only(right: 4),
            child: Center(child: Text(abas[idx].titulo, style: Theme.of(context).textTheme.labelLarge)),
          ),
        menuUsuario
      ],
      bottom: s.repo.nuvem
          ? null
          : PreferredSize(
              preferredSize: const Size.fromHeight(22),
              child: Container(
                width: double.infinity,
                color: Theme.of(context).colorScheme.surfaceContainerHigh,
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: const Text('Modo demonstração: os dados ficam só neste aparelho', textAlign: TextAlign.center, style: TextStyle(fontSize: 12)),
              ),
            ),
    );

    void ir(String id) => setState(() => atual = id);
    final conteudo = Navegacao(ir: ir, child: corpo);

    if (larga) {
      return Scaffold(
        appBar: appBar,
        body: Row(children: [
          NavigationRail(
            extended: MediaQuery.sizeOf(context).width >= 1200,
            selectedIndex: idx,
            labelType: MediaQuery.sizeOf(context).width >= 1200 ? NavigationRailLabelType.none : NavigationRailLabelType.all,
            onDestinationSelected: (i) => ir(abas[i].id),
            destinations: [for (final a in abas) NavigationRailDestination(icon: Icon(a.icone), label: Text(a.titulo))],
          ),
          const VerticalDivider(width: 1),
          Expanded(child: conteudo),
        ]),
      );
    }

    // celular: 4 principais + Mais
    final principais = s.socio ? ['programacao', 'hoje', 'pedidos', 'wip'] : ['hoje', 'programacao', 'wip', 'estoque'];
    final barra = principais.map((id) => abas.firstWhere((a) => a.id == id)).toList();
    final bi = barra.indexWhere((a) => a.id == atual);
    return Scaffold(
      appBar: appBar,
      body: conteudo,
      bottomNavigationBar: NavigationBar(
        selectedIndex: bi >= 0 ? bi : barra.length,
        onDestinationSelected: (i) {
          if (i < barra.length) {
            ir(barra[i].id);
            return;
          }
          showModalBottomSheet(
            context: context,
            showDragHandle: true,
            builder: (c) => SafeArea(
              child: ListView(shrinkWrap: true, children: [
                for (final a in abas.where((a) => !principais.contains(a.id)))
                  ListTile(
                    leading: Icon(a.icone),
                    title: Text(a.titulo),
                    selected: a.id == atual,
                    onTap: () {
                      Navigator.pop(c);
                      ir(a.id);
                    },
                  ),
              ]),
            ),
          );
        },
        destinations: [
          for (final a in barra) NavigationDestination(icon: Icon(a.icone), label: a.titulo),
          const NavigationDestination(icon: Icon(Icons.menu), label: 'Mais'),
        ],
      ),
    );
  }
}
