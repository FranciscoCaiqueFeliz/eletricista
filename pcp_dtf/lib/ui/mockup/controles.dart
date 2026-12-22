// Controles do mockup: etapas, passo − e +, selo de DPI, cores da malha e grade de tamanhos.
import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/mockup.dart';
import '../../core/util.dart';
import '../theme.dart';

/// Etapas no topo da tela.
class EtapasMockup extends StatelessWidget {
  final List<String> etapas;
  final int atual;
  final ValueChanged<int> onIr;
  const EtapasMockup({super.key, required this.etapas, required this.atual, required this.onIr});
  @override
  Widget build(BuildContext context) => Row(children: [
        for (final (i, t) in etapas.indexed)
          Expanded(
            // cada etapa ocupa conforme o nome: as quatro cabem em 360 px sem cortar
            flex: t.length + 3,
            child: Semantics(
              button: true,
              selected: i == atual,
              label: 'Etapa ${i + 1}, $t',
              excludeSemantics: true,
              onTap: () => onIr(i),
              child: InkWell(
                onTap: () => onIr(i),
                child: Container(
                  constraints: const BoxConstraints(minHeight: 52),
                  padding: const EdgeInsets.fromLTRB(3, 6, 3, 6),
                  decoration: BoxDecoration(border: Border(bottom: BorderSide(color: i == atual ? Tema.destaque : Tema.linha, width: 4))),
                  child: Column(mainAxisAlignment: MainAxisAlignment.end, crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${i + 1}', style: Tema.numero(12, cor: i == atual ? Tema.destaque : Tema.textoFraco)),
                    const SizedBox(height: 3),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(t.toUpperCase(), maxLines: 1, softWrap: false, style: Tema.titulo(17, cor: i == atual ? Tema.texto : Tema.textoFraco)),
                    ),
                  ]),
                ),
              ),
            ),
          ),
      ]);
}

/// Botão − ou + de 48 px. Segurar repete.
class BotaoPasso extends StatefulWidget {
  final IconData icone;
  final String rotulo;
  final VoidCallback? onPasso;
  const BotaoPasso({super.key, required this.icone, required this.rotulo, required this.onPasso});
  @override
  State<BotaoPasso> createState() => _BotaoPassoState();
}

class _BotaoPassoState extends State<BotaoPasso> {
  Timer? _t;
  void _parar() {
    _t?.cancel();
    _t = null;
  }

  @override
  void dispose() {
    _parar();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ativo = widget.onPasso != null;
    return Semantics(
      button: true,
      enabled: ativo,
      label: widget.rotulo,
      excludeSemantics: true,
      onTap: widget.onPasso,
      child: Material(
        color: Tema.superficie2,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Tema.raio), side: const BorderSide(color: Tema.linhaForte)),
        clipBehavior: Clip.antiAlias,
        child: GestureDetector(
          onLongPressStart: ativo ? (_) => _t = Timer.periodic(const Duration(milliseconds: 90), (_) => widget.onPasso == null ? _parar() : widget.onPasso!()) : null,
          onLongPressEnd: (_) => _parar(),
          onLongPressCancel: _parar,
          child: InkWell(
            onTap: widget.onPasso,
            child: SizedBox.square(dimension: 48, child: Icon(widget.icone, color: ativo ? Tema.texto : Tema.linhaForte)),
          ),
        ),
      ),
    );
  }
}

Color corDpi(LogoMockup l) => switch (nivelDpi(l.dpi)) { NivelDpi.bom => Tema.ok, NivelDpi.medio => Tema.aviso, NivelDpi.baixo => Tema.ruim };

/// Qualidade da impressão no tamanho atual. Cor e texto dizem a mesma coisa.
class SeloDpi extends StatelessWidget {
  final LogoMockup logo;
  const SeloDpi({super.key, required this.logo});
  @override
  Widget build(BuildContext context) {
    final cor = corDpi(logo);
    final texto = switch (nivelDpi(logo.dpi)) {
      NivelDpi.bom => 'Nítido na impressão',
      NivelDpi.medio => 'Perde um pouco de definição',
      NivelDpi.baixo => 'Vai sair borrado: diminua ou use um arquivo maior',
    };
    return Semantics(
      container: true,
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        decoration: BoxDecoration(color: Cores.fundoDe(cor), borderRadius: BorderRadius.circular(Tema.raio), border: Border.all(color: cor.withValues(alpha: .55))),
        child: Row(children: [
          Text('${logo.dpi.round()} DPI', style: Tema.numero(24, cor: cor)),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(texto, style: const TextStyle(fontWeight: FontWeight.w600, height: 1.25)),
              Text('Máximo recomendado: ${nf(logo.maximoRecomendadoCm, 1)} cm', style: const TextStyle(fontSize: 13.5, color: Tema.textoFraco)),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// As cores da malha. [onEscolher] recebe também o centro da bolinha, de onde a cor se abre.
class CoresMalha extends StatelessWidget {
  final String corId;
  final void Function(CorCamiseta cor, Offset origem) onEscolher;
  const CoresMalha({super.key, required this.corId, required this.onEscolher});
  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (c, k) => Wrap(runSpacing: 10, children: [
          for (final cor in kCoresCamiseta) SizedBox(width: k.maxWidth / 4, child: Builder(builder: (c2) => _bolinha(c2, cor))),
        ]),
      );

  Widget _bolinha(BuildContext context, CorCamiseta cor) {
    final escolhida = cor.id == corId;
    void tocar() {
      final b = context.findRenderObject() as RenderBox;
      onEscolher(cor, b.localToGlobal(Offset(b.size.width / 2, 24)));
    }

    return Semantics(
      button: true,
      selected: escolhida,
      label: 'Cor ${cor.nome}',
      excludeSemantics: true,
      onTap: tocar,
      child: InkWell(
        onTap: tocar,
        borderRadius: BorderRadius.circular(Tema.raio),
        child: Column(children: [
          Container(
            width: 48,
            height: 48,
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: escolhida ? Tema.destaque : Colors.transparent, width: 3)),
            child: DecoratedBox(decoration: BoxDecoration(shape: BoxShape.circle, color: corHex(cor.hex), border: Border.all(color: Tema.linhaForte))),
          ),
          const SizedBox(height: 4),
          SizedBox(
            height: 34,
            child: Text(cor.nome,
                textAlign: TextAlign.center, maxLines: 2, style: Tema.rotulo(14, cor: escolhida ? Tema.texto : Tema.textoFraco).copyWith(height: 1.15, letterSpacing: .2)),
          ),
        ]),
      ),
    );
  }
}

/// Peças por tamanho, de PP a XG.
class GradeTamanhos extends StatelessWidget {
  final Map<String, int> grade;
  final void Function(String tamanho, int quantidade) onMudar;
  const GradeTamanhos({super.key, required this.grade, required this.onMudar});
  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (c, k) {
        const vao = 14.0;
        final w = (k.maxWidth - vao) / 2;
        return Wrap(spacing: vao, runSpacing: 10, children: [
          for (final t in kTamanhos)
            SizedBox(
              width: w,
              child: Row(children: [
                SizedBox(width: 26, child: Text(t, style: Tema.titulo(18, cor: (grade[t] ?? 0) > 0 ? Tema.texto : Tema.textoFraco))),
                BotaoPasso(icone: Icons.remove, rotulo: 'Tirar uma peça $t', onPasso: (grade[t] ?? 0) > 0 ? () => onMudar(t, (grade[t] ?? 0) - 1) : null),
                Expanded(
                  child: Semantics(
                    label: '${grade[t] ?? 0} peças $t',
                    excludeSemantics: true,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('${grade[t] ?? 0}', style: Tema.numero(22, cor: (grade[t] ?? 0) > 0 ? Tema.texto : Tema.textoFraco)),
                    ),
                  ),
                ),
                BotaoPasso(icone: Icons.add, rotulo: 'Pôr uma peça $t', onPasso: () => onMudar(t, (grade[t] ?? 0) + 1)),
              ]),
            ),
        ]);
      });
}

/// Preço sempre à vista. Enquanto falta algo, diz o quê em vez de mostrar zero.
class BarraPreco extends StatelessWidget {
  final Orcamento orcamento;
  final bool temLogo;
  final VoidCallback? onContinuar, onMandar;

  /// Resposta da última ação, logo acima do preço.
  final Widget? aviso;
  const BarraPreco({super.key, required this.orcamento, required this.temLogo, this.onContinuar, this.onMandar, this.aviso});
  @override
  Widget build(BuildContext context) {
    final o = orcamento, temPecas = o.pecas > 0;
    final falta = !temLogo && !temPecas
        ? 'Falta escolher o logo e a quantidade de peças'
        : !temLogo
            ? 'Falta escolher o logo'
            : !temPecas
                ? 'Falta a quantidade de peças'
                : null;
    return Semantics(
      container: true,
      label: 'Preço',
      child: Container(
        decoration: const BoxDecoration(color: Tema.superficie, border: Border(top: BorderSide(color: Tema.linhaForte))),
        padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
        constraints: const BoxConstraints(minHeight: 66),
        child: Column(mainAxisSize: MainAxisSize.min, children: [?aviso, Row(children: [
          Expanded(
            child: falta != null
                ? Text(falta, style: const TextStyle(color: Tema.textoFraco, fontWeight: FontWeight.w600, height: 1.25))
                : Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                    FittedBox(fit: BoxFit.scaleDown, child: Text(brl(o.total), style: Tema.numero(26))),
                    const SizedBox(height: 3),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text.rich(
                        TextSpan(children: [
                          TextSpan(text: brl(o.precoUnit), style: Tema.numero(16, cor: Tema.destaque)),
                          TextSpan(text: ' por peça · ${o.pecas} ${o.pecas == 1 ? 'peça' : 'peças'}', style: const TextStyle(fontSize: 14, color: Tema.textoFraco)),
                        ]),
                      ),
                    ),
                  ]),
          ),
          if (onContinuar != null) ...[
            const SizedBox(width: 10),
            FilledButton(style: FilledButton.styleFrom(minimumSize: const Size(48, 48)), onPressed: onContinuar, child: const Text('Continuar')),
          ],
          if (onMandar != null) ...[
            const SizedBox(width: 10),
            FilledButton.icon(
              style: FilledButton.styleFrom(minimumSize: const Size(48, 48), padding: const EdgeInsets.symmetric(horizontal: 14)),
              onPressed: onMandar,
              icon: const Icon(Icons.send),
              label: const Text('Mandar no WhatsApp'),
            ),
          ],
        ])]),
      ),
    );
  }
}
