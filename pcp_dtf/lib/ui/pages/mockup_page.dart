// Mockup: do logo do cliente ao orçamento.
// Etapas: tratar o logo; posicionar; cor da malha e quantidade por tamanho; orçamento.
import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/mockup.dart';
import '../../core/models.dart';
import '../../core/util.dart';
import '../../data/repo.dart';
import '../../main.dart';
import '../../state/app_state.dart';
import '../mockup/camiseta.dart';
import '../mockup/controles.dart';
import '../mockup/etapa_orcamento.dart';
import '../mockup/filme.dart';
import '../mockup/imagem_cliente.dart';
import '../mockup/logo.dart';
import '../mockup/palco.dart';
import '../mockup/rascunho.dart';
import '../mockup/tratamento.dart';
import '../theme.dart';
import '../widgets/common.dart';

const _kEtapas = ['Logo', 'Posição', 'Cor e tamanho', 'Orçamento'];
const _kPassoCm = .5;
const _kNaoAbriu = 'O logo não abriu. Confira a internet e tente de novo.';

class MockupPage extends StatefulWidget {
  const MockupPage({super.key});
  @override
  State<MockupPage> createState() => _MockupPageState();
}

class _MockupPageState extends State<MockupPage> with TickerProviderStateMixin {
  late RascunhoMockup r;
  Face face = Face.frente;
  bool emGesto = false, sobrePreto = false;
  CorCamiseta? corAnterior;
  Offset? origemCor;
  final _abrindo = <String>{};
  bool _iniciado = false, _ligado = false;

  // prévia do tratamento, enquanto o arquivo definitivo não é refeito
  final _previas = <Face, (String, ui.Image)>{}; // com o ajuste que ela mostra
  bool _previaFalhou = false;
  Timer? _espera;
  int _pedido = 0;
  final _chaveImagem = GlobalKey();

  late final cola = AnimationController(vsync: this, duration: const Duration(milliseconds: 320), value: 1);
  late final revelacao = AnimationController(vsync: this, duration: const Duration(milliseconds: 380), value: 1)
    ..addStatusListener((e) {
      // a malha anterior só existe enquanto a nova abre por cima
      if (e.isCompleted && mounted) setState(() => corAnterior = null);
    });

  // trava a tela e aparece sobre o palco
  String? get ocupado => r.ocupado;
  String? get erro => r.erro;
  set erro(String? v) => r.erro = v;

  AppState get s => AppScope.of(context);
  bool get semMov => MediaQuery.maybeDisableAnimationsOf(context) ?? false;
  Mockup get m => r.m;
  int get etapa => r.etapa;
  LogoMockup? get logo => m.logoDe(face);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_iniciado) return;
    _iniciado = true;
    _usar(RascunhoMockup.atual(s));
  }

  void _usar(RascunhoMockup novo) {
    if (_ligado) r.removeListener(_rascunhoMudou);
    _ligado = true;
    r = novo..addListener(_rascunhoMudou);
    _previas.clear();
    if (m.logoDe(face) == null && m.logos.isNotEmpty) face = m.logos.first.face;
    for (final l in m.logos) {
      _abrirImagem(l);
    }
    _garantirPrevia();
  }

  /// Terminou algo começado aqui ou na tela que estava aberta antes da troca de aba.
  void _rascunhoMudou() {
    if (!mounted) return;
    setState(() {});
    if (ocupado != null) return;
    for (final l in m.logos) {
      _abrirImagem(l);
    }
    _garantirPrevia();
  }

  @override
  void dispose() {
    r.removeListener(_rascunhoMudou);
    _espera?.cancel();
    cola.dispose();
    revelacao.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------- ações
  Future<void> _abrirImagem(LogoMockup l) async {
    final path = l.tratadoPath ?? l.origemPath;
    if (path == null || RascunhoMockup.imagens.containsKey(path) || !_abrindo.add(path)) return;
    try {
      final b = await s.repo.baixarArquivo(path);
      if (b == null) throw StateError('arquivo não encontrado');
      RascunhoMockup.imagens[path] = await abrirLogo(b);
      if (!mounted) return;
      if (erro == _kNaoAbriu) erro = null;
      _assentar();
    } catch (_) {
      if (mounted) setState(() => erro = _kNaoAbriu);
    } finally {
      _abrindo.remove(path);
    }
  }

  ui.Image? _imagemDe(LogoMockup? l) => l == null ? null : RascunhoMockup.imagens[l.tratadoPath ?? l.origemPath];

  /// Efeito adesivo: o logo assenta na malha.
  void _assentar() => setState(() => semMov ? cola.value = 1 : cola.forward(from: 0));

  void _porLogo(LogoMockup l) => m.logos = [for (final f in Face.values) ...[if (f == l.face) l else ...m.logos.where((x) => x.face == f)]];

  /// Mostra [texto] e só então começa: na web o trabalho pesado trava a tela, e o aviso precisa já estar pintado.
  Future<T?> _ocupar<T>(String texto, Future<T> Function() f) async {
    final d = r;
    if (d.ocupado != null) return null;
    d
      ..ocupado = texto
      ..erro = null
      ..avisar();
    try {
      await WidgetsBinding.instance.endOfFrame;
      await Future<void>.delayed(const Duration(milliseconds: 40));
      return await f();
    } on FormatException catch (e) {
      d.erro = e.message;
    } catch (_) {
      d.erro = 'Não deu certo agora. Confira a internet e tente de novo.';
    } finally {
      d
        ..ocupado = null
        ..avisar();
    }
    return null;
  }

  Future<void> _escolherLogo() async {
    if (ocupado != null) return;
    final f = face, st = s, dono = r;
    setState(() => erro = null);
    final PlatformFile? arq;
    try {
      arq = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: ['png', 'jpg', 'jpeg']);
    } catch (_) {
      if (mounted) setState(() => erro = 'Não foi possível abrir a escolha de arquivos.');
      return;
    }
    if (arq == null || !identical(RascunhoMockup.atual(st), dono)) return;
    final nome = arq.name, bytes = arq.readAsBytes;
    await _ocupar('Tratando o logo…', () async {
      var l = await st.enviarLogo(dono.m.id, f, await bytes(), nome);
      // daqui em diante vale mesmo se a pessoa trocou de aba: o rascunho é o mesmo
      final velho = dono.m.logoDe(f);
      if (velho != null) {
        // trocar o arquivo não desfaz a posição: mesma largura, mesmo centro
        l = prenderNaArea(l..larguraCm = velho.larguraCm);
        l
          ..xCm = velho.xCm + (velho.larguraCm - l.larguraCm) / 2
          ..yCm = velho.yCm + (velho.alturaCm - l.alturaCm) / 2;
        l = prenderNaArea(l);
      }
      _pedido++;
      _espera?.cancel();
      _previas.remove(f);
      dono.porTratar.remove(f);
      dono.mudar(st, () => _porLogo(l));
      dono.etapa = 0;
      if (mounted) await _abrirImagem(l);
    });
  }

  Future<void> _remover() async {
    final f = face;
    if (!await confirmar(context, 'Remover o logo ${f == Face.frente ? 'da frente' : 'das costas'}? O tratamento e a posição dele se perdem.', sim: 'Remover', nao: 'Voltar') || !mounted) return;
    setState(() {
      _pedido++;
      r.mudar(s, () => m.logos = [...m.logos.where((l) => l.face != f)]);
      _previas.remove(f);
      r.porTratar.remove(f);
      erro = null;
    });
  }

  // ---------- tratamento do fundo
  void _ajustar(LogoMockup l) {
    setState(() {
      _porLogo(l);
      r.porTratar.add(l.face);
      erro = null;
    });
    _pedirPrevia(const Duration(milliseconds: 150));
  }

  /// A etapa Logo mostra a imagem inteira, não a recortada que vai para a camiseta: os toques são frações dela.
  void _garantirPrevia() {
    if (etapa == 0 && logo != null && _previas[face]?.$1 != _ajusteDe(logo!)) _pedirPrevia(Duration.zero);
  }

  static String _ajusteDe(LogoMockup l) =>
      jsonEncode([l.origemPath, l.fundoRemovido, l.tolerancia, l.limpezaBordaPx, for (final t in l.toques) [t.x, t.y]]);

  void _pedirPrevia(Duration espera) {
    final n = ++_pedido, f = face, st = s;
    _espera?.cancel();
    _espera = Timer(espera, () async {
      final l = m.logoDe(f);
      if (l == null || !mounted) return;
      final ajuste = _ajusteDe(l);
      if (_previaFalhou) setState(() => _previaFalhou = false);
      try {
        final p = await st.previaLogo(l);
        final im = await abrirLogo(p.png);
        if (!mounted || n != _pedido) return;
        setState(() {
          _previas[f] = (ajuste, im);
          m.logoDe(f)?.bordaClara = p.bordaClara;
        });
      } on FormatException catch (e) {
        if (mounted && n == _pedido) _falhouPrevia(e.message);
      } catch (_) {
        if (mounted && n == _pedido) _falhouPrevia('A prévia não abriu. Confira a internet e tente de novo.');
      }
    });
  }

  void _falhouPrevia(String motivo) => setState(() {
        erro = motivo;
        _previaFalhou = true;
      });

  void _tocou(ToqueLogo? t) {
    final l = logo;
    if (l == null || !mounted) return;
    if (t == null) return s.toast('Nada para apagar aí: esse ponto já está transparente.');
    _ajustar(l.copy()..toques.add(t));
  }

  /// Refaz os arquivos que vão para a impressão com os ajustes da prévia.
  Future<bool> _tratarPendentes() async {
    if (r.porTratar.isEmpty) return true;
    final st = s, dono = r;
    _espera?.cancel();
    final ok = await _ocupar('Tratando o logo…', () async {
      for (final f in dono.porTratar.toList()) {
        final l = dono.m.logoDe(f);
        if (l != null) {
          final novo = await st.tratarLogo(dono.m.id, l);
          dono.mudar(st, () => l.usarTratamento(novo));
          if (mounted) await _abrirImagem(l);
        }
        // mexeram no logo enquanto tratava: este resultado já não vale
        if (identical(dono.m.logoDe(f), l)) dono.porTratar.remove(f);
      }
      return dono.porTratar.isEmpty;
    });
    return ok == true && mounted;
  }

  Future<void> _ir(int i) async {
    if (i == etapa || ocupado != null) return;
    if (etapa == 0 && !await _tratarPendentes()) return;
    setState(() {
      r.etapa = i;
      erro = null;
    });
    _garantirPrevia();
  }

  // ---------- salvar e mandar
  String? get _respondido {
    final p = s.ped(m.id);
    return p == null || p.status == 'orcamento' ? null : kStatusPedido[p.status] ?? p.status;
  }

  bool get _semImagem => m.logos.any((l) => _imagemDe(l) == null);

  String? _falta() {
    if (m.logos.isEmpty) return 'Falta o logo. Escolha um arquivo na etapa Logo.';
    if (m.pecas == 0) return 'Falta a quantidade de peças. Informe na etapa Cor e tamanho.';
    if (_semImagem) {
      for (final l in m.logos) {
        _abrirImagem(l);
      }
      return _kNaoAbriu; // some sozinho quando abrir
    }
    if (r.cliente.trim().isEmpty) return 'Informe o cliente.';
    if (r.clienteId == null && r.whatsapp.isNotEmpty && r.whatsapp.length < 10) return 'WhatsApp incompleto: coloque o DDD e o número.';
    return null;
  }

  bool _podeSeguir({bool soImagem = false}) {
    var f = _falta();
    if (soImagem && m.logos.isNotEmpty && !_semImagem) f = null;
    setState(() => erro = f);
    return f == null;
  }

  String get _fone {
    final c = s.cliente(r.clienteId);
    return c == null ? r.whatsapp : (c.whatsapp.isNotEmpty ? c.whatsapp : c.telefone);
  }

  /// null = a lista de pedidos não chegou e não há código para pôr no texto (o aviso já apareceu).
  String? _texto() {
    final codigo = s.codigoDoMockup(m.id);
    return codigo == null ? null : textoWhatsApp(m, s.orcamentoDe(m), cliente: r.cliente.trim(), codigo: codigo, prazo: r.prazo);
  }

  String get _nomeJpg => 'mockup-${semAcento(r.cliente.trim()).replaceAll(RegExp('[^a-z0-9]+'), '-')}.jpg'.replaceAll('--', '-').replaceAll('-.', '.');

  Future<bool> _gravar(AppState st, Uint8List jpg) async {
    final d = r, nome = d.cliente.trim(), antes = RascunhoMockup.ficha(d.m);
    if (d.clienteId == null) {
      final novo = Cliente(id: uid('cli'), tipo: 'PF', nome: nome, whatsapp: d.whatsapp, criadoEm: agoraMs());
      st.put(Col.clientes, novo);
      d.clienteId = novo.id; // se salvar falhar e a pessoa tentar de novo, não cadastra outra vez
    }
    final p = await st.salvarOrcamento(d.m, cliente: nome, clienteId: d.clienteId, prazo: d.prazo, precoUnit: d.m.precoUnit, previewJpg: jpg);
    if (p == null) return false;
    // digitaram enquanto salvava: a mudança fica, como não salva
    if (RascunhoMockup.ficha(d.m) == antes) d.m = st.mockup(d.m.id)!.copy();
    if (d.cliente.trim() == nome) d.cliente = nome;
    // a confirmação já aparece junto dos botões, e o aviso flutuante os cobriria
    if (mounted) ScaffoldMessenger.maybeOf(context)?.removeCurrentSnackBar();
    return true;
  }

  Future<void> _salvar() async {
    final st = s, dono = r;
    if (ocupado != null || !_podeSeguir()) return;
    await _ocupar('Salvando o orçamento…', () async {
      if (!await _gravar(st, await fotografar(_chaveImagem))) dono.erro = 'O orçamento não foi salvo.';
    });
  }

  Future<void> _mandar() async {
    final st = s, dono = r;
    if (ocupado != null || !_podeSeguir()) return;
    final texto = _texto();
    if (texto == null) return;
    String? falha;
    await _ocupar('Preparando a imagem…', () async {
      final nome = _nomeJpg;
      final jpg = await fotografar(_chaveImagem);
      // salva ao mesmo tempo: o navegador só abre o compartilhar logo depois do toque
      final salvando = _gravar(st, jpg);
      try {
        await SharePlus.instance.share(ShareParams(
          text: texto,
          files: [XFile.fromData(jpg, name: nome, mimeType: 'image/jpeg')],
          fileNameOverrides: [nome],
          downloadFallbackEnabled: false,
          mailToFallbackEnabled: false,
        ));
      } catch (_) {
        falha = 'Este aparelho não compartilha imagem direto. Use “Baixar imagem” e depois “Abrir WhatsApp com o texto”.';
      }
      if (!await salvando) falha = 'O orçamento não foi salvo. ${falha ?? ''}'.trim();
      if (falha != null) dono.erro = falha;
    });
  }

  Future<void> _abrirWhats() async {
    final st = s, dono = r;
    if (ocupado != null || !_podeSeguir()) return;
    final texto = _texto();
    if (texto == null) return;
    // antes de qualquer espera, senão o navegador bloqueia a janela nova
    unawaited(abrirLink(linkWhatsApp(_fone, texto)));
    await _ocupar('Salvando o orçamento…', () async {
      if (!await _gravar(st, await fotografar(_chaveImagem))) dono.erro = 'O orçamento não foi salvo.';
    });
  }

  Future<void> _baixar() async {
    if (ocupado != null || !_podeSeguir(soImagem: true)) return;
    await _ocupar('Preparando a imagem…', () async {
      await FilePicker.saveFile(fileName: _nomeJpg, bytes: await fotografar(_chaveImagem), mimeType: 'image/jpeg');
    });
  }

  Future<void> _novo() async {
    final st = s;
    if (ocupado != null || !await confirmarTroca(context, st) || !mounted) return;
    setState(() {
      face = Face.frente;
      _usar(RascunhoMockup.trocar(st, RascunhoMockup(Mockup(id: uid('ped')))));
    });
  }

  /// Se a face do atalho já tem logo, o atalho vale para ele; se não, o logo atual vai para lá.
  void _atalho(Atalho a) {
    final alvo = m.logoDe(a.face) ?? logo;
    if (alvo == null) return;
    r.mudar(s, () {
      m.logos = [...m.logos.where((l) => l != alvo)];
      _porLogo(aplicarAtalho(alvo, a));
    });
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
    setState(() => r.mudar(s, () => _porLogo(prenderNaArea(novo))));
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
    final larga = telaLarga(context), respondido = _respondido;
    final orcamento = s.orcamentoDe(m);
    final etapas = EtapasMockup(etapas: _kEtapas, atual: etapa, onIr: _ir);
    final controles = switch (etapa) {
      0 => _controlesLogo(),
      1 => _controlesPosicao(),
      2 => _controlesCor(),
      _ => [
          EtapaOrcamento(
            key: ObjectKey(r),
            s: s,
            r: r,
            orcamento: orcamento,
            respondido: respondido,
            onMudou: () => setState(() => erro = null),
            onSalvar: _salvar,
            onBaixar: _baixar,
            onAbrirWhats: _abrirWhats,
            onNovo: _novo,
          ),
        ],
    };
    final barra = BarraPreco(orcamento: orcamento, temLogo: m.logos.isNotEmpty, onContinuar: etapa < _kEtapas.length - 1 ? () => _ir(etapa + 1) : null,
        onMandar: etapa == 3 && respondido == null ? _mandar : null, aviso: etapa == 3 ? _avisoOrcamento(respondido) : null);

    final Widget corpo;
    if (larga) {
      corpo = Padding(
        padding: const EdgeInsets.all(20),
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(child: _quadro(etapa == 3 ? FundoEstudio(child: Padding(padding: const EdgeInsets.all(8), child: _imagemCliente())) : _palco(larga))),
          const SizedBox(width: 24),
          SizedBox(
            width: 360,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              etapas,
              const SizedBox(height: 16),
              Expanded(
                child: SingleChildScrollView(key: ValueKey(etapa), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: controles)),
              ),
            ]),
          ),
        ]),
      );
    } else {
      corpo = Pagina(key: ValueKey(etapa), maxW: 640, children: [
        etapas,
        const SizedBox(height: 10),
        if (etapa == 3)
          ClipRRect(
            borderRadius: BorderRadius.circular(Tema.raio),
            child: Column(children: [
              // com um lado só a peça fica grande, mas sem empurrar os campos para longe
              AspectRatio(
                aspectRatio: math.max(1.25, ImagemCliente.proporcao(m)),
                child: Stack(fit: StackFit.expand, children: [FundoEstudio(child: _imagemCliente()), if (ocupado != null) _aviso()]),
              ),
              const FaixaTintas(),
            ]),
          )
        else
          AspectRatio(aspectRatio: kQuadroCamiseta.width / (kQuadroCamiseta.height + 2), child: _quadro(_palco(larga))),
        const SizedBox(height: 12),
        ...controles,
      ]);
    }
    return AbsorbPointer(absorbing: ocupado != null, child: Column(children: [Expanded(child: corpo), barra]));
  }

  Widget? _avisoOrcamento(String? respondido) {
    final p = s.ped(m.id);
    if (erro != null) return _avisoErro();
    if (p == null || respondido != null || s.mockup(m.id) == null || r.naoSalvo(s)) return null;
    final guarda = s.avisoGuarda(m);
    if (guarda != null) return Aviso.texto('Orçamento ${p.codigo} salvo em Pedidos. $guarda', tipo: 'warn');
    return Aviso.texto('Orçamento ${p.codigo} salvo em Pedidos.', tipo: 'ok');
  }

  Widget _imagemCliente() => ImagemCliente(chave: _chaveImagem, mockup: m, imagemDe: _imagemDe);

  Widget _palco(bool larga) {
    // a de outro arquivo não serve; a do mesmo, com ajuste antigo, fica até a nova chegar
    final guardada = _previas[face], previa = guardada != null && guardada.$1.startsWith('[${jsonEncode(logo?.origemPath)},') ? guardada.$2 : null;
    // no celular, posicionar com o tronco aproximado; a peça inteira volta na etapa da cor
    final perto = !larga && etapa == 1 && logo != null;
    return AnimatedSwitcher(
      duration: semMov ? Duration.zero : const Duration(milliseconds: 150),
      child: etapa == 0 && logo != null
          ? previa == null
              ? ColoredBox(
                  key: const ValueKey('esperando'),
                  color: Tema.superficie2,
                  child: Center(
                    child: _previaFalhou
                        ? OutlinedButton.icon(
                            onPressed: () {
                              setState(() => erro = null);
                              _pedirPrevia(Duration.zero);
                            },
                            icon: const Icon(Icons.refresh),
                            label: const Text('Tentar de novo'),
                          )
                        : const CircularProgressIndicator(),
                  ),
                )
              : PreviaLogo(key: ValueKey(('logo', face)), imagem: previa, sobrePreto: sobrePreto, onTocar: logo!.fundoRemovido ? _tocou : null)
          : PalcoCamiseta(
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
              onMudou: etapa == 1 ? (l) => setState(() => r.mudar(s, () => _porLogo(l))) : null,
              onGesto: (g) {
                setState(() => emGesto = g);
                if (!g) _assentar();
              },
            ),
    );
  }

  Widget _quadro(Widget palco) => ClipRRect(
        borderRadius: BorderRadius.circular(Tema.raio),
        child: Column(children: [
          Expanded(child: SizedBox(width: double.infinity, child: Stack(fit: StackFit.expand, children: [palco, if (ocupado != null) _aviso()]))),
          const FaixaTintas(),
        ]),
      );

  Widget _aviso() => ColoredBox(
        color: Tema.fundo.withValues(alpha: .72),
        child: Center(
          child: Semantics(liveRegion: true, child: Text(ocupado!.toUpperCase(), textAlign: TextAlign.center, style: Tema.titulo(26))),
        ),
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
        onSelectionChanged: (v) {
          setState(() {
            face = v.first;
            erro = null;
          });
          _garantirPrevia();
        },
      );

  List<Widget> _semLogo() {
    final a = AreaImpressao.de(face);
    return [
      FilledButton.icon(onPressed: _escolherLogo, icon: const Icon(Icons.upload), label: const Text('Escolher logo')),
      const SizedBox(height: 8),
      Text(
        'PNG ou JPG, um logo na frente e um nas costas. Aqui cabe até ${nf(a.larguraCm)} × ${nf(a.alturaCm)} cm.',
        style: const TextStyle(color: Tema.textoFraco, height: 1.4),
      ),
    ];
  }

  Widget _acoesLogo() => Row(children: [
        Expanded(child: TextButton.icon(onPressed: _escolherLogo, icon: const Icon(Icons.upload), label: const Text('Trocar logo'))),
        Expanded(child: TextButton.icon(onPressed: _remover, icon: const Icon(Icons.delete_outline), label: const Text('Remover'))),
      ]);

  List<Widget> _controlesLogo() {
    final l = logo;
    const vao = SizedBox(height: 12);
    return [
      _faces(),
      vao,
      if (erro != null) _avisoErro(),
      if (l == null)
        ..._semLogo()
      else ...[
        ControlesTratamento(logo: l, sobrePreto: sobrePreto, onFundo: (v) => setState(() => sobrePreto = v), onMudou: _ajustar),
        vao,
        _acoesLogo(),
      ],
      if (RascunhoMockup.atual(s).naoSalvo(s) || s.mockup(m.id) != null)
        Align(alignment: Alignment.centerLeft, child: TextButton.icon(onPressed: _novo, icon: const Icon(Icons.add), label: const Text('Novo mockup'))),
    ];
  }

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
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Column(children: [
                  Text(tamanhoDoLogo(l), style: Tema.numero(26)),
                  const SizedBox(height: 4),
                  // no celular o selo completo fica abaixo da dobra
                  if (!telaLarga(context)) ExcludeSemantics(child: Text('${l.dpi.round()} DPI', style: Tema.numero(15, cor: corDpi(l)))),
                ]),
              ),
            ),
          ),
          BotaoPasso(
            icone: Icons.add,
            rotulo: 'Aumentar o logo meio centímetro',
            onPasso: l.larguraCm < a.larguraCm - .001 && l.alturaCm < a.alturaCm - .001 ? () => _passo(_kPassoCm) : null,
          ),
        ]),
        const SizedBox(height: 10),
        Linha(min: 150, children: [
          for (final x in kAtalhos)
            OutlinedButton(
              style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 8), minimumSize: const Size(48, 48)),
              onPressed: () => _atalho(x),
              child: FittedBox(fit: BoxFit.scaleDown, child: Text('${x.nome} ${nf(x.larguraCm)} cm', softWrap: false)),
            ),
        ]),
        vao,
        SeloDpi(logo: l),
        vao,
      ],
      _faces(),
      vao,
      if (erro != null) _avisoErro(),
      if (l == null) ..._semLogo() else _acoesLogo(),
    ];
  }

  /// Preço digitado à mão não acompanha a quantidade: mostra o sugerido novo ao lado.
  List<Widget> _precoDigitado() {
    final o = s.orcamentoDe(m);
    if (o.pecas == 0 || m.precoUnit <= 0 || brl(o.precoUnit) == brl(o.precoSugeridoUnit)) return const [];
    return [
      const SizedBox(height: 8),
      Text('Preço digitado: ${brl(o.precoUnit)} por peça. O sugerido agora é ${brl(o.precoSugeridoUnit)}.', style: const TextStyle(height: 1.35)),
      Align(alignment: Alignment.centerLeft, child: TextButton(onPressed: () => setState(() => m.precoUnit = 0), child: const Text('Usar o sugerido'))),
    ];
  }

  Widget _avisoErro() => Aviso(
        tipo: 'bad',
        onFechar: () => setState(() => erro = null),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(erro!),
          if (erro == _kNaoAbriu)
            TextButton(
              onPressed: () {
                setState(() => erro = null);
                for (final l in m.logos) {
                  _abrirImagem(l);
                }
              },
              child: const Text('Tentar de novo'),
            ),
        ]),
      );

  List<Widget> _controlesCor() => [
        if (erro != null) _avisoErro(),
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
          onMudar: (t, n) => setState(() => r.mudar(s, () => m.grade = {for (final x in kTamanhos) if ((x == t ? n : m.grade[x] ?? 0) > 0) x: x == t ? n : m.grade[x]!})),
        ),
        const SizedBox(height: 8),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Cliente traz a peça'),
          subtitle: const Text('A estamparia só imprime e prensa.'),
          value: m.clienteTrazPeca,
          onChanged: (v) => setState(() => r.mudar(s, () => m.clienteTrazPeca = v)),
        ),
        ..._precoDigitado(),
      ];
}
