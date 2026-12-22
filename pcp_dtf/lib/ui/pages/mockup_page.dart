// Mockup: o logo do cliente na camiseta, em centímetros reais.
// Etapas: posição do logo; cor da malha e quantidade por tamanho.
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/mockup.dart';
import '../../core/util.dart';
import '../../main.dart';
import '../../state/app_state.dart';
import '../mockup/camiseta.dart';
import '../mockup/controles.dart';
import '../mockup/filme.dart';
import '../mockup/logo.dart';
import '../mockup/palco.dart';
import '../theme.dart';
import '../widgets/common.dart';

const _kEtapas = ['Posição', 'Cor e tamanho'];
const _kPassoCm = .5;

class MockupPage extends StatefulWidget {
  const MockupPage({super.key});
  @override
  State<MockupPage> createState() => _MockupPageState();
}

class _MockupPageState extends State<MockupPage> with TickerProviderStateMixin {
  // O trabalho em andamento sobrevive à troca de aba (a tela é recriada), mas não ao fim da sessão.
  static Mockup? _rascunho;
  static String? _dono;
  static final _imagens = <String, ui.Image>{};

  late Mockup m;
  Face face = Face.frente;
  int etapa = 0;
  bool enviando = false, emGesto = false;
  String? erro;
  CorCamiseta? corAnterior;
  Offset? origemCor;
  final _abrindo = <String>{};
  bool _iniciado = false;

  late final cola = AnimationController(vsync: this, duration: const Duration(milliseconds: 320), value: 1);
  late final revelacao = AnimationController(vsync: this, duration: const Duration(milliseconds: 380), value: 1)
    ..addStatusListener((e) {
      // a malha anterior só existe enquanto a nova abre por cima
      if (e.isCompleted && mounted) setState(() => corAnterior = null);
    });

  AppState get s => AppScope.of(context);
  bool get semMov => MediaQuery.maybeDisableAnimationsOf(context) ?? false;
  LogoMockup? get logo => m.logoDe(face);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_iniciado) return;
    _iniciado = true;
    final dono = s.usuario?.id;
    if (_rascunho == null || _dono != dono) {
      _rascunho = Mockup(id: uid('ped'));
      _dono = dono;
      _imagens.clear();
    }
    m = _rascunho!;
    for (final l in m.logos) {
      _abrirImagem(l);
    }
  }

  @override
  void dispose() {
    cola.dispose();
    revelacao.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------- ações
  Future<void> _abrirImagem(LogoMockup l) async {
    final path = l.tratadoPath ?? l.origemPath;
    if (path == null || _imagens.containsKey(path) || !_abrindo.add(path)) return;
    try {
      final b = await s.repo.baixarArquivo(path);
      if (b == null) throw StateError('arquivo não encontrado');
      _imagens[path] = await abrirLogo(b);
      if (mounted) _assentar();
    } catch (_) {
      if (mounted) setState(() => erro = 'Não foi possível abrir o logo. Remova e escolha o arquivo de novo.');
    } finally {
      _abrindo.remove(path);
    }
  }

  ui.Image? _imagemDe(LogoMockup? l) => l == null ? null : _imagens[l.tratadoPath ?? l.origemPath];

  /// Efeito adesivo: o logo assenta na malha.
  void _assentar() => setState(() => semMov ? cola.value = 1 : cola.forward(from: 0));

  void _porLogo(LogoMockup l) => m.logos = [for (final f in Face.values) ...[if (f == l.face) l else ...m.logos.where((x) => x.face == f)]];

  Future<void> _escolherLogo() async {
    final f = face, st = s;
    setState(() => erro = null);
    try {
      final arq = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: ['png', 'jpg', 'jpeg']);
      if (arq == null || !mounted) return;
      setState(() => enviando = true);
      final bytes = await arq.readAsBytes();
      // na web o tratamento trava a tela: garante que o aviso de espera já apareceu
      await WidgetsBinding.instance.endOfFrame;
      final l = await st.enviarLogo(m.id, f, bytes, arq.name);
      if (!mounted) return;
      setState(() => _porLogo(l));
      await _abrirImagem(l);
    } on FormatException catch (e) {
      if (mounted) setState(() => erro = e.message);
    } catch (_) {
      if (mounted) setState(() => erro = 'O logo não foi enviado. Confira a internet e tente de novo.');
    } finally {
      if (mounted) setState(() => enviando = false);
    }
  }

  void _remover() => setState(() {
        m.logos = [...m.logos.where((l) => l.face != face)];
        erro = null;
      });

  /// Se a face do atalho já tem logo, o atalho vale para ele; se não, o logo atual vai para lá.
  void _atalho(Atalho a) {
    final alvo = m.logoDe(a.face) ?? logo;
    if (alvo == null) return;
    m.logos = [...m.logos.where((l) => l != alvo)];
    _porLogo(aplicarAtalho(alvo, a));
    face = a.face;
    _assentar();
  }

  void _passo(double d) {
    final l = logo!.copy();
    final h = l.alturaCm;
    l.larguraCm = l.larguraCm + d < kLogoMinCm ? kLogoMinCm : l.larguraCm + d;
    // cresce a partir do centro
    final novo = prenderNaArea(l);
    novo.xCm = logo!.xCm + (logo!.larguraCm - novo.larguraCm) / 2;
    novo.yCm = logo!.yCm + (h - novo.alturaCm) / 2;
    setState(() => _porLogo(prenderNaArea(novo)));
  }

  void _cor(CorCamiseta c, Offset origem) {
    if (c.id == m.corId) return;
    setState(() {
      corAnterior = corCamiseta(m.corId);
      origemCor = origem;
      m.corId = c.id;
    });
    if (semMov) {
      setState(() => corAnterior = null);
      return;
    }
    // o primeiro quadro desenha a malha nova (ainda escondida) e pode demorar; o círculo só abre depois
    revelacao.value = 0;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) revelacao.forward(from: 0);
    });
  }

  // ---------------------------------------------------------------- tela
  @override
  Widget build(BuildContext context) {
    final larga = telaLarga(context);
    final posicao = etapa == 0;
    // no celular, posicionar com o tronco aproximado; a peça inteira volta na etapa da cor
    final perto = !larga && posicao && logo != null;
    final palco = AnimatedSwitcher(
      duration: semMov ? Duration.zero : const Duration(milliseconds: 150),
      child: PalcoCamiseta(
        key: ValueKey((face, perto)),
        cor: corCamiseta(m.corId),
        face: face,
        logo: logo,
        imagem: _imagemDe(logo),
        quadro: perto ? kQuadroEditor : kQuadroCamiseta,
        cola: cola,
        corAnterior: corAnterior,
        revelacao: revelacao,
        origemCor: origemCor,
        emGesto: emGesto,
        onMudou: posicao ? (l) => setState(() => _porLogo(l)) : null,
        onGesto: (g) {
          setState(() => emGesto = g);
          if (!g) _assentar();
        },
      ),
    );
    final etapas = EtapasMockup(etapas: _kEtapas, atual: etapa, onIr: (i) => setState(() => etapa = i));
    final controles = posicao ? _controlesPosicao() : _controlesCor();

    if (larga) {
      return Padding(
        padding: const EdgeInsets.all(20),
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(child: _quadro(palco)),
          const SizedBox(width: 24),
          SizedBox(
            width: 340,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              etapas,
              const SizedBox(height: 16),
              Expanded(child: SingleChildScrollView(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: controles))),
            ]),
          ),
        ]),
      );
    }
    return Pagina(maxW: 640, children: [
      etapas,
      const SizedBox(height: 10),
      AspectRatio(aspectRatio: kQuadroCamiseta.width / (kQuadroCamiseta.height + 2), child: _quadro(palco)),
      const SizedBox(height: 12),
      ...controles,
    ]);
  }

  Widget _quadro(Widget palco) => ClipRRect(
        borderRadius: BorderRadius.circular(Tema.raio),
        child: Column(children: [Expanded(child: SizedBox(width: double.infinity, child: palco)), const FaixaTintas()]),
      );

  Widget _faces() => SegmentedButton<Face>(
        showSelectedIcon: false,
        expandedInsets: EdgeInsets.zero,
        style: const ButtonStyle(
          visualDensity: VisualDensity.standard,
          padding: WidgetStatePropertyAll(EdgeInsets.symmetric(vertical: 16)),
          tapTargetSize: MaterialTapTargetSize.padded,
        ),
        segments: [for (final f in Face.values) ButtonSegment(value: f, label: Text(kNomeFace[f]!))],
        selected: {face},
        onSelectionChanged: (v) => setState(() {
          face = v.first;
          erro = null;
        }),
      );

  List<Widget> _controlesPosicao() {
    final l = logo, a = AreaImpressao.de(face);
    const vao = SizedBox(height: 12);
    return [
      if (l != null) ...[
        Row(children: [
          BotaoPasso(icone: Icons.remove, rotulo: 'Diminuir o logo meio centímetro', onPasso: l.larguraCm > kLogoMinCm ? () => _passo(-_kPassoCm) : null),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: FittedBox(fit: BoxFit.scaleDown, child: Text(tamanhoDoLogo(l), style: Tema.numero(30))),
            ),
          ),
          BotaoPasso(
            icone: Icons.add,
            rotulo: 'Aumentar o logo meio centímetro',
            onPasso: l.larguraCm < a.larguraCm - .001 && l.alturaCm < a.alturaCm - .001 ? () => _passo(_kPassoCm) : null,
          ),
        ]),
        vao,
        SeloDpi(logo: l),
        vao,
      ],
      _faces(),
      vao,
      if (erro != null) Aviso.texto(erro!, tipo: 'bad', onFechar: () => setState(() => erro = null)),
      if (l == null) ...[
        FilledButton.icon(
          onPressed: enviando ? null : _escolherLogo,
          icon: enviando ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2.5)) : const Icon(Icons.upload),
          label: Text(enviando ? 'Abrindo o logo' : 'Escolher logo'),
        ),
        const SizedBox(height: 8),
        Text(
          'PNG ou JPG, um logo na frente e um nas costas. Aqui cabe até ${nf(a.larguraCm)} × ${nf(a.alturaCm)} cm.',
          style: const TextStyle(color: Tema.textoFraco, height: 1.4),
        ),
      ] else ...[
        Linha(min: 150, children: [for (final x in kAtalhos) OutlinedButton(
              style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 8), minimumSize: const Size(48, 48)),
              onPressed: () => _atalho(x),
              child: FittedBox(fit: BoxFit.scaleDown, child: Text('${x.nome} ${nf(x.larguraCm)} cm', softWrap: false)),
            )]),
        vao,
        Row(children: [
          Expanded(
            child: TextButton.icon(
              onPressed: enviando ? null : _escolherLogo,
              icon: enviando ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2.5)) : const Icon(Icons.upload),
              label: Text(enviando ? 'Abrindo o logo' : 'Trocar logo'),
            ),
          ),
          Expanded(child: TextButton.icon(onPressed: enviando ? null : _remover, icon: const Icon(Icons.delete_outline), label: const Text('Remover'))),
        ]),
      ],
    ];
  }

  List<Widget> _controlesCor() => [
        _faces(),
        const SizedBox(height: 16),
        CoresMalha(corId: m.corId, onEscolher: _cor),
        const SizedBox(height: 14),
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text('${m.pecas}', style: Tema.numero(34)),
          const SizedBox(width: 8),
          Padding(padding: const EdgeInsets.only(bottom: 3), child: Text(m.pecas == 1 ? 'peça no total' : 'peças no total', style: const TextStyle(color: Tema.textoFraco))),
        ]),
        const SizedBox(height: 10),
        GradeTamanhos(
          grade: m.grade,
          onMudar: (t, n) => setState(() => m.grade = {for (final x in kTamanhos) if ((x == t ? n : m.grade[x] ?? 0) > 0) x: x == t ? n : m.grade[x]!}),
        ),
        const SizedBox(height: 8),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Cliente traz a peça'),
          subtitle: const Text('A estamparia só imprime e prensa.'),
          value: m.clienteTrazPeca,
          onChanged: (v) => setState(() => m.clienteTrazPeca = v),
        ),
      ];
}
