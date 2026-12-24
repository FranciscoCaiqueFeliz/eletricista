// Tira de agora: dá para enviar? Se não, por quê? Quantos metros?
// No celular, pedidos e prévia dividem a mesma rolagem; no computador ficam lado a lado.
import 'dart:math' as math;

import 'package:flutter/rendering.dart' show RenderAbstractViewport;
import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../../core/montagem.dart';
import '../../core/util.dart';
import '../../state/app_state.dart';
import '../app_shell.dart' show Navegacao;
import '../pages/pedidos_page.dart' show abrirPedido;
import '../theme.dart';
import '../widgets/common.dart';
import 'comum.dart';
import 'previa.dart';

class TiraDeAgora extends StatefulWidget {
  final AppState s;
  final ValueChanged<Tira> onEnviada;
  const TiraDeAgora({super.key, required this.s, required this.onEnviada});
  @override
  State<TiraDeAgora> createState() => _TiraDeAgoraState();
}

class _TiraDeAgoraState extends State<TiraDeAgora> {
  final _artes = ArtesPrevia(), _rolagem = ScrollController(), _rolagemPrevia = ScrollController(), _ancora = GlobalKey();
  bool _verPrevia = false, _todas = false;
  PropostaTira? _prop;
  late MapaTira _mapa;

  AppState get s => widget.s;
  Tira get t => _mapa.t;

  @override
  void dispose() {
    _artes.dispose();
    _rolagem.dispose();
    _rolagemPrevia.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------- ações
  Future<void> _enviar() async {
    final fracas = [for (final b in t.blocos) if (b.itens.any((i) => i.aviso == AvisoDpi.vermelho)) b.codigo];
    final ok = await confirmar(
        context,
        'Enviar ${metros(t.alturaMm)} ao RIP? São ${plural(t.blocos.length, 'pedido', 'pedidos')} em ${plural(_mapa.pedacos.length, 'arquivo', 'arquivos')}.\n\n'
        '${fracas.isEmpty ? '' : 'Atenção: arte abaixo de 200 DPI em ${fracas.join(', ')}. Vai sair borrada.\n\n'}'
        'Depois de enviar, esta tira não muda mais.',
        sim: 'Enviar',
        nao: 'Voltar',
        perigo: false);
    if (!ok) return;
    final n = await ocupar(s, 'Enviando a tira…', s.enviarTira);
    if (n != null && mounted) widget.onEnviada(n);
  }

  void _verNaPrevia(String pedidoId) {
    setState(() => _verPrevia = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ro = _ancora.currentContext?.findRenderObject();
      if (!mounted || ro is! RenderBox) return;
      final c = telaLarga(context) ? _rolagemPrevia : _rolagem;
      final y = RenderAbstractViewport.of(ro).getOffsetToReveal(ro, 0).offset + ro.size.height + alturaPrevia(ro.size.width, t, _mapa.inicioDe(pedidoId));
      final alvo = math.min(math.max(0.0, y - 10), c.position.maxScrollExtent);
      if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) return c.jumpTo(alvo);
      c.animateTo(alvo, duration: const Duration(milliseconds: 350), curve: Tema.curva);
    });
  }

  // ---------------------------------------------------------------- tela
  @override
  Widget build(BuildContext context) {
    final p = s.propostaTira();
    if (!identical(p, _prop)) {
      _prop = p;
      _mapa = MapaTira(p.temMudanca ? p.nova : p.nova.com(versao: p.atual.versao)); // a versão só sobe ao Aplicar
    }
    if (t.blocos.isEmpty && !p.temMudanca && t.adiados.isEmpty) {
      return const Vazio(titulo: 'Nada para montar', texto: 'Pedido aprovado que ainda não foi impresso aparece aqui sozinho.');
    }
    final larga = telaLarga(context), vazia = t.blocos.isEmpty;
    final topo = <Widget>[
      _Situacao(t: t, prop: p, arquivos: _mapa.pedacos.length),
      if (p.temMudanca) _Diferenca(p: p, todas: _todas, onTodas: () => setState(() => _todas = true)),
    ];
    final pedidos = <Widget>[
      SliverList.builder(
        itemCount: t.blocos.length,
        itemBuilder: (c, i) => _CartaoBloco(
          key: ValueKey(t.blocos[i].pedidoId),
          s: s,
          b: t.blocos[i],
          t: t,
          // sobra só entra no que já foi aplicado
          aplicado: p.atual.blocos.any((x) => x.pedidoId == t.blocos[i].pedidoId && x.assinatura == t.blocos[i].assinatura),
          onAnexar: (k) => anexarPng(s, t.blocos[i].pedidoId, k),
          onVer: () => _verNaPrevia(t.blocos[i].pedidoId),
        ),
      ),
      SliverToBoxAdapter(child: _Adiados(s: s, ids: t.adiados)),
      if (s.socio && !vazia && !s.config.montagem.estoque.any((e) => e.pronta))
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.only(top: 14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Para aproveitar as sobras do filme, cadastre as peças de estoque nos ajustes.', style: TextStyle(color: Tema.textoFraco, height: 1.35)),
              TextButton(style: TextButton.styleFrom(minimumSize: const Size(48, 48), padding: EdgeInsets.zero), onPressed: () => Navegacao.of(context)?.ir('maquinas'), child: const Text('Abrir ajustes')),
            ]),
          ),
        ),
    ];
    final previa = <Widget>[
      SliverToBoxAdapter(key: const ValueKey('ancora'), child: KeyedSubtree(key: _ancora, child: LegendaPrevia(t))),
      PreviaTira(s: s, mapa: _mapa, artes: _artes),
    ];
    Widget rolar(ScrollController c, List<Widget> slivers, {EdgeInsets borda = const EdgeInsets.fromLTRB(14, 4, 14, 32)}) => CustomScrollView(
          controller: c,
          slivers: [SliverPadding(padding: borda, sliver: SliverMainAxisGroup(slivers: slivers))],
        );

    final Widget corpo;
    if (larga) {
      corpo = Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Expanded(flex: 5, child: rolar(_rolagem, [SliverToBoxAdapter(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: topo)), ...pedidos])),
        const VerticalDivider(width: 1, color: Tema.linha),
        Expanded(flex: 4, child: vazia ? const SizedBox() : rolar(_rolagemPrevia, previa, borda: const EdgeInsets.fromLTRB(16, 8, 8, 32))),
      ]);
    } else {
      corpo = rolar(_rolagem, [
        SliverToBoxAdapter(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            ...topo,
            if (!vazia) ...[
              const SizedBox(height: 12),
              SegmentedButton<bool>(
                showSelectedIcon: false,
                expandedInsets: EdgeInsets.zero,
                style: const ButtonStyle(visualDensity: VisualDensity.standard, minimumSize: WidgetStatePropertyAll(Size(48, 48))),
                segments: [
                  ButtonSegment(value: false, label: Text('Pedidos (${t.blocos.length})')),
                  const ButtonSegment(value: true, label: Text('Prévia do filme')),
                ],
                selected: {_verPrevia},
                onSelectionChanged: (v) => setState(() => _verPrevia = v.first),
              ),
              const SizedBox(height: 10),
            ],
          ]),
        ),
        if (_verPrevia && !vazia) ...previa else ...pedidos,
      ]);
    }
    return Column(children: [
      Expanded(child: corpo),
      if (!vazia || p.temMudanca)
        _BarraAcao(
          t: t,
          prop: p,
          onAplicar: () {
            setState(() => _todas = false);
            s.aplicarProposta();
          },
          onEnviar: _enviar,
        ),
    ]);
  }
}

/// (cor, título) do estado da tira.
(Color, String) _estado(Tira t, PropostaTira p) => t.travas.isNotEmpty
    ? (Tema.ruim, 'Não dá para enviar')
    : p.temMudanca
        ? (Tema.aviso, 'Falta aplicar')
        : (Tema.ok, 'Pronta para enviar');

/// A resposta em um olhar: situação, metros e o que trava.
class _Situacao extends StatelessWidget {
  final Tira t;
  final PropostaTira prop;
  final int arquivos;
  const _Situacao({required this.t, required this.prop, required this.arquivos});
  @override
  Widget build(BuildContext context) {
    final travas = t.travas;
    if (t.blocos.isEmpty) return Aviso.texto(prop.temMudanca ? 'Todos os pedidos saíram da tira.' : 'Todos os pedidos ficaram para a próxima tira.');
    final (cor, titulo) = _estado(t, prop);
    Widget num(String v, String r) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          FittedBox(fit: BoxFit.scaleDown, child: Text(v, style: Tema.numero(22))),
          const SizedBox(height: 3),
          FittedBox(fit: BoxFit.scaleDown, child: Text(r, style: Tema.rotulo(13))),
        ]);
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 6),
      clipBehavior: Clip.antiAlias,
      child: Container(
        decoration: BoxDecoration(border: Border(top: BorderSide(color: cor, width: 4))),
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Semantics(liveRegion: true, child: Text(titulo.toUpperCase(), style: Tema.titulo(26, cor: cor))),
          if (travas.isNotEmpty) ...[
            const SizedBox(height: 6),
            for (final x in travas.take(4)) Text(x, style: const TextStyle(fontWeight: FontWeight.w600, height: 1.4)),
            if (travas.length > 4) Text('E mais ${travas.length - 4}. Veja nos pedidos abaixo.', style: const TextStyle(color: Tema.textoFraco, height: 1.4)),
          ],
          const SizedBox(height: 12),
          FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text('${metros(t.alturaMm)} DE FILME', style: Tema.numero(40))),
          const SizedBox(height: 14),
          Linha(min: 66, children: [
            num(pctTxt(t.aproveitamentoPct.roundToDouble()), 'APROVEITADO'),
            num('${t.blocos.length}', t.blocos.length == 1 ? 'PEDIDO' : 'PEDIDOS'),
            num('${t.pecas}', t.pecas == 1 ? 'ESTAMPA' : 'ESTAMPAS'),
            num('$arquivos', arquivos == 1 ? 'ARQUIVO' : 'ARQUIVOS'),
          ]),
        ]),
      ),
    );
  }
}

class _Diferenca extends StatelessWidget {
  final PropostaTira p;
  final bool todas;
  final VoidCallback onTodas;
  const _Diferenca({required this.p, required this.todas, required this.onTodas});
  @override
  Widget build(BuildContext context) {
    const nomes = {TipoMudanca.entrou: 'Entrou', TipoMudanca.mudou: 'Mudou', TipoMudanca.saiu: 'Saiu', TipoMudanca.mudouDeLugar: 'Mudou de lugar'};
    final antes = p.atual.blocos.isEmpty ? 0 : p.atual.alturaMm, depois = p.nova.blocos.isEmpty ? 0 : p.nova.alturaMm;
    final mostra = todas || p.mudancas.length <= 6 ? p.mudancas : p.mudancas.take(5).toList();
    return Aviso(
      tipo: 'warn',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('O que muda ao aplicar', style: Tema.rotulo(17, cor: Tema.texto)),
        const SizedBox(height: 6),
        if (p.ajustesMudaram) const Padding(padding: EdgeInsets.only(bottom: 4), child: Text('Os ajustes da montagem mudaram.')),
        for (final m in mostra)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(child: Text.rich(TextSpan(children: [TextSpan(text: m.codigo, style: const TextStyle(fontWeight: FontWeight.w700)), TextSpan(text: '  ${nomes[m.tipo]!.toLowerCase()}')]))),
              const SizedBox(width: 8),
              Text(switch (m.tipo) {
                TipoMudanca.entrou => '+ ${metros(m.depoisMm)}',
                TipoMudanca.saiu => '− ${metros(m.antesMm)}',
                TipoMudanca.mudou => 'de ${metros(m.antesMm)} para ${metros(m.depoisMm)}',
                TipoMudanca.mudouDeLugar => metros(m.depoisMm),
              }),
            ]),
          ),
        if (mostra.length < p.mudancas.length)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              style: TextButton.styleFrom(minimumSize: const Size(48, 48), padding: EdgeInsets.zero),
              onPressed: onTodas,
              child: Text('Mostrar mais ${p.mudancas.length - mostra.length}'),
            ),
          ),
        const SizedBox(height: 6),
        Text('Filme: de ${metros(antes)} para ${metros(depois)}', style: const TextStyle(fontWeight: FontWeight.w700)),
      ]),
    );
  }
}

/// Uma ação por vez, sempre no mesmo lugar da tela.
class _BarraAcao extends StatelessWidget {
  final Tira t;
  final PropostaTira prop;
  final VoidCallback onAplicar, onEnviar;
  const _BarraAcao({required this.t, required this.prop, required this.onAplicar, required this.onEnviar});
  @override
  Widget build(BuildContext context) {
    final (cor, titulo) = t.blocos.isEmpty ? (Tema.aviso, 'Falta aplicar') : _estado(t, prop);
    return Container(
      decoration: const BoxDecoration(color: Tema.superficie, border: Border(top: BorderSide(color: Tema.linhaForte))),
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
      child: Row(children: [
        Expanded(
          child: ExcludeSemantics(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              FittedBox(fit: BoxFit.scaleDown, child: Text(t.blocos.isEmpty ? 'Tira vazia' : metros(t.alturaMm), style: Tema.numero(24))),
              const SizedBox(height: 3),
              FittedBox(fit: BoxFit.scaleDown, child: Text(titulo.toUpperCase(), style: Tema.rotulo(14, cor: cor))),
            ]),
          ),
        ),
        const SizedBox(width: 12),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size(150, 54)),
          onPressed: prop.temMudanca ? onAplicar : t.travas.isEmpty ? onEnviar : null,
          child: Text(prop.temMudanca ? 'Aplicar' : 'Enviar ao RIP'),
        ),
      ]),
    );
  }
}

/// Um pedido na tira.
class _CartaoBloco extends StatelessWidget {
  final AppState s;
  final Bloco b;
  final Tira t;
  final bool aplicado;
  final ValueChanged<int> onAnexar;
  final VoidCallback onVer;
  const _CartaoBloco({super.key, required this.s, required this.b, required this.t, required this.aplicado, required this.onAnexar, required this.onVer});

  /// Aplicações do pedido que a montagem não achou a arte: (posição no pedido, nome).
  List<(int, String)> _semArte(Pedido? p) => [
        if (p != null && b.semArte)
          for (final (i, a) in p.aplicacoes.indexed)
            if (itensDoPedido(p.copy()..aplicacoes = [a], s.mockup(p.id), s.config).any((x) => x.semArte)) (i, a.local.isEmpty ? 'Estampa ${i + 1}' : a.local),
      ];

  @override
  Widget build(BuildContext context) {
    final vencido = b.vencido(agoraMs()), p = s.ped(b.pedidoId), faltam = _semArte(p);
    final sobras = sobrasDe(b), cabem = s.socio && sobras.isEmpty ? sobrasDe(comEstoque(b, s.config.montagem.estoque, t.params)) : '';
    const fraco = TextStyle(fontSize: 14.5, color: Tema.textoFraco, height: 1.35);
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      clipBehavior: Clip.antiAlias,
      color: b.semArte ? Tema.superficie3 : null,
      child: Container(
        decoration: BoxDecoration(border: Border(left: BorderSide(color: vencido ? Tema.ruim : Tema.linhaForte, width: vencido ? 6 : 3))),
        padding: const EdgeInsets.fromLTRB(10, 12, 14, 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            PrazoGrande(prazo: b.prazo, tamanho: 30),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Wrap(spacing: 8, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  Text(b.codigo, style: Tema.titulo(22, cor: Tema.destaque)),
                  if (vencido) const Tag('vencido', tipo: 'bad'),
                  if (b.semArte) const Tag('sem arte'),
                ]),
                const SizedBox(height: 4),
                Text(b.cliente, style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w600)),
                const SizedBox(height: 2),
                Text('${metros(b.alturaMm)} · ${plural(b.pecas, 'estampa', 'estampas')}', style: const TextStyle(fontWeight: FontWeight.w600)),
                if (s.faltamNoFilme(b.pedidoId) > 0) const Text('Só o que falta: o resto deste pedido já foi para o RIP.', style: TextStyle(color: Tema.ciano, height: 1.35)),
              ]),
            ),
          ]),
          const SizedBox(height: 8),
          for (final i in b.itens.where((i) => i.qtd > 0)) ...[
            Text('${i.qtd} × ${i.nome} · ${cm(i.larguraMm)} × ${cm(i.alturaMm)} cm', style: fraco),
            if (i.aviso != AvisoDpi.ok)
              Padding(
                padding: const EdgeInsets.only(top: 2, bottom: 4),
                child: Text('${i.dpi.round()} DPI: ${i.aviso == AvisoDpi.vermelho ? 'vai sair borrado' : 'perde um pouco de definição'}',
                    style: Tema.rotulo(15, cor: corAviso(i.aviso))),
              ),
          ],
          for (final x in b.problemas) Text(x, style: const TextStyle(color: Tema.ruim, fontWeight: FontWeight.w600, height: 1.35)),
          if (sobras.isNotEmpty) Text('Na sobra: $sobras (estoque)', style: const TextStyle(color: Tema.ciano, height: 1.5)),
          if (faltam.isNotEmpty && !s.socio) const Text('Peça a um sócio para anexar o PNG, ou deixe para a próxima.', style: TextStyle(height: 1.4)),
          const SizedBox(height: 6),
          if (s.socio)
            for (final (i, nome) in faltam)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: FilledButton.icon(onPressed: () => onAnexar(i), icon: const Icon(Icons.upload), label: Text('Anexar PNG: $nome', overflow: TextOverflow.ellipsis)),
              ),
          if (s.socio && p != null)
            for (final (i, nome) in estampasComArte(p, b))
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: OutlinedButton.icon(onPressed: () => onAnexar(i), icon: const Icon(Icons.upload), label: Text('Trocar PNG: $nome', overflow: TextOverflow.ellipsis)),
              ),
          if (s.socio && sobras.isNotEmpty)
            Padding(padding: const EdgeInsets.only(bottom: 8), child: OutlinedButton(onPressed: () => s.usarSobras(b.pedidoId, false), child: const Text('Tirar peças de estoque'))),
          if (cabem.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text(aplicado ? 'Cabem na sobra, sem gastar mais filme: $cabem.' : 'Cabem na sobra: $cabem. Aplique as mudanças antes.', style: fraco),
                const SizedBox(height: 6),
                OutlinedButton(onPressed: aplicado ? () => s.usarSobras(b.pedidoId, true) : null, child: const Text('Usar sobras com estoque')),
              ]),
            ),
          Wrap(spacing: 20, children: [
            TextButton(style: _texto, onPressed: () => s.adiarPedido(b.pedidoId, true), child: const Text('Deixar para a próxima')),
            TextButton(style: _texto, onPressed: onVer, child: const Text('Ver na prévia')),
            if (s.socio && b.problemas.isNotEmpty && s.ped(b.pedidoId) != null)
              TextButton(style: _texto, onPressed: () => abrirPedido(context, s, b.pedidoId), child: const Text('Abrir pedido')),
          ]),
        ]),
      ),
    );
  }

  static final _texto = TextButton.styleFrom(minimumSize: const Size(48, 48), padding: EdgeInsets.zero);
}

class _Adiados extends StatelessWidget {
  final AppState s;
  final List<String> ids;
  const _Adiados({required this.s, required this.ids});
  @override
  Widget build(BuildContext context) {
    if (ids.isEmpty) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const Secao('Para a próxima'),
      for (final p in ids.map(s.ped).nonNulls)
        Card(
          margin: const EdgeInsets.only(bottom: 8),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 6, 8, 6),
            child: Row(children: [
              Expanded(child: Text('${p.codigo} · ${p.cliente}${p.prazo == null ? '' : ' · ${dmYmd(p.prazo)}'}')),
              const SizedBox(width: 8),
              OutlinedButton(onPressed: () => s.adiarPedido(p.id, false), child: const Text('Pôr na tira')),
            ]),
          ),
        ),
    ]);
  }
}
