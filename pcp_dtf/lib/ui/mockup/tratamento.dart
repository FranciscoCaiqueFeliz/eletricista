// Etapa LOGO: ver o logo sem o fundo, sobre xadrez ou preto, e tocar no que ainda precisa sair.
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../core/mockup.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// Distância, em px da tela, em que o toque procura o pedaço claro mais perto do dedo.
const _kMiraPx = 14.0;

class PreviaLogo extends StatelessWidget {
  final ui.Image imagem;
  final bool sobrePreto;

  /// Ponto tocado em fração da imagem, ou null se ali não há nada para apagar. Sem [onTocar], só mostra.
  final ValueChanged<ToqueLogo?>? onTocar;
  const PreviaLogo({super.key, required this.imagem, required this.sobrePreto, this.onTocar});

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (c, k) {
        final area = (Offset.zero & k.biggest).deflate(16);
        final tam = applyBoxFit(BoxFit.contain, Size(imagem.width.toDouble(), imagem.height.toDouble()), area.size).destination;
        final onde = Alignment.center.inscribe(tam, area);
        return Semantics(
          image: true,
          label: 'Prévia do logo sobre ${sobrePreto ? 'preto' : 'xadrez'}',
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: onTocar == null ? null : (d) async => onTocar!(await _alvo(d.localPosition, onde)),
            child: CustomPaint(size: k.biggest, painter: _Previa(imagem, onde, sobrePreto)),
          ),
        );
      });

  /// O dedo é maior que o miolo de um "A": vale o ponto claro mais perto do toque.
  Future<ToqueLogo?> _alvo(Offset p, Rect onde) async {
    if (!onde.inflate(_kMiraPx).contains(p)) return null;
    final d = await imagem.toByteData(format: ui.ImageByteFormat.rawStraightRgba);
    if (d == null) return null;
    final w = imagem.width, h = imagem.height, esc = w / onde.width;
    final cx = ((p.dx - onde.left) * esc).floor(), cy = ((p.dy - onde.top) * esc).floor(), r = (_kMiraPx * esc).ceil();
    // o branco cheio, não o serrilhado da beirada: apagar a partir do serrilhado levaria só um fio
    bool claro(int x, int y) {
      final i = (y * w + x) * 4;
      return d.getUint8(i + 3) > 250 && math.min(d.getUint8(i), math.min(d.getUint8(i + 1), d.getUint8(i + 2))) >= 238;
    }

    ToqueLogo ponto(int x, int y) => (x: (x + .5) / w, y: (y + .5) / h);
    (int, int)? melhor;
    var dist = r * r + 1;
    for (var y = math.max(0, cy - r); y <= math.min(h - 1, cy + r); y++) {
      for (var x = math.max(0, cx - r); x <= math.min(w - 1, cx + r); x++) {
        final q = (x - cx) * (x - cx) + (y - cy) * (y - cy);
        if (q < dist && claro(x, y)) {
          dist = q;
          melhor = (x, y);
        }
      }
    }
    if (melhor != null) return ponto(melhor.$1, melhor.$2);
    if (cx < 0 || cy < 0 || cx >= w || cy >= h || d.getUint8((cy * w + cx) * 4 + 3) <= 128) return null;
    return ponto(cx, cy); // fundo de outra cor
  }
}

class _Previa extends CustomPainter {
  final ui.Image imagem;
  final Rect onde;
  final bool preto;
  _Previa(this.imagem, this.onde, this.preto);
  @override
  bool shouldRepaint(_Previa o) => o.imagem != imagem || o.onde != onde || o.preto != preto;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRect(Offset.zero & size);
    if (preto) {
      canvas.drawRect(Offset.zero & size, Paint()..color = corHex(corCamiseta('preto').hex));
    } else {
      // tons médios: tanto a sobra branca quanto o traço preto aparecem
      const q = 12.0;
      canvas.drawRect(Offset.zero & size, Paint()..color = Tema.manual);
      final p = Paint()..color = Tema.textoFraco;
      for (var y = 0; y * q < size.height; y++) {
        for (var x = y % 2; x * q < size.width; x += 2) {
          canvas.drawRect(Rect.fromLTWH(x * q, y * q, q, q), p);
        }
      }
    }
    canvas.drawImageRect(imagem, Rect.fromLTWH(0, 0, imagem.width.toDouble(), imagem.height.toDouble()), onde, Paint()..filterQuality = FilterQuality.medium);
  }
}

/// Ajustes do fundo. [onMudou] recebe uma cópia do logo já alterada.
class ControlesTratamento extends StatelessWidget {
  final LogoMockup logo;
  final bool sobrePreto;
  final ValueChanged<bool> onFundo;
  final ValueChanged<LogoMockup> onMudou;
  const ControlesTratamento({super.key, required this.logo, required this.sobrePreto, required this.onFundo, required this.onMudou});

  @override
  Widget build(BuildContext context) {
    final l = logo, tira = l.fundoRemovido;
    void muda(void Function(LogoMockup) f) => onMudou(l.copy()..let(f));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Expanded(
          child: SegmentedButton<bool>(
            showSelectedIcon: false,
            style: const ButtonStyle(visualDensity: VisualDensity.standard, padding: WidgetStatePropertyAll(EdgeInsets.symmetric(vertical: 16, horizontal: 6))),
            segments: const [ButtonSegment(value: false, label: Text('Xadrez')), ButtonSegment(value: true, label: Text('Preto'))],
            selected: {sobrePreto},
            onSelectionChanged: (v) => onFundo(v.first),
          ),
        ),
        const SizedBox(width: 10),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(minimumSize: const Size(48, 48), padding: const EdgeInsets.symmetric(horizontal: 12)),
          onPressed: tira && l.toques.isNotEmpty ? () => muda((x) => x.toques.removeLast()) : null,
          icon: const Icon(Icons.undo),
          label: Text(l.toques.isEmpty ? 'Desfazer' : 'Desfazer (${l.toques.length})'),
        ),
      ]),
      const SizedBox(height: 10),
      if (tira) const Text('Sobrou fundo dentro de uma letra? Toque nele, na imagem, para apagar.', style: TextStyle(color: Tema.textoFraco, height: 1.35)),
      if (tira && l.bordaClara && l.limpezaBordaPx > 0)
        Aviso(
          tipo: 'warn',
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Este logo tem contorno claro. Limpar a borda pode apagar o contorno.'),
            TextButton(onPressed: () => muda((x) => x.limpezaBordaPx = 0), child: const Text('Não limpar a borda')),
          ]),
        ),
      const SizedBox(height: 6),
      _linha('Tolerância', '${l.tolerancia.round()}%', tira),
      Slider(
        value: l.tolerancia.clamp(0, 40),
        max: 40,
        divisions: 40,
        semanticFormatterCallback: (v) => 'Tolerância ${v.round()}%',
        onChanged: tira ? (v) => muda((x) => x.tolerancia = v) : null,
      ),
      const Text('Quanto maior, mais tons claros saem junto com o fundo.', style: TextStyle(fontSize: 13.5, color: Tema.textoFraco)),
      const SizedBox(height: 14),
      _linha('Limpar borda', '', tira),
      const SizedBox(height: 8),
      SegmentedButton<int>(
        showSelectedIcon: false,
        style: const ButtonStyle(visualDensity: VisualDensity.standard, padding: WidgetStatePropertyAll(EdgeInsets.symmetric(vertical: 16, horizontal: 4))),
        segments: [for (var i = 0; i <= 3; i++) ButtonSegment(value: i, label: Text(i == 0 ? 'Não' : '$i px'))],
        selected: {l.limpezaBordaPx},
        onSelectionChanged: tira ? (v) => muda((x) => x.limpezaBordaPx = v.first) : null,
      ),
      const SizedBox(height: 6),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('Manter fundo'),
        subtitle: const Text('Imprime o arquivo como ele veio.'),
        value: !tira,
        onChanged: (v) => muda((x) => x.fundoRemovido = !v),
      ),
    ]);
  }

  Widget _linha(String a, String b, bool ativo) => Row(children: [
        Expanded(child: Text(a, style: TextStyle(fontWeight: FontWeight.w600, color: ativo ? Tema.texto : Tema.textoFraco))),
        Text(b, style: Tema.numero(20, cor: ativo ? Tema.texto : Tema.textoFraco)),
      ]);
}

extension<T> on T {
  void let(void Function(T) f) => f(this);
}
