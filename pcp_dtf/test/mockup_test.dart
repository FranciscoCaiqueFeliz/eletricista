import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:pcp_dtf/core/engine.dart';
import 'package:pcp_dtf/core/estoque.dart' as est;
import 'package:pcp_dtf/core/financeiro_calc.dart';
import 'package:pcp_dtf/core/marcos.dart';
import 'package:pcp_dtf/core/mockup.dart';
import 'package:pcp_dtf/core/models.dart';
import 'package:pcp_dtf/core/util.dart';
import 'package:pcp_dtf/data/repo.dart';
import 'package:pcp_dtf/state/app_state.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  LogoMockup logo([int w = 1000, int h = 1000, Face f = Face.frente]) => LogoMockup(face: f, pxLargura: w, pxAltura: h);

  void dentro(LogoMockup l) {
    final a = AreaImpressao.de(l.face);
    expect(l.larguraCm, greaterThan(0));
    expect(l.xCm, greaterThanOrEqualTo(a.xCm - 1e-6));
    expect(l.yCm, greaterThanOrEqualTo(a.yCm - 1e-6));
    expect(l.xCm + l.larguraCm, lessThanOrEqualTo(a.direita + 1e-6));
    expect(l.yCm + l.alturaCm, lessThanOrEqualTo(a.base + 1e-6));
    expect(l.alturaCm / l.larguraCm, closeTo(l.pxAltura / l.pxLargura, 1e-6)); // proporção travada
  }

  test('mockup vai e volta do JSON', () {
    final m = Mockup(
      id: 'p1',
      corId: 'verde-bandeira',
      grade: {'P': 2, 'M': 5, 'XG': 1},
      logos: [
        LogoMockup(face: Face.frente, origemPath: 'p1/a.jpg', tratadoPath: 'p1/a.png', pxLargura: 1200, pxAltura: 800, fundoRemovido: false, tolerancia: 20, limpezaBordaPx: 0, toques: [(x: .25, y: .5), (x: 1, y: 0)], xCm: 13.5, yCm: 16, larguraCm: 25, alturaCm: 16.7),
        LogoMockup(face: Face.costas, pxLargura: 500, pxAltura: 500, xCm: 12, yCm: 15, larguraCm: 28, alturaCm: 28),
      ],
      clienteTrazPeca: true,
      previewPath: 'p1/previa.jpg',
      precoUnit: 42.5,
    );
    final v = Mockup.fromJson(jsonDecode(jsonEncode(m.toJson())) as Map<String, dynamic>);
    expect(v.toJson(), m.toJson());
    expect(v.pecas, 8);
    expect(v.logoDe(Face.costas)!.larguraCm, 28);
    expect(v.logoDe(Face.frente)!.fundoRemovido, isFalse);
    expect(v.logoDe(Face.frente)!.toques, [(x: .25, y: .5), (x: 1.0, y: 0.0)]);
    expect(LogoMockup.fromJson({'face': 'frente'}).toques, isEmpty);
    final vazio = Mockup.fromJson({'id': 'x', 'corId': 'não existe'});
    expect((vazio.corId, vazio.pecas, vazio.logos.length), ('preto', 0, 0));
  });

  test('DPI, níveis e máximo recomendado', () {
    expect(dpiDe(1000, 25.4), closeTo(100, 1e-9));
    expect(dpiDe(1000, 0), 0);
    expect(nivelDpi(300), NivelDpi.bom);
    expect(nivelDpi(299), NivelDpi.medio);
    expect(nivelDpi(150), NivelDpi.medio);
    expect(nivelDpi(149), NivelDpi.baixo);
    for (final px in [333, 1181, 2953, 4000]) {
      expect(nivelDpi(dpiDe(px, larguraMaximaCm(px))), NivelDpi.bom);
    }
  });

  test('área de impressão centrada e dentro da camiseta', () {
    for (final f in Face.values) {
      final a = AreaImpressao.de(f);
      expect(a.face, f);
      expect(a.centroX, kCamisetaLarguraCm / 2);
      expect(a.direita, lessThanOrEqualTo(kCamisetaLarguraCm));
      expect(a.base, lessThanOrEqualTo(kCamisetaAlturaCm));
    }
  });

  test('atalhos ficam dentro da área, inclusive a nuca', () {
    for (final a in kAtalhos) {
      final l = aplicarAtalho(logo(), a);
      expect(l.face, a.face);
      dentro(l);
      // logo quadrado cabe sem mexer em nada do atalho
      expect(l.larguraCm, closeTo(a.larguraCm, 1e-6), reason: a.id);
      expect(l.xCm + l.larguraCm / 2, closeTo(a.centroXCm, 1e-6), reason: a.id);
      expect(l.yCm, a.topoYCm, reason: a.id);
      // muito alto, muito largo
      dentro(aplicarAtalho(logo(300, 3000), a));
      dentro(aplicarAtalho(logo(3000, 300), a));
    }
    expect(aplicarAtalho(logo(), kAtalhos.firstWhere((a) => a.id == 'nuca')).face, Face.costas);
    final peito = aplicarAtalho(logo(), kAtalhos.firstWhere((a) => a.id == 'peito_esquerdo'));
    expect(peito.xCm, greaterThan(kAreaFrente.centroX)); // esquerdo de quem veste = direita da imagem
  });

  test('prender na área não muda o original e corrige posição e tamanho', () {
    final l = logo(1000, 2000)
      ..larguraCm = 90
      ..alturaCm = 10
      ..xCm = -20
      ..yCm = 200;
    final p = prenderNaArea(l);
    dentro(p);
    expect((p.larguraCm, p.alturaCm), (20, 40));
    expect(l.larguraCm, 90);
  });

  test('pedido do mockup nasce como orçamento', () {
    final m = Mockup(id: 'p1', grade: {'P': 2, 'G': 3}, precoUnit: 50, logos: [aplicarAtalho(logo(), kAtalhos[1]), aplicarAtalho(logo(), kAtalhos[2])]);
    final p = pedidoDoMockup(m, codigo: 'P-0009', cliente: 'Ana', criadoEm: 1);
    expect((p.id, p.status, p.pecas, p.ativo), ('p1', 'orcamento', 5, false));
    expect(p.aplicacoes.map((a) => (a.local, a.larguraCm)).toList(), [('Frente', 25.0), ('Costas', 28.0)]);
    expect(p.toJson().toString().contains('precoUnit'), isFalse); // operador lê os pedidos
  });

  group('AppState e LocalRepo', () {
    TestWidgetsFlutterBinding.ensureInitialized();

    test('arquivo sobe, desce e continua depois de reabrir', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final b = Uint8List.fromList([1, 2, 3, 250]);
      expect(await LocalRepo(prefs).subirArquivo('m/a.png', b), 'm/a.png');
      expect(await LocalRepo(prefs).baixarArquivo('m/a.png'), b);
      expect(await LocalRepo(prefs).baixarArquivo('m/nada.png'), isNull);
    });

    Future<AppState> socio() async {
      SharedPreferences.setMockInitialValues({'pcp-dtf:papel': 'socio'});
      return AppState(LocalRepo(await SharedPreferences.getInstance()));
    }

    Future<void> fim(AppState s) async {
      await Future<void>.delayed(const Duration(milliseconds: 50));
      s.dispose();
    }

    test('envia e trata o logo: original intacto, PNG novo a cada vez', () async {
      final s = await socio();
      final im = img.Image(width: 400, height: 200)..clear(img.ColorRgb8(255, 255, 255));
      img.fillRect(im, x1: 100, y1: 50, x2: 300, y2: 150, color: img.ColorRgb8(0, 0, 0));
      final jpg = img.encodeJpg(im);
      final l = await s.enviarLogo('m1', Face.costas, jpg, 'logo.jpg');
      expect((l.face, l.pxLargura, l.pxAltura, l.larguraCm, l.alturaCm), (Face.costas, 400, 200, 28.0, 14.0));
      expect(l.dpi, closeTo(400 / (28 / 2.54), 1e-6));
      expect(await s.repo.baixarArquivo(l.origemPath!), jpg);
      Future<num> canto(LogoMockup l) async => img.decodePng((await s.repo.baixarArquivo(l.tratadoPath!))!)!.getPixel(0, 0).a;
      expect(await canto(l), 0);

      l.xCm = 12;
      final m = await s.tratarLogo('m1', l.copy()..fundoRemovido = false);
      expect(m.tratadoPath, isNot(l.tratadoPath));
      expect((m.origemPath, m.xCm, m.fundoRemovido), (l.origemPath, 12, false));
      expect(await canto(m), 255);
      expect(await s.repo.baixarArquivo(l.origemPath!), jpg);

      await expectLater(s.enviarLogo('m1', Face.frente, Uint8List.fromList([1, 2, 3]), 'x.gif'), throwsFormatException);
      await expectLater(s.tratarLogo('m1', LogoMockup(face: Face.frente, origemPath: 'nada')), throwsFormatException);
      await fim(s);
    });

    test('prévia do logo: cópia de até 1200 px, sem subir arquivo', () async {
      final s = await socio();
      final l = await s.enviarLogo('m1', Face.frente, img.encodePng(img.Image(width: 2400, height: 600)..clear(img.ColorRgb8(210, 210, 210))), 'l.png');
      final prefs = await SharedPreferences.getInstance(), antes = prefs.getKeys().length;
      Future<num> canto(double tol) async {
        final im = img.decodePng((await s.previaLogo(l.copy()..tolerancia = tol)).png)!;
        expect((im.width, im.height), (1200, 300));
        return im.getPixel(0, 0).a;
      }

      expect((await canto(5), await canto(30)), (255, 0));
      expect(prefs.getKeys().length, antes);
      expect(l.pxLargura, 2400);
      await fim(s);
    });

    test('salva e responde o orçamento', () async {
      final s = await socio();
      expect(await s.salvarOrcamento(Mockup(id: 'm1'), cliente: 'Ana'), isNull); // sem peças
      final p = await s.salvarOrcamento(Mockup(id: 'm1', grade: {'M': 4}), cliente: 'Ana', precoUnit: 40, previewJpg: Uint8List(3));
      expect((p!.id, s.ped('m1')!.status, s.mockup('m1')!.precoUnit), ('m1', 'orcamento', 40.0));
      expect(s.mockup('m1')!.previewPath, isNotNull);
      expect(s.aprovarOrcamento('m1'), isTrue);
      expect(s.ped('m1')!.status, 'novo');
      s.recusarOrcamento('m1'); // já respondido: não muda
      expect(s.ped('m1')!.status, 'novo');
      s.excluirPedido('m1');
      expect((s.ped('m1'), s.mockup('m1')), (null, null));
      await fim(s);
    });

    // logo 400 x 400: disco preto com miolo branco cercado, fundo branco
    Uint8List arquivo() {
      final im = img.Image(width: 400, height: 400)..clear(img.ColorRgb8(255, 255, 255));
      img.fillCircle(im, x: 200, y: 200, radius: 150, color: img.ColorRgb8(0, 0, 0));
      return img.encodePng(img.fillCircle(im, x: 200, y: 200, radius: 50, color: img.ColorRgb8(255, 255, 255)));
    }

    test('toques valem na prévia e no tratamento, e refazem com a tolerância', () async {
      final s = await socio();
      final l = await s.enviarLogo('m1', Face.frente, arquivo(), 'l.png');
      num meio(Uint8List b) => img.decodePng(b)!.getPixel(200, 200).a;
      expect(meio((await s.previaLogo(l)).png), 255);
      l.toques.add((x: .5, y: .5));
      expect(meio((await s.previaLogo(l)).png), 0);
      final t = await s.tratarLogo('m1', l..tolerancia = 20);
      expect(t.toques, [(x: .5, y: .5)]);
      expect(t.tolerancia, 20);
      expect(meio((await s.repo.baixarArquivo(t.tratadoPath!))!), 0);
      final d = await s.tratarLogo('m1', t.copy()..toques.removeLast());
      expect(meio((await s.repo.baixarArquivo(d.tratadoPath!))!), 255);
      await fim(s);
    });

    test('ponta a ponta: logo, orçamento, aprovar, venda e programação', () async {
      final s = await socio();
      s.seed();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      final l = await s.enviarLogo('m1', Face.frente, arquivo(), 'l.png');
      final m = Mockup(id: 'm1', grade: {'M': 10}, logos: [l]);
      final p = await s.salvarOrcamento(m, cliente: 'Ana', prazo: ymd(addDays(agoraMs(), 5)));
      final sugerido = s.orcamentoDe(m).precoSugeridoUnit;
      FinCtx f() => FinCtx(s.estado, s.finDespesas, s.finVendas, s.finCustos, s.finParams);
      s.programar();
      expect((p!.ativo, s.ops.length, s.contexto().fim.length, todosMarcos(s.pedidos, s.marcos).length, linhasPedidos(f()).length, s.finVendas.length), (false, 0, 0, 0, 0, 0));
      expect((sugerido > 0, s.mockup('m1')!.precoUnit), (true, sugerido)); // 0 virou o sugerido do momento

      // os custos sobem depois: o combinado não muda
      s.putFinParams(FinParams({'filmeRm': 99.0, 'custoPecaPadrao': 60.0}));
      expect(s.orcamentoDe(s.mockup('m1')!).precoSugeridoUnit, greaterThan(sugerido));
      final o = s.orcamentoDe(s.mockup('m1')!);
      expect(s.aprovarOrcamento('m1'), isTrue);
      expect((s.ped('m1')!.status, s.finVendas.single.id, s.finVendas.single.precoUnit), ('novo', 'm1', sugerido));
      final linha = linhasPedidos(f()).single;
      expect((linha.receita, linha.r!.custoTotal, linha.r!.lucro), (o.total, o.custoTotal, o.lucro));
      // segundo clique: não duplica nem troca o que foi ajustado na venda
      s.put(Col.finVendas, s.finVendas.single..desconto = 5);
      expect(s.aprovarOrcamento('m1'), isFalse);
      expect((s.finVendas.length, s.finVendas.single.desconto), (1, 5));
      s.programar();
      expect(s.ops.where((x) => x.pedidoId == 'm1'), isNotEmpty);
      expect(s.ped('m1')!.status, 'programado');
      expect(jsonEncode([for (final x in s.pedidos) x.toJson(), for (final x in s.ops) x.toJson()]).toLowerCase(), isNot(contains('preco')));
      expect(await s.salvarOrcamento(m, cliente: 'Ana'), isNull); // já respondido
      await fim(s);
    });

    test('recusar e reabrir volta para orçamento; aprovado e cancelado não', () async {
      final s = await socio();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      await s.salvarOrcamento(Mockup(id: 'm1', grade: {'M': 4}), cliente: 'Ana', precoUnit: 40);
      s.reabrirOrcamento('m1');
      expect(s.ped('m1')!.status, 'orcamento');
      s.recusarOrcamento('m1');
      expect((s.ped('m1')!.status, s.orcamentoRecusado(s.ped('m1')!), s.finVendas.length), ('cancelado', true, 0));
      expect(s.aprovarOrcamento('m1'), isFalse);
      s.reabrirOrcamento('m1');
      expect(s.ped('m1')!.status, 'orcamento');
      expect(s.aprovarOrcamento('m1'), isTrue);
      s.cancelarPedido('m1');
      expect(s.orcamentoRecusado(s.ped('m1')!), isFalse);
      s.reabrirOrcamento('m1');
      expect(s.ped('m1')!.status, 'cancelado');
      await fim(s);
    });

    test('arquivos: some só o que ninguém usa', () async {
      final s = await socio();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      Future<bool> tem(String? p) async => await s.repo.baixarArquivo(p!) != null;
      final a = await s.enviarLogo('m1', Face.frente, arquivo(), 'l.png');
      final b = await s.tratarLogo('m1', a..tolerancia = 20);
      await s.salvarOrcamento(Mockup(id: 'm1', grade: {'M': 4}, logos: [b]), cliente: 'Ana', previewJpg: Uint8List(3));
      final previa = s.mockup('m1')!.previewPath;
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect([await tem(b.origemPath), await tem(b.tratadoPath), await tem(previa), await tem(a.tratadoPath)], [true, true, true, false]);

      // outro mockup salvo usa o mesmo original: não pode sumir
      s.put(Col.mockups, Mockup(id: 'm2', logos: [LogoMockup(face: Face.frente, origemPath: b.origemPath)]));
      final c = await s.enviarLogo('m1', Face.frente, arquivo(), 'novo.png');
      s.descartarMockup('m1'); // ainda sem salvar: só o que é novo sai
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect([await tem(c.origemPath), await tem(b.origemPath), await tem(b.tratadoPath)], [false, true, true]);
      final d = await s.enviarLogo('m1', Face.frente, arquivo(), 'novo.png');
      await s.salvarOrcamento(s.mockup('m1')!.copy()..logos = [d], cliente: 'Ana');
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect([await tem(d.origemPath), await tem(d.tratadoPath), await tem(previa), await tem(b.tratadoPath), await tem(b.origemPath)], [true, true, true, false, true]);
      s.excluirPedido('m1');
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect([await tem(d.origemPath), await tem(previa), await tem(b.origemPath)], [false, false, true]);
      await fim(s);
    });

    test('banco falhou ao salvar: devolve null e não apaga arquivo nenhum', () async {
      SharedPreferences.setMockInitialValues({'pcp-dtf:papel': 'socio'});
      final repo = _RepoFalho(await SharedPreferences.getInstance()), s = AppState(repo), msgs = <String>[];
      s.onToast = msgs.add;
      await Future<void>.delayed(const Duration(milliseconds: 20));
      final a = await s.enviarLogo('m1', Face.frente, arquivo(), 'l.png');
      final b = await s.tratarLogo('m1', a);
      repo.falha = true;
      expect(await s.salvarOrcamento(Mockup(id: 'm1', grade: {'M': 4}, logos: [b]), cliente: 'Ana'), isNull);
      expect((s.ped('m1'), s.mockup('m1'), msgs.last.startsWith('Não foi possível')), (null, null, true));
      expect(await repo.baixarArquivo(a.tratadoPath!), isNotNull);
      await fim(s);
    });

    test('orçamento não vira venda nem entra na produção pelas ações', () async {
      final s = await socio();
      s.seed();
      s.put(Col.produtos, Produto(id: 'pr', nome: 'Camiseta', precoVenda: 45));
      final p = Pedido(id: 'o1', codigo: 'P-0001', pecas: 10, produtoId: 'pr', status: 'orcamento', aplicacoes: [Aplicacao('Frente', 25, 30)], prazo: '2020-01-01', criadoEm: agoraMs());
      s.salvarPedido(p);
      expect(s.finVendas, isEmpty);
      s.programar();
      expect(s.ops, isEmpty);
      expect(s.contexto().fim, isEmpty);
      final op = Op(id: 'x', pedidoId: 'o1', etapaId: s.etapas.first.id, seq: 0, inicio: agoraMs(), fim: agoraMs() + kMin, duracaoMin: 1, cargaOperador: 1);
      s.put(Col.ops, op);
      expect(s.iniciarOp('x'), '');
      s.moverOp('x', null, 0);
      expect((s.ops.single.status, s.ops.single.inicio, s.ped('o1')!.status), ('planejada', op.inicio, 'orcamento'));
      s.salvarPedido(p.copy()..status = 'novo');
      expect(s.finVendas.single.precoUnit, 45);
      await fim(s);
    });
  });

  test('orçamento fica fora de programação, marcos, estoque e financeiro até virar novo', () {
    final agora = DateTime(2027, 1, 4, 7).millisecondsSinceEpoch;
    final e = estadoInicial();
    final ex = est.estoqueExemplo(agora);
    e.itensEstoque = ex.itens;
    e.movimentos = ex.movimentos;
    final p = Pedido(
        id: 'o1',
        codigo: 'P-1',
        pecas: 500,
        status: 'orcamento',
        prazo: '2027-01-05',
        aplicacoes: [Aplicacao('Frente', 28, 30)],
        materiais: [MaterialPedido('it_cam_pre_m', 500)],
        marcos: [MarcoPedido(id: 'k', tipoId: 'entrega', data: '2027-01-05')],
        criadoEm: agora);
    e.pedidos = [p];
    final f = FinCtx(e, [], [], [], FinParams());
    List<Object> visto() => [
          programar(e, agora).ops.isNotEmpty,
          programar(e, agora).atrasados.isNotEmpty,
          todosMarcos(e.pedidos, []).isNotEmpty,
          est.saldos(e).any((s) => s.reservado > 0),
          est.faltasPedido(e, 'o1').isNotEmpty,
          linhasPedidos(f).isNotEmpty,
        ];
    expect(visto(), everyElement(isFalse));
    // op travada que sobrou não segura a máquina
    e.ops = [Op(id: 'x', pedidoId: 'o1', etapaId: e.etapas[1].id, seq: 1, inicio: agora + 3600000, fim: agora + 7200000, duracaoMin: 60, cargaOperador: 1, travada: true)];
    expect(programar(e, agora).ops, isEmpty);
    e.ops = [];
    p.status = 'novo';
    expect(visto(), everyElement(isTrue)); // o mesmo pedido, aprovado, aparece em tudo
    expect((kAtivos.contains('orcamento'), kStatusPedido['orcamento']), (false, 'Orçamento'));
  });

  test('cliente traz a peça zera a peça no Financeiro', () {
    final e = estadoInicial();
    final p = pedidoDoMockup(Mockup(id: 'p1', grade: {'M': 10}, clienteTrazPeca: true, logos: [aplicarAtalho(logo(), kAtalhos[1])]), codigo: 'P-1', criadoEm: 1);
    expect(Pedido.fromJson(p.toJson()).clienteTrazPeca, isTrue);
    expect(Pedido.fromJson({'id': 'velho'}).clienteTrazPeca, isFalse);
    e.pedidos = [p.copy()..status = 'novo'];
    final f = FinCtx(e, [], [], [], FinParams());
    final l = linhasPedidos(f).single;
    expect((l.c.pecaBase, l.c.origemPeca), (0, 'cliente'));
    final padrao = calcular(f, p.copy()..clienteTrazPeca = false);
    expect(padrao.pecaBase, 10 * f.pr.n('custoPecaPadrao'));
    expect((padrao.pecaBase > 0, padrao.origemPeca), (true, 'padrao'));
    expect(calcular(f, p, pecaCusto: 20).pecaBase, 200); // valor forçado continua valendo
  });

  group('orçar', () {
    FinCtx ctx() => FinCtx(estadoInicial(), [], [], [], FinParams());
    Mockup mk(int n, {bool traz = false, double preco = 0}) => Mockup(
        id: 'p1', grade: {'M': n ~/ 2, 'G': n - n ~/ 2}, clienteTrazPeca: traz, precoUnit: preco, logos: [aplicarAtalho(logo(4000, 3000), kAtalhos[1]), aplicarAtalho(logo(4000, 4000), kAtalhos[3])]);

    for (final n in [10, 60]) {
      for (final traz in [false, true]) {
        test('$n peças${traz ? ', cliente traz a peça' : ''}: igual ao Financeiro depois de aprovar', () {
          final f0 = ctx(), m = mk(n, traz: traz), o = orcar(f0, m);
          final p = pedidoDoMockup(m, codigo: 'P-1', criadoEm: 1)..status = 'novo';
          final f = FinCtx(f0.e..pedidos = [p], [], [FinVenda(id: 'p1', precoUnit: o.precoUnit)], [], f0.pr);
          final l = linhasPedidos(f).single;
          final (mn, mx) = faixaMercado(f.pr, n);
          expect((o.pecas, o.metrosFilme, o.minutosImpressao, o.minutosTotal), (l.c.pecas, l.c.metros, l.c.minImp, l.c.minTotal));
          expect((o.total, o.custoTotal, o.lucro), (l.receita, l.r!.custoTotal, l.r!.lucro));
          expect((o.precoSugeridoUnit, o.precoUnit), (r2(l.c.precoUnit), r2(l.c.precoUnit)));
          expect((o.mercadoMin, o.mercadoMax, o.foraDaFaixa), (mn, mx, o.precoUnit < mn || o.precoUnit > mx));
          expect(l.c.pecaBase, traz ? 0 : n * f.pr.n('custoPecaPadrao'));
          expect(o.metrosFilme, demanda(p, f.e.config).metrosFilme);
        });
      }
    }

    test('preço: o digitado vale mais que o do mockup, que vale mais que o sugerido', () {
      expect(orcar(ctx(), mk(10, preco: 40), precoUnit: 33).precoUnit, 33);
      expect(orcar(ctx(), mk(10, preco: 40), precoUnit: 0).precoUnit, 40);
      expect(orcar(ctx(), mk(10), precoUnit: 0).precoUnit, orcar(ctx(), mk(10)).precoSugeridoUnit);
    });

    test('sem peças ou sem logo não quebra', () {
      for (final m in [Mockup(id: 'x'), Mockup(id: 'x', grade: {'M': 3}), Mockup(id: 'x', logos: [aplicarAtalho(logo(), kAtalhos[1])])]) {
        final o = orcar(ctx(), m);
        for (final v in [o.metrosFilme, o.minutosTotal, o.custoTotal, o.precoSugeridoUnit, o.precoUnit, o.total, o.lucro]) {
          expect(v.isFinite, isTrue);
        }
        expect(o.avisos.any((a) => a.contains('quantidade')), m.pecas == 0);
        expect(o.avisos.any((a) => a.contains('Nenhum logo')), m.logos.isEmpty);
      }
    });

    test('avisos', () {
      Mockup costas(Map<String, int> g, {int px = 4000}) => Mockup(id: 'x', grade: g, logos: [aplicarAtalho(logo(px, px), kAtalhos[2])]);
      String av(Mockup m, [double? preco]) => orcar(ctx(), m, precoUnit: preco).avisos.join('|');
      expect(av(costas({'PP': 1, 'P': 2, 'M': 9})), contains('Logo das costas (28 cm) pode não caber em PP e P.'));
      expect(av(costas({'P': 0, 'M': 9})), isNot(contains('caber'))); // só tamanhos com peças
      expect(av(costas({'P': 1})), contains('caber em P.'));
      expect(av(costas({'M': 9}, px: 1000)), contains('com 91 DPI: pode sair borrado. Reduza para até 16,9 cm'));
      expect(av(costas({'M': 9})), isNot(contains('DPI')));
      expect(av(costas({'M': 9}), 5), allOf(contains('abaixo do custo'), contains('abaixo da faixa')));
      expect(av(costas({'M': 9}), 200), allOf(contains('acima da faixa'), isNot(contains('custo'))));
      expect(kLarguraMaxLogoCm.keys, kTamanhos);
    });
  });

  test('texto e link do WhatsApp', () {
    final m = Mockup(id: 'x', corId: 'azul-royal', grade: {'P': 2, 'M': 5, 'G': 3}, clienteTrazPeca: true, logos: [aplicarAtalho(logo(1000, 500), kAtalhos[1])]);
    final o = orcar(FinCtx(estadoInicial(), [], [], [], FinParams()), m, precoUnit: 45);
    final t = textoWhatsApp(m, o, cliente: 'Ana', codigo: 'P-0007', prazo: '2027-01-15', validade: '2027-01-10').replaceAll('\u00a0', ' ');
    for (final x in ['Olá, Ana!', 'P-0007', '10 camisetas, cor azul royal', '2 P, 5 M e 3 G', 'na frente: 25 x 12,5 cm', 'fornecidas por você', r'Preço por peça: R$ 45,00', r'Total: R$ 450,00', 'entrega: 15/01/2027', 'até 10/01/2027']) {
      expect(t, contains(x));
    }
    expect(t.toLowerCase(), isNot(matches(RegExp('custo|lucro|dpi|dtf|filme|margem|mercado'))));
    final curto = textoWhatsApp(Mockup(id: 'x', grade: {'M': 1}), o);
    expect(curto, isNot(matches(RegExp('null|Prazo|válido|Estampa|fornecidas'))));

    for (final tel in ['(15) 99999-1234', '015 99999-1234', '+55 15 99999-1234', '5515999991234']) {
      expect(linkWhatsApp(tel, 'a & b'), 'https://wa.me/5515999991234?text=a%20%26%20b', reason: tel);
    }
    expect(linkWhatsApp('(55) 99999-1234', ''), 'https://wa.me/5555999991234?text='); // DDD 55
    expect(linkWhatsApp(null, 'oi'), 'https://wa.me/?text=oi');
    expect(linkWhatsApp('9999', 'oi'), 'https://wa.me/?text=oi');
    expect(Uri.parse(linkWhatsApp('', t)).queryParameters['text'], t);
  });
}

class _RepoFalho extends LocalRepo {
  bool falha = false;
  _RepoFalho(super.prefs);
  @override
  Future<void> salvar(String col, String id, Map<String, dynamic> doc) => falha ? Future.error('sem internet') : super.salvar(col, id, doc);
}
