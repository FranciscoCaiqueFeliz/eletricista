// Peças de interface usadas em várias telas.
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/util.dart';
import '../theme.dart';

bool telaLarga(BuildContext c) => MediaQuery.sizeOf(c).width >= 900;

/// Etiqueta curta, tipo adesivo (texto condensado em maiúsculas).
class Tag extends StatelessWidget {
  final String texto;
  final String tipo; // '', bad, warn, ok
  final Color? cor;
  const Tag(this.texto, {super.key, this.tipo = '', this.cor});
  @override
  Widget build(BuildContext context) {
    final c = switch (tipo) {
      'bad' => Cores.bad,
      'warn' => Cores.warn,
      'ok' => Cores.ok,
      _ => cor,
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: c == null ? Tema.superficie3 : Cores.fundoDe(c),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: c?.withValues(alpha: .55) ?? Tema.linha),
      ),
      child: Text(texto.toUpperCase(), style: Tema.rotulo(12.5, cor: c ?? Tema.texto)),
    );
  }
}

Tag tagStatusPedido(String status, String rotulo) => Tag(rotulo,
    cor: status == 'orcamento' ? Tema.texto : null,
    tipo: status == 'em_producao'
        ? 'warn'
        : status == 'concluido'
            ? 'ok'
            : '');

/// Caixa de aviso, com faixa colorida à esquerda.
class Aviso extends StatelessWidget {
  final Widget child;
  final String tipo; // '', bad, warn
  final VoidCallback? onFechar;
  const Aviso({super.key, required this.child, this.tipo = '', this.onFechar});
  factory Aviso.texto(String t, {String tipo = '', VoidCallback? onFechar}) => Aviso(tipo: tipo, onFechar: onFechar, child: Text(t));
  @override
  Widget build(BuildContext context) {
    final c = switch (tipo) {
      'bad' => Cores.bad,
      'warn' => Cores.warn,
      'ok' => Cores.ok,
      _ => null,
    };
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.symmetric(vertical: 6),
      padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
      decoration: BoxDecoration(
        color: c == null ? Tema.superficie2 : Cores.fundoDe(c),
        borderRadius: BorderRadius.circular(Tema.raio),
        border: Border(left: BorderSide(color: c ?? Tema.linhaForte, width: 4)),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(child: DefaultTextStyle.merge(style: const TextStyle(fontSize: 15.5, color: Tema.texto), child: child)),
        if (onFechar != null) IconButton(onPressed: onFechar, icon: const Icon(Icons.close, size: 18), tooltip: 'Fechar', visualDensity: VisualDensity.compact),
      ]),
    );
  }
}

/// Cartão com um número grande (estilo pôster).
class NumCard extends StatelessWidget {
  final String titulo, valor;
  final String? nota;
  final bool ruim;
  final Color? cor;
  final Widget? extra;
  const NumCard({super.key, required this.titulo, required this.valor, this.nota, this.ruim = false, this.cor, this.extra});
  @override
  Widget build(BuildContext context) {
    final c = ruim ? Cores.bad : cor;
    return Card(
      child: Container(
        decoration: c == null ? null : BoxDecoration(border: Border(top: BorderSide(color: c, width: 3))),
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(titulo.toUpperCase(), style: Tema.rotulo(13.5)),
          const SizedBox(height: 8),
          FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(valor, style: Tema.numero(36, cor: c))),
          if (nota != null) ...[const SizedBox(height: 6), Text(nota!, style: const TextStyle(fontSize: 13.5, color: Tema.textoFraco))],
          if (extra != null) ...[const SizedBox(height: 8), extra!],
        ]),
      ),
    );
  }
}

/// Barra de progresso que anda até o valor novo (animada).
class BarraProgresso extends StatelessWidget {
  final double valor; // 0..1
  final Color? cor;
  final double altura;
  const BarraProgresso({super.key, required this.valor, this.cor, this.altura = 10});
  @override
  Widget build(BuildContext context) {
    final v = valor.isNaN ? 0.0 : valor.clamp(0.0, 1.0);
    final c = cor ?? Tema.ciano;
    final semMov = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    return Semantics(
      value: '${(v * 100).round()}%',
      child: Container(
        height: altura,
        width: double.infinity,
        decoration: BoxDecoration(color: Tema.superficie3, borderRadius: BorderRadius.circular(altura)),
        clipBehavior: Clip.antiAlias,
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: v),
          duration: semMov ? Duration.zero : const Duration(milliseconds: 900),
          curve: Tema.curva,
          builder: (c2, x, _) => FractionallySizedBox(
            alignment: Alignment.centerLeft,
            widthFactor: x,
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(altura),
                gradient: LinearGradient(colors: [c.withValues(alpha: .75), c]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Prazo em número grande: dia, mês e quantos dias faltam.
/// Magenta = vencido ou vai atrasar; amarelo = vence em até 2 dias.
class PrazoGrande extends StatelessWidget {
  final String? prazo; // YYYY-MM-DD
  final bool atrasa, concluido;
  final double tamanho;
  const PrazoGrande({super.key, required this.prazo, this.atrasa = false, this.concluido = false, this.tamanho = 34});
  @override
  Widget build(BuildContext context) {
    final t = parseYmd(prazo);
    if (t == null) {
      return SizedBox(width: tamanho * 1.6, child: Text('SEM\nPRAZO', textAlign: TextAlign.center, style: Tema.rotulo(12)));
    }
    final d = dt(t);
    final dias = ((t - sod(agoraMs())) / kDiaMs).round();
    final cor = concluido
        ? Tema.textoFraco
        : atrasa || dias < 0
            ? Tema.ruim
            : dias <= 2
                ? Tema.aviso
                : Tema.texto;
    final falta = concluido
        ? 'ENTREGUE'
        : dias < 0
            ? '${-dias}D ATRASO'
            : dias == 0
                ? 'HOJE'
                : dias == 1
                    ? 'AMANHÃ'
                    : '$dias DIAS';
    return SizedBox(
      width: tamanho * 1.75,
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Text(d.day.toString().padLeft(2, '0'), style: Tema.numero(tamanho, cor: cor)),
        Text(kMeses[d.month - 1].substring(0, 3).toUpperCase(), style: Tema.rotulo(tamanho * .36, cor: cor)),
        const SizedBox(height: 2),
        FittedBox(child: Text(falta, style: Tema.rotulo(tamanho * .32, cor: concluido ? Tema.textoFraco : cor == Tema.texto ? Tema.textoFraco : cor))),
      ]),
    );
  }
}

/// Grade responsiva de cartões.
class Grade extends StatelessWidget {
  final List<Widget> children;
  final double minLargura;
  const Grade({super.key, required this.children, this.minLargura = 220});
  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (c, k) {
        final n = (k.maxWidth / minLargura).floor().clamp(1, 6);
        final w = (k.maxWidth - (n - 1) * 12) / n;
        return Wrap(spacing: 12, runSpacing: 12, children: [for (final ch in children) SizedBox(width: w, child: ch)]);
      });
}

/// Cabeçalho de tela: título grande de pôster, com ações à direita.
class Cabecalho extends StatelessWidget {
  final String titulo;
  final List<Widget> acoes;
  final Widget? sub;
  const Cabecalho(this.titulo, {super.key, this.acoes = const [], this.sub});
  @override
  Widget build(BuildContext context) {
    final grande = MediaQuery.sizeOf(context).width >= 600;
    return Padding(
      padding: const EdgeInsets.only(top: 10, bottom: 14),
      child: Wrap(
        spacing: 10,
        runSpacing: 10,
        crossAxisAlignment: WrapCrossAlignment.end,
        alignment: WrapAlignment.spaceBetween,
        children: [
          Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text(titulo.toUpperCase(), style: Tema.titulo(grande ? 42 : 32)),
            const SizedBox(height: 6),
            Container(width: 56, height: 4, color: Tema.destaque),
            if (sub != null) ...[const SizedBox(height: 8), DefaultTextStyle.merge(style: const TextStyle(color: Tema.textoFraco), child: sub!)],
          ]),
          if (acoes.isNotEmpty) Wrap(spacing: 8, runSpacing: 8, children: acoes),
        ],
      ),
    );
  }
}

/// Título de seção dentro de uma tela.
class Secao extends StatelessWidget {
  final String titulo;
  final Widget? fim;
  const Secao(this.titulo, {super.key, this.fim});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 22, bottom: 10),
        child: Row(children: [
          Text(titulo.toUpperCase(), style: Tema.titulo(24)),
          if (fim != null) ...[const SizedBox(width: 10), fim!],
        ]),
      );
}

class Vazio extends StatelessWidget {
  final String titulo, texto;
  final Widget? acao;
  const Vazio({super.key, required this.titulo, required this.texto, this.acao});
  @override
  Widget build(BuildContext context) => Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(titulo.toUpperCase(), style: Tema.titulo(34), textAlign: TextAlign.center),
              const SizedBox(height: 10),
              Text(texto, textAlign: TextAlign.center, style: const TextStyle(color: Tema.textoFraco, fontSize: 16)),
              if (acao != null) ...[const SizedBox(height: 16), acao!],
            ]),
          ),
        ),
      );
}

class Bolinha extends StatelessWidget {
  final Color cor;
  final double size;
  const Bolinha(this.cor, {super.key, this.size = 12});
  @override
  Widget build(BuildContext context) => Container(
      width: size, height: size, margin: const EdgeInsets.only(right: 6), decoration: BoxDecoration(color: cor, borderRadius: BorderRadius.circular(2)));
}

/// Página rolável com largura máxima confortável.
class Pagina extends StatelessWidget {
  final List<Widget> children;
  final double maxW;
  const Pagina({super.key, required this.children, this.maxW = 1200});
  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(14, 8, 14, 80),
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: maxW),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
          ),
        ),
      );
}

/// Abre um formulário: painel lateral no computador, tela cheia no celular.
Future<T?> abrirPainel<T>(BuildContext context, Widget Function(BuildContext) builder) {
  if (telaLarga(context)) {
    return showGeneralDialog<T>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Fechar',
      barrierColor: Colors.black54,
      transitionDuration: Tema.duracao,
      transitionBuilder: (c, a, a2, ch) => SlideTransition(
        position: Tween(begin: const Offset(.08, 0), end: Offset.zero).animate(CurvedAnimation(parent: a, curve: Tema.curva)),
        child: FadeTransition(opacity: a, child: ch),
      ),
      pageBuilder: (c, a1, a2) => Align(
        alignment: Alignment.centerRight,
        child: Material(
          color: Tema.fundo,
          elevation: 0,
          shape: const Border(left: BorderSide(color: Tema.linhaForte)),
          child: SizedBox(width: 640, height: double.infinity, child: builder(c)),
        ),
      ),
    );
  }
  return Navigator.of(context).push<T>(MaterialPageRoute(builder: builder, fullscreenDialog: true));
}

/// Estrutura de painel: título, conteúdo rolável e rodapé com botões.
class Painel extends StatelessWidget {
  final String titulo;
  final List<Widget> children;
  final List<Widget> rodape;
  const Painel({super.key, required this.titulo, required this.children, this.rodape = const []});
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(titulo.toUpperCase()), automaticallyImplyLeading: false, actions: [
          IconButton(onPressed: () => Navigator.of(context).maybePop(), icon: const Icon(Icons.close), tooltip: 'Fechar'),
        ]),
        body: SafeArea(
          child: Column(children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: _espacar(children, 14)),
              ),
            ),
            if (rodape.isNotEmpty)
              Container(
                decoration: const BoxDecoration(color: Tema.superficie, border: Border(top: BorderSide(color: Tema.linha))),
                padding: const EdgeInsets.all(12),
                child: Wrap(spacing: 10, runSpacing: 10, children: rodape),
              ),
          ]),
        ),
      );
}

List<Widget> _espacar(List<Widget> l, double h) => [
      for (var i = 0; i < l.length; i++) ...[if (i > 0) SizedBox(height: h), l[i]]
    ];

/// Quadro com título (como um fieldset).
class Grupo extends StatelessWidget {
  final String titulo;
  final List<Widget> children;
  const Grupo(this.titulo, {super.key, required this.children});
  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(color: Tema.superficie, border: Border.all(color: Tema.linha), borderRadius: BorderRadius.circular(Tema.raio)),
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(titulo.toUpperCase(), style: Tema.rotulo(15, cor: Tema.texto)),
          const SizedBox(height: 10),
          ..._espacar(children, 10),
        ]),
      );
}

/// Linha de campos que quebra no celular.
class Linha extends StatelessWidget {
  final List<Widget> children;
  final double min;
  const Linha({super.key, required this.children, this.min = 150});
  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (c, k) {
        final n = (k.maxWidth / min).floor().clamp(1, children.length);
        final w = (k.maxWidth - (n - 1) * 10) / n;
        return Wrap(spacing: 10, runSpacing: 10, children: [for (final ch in children) SizedBox(width: w, child: ch)]);
      });
}

// ---------------------------------------------------------------- campos
InputDecoration deco(String rotulo, {String? dica, String? sufixo, String? erro}) =>
    InputDecoration(labelText: rotulo, hintText: dica, suffixText: sufixo, errorText: erro);

/// Campo de texto que mantém o próprio controller (o valor inicial só é lido uma vez).
class CampoTexto extends StatefulWidget {
  final String rotulo;
  final String valor;
  final ValueChanged<String> onChanged;
  final String? dica, sufixo, erro;
  final TextInputType? teclado;
  final int maxLinhas;
  final List<TextInputFormatter>? formatadores;
  final bool autofoco;
  const CampoTexto({
    super.key,
    required this.rotulo,
    required this.valor,
    required this.onChanged,
    this.dica,
    this.sufixo,
    this.erro,
    this.teclado,
    this.maxLinhas = 1,
    this.formatadores,
    this.autofoco = false,
  });
  @override
  State<CampoTexto> createState() => _CampoTextoState();
}

class _CampoTextoState extends State<CampoTexto> {
  late final TextEditingController c = TextEditingController(text: widget.valor);
  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TextField(
        controller: c,
        autofocus: widget.autofoco,
        keyboardType: widget.teclado,
        maxLines: widget.maxLinhas,
        minLines: 1,
        inputFormatters: widget.formatadores,
        decoration: deco(widget.rotulo, dica: widget.dica, sufixo: widget.sufixo, erro: widget.erro),
        onChanged: widget.onChanged,
      );
}

/// Campo numérico (aceita vírgula).
class CampoNum extends StatelessWidget {
  final String rotulo;
  final num? valor;
  final ValueChanged<double?> onChanged;
  final String? sufixo, dica;
  const CampoNum({super.key, required this.rotulo, required this.valor, required this.onChanged, this.sufixo, this.dica});
  @override
  Widget build(BuildContext context) => CampoTexto(
        rotulo: rotulo,
        valor: valor == null ? '' : nf(valor, 2).replaceAll('.', ''),
        dica: dica,
        sufixo: sufixo,
        teclado: const TextInputType.numberWithOptions(decimal: true),
        onChanged: (s) => onChanged(parseNum(s)),
      );
}

/// Escolher data (YYYY-MM-DD).
class CampoData extends StatelessWidget {
  final String rotulo;
  final String? valor;
  final ValueChanged<String?> onChanged;
  final bool limpar;
  const CampoData({super.key, required this.rotulo, required this.valor, required this.onChanged, this.limpar = true});
  @override
  Widget build(BuildContext context) {
    final t = parseYmd(valor);
    return InkWell(
      borderRadius: BorderRadius.circular(4),
      onTap: () async {
        final d = await showDatePicker(
          context: context,
          initialDate: t != null ? dt(t) : DateTime.now(),
          firstDate: DateTime(1900),
          lastDate: DateTime(2100),
          locale: const Locale('pt', 'BR'),
        );
        if (d != null) onChanged(ymd(d.millisecondsSinceEpoch));
      },
      child: InputDecorator(
        decoration: deco(rotulo).copyWith(
          suffixIcon: limpar && t != null
              ? IconButton(icon: const Icon(Icons.clear, size: 18), tooltip: 'Limpar', onPressed: () => onChanged(null))
              : const Icon(Icons.calendar_today, size: 18),
        ),
        child: Text(t == null ? '—' : '${dm(t)}/${dt(t).year}'),
      ),
    );
  }
}

/// Escolher hora (HH:MM).
class CampoHora extends StatelessWidget {
  final String rotulo;
  final String valor;
  final ValueChanged<String> onChanged;
  const CampoHora({super.key, required this.rotulo, required this.valor, required this.onChanged});
  @override
  Widget build(BuildContext context) => InkWell(
        onTap: () async {
          final m = hmToMin(valor);
          final r = await showTimePicker(
            context: context,
            initialTime: TimeOfDay(hour: m ~/ 60, minute: m % 60),
            builder: (c, ch) => MediaQuery(data: MediaQuery.of(c).copyWith(alwaysUse24HourFormat: true), child: ch!),
          );
          if (r != null) onChanged(minToHm(r.hour * 60 + r.minute));
        },
        child: InputDecorator(decoration: deco(rotulo).copyWith(suffixIcon: const Icon(Icons.schedule, size: 18)), child: Text(valor.isEmpty ? '—' : valor)),
      );
}

/// Lista de opções.
class CampoEscolha<T> extends StatelessWidget {
  final String rotulo;
  final T? valor;
  final Map<T, String> opcoes;
  final ValueChanged<T?> onChanged;
  const CampoEscolha({super.key, required this.rotulo, required this.valor, required this.opcoes, required this.onChanged});
  @override
  Widget build(BuildContext context) => DropdownButtonFormField<T>(
        key: ValueKey('$rotulo|$valor|${opcoes.length}'),
        initialValue: opcoes.containsKey(valor) ? valor : null,
        isExpanded: true,
        decoration: deco(rotulo),
        items: [for (final e in opcoes.entries) DropdownMenuItem(value: e.key, child: Text(e.value, overflow: TextOverflow.ellipsis))],
        onChanged: onChanged,
      );
}

/// Seletor segmentado simples.
class Segmentos<T> extends StatelessWidget {
  final T valor;
  final List<(T, String)> opcoes;
  final ValueChanged<T> onChanged;
  const Segmentos({super.key, required this.valor, required this.opcoes, required this.onChanged});
  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: SegmentedButton<T>(
          showSelectedIcon: false,
          segments: [for (final o in opcoes) ButtonSegment(value: o.$1, label: Text(o.$2))],
          selected: {valor},
          onSelectionChanged: (s) => onChanged(s.first),
        ),
      );
}

Future<bool> confirmar(BuildContext context, String texto, {String sim = 'Sim', String nao = 'Não', bool perigo = true}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      content: Text(texto),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: Text(nao)),
        FilledButton(
            style: perigo ? FilledButton.styleFrom(backgroundColor: Cores.bad, foregroundColor: Tema.textoSobreDestaque) : null,
            onPressed: () => Navigator.pop(c, true),
            child: Text(sim)),
      ],
    ),
  );
  return r == true;
}

Future<void> abrirLink(String url) async {
  final u = Uri.tryParse(url);
  if (u != null) await launchUrl(u, mode: LaunchMode.externalApplication);
}

/// Tabela simples que rola na horizontal.
class Tabela extends StatelessWidget {
  final List<String> colunas;
  final List<DataRow> linhas;
  final Set<int> numericas;
  const Tabela({super.key, required this.colunas, required this.linhas, this.numericas = const {}});
  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: DataTable(
          headingRowHeight: 40,
          dataRowMinHeight: 44,
          dataRowMaxHeight: 72,
          columnSpacing: 18,
          columns: [for (var i = 0; i < colunas.length; i++) DataColumn(label: Text(colunas[i]), numeric: numericas.contains(i))],
          rows: linhas,
        ),
      );
}
