// Tiras enviadas: baixar os arquivos, refazer o que falhou, marcar impressa e separar por pedido.
import 'dart:async';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/montagem.dart';
import '../../core/util.dart';
import '../../state/app_state.dart';
import '../mockup/controles.dart' show BotaoPasso;
import '../theme.dart';
import '../widgets/common.dart';
import 'comum.dart';

final _baixados = <String>{}; // nomes já baixados desde que o app abriu
(String, Uint8List)? _ultimo; // o último arquivo gerado: baixar e compartilhar sem esperar de novo

class TirasEnviadas extends StatefulWidget {
  final AppState s;
  final String? abrir; // tira que acabou de ser enviada
  const TirasEnviadas({super.key, required this.s, this.abrir});
  @override
  State<TirasEnviadas> createState() => _TirasEnviadasState();
}

class _TirasEnviadasState extends State<TirasEnviadas> {
  final _rolagem = ScrollController();
  Set<String>? _abertas;
  AppState get s => widget.s;

  @override
  void dispose() {
    _rolagem.dispose();
    super.dispose();
  }

  Future<void> _falhou(Tira t, Pedaco p) async {
    final r = refazerDesde(t, p.nome), velhos = [for (final b in r.blocos) if (s.logosTrocados(r, b.pedidoId).isNotEmpty) b.codigo];
    final ok = await confirmar(
        context,
        'Refazer a partir de ${p.nome}?\n\nVão ser impressos de novo ${metros(r.alturaMm)}: ${r.blocos.map((b) => b.codigo).join(', ')}. '
        'Sai uma tira nova, com arquivos novos. Esta não muda.'
        '${velhos.isEmpty ? '' : '\n\nAtenção: ${velhos.join(', ')} trocou de logo. Aqui sai de novo o logo antigo; o novo vai em “Tira de agora”.'}',
        sim: 'Refazer ${metros(r.alturaMm)}',
        nao: 'Voltar');
    if (!ok) return;
    final nova = await ocupar(s, 'Montando a reimpressão…', () => s.falhouAqui(t.id, p.nome));
    if (nova == null || !mounted) return;
    setState(() => _abertas = {nova.id});
    if (_rolagem.hasClients) _rolagem.jumpTo(0);
  }

  @override
  Widget build(BuildContext context) {
    final l = s.tiras.where((t) => t.enviada).toList()..sort((a, b) => (b.enviadaEm ?? 0).compareTo(a.enviadaEm ?? 0));
    if (l.isEmpty) return const Vazio(titulo: 'Nenhuma tira enviada', texto: 'Depois do “Enviar ao RIP”, os arquivos aparecem aqui.');
    final abertas = _abertas ??= {widget.abrir ?? (l.where((t) => !_pronta(s, t)).firstOrNull ?? l.first).id};
    return ListView.builder(
      controller: _rolagem,
      padding: const EdgeInsets.fromLTRB(14, 4, 14, 80),
      itemCount: l.length,
      itemBuilder: (c, i) => Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 860),
          child: _CartaoTira(
            key: ValueKey(l[i].id),
            s: s,
            t: l[i],
            refeitas: l.where((x) => x.origemId == l[i].id).toList(),
            aberta: abertas.contains(l[i].id),
            onAbrir: () => setState(() => abertas.contains(l[i].id) ? abertas.remove(l[i].id) : abertas.add(l[i].id)),
            onFalhou: (p) => _falhou(l[i], p),
          ),
        ),
      ),
    );
  }
}

/// Nada mais a fazer nela.
bool _pronta(AppState s, Tira t) => t.impressa && (t.reimpressao || t.blocos.every((b) => _separado(s, t, b)));

bool _separado(AppState s, Tira t, Bloco b) {
  final n = s.contagemDe(t, b.pedidoId);
  return n.separadas >= n.total;
}

class _CartaoTira extends StatefulWidget {
  final AppState s;
  final Tira t;
  final List<Tira> refeitas;
  final bool aberta;
  final VoidCallback onAbrir;
  final ValueChanged<Pedaco> onFalhou;
  const _CartaoTira({super.key, required this.s, required this.t, required this.refeitas, required this.aberta, required this.onAbrir, required this.onFalhou});
  @override
  State<_CartaoTira> createState() => _CartaoTiraState();
}

class _CartaoTiraState extends State<_CartaoTira> {
  bool _verArquivos = false;
  AppState get s => widget.s;
  Tira get t => widget.t;

  // ---------------------------------------------------------------- ações
  Future<Uint8List?> _gerar(Pedaco p) async {
    if (_ultimo?.$1 == '${t.id}/${p.nome}') return _ultimo!.$2;
    final b = await s.gerarArquivo(t.id, p.nome);
    if (b != null) _ultimo = ('${t.id}/${p.nome}', b);
    return b;
  }

  Future<void> _baixar(Pedaco p) async {
    await ocupar(s, 'Gerando ${p.nome}…', () async {
      final b = await _gerar(p);
      if (b == null) return;
      final onde = await FilePicker.saveFile(fileName: '${p.nome}.png', bytes: b, mimeType: 'image/png');
      if (onde != null) _baixados.add(p.nome);
    });
    if (mounted) setState(() {});
  }

  /// Gera e só então pergunta: o navegador só abre o compartilhar logo depois de um toque.
  Future<void> _compartilhar(Pedaco p) async {
    final b = await ocupar(s, 'Gerando ${p.nome}…', () => _gerar(p));
    if (b == null || !mounted) return;
    if (!await confirmar(context, '${p.nome} está pronto.', sim: 'Compartilhar', nao: 'Fechar', perigo: false)) return;
    try {
      await SharePlus.instance.share(ShareParams(
        files: [XFile.fromData(b, name: '${p.nome}.png', mimeType: 'image/png')],
        fileNameOverrides: ['${p.nome}.png'],
        downloadFallbackEnabled: false,
        mailToFallbackEnabled: false,
      ));
    } catch (_) {
      s.toast('Este aparelho não compartilha o arquivo direto. Use Baixar.');
    }
  }

  Future<void> _marcarImpressa() async {
    double? m = t.previstoMm / 1000;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          scrollable: true,
          title: const Text('Quantos metros saíram?'),
          content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('Previsto: ${metros(t.previstoMm)}. Mude só se gastou mais ou menos filme.'),
            const SizedBox(height: 14),
            CampoNum(rotulo: 'Metros impressos', sufixo: 'm', valor: m, onChanged: (v) => set(() => m = v)),
          ]),
          actions: [
            TextButton(style: TextButton.styleFrom(minimumSize: const Size(48, 48)), onPressed: () => Navigator.pop(c, false), child: const Text('Voltar')),
            FilledButton(onPressed: (m ?? 0) > 0 ? () => Navigator.pop(c, true) : null, child: const Text('Marcar impressa')),
          ],
        ),
      ),
    );
    if (ok == true) await ocupar(s, 'Salvando…', () => s.marcarImpressa(t.id, metrosReais: m));
  }

  // ---------------------------------------------------------------- tela
  @override
  Widget build(BuildContext context) {
    final sep = t.blocos.where((b) => _separado(s, t, b)).length;
    const fraco = TextStyle(fontSize: 14.5, color: Tema.textoFraco, height: 1.35);
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      clipBehavior: Clip.antiAlias,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Semantics(
          button: true,
          expanded: widget.aberta,
          child: InkWell(
            onTap: widget.onAbrir,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Wrap(spacing: 8, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
                      Text('TIRA ${t.codigo}', style: Tema.titulo(21, cor: Tema.destaque)),
                      Tag(t.impressa ? 'impressa' : 'para imprimir', tipo: t.impressa ? 'ok' : 'warn'),
                      if (t.reimpressao) const Tag('reimpressão') else if (sep > 0) Tag('separados $sep de ${t.blocos.length}', tipo: sep == t.blocos.length ? 'ok' : ''),
                    ]),
                    const SizedBox(height: 5),
                    Text('${metros(t.realMm ?? t.previstoMm)} · ${plural(t.blocos.length, 'pedido', 'pedidos')} · ${plural(t.pecas, 'estampa', 'estampas')} · ${dmhm(t.enviadaEm)}', style: fraco),
                    if (t.origemPedaco != null) Text('Refeita a partir de ${t.origemPedaco}', style: fraco),
                    for (final r in widget.refeitas) Text('Falhou em ${r.origemPedaco}: refeita na tira ${r.codigo}', style: fraco),
                  ]),
                ),
                Icon(widget.aberta ? Icons.expand_less : Icons.expand_more, color: Tema.textoFraco),
              ]),
            ),
          ),
        ),
        if (widget.aberta)
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (!t.impressa) ...[
                ..._arquivos(),
                const SizedBox(height: 14),
                FilledButton.icon(onPressed: _marcarImpressa, icon: const Icon(Icons.print), label: const Text('Marcar impressa')),
              ],
              if (!t.reimpressao) ..._separacao(),
              if (t.impressa) ...[
                const SizedBox(height: 8),
                OutlinedButton(onPressed: () => setState(() => _verArquivos = !_verArquivos), child: Text(_verArquivos ? 'Esconder arquivos' : 'Mostrar arquivos (${t.pedacos.length})')),
                if (_verArquivos) ..._arquivos(),
              ],
            ]),
          ),
      ]),
    );
  }

  List<Widget> _arquivos() {
    final ys = t.iniciosMm;
    return [
      const Secao('Arquivos'),
      const Text('Se a impressão falhar, toque em Falhou aqui no arquivo com o nome que está no RIP.', style: TextStyle(color: Tema.textoFraco, height: 1.35)),
      for (final p in t.pedacos)
        Container(
          margin: const EdgeInsets.only(top: 10),
          padding: const EdgeInsets.only(top: 10),
          decoration: const BoxDecoration(border: Border(top: BorderSide(color: Tema.linha))),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Expanded(child: SelectableText(p.nome, style: Tema.rotulo(18, cor: Tema.texto))),
              if (_baixados.contains(p.nome)) const Tag('baixado', tipo: 'ok'),
            ]),
            const SizedBox(height: 2),
            Text(
                '${metros(p.ateMm - p.deMm)} · ${[for (final (k, b) in t.blocos.indexed) if (ys[k] < p.ateMm && ys[k] + b.alturaMm > p.deMm) b.codigo].join(', ')}',
                style: const TextStyle(fontSize: 14.5, color: Tema.textoFraco)),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(child: OutlinedButton(style: _apertado, onPressed: () => _baixar(p), child: const Text('Baixar'))),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton(
                  style: _apertado.copyWith(foregroundColor: const WidgetStatePropertyAll(Tema.ruim)),
                  onPressed: () => widget.onFalhou(p),
                  child: const Text('Falhou aqui'),
                ),
              ),
              const SizedBox(width: 4),
              IconButton(
                  style: IconButton.styleFrom(minimumSize: const Size(48, 48)), tooltip: 'Compartilhar', onPressed: () => _compartilhar(p), icon: const Icon(Icons.share)),
            ]),
          ]),
        ),
    ];
  }

  static final _apertado = OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 8), minimumSize: const Size(48, 48));

  List<Widget> _separacao() => [
        const Secao('Separar'),
        Text(t.impressa ? 'Com todas as estampas separadas, o pedido segue para a próxima etapa.' : 'O pedido segue quando a tira estiver impressa e todas as estampas separadas.',
            style: const TextStyle(color: Tema.textoFraco, height: 1.35)),
        for (final b in t.blocos) _Separador(key: ValueKey(b.pedidoId), s: s, t: t, b: b),
      ];
}

/// Contador grande de um pedido. Os toques valem na hora; grava quando a mão para.
class _Separador extends StatefulWidget {
  final AppState s;
  final Tira t;
  final Bloco b;
  const _Separador({super.key, required this.s, required this.t, required this.b});
  @override
  State<_Separador> createState() => _SeparadorState();
}

class _SeparadorState extends State<_Separador> {
  int? _local; // ainda não gravado
  bool _gravando = false;
  Timer? _espera;

  ({int total, int separadas, int velhas}) get _conta => widget.s.contagemDe(widget.t, widget.b.pedidoId);
  int get total => _conta.total;
  int get n => _local ?? _conta.separadas;

  void _por(int v) {
    if (v < 0 || v > total || v == n) return;
    setState(() => _local = v);
    _espera?.cancel();
    _espera = Timer(const Duration(milliseconds: 600), _gravar);
  }

  Future<void> _gravar() async {
    if (_gravando) return;
    _gravando = true;
    final s = widget.s, t = widget.t.id, p = widget.b.pedidoId;
    while (_local != null) {
      final v = _local!;
      var ok = false;
      try {
        ok = await s.separar(t, p, v);
      } catch (_) {
        s.toast('A contagem não foi salva. Tente de novo.');
      }
      if (!ok || _local == v) _local = null; // não gravou: volta ao que está salvo
    }
    _gravando = false;
    if (mounted) setState(() {});
  }

  Future<void> _trocar(int i, String nome) async {
    // a contagem que ainda não foi gravada é das estampas antigas: vai antes
    _espera?.cancel();
    await _gravar();
    if (!mounted) return;
    final b = widget.b;
    final ok = await confirmar(
        context, 'Trocar o PNG de $nome no ${b.codigo}?\n\nEsta tira já foi para o RIP e não muda. As estampas de $nome que saíram com a arte antiga não valem mais: elas entram de novo na próxima tira, com a arte nova.',
        sim: 'Escolher PNG', nao: 'Voltar', perigo: false);
    if (ok) await anexarPng(widget.s, b.pedidoId, i);
  }

  Future<void> _defeito() async {
    // a contagem que ainda não foi gravada vai antes, para não brigar com o defeito
    _espera?.cancel();
    await _gravar();
    if (!mounted) return;
    final b = widget.b, ns = [for (var i = 0; i < b.itens.length; i++) widget.t.defeitosDe(b.pedidoId, i)], antes = [...ns], trocados = widget.s.logosTrocados(widget.t, b.pedidoId);
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          scrollable: true,
          title: const Text('Quantas saíram com defeito?'),
          content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('${b.codigo}: as estampas marcadas entram de novo na próxima tira.'),
            for (final (i, it) in b.itens.indexed)
              if (it.qtd > 0) ...[
                const SizedBox(height: 14),
                Text('${it.nome} · ${cm(it.larguraMm)} × ${cm(it.alturaMm)} cm', style: const TextStyle(fontWeight: FontWeight.w600)),
                const SizedBox(height: 6),
                if (trocados.contains(i)) const Text('Logo trocado depois do envio: todas saem de novo.', style: TextStyle(height: 1.35)) else Row(children: [
                  BotaoPasso(icone: Icons.remove, rotulo: 'Menos um defeito em ${it.nome}', onPasso: ns[i] > 0 ? () => set(() => ns[i]--) : null),
                  Expanded(child: Text('${ns[i]} de ${it.qtd}', textAlign: TextAlign.center, style: Tema.numero(24))),
                  BotaoPasso(icone: Icons.add, rotulo: 'Mais um defeito em ${it.nome}', onPasso: ns[i] < it.qtd ? () => set(() => ns[i]++) : null),
                ]),
              ],
          ]),
          actions: [
            TextButton(style: TextButton.styleFrom(minimumSize: const Size(48, 48)), onPressed: () => Navigator.pop(c, false), child: const Text('Voltar')),
            FilledButton(onPressed: ns.toString() == antes.toString() ? null : () => Navigator.pop(c, true), child: const Text('Salvar defeitos')),
          ],
        ),
      ),
    );
    if (ok == true) await ocupar(widget.s, 'Salvando…', () => widget.s.marcarDefeitos(widget.t.id, b.pedidoId, ns));
  }

  @override
  void dispose() {
    // saiu da tela antes de gravar: grava mesmo assim
    if (_espera?.isActive ?? false) scheduleMicrotask(_gravar);
    _espera?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final b = widget.b, tudo = n >= total, seguiu = widget.t.avancados.contains(b.pedidoId);
    final ruins = widget.t.totalDefeitos(b.pedidoId), aberto = widget.s.ped(b.pedidoId)?.ativo ?? false;
    final velhas = _conta.velhas;
    final espera = aberto && tudo ? widget.s.esperaDoPedido(b.pedidoId) : null;
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.only(top: 10),
      decoration: const BoxDecoration(border: Border(top: BorderSide(color: Tema.linha))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Container(
            constraints: const BoxConstraints(minWidth: 62),
            padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
            decoration: BoxDecoration(color: Tema.superficie3, borderRadius: BorderRadius.circular(Tema.raio)),
            child: Column(children: [Text('BANDEJA', style: Tema.rotulo(12)), const SizedBox(height: 2), Text('${b.bandeja}', style: Tema.numero(24))]),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(b.codigo, style: Tema.titulo(20, cor: Tema.destaque)),
              Text(b.cliente, maxLines: 2, overflow: TextOverflow.ellipsis),
            ]),
          ),
          if (seguiu) const Tag('seguiu', tipo: 'ok'),
        ]),
        const SizedBox(height: 10),
        Row(children: [
          BotaoPasso(icone: Icons.remove, rotulo: 'Tirar uma estampa de ${b.codigo}', onPasso: n > 0 && !seguiu ? () => _por(n - 1) : null),
          Expanded(
            child: Semantics(
              liveRegion: true,
              label: '$n de $total separadas',
              excludeSemantics: true,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text.rich(TextSpan(children: [
                    TextSpan(text: '$n', style: Tema.numero(38, cor: tudo ? Tema.ok : Tema.texto)),
                    TextSpan(text: ' / $total', style: Tema.numero(20, cor: Tema.textoFraco)),
                  ])),
                ),
              ),
            ),
          ),
          BotaoPasso(icone: Icons.add, rotulo: 'Separar mais uma estampa de ${b.codigo}', onPasso: !tudo && !seguiu ? () => _por(n + 1) : null),
          const SizedBox(width: 8),
          OutlinedButton(onPressed: tudo || seguiu ? null : () => _por(total), child: const Text('Todas')),
        ]),
        if (velhas > 0)
          Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text('Logo trocado depois do envio: descarte ${velhas == 1 ? 'a estampa antiga' : 'as $velhas estampas antigas'}. Conte só as outras.',
                  style: const TextStyle(color: Tema.ruim, fontWeight: FontWeight.w600, height: 1.35))),
        if (espera != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(espera, style: const TextStyle(color: Tema.aviso, fontWeight: FontWeight.w600, height: 1.35))),
        if (aberto)
          Wrap(spacing: 16, children: [
            TextButton.icon(
              style: TextButton.styleFrom(minimumSize: const Size(48, 48), foregroundColor: Tema.ruim, padding: const EdgeInsets.symmetric(horizontal: 4)),
              onPressed: _defeito,
              icon: const Icon(Icons.report_outlined),
              label: Text(ruins == 0 ? 'Defeito' : 'Defeito: $ruins'),
            ),
            if (widget.s.socio && !widget.t.reimpressao)
              for (final (i, nome) in estampasComArte(widget.s.ped(b.pedidoId)!, b, widget.s.logosTrocados(widget.t, b.pedidoId)))
                TextButton.icon(
                  style: TextButton.styleFrom(minimumSize: const Size(48, 48), padding: const EdgeInsets.symmetric(horizontal: 4)),
                  onPressed: () => _trocar(i, nome),
                  icon: const Icon(Icons.upload),
                  label: Text('Trocar PNG: $nome', overflow: TextOverflow.ellipsis),
                ),
          ]),
      ]),
    );
  }
}
