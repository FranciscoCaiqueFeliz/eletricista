// Ajustes da montagem (só sócios): folga, largura das estampas, arquivo do RIP e peças de estoque.
import 'package:material_ui/material_ui.dart';

import '../../core/mockup.dart' show kLarguraMaxLogoCm;
import '../../core/models.dart';
import '../../core/util.dart';
import '../../state/app_state.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'comum.dart';

class AjustesDaMontagem extends StatefulWidget {
  final AppState s;
  const AjustesDaMontagem({super.key, required this.s});
  @override
  State<AjustesDaMontagem> createState() => _AjustesDaMontagemState();
}

class _AjustesDaMontagemState extends State<AjustesDaMontagem> {
  late AjustesMontagem a;
  // o que está digitado: só vira ajuste ao salvar, depois de conferido
  late double? folga, largura, dpi, pedacoCm;
  late String cor, prefixo;
  bool mudou = false, enviando = false;
  String? erro;
  int _k = 0; // refaz os campos ao desfazer

  AppState get s => widget.s;

  @override
  void initState() {
    super.initState();
    _ler();
  }

  void _ler() {
    a = s.config.copy().montagem;
    folga = a.folgaMm.toDouble();
    largura = a.larguraMaxCm;
    dpi = a.saida.dpi.toDouble();
    pedacoCm = a.saida.pedacoMaxMm / 10;
    cor = a.saida.corMarca;
    prefixo = a.saida.prefixo;
    mudou = false;
    erro = null;
    _k++;
  }

  void _m(VoidCallback f) => setState(() {
        f();
        mudou = true;
        erro = null;
      });

  String? _confere() {
    final util = s.config.filme.larguraUtilCm;
    if (folga == null || folga! < 6 || folga! > 30) return 'A folga entre artes vai de 6 a 30 mm.';
    if (largura != null && (largura! < 5 || largura! > util)) return 'A largura de M a XG vai de 5 a ${nf(util, 1)} cm.';
    if (dpi == null || dpi! < 72 || dpi! > 1440) return 'O DPI do arquivo vai de 72 a 1440.';
    if (pedacoCm == null || pedacoCm! < 65 || pedacoCm! > 100) return 'O arquivo vai de 65 a 100 cm.';
    if (!RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(cor)) return 'Escreva a cor da faixa assim: #000000.';
    for (final e in a.estoque) {
      if (e.nome.trim().isEmpty) return 'Dê um nome a cada peça de estoque.';
      if (e.larguraCm <= 0 || e.larguraCm > util) return '${e.nome}: a largura vai até ${nf(util, 1)} cm.';
    }
    return null;
  }

  void _salvar() {
    final e = _confere();
    if (e != null) return setState(() => erro = e);
    a
      ..folgaMm = folga!.round()
      ..larguraMaxCm = largura ?? kLarguraMaxLogoCm['M']!
      ..saida = FormatoSaida(dpi: dpi!.round(), pedacoMaxMm: (pedacoCm! * 10).round(), corMarca: cor, espelhar: a.saida.espelhar, prefixo: FormatoSaida.prefixoOk(prefixo));
    for (final x in a.estoque) {
      x.nome = x.nome.trim();
    }
    s.putConfig(s.config.copy()..montagem = a);
    s.programar('Ajustes da montagem salvos e programação refeita.');
    setState(_ler);
  }

  Future<void> _png(int i) async {
    final arq = await escolherPng(s);
    if (arq == null || !mounted) return;
    setState(() => enviando = true);
    try {
      final n = await s.enviarArteEstoque(a.estoque[i], await arq.readAsBytes(), arq.name);
      // nome e largura podem ter mudado enquanto subia: só a arte vem de volta
      if (n != null && mounted) {
        _m(() => a.estoque[i]
          ..artePath = n.artePath
          ..pxLargura = n.pxLargura
          ..pxAltura = n.pxAltura);
      }
    } catch (_) {
      s.toast('O PNG não foi enviado. Confira a internet e tente de novo.');
    } finally {
      if (mounted) setState(() => enviando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    const nota = TextStyle(fontSize: 13.5, color: Tema.textoFraco, height: 1.35);
    const vao = SizedBox(height: 12);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(key: ValueKey(_k), crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Linha(min: 200, children: [
            CampoNum(rotulo: 'Folga entre artes', sufixo: 'mm', valor: folga, onChanged: (v) => _m(() => folga = v)),
            CampoNum(rotulo: 'Largura máxima, M a XG', sufixo: 'cm', dica: nf(kLarguraMaxLogoCm['M'], 1), valor: largura, onChanged: (v) => _m(() => largura = v == null ? null : r1(v))),
          ]),
          const SizedBox(height: 6),
          Text('Folga de 6 a 30 mm. PP sai com até ${nf(kLarguraMaxLogoCm['PP'], 1)} cm e P com até ${nf(kLarguraMaxLogoCm['P'], 1)} cm. '
              'Largura vazia volta para ${nf(kLarguraMaxLogoCm['M'], 1)} cm.', style: nota),
          vao,
          Grupo('Arquivo para o RIP', children: [
            Linha(min: 130, children: [
              CampoNum(rotulo: 'DPI', valor: dpi, onChanged: (v) => _m(() => dpi = v)),
              CampoNum(rotulo: 'Tamanho máximo', sufixo: 'cm', valor: pedacoCm, onChanged: (v) => _m(() => pedacoCm = v)),
              CampoTexto(rotulo: 'Começo do nome', valor: prefixo, onChanged: (v) => _m(() => prefixo = v)),
              Row(children: [
                Expanded(child: CampoTexto(rotulo: 'Cor da faixa', valor: cor, onChanged: (v) => _m(() => cor = v.trim()))),
                Container(
                    width: 28,
                    height: 28,
                    margin: const EdgeInsets.only(left: 8),
                    decoration: BoxDecoration(color: corHex(cor), borderRadius: BorderRadius.circular(4), border: Border.all(color: Tema.linhaForte))),
              ]),
            ]),
            const Text('Nome: até 8 letras ou números. Use na faixa a cor mais escura da impressora.', style: nota),
            Material(
              type: MaterialType.transparency,
              child: SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Espelhar o arquivo'),
                subtitle: const Text('Só se o RIP não espelhar sozinho.'),
                value: a.saida.espelhar,
                onChanged: (v) => _m(() => a.saida.espelhar = v),
              ),
            ),
          ]),
          vao,
          Grupo('Peças de estoque para as sobras', children: [
            const Text('Entram no espaço vazio do filme só quando um sócio aprova, pedido por pedido.', style: nota),
            for (final (i, e) in a.estoque.indexed) _peca(i, e),
          ]),
          if (erro != null) ...[vao, Text(erro!, style: const TextStyle(color: Cores.bad, fontWeight: FontWeight.w600))],
          if (mudou) ...[
            vao,
            Wrap(spacing: 8, runSpacing: 8, children: [
              FilledButton(onPressed: enviando ? null : _salvar, child: const Text('Salvar e reprogramar')),
              TextButton(style: TextButton.styleFrom(minimumSize: const Size(48, 48)), onPressed: enviando ? null : () => setState(_ler), child: const Text('Desfazer')),
            ]),
          ],
        ]),
      ),
    );
  }

  Widget _peca(int i, PecaEstoque e) => Container(
        padding: const EdgeInsets.only(top: 12),
        decoration: const BoxDecoration(border: Border(top: BorderSide(color: Tema.linha))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(flex: 3, child: CampoTexto(rotulo: 'Nome', valor: e.nome, onChanged: (v) => _m(() => e.nome = v))),
            const SizedBox(width: 8),
            Expanded(flex: 2, child: CampoNum(rotulo: 'Largura', sufixo: 'cm', valor: e.larguraCm, onChanged: (v) => _m(() => e.larguraCm = v ?? 0))),
            Semantics(label: 'Usar ${e.nome}', child: Switch(value: e.ativa, onChanged: (v) => _m(() => e.ativa = v))),
          ]),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(
              child: Text(
                  e.artePath == null || e.pxLargura <= 0
                      ? 'Sem PNG: ainda não entra na sobra.'
                      : e.larguraCm > 0
                          ? '${nf(e.larguraCm, 1)} × ${nf(e.larguraCm * e.pxAltura / e.pxLargura, 1)} cm'
                          : 'Falta a largura.',
                  style: const TextStyle(color: Tema.textoFraco)),
            ),
            const SizedBox(width: 8),
            OutlinedButton.icon(
                onPressed: enviando ? null : () => _png(i), icon: const Icon(Icons.upload), label: Text(enviando ? 'Enviando…' : e.artePath == null ? 'PNG' : 'Trocar PNG')),
          ]),
        ]),
      );
}
