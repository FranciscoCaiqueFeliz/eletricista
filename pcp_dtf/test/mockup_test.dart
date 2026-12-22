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
      // desenho de 201 x 101 px numa folha de 400 x 200: valem os pixels da tinta (mais 1 de folga)
      expect((l.face, l.larguraCm), (Face.costas, 28.0));
      expect(l.pxLargura, closeTo(203, 2));
      expect(l.pxAltura, closeTo(103, 2));
      expect(l.alturaCm, closeTo(28 * l.pxAltura / l.pxLargura, 1e-9));
      expect(l.dpi, closeTo(l.pxLargura / (28 / 2.54), 1e-6));
      expect(await s.repo.baixarArquivo(l.origemPath!), jpg);
      Future<img.Image> png(LogoMockup l) async => img.decodePng((await s.repo.baixarArquivo(l.tratadoPath!))!)!;
      expect(((await png(l)).width, (await png(l)).height), (l.pxLargura, l.pxAltura));

      final m = await s.tratarLogo('m1', l.copy()..fundoRemovido = false);
      expect(m.tratadoPath, isNot(l.tratadoPath));
      expect((m.origemPath, m.fundoRemovido, m.recorte), (l.origemPath, false, kImagemInteira));
      expect((m.pxLargura, m.pxAltura, (await png(m)).getPixel(0, 0).a), (400, 200, 255)); // manter fundo não recorta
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
      await Future<void>.delayed(const Duration(milliseconds: 20)); // sem a lista de pedidos não salva
      expect(await s.salvarOrcamento(Mockup(id: 'm1'), cliente: 'Ana'), isNull); // sem peças
      final p = await s.salvarOrcamento(Mockup(id: 'm1', grade: {'M': 4}), cliente: 'Ana', precoUnit: 40, previewJpg: Uint8List(3));
      expect((p!.id, s.ped('m1')!.status, s.mockup('m1')!.precoUnit), ('m1', 'orcamento', 40.0));
      expect(s.mockup('m1')!.previewPath, isNotNull);
      expect(await s.aprovarOrcamento('m1'), isTrue);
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

    group('recorte rente à tinta', () {
      // folha de 1000 x 600; traço preto de 500 x 120 em (300, 100) e uma marca cinza clara longe, em (850..900, 500..550)
      Uint8List folha() {
        final im = img.Image(width: 1000, height: 600)..clear(img.ColorRgb8(255, 255, 255));
        img.fillRect(im, x1: 300, y1: 100, x2: 799, y2: 219, color: img.ColorRgb8(0, 0, 0));
        return img.encodePng(img.fillRect(im, x1: 850, y1: 500, x2: 899, y2: 549, color: img.ColorRgb8(200, 200, 200)));
      }

      /// Onde cai na camiseta o ponto (x, y) da folha original, em cm.
      (double, double) cm(LogoMockup l, double x, double y) => (
            l.xCm + (x / 1000 - l.recorte.x) / l.recorte.largura * l.larguraCm,
            l.yCm + (y / 600 - l.recorte.y) / l.recorte.altura * l.alturaCm,
          );
      void mesmoLugar(LogoMockup a, LogoMockup b) {
        for (final (x, y) in [(300.0, 100.0), (800.0, 220.0)]) {
          final (ax, ay) = cm(a, x, y);
          final (bx, by) = cm(b, x, y);
          expect(bx, closeTo(ax, .06));
          expect(by, closeTo(ay, .06));
        }
      }

      test('atalho vale para a tinta e retratar não tira o desenho do lugar', () async {
        final s = await socio();
        var l = await s.enviarLogo('m1', Face.frente, folha(), 'f.png');
        expect(l.larguraCm, 25);
        expect(l.pxLargura, closeTo(601, 3)); // do traço até a marca
        l = prenderNaArea(l
          ..larguraCm = 12
          ..xCm = 20 // a folha inteira (20 x 12 cm) também cabe aqui
          ..yCm = 20);
        final antes = l.toJson().toString();
        final sem = await s.tratarLogo('m1', l.copy()..tolerancia = 25); // a marca some: recorte menor
        expect(sem.pxLargura, closeTo(501, 3));
        expect(sem.larguraCm, closeTo(10, .1));
        expect(sem.dpi, closeTo(l.dpi, 1)); // mesma escala, mesmo DPI
        mesmoLugar(l, sem);
        final tudo = await s.tratarLogo('m1', sem.copy()..fundoRemovido = false);
        expect((tudo.recorte, tudo.pxLargura), (kImagemInteira, 1000));
        mesmoLugar(l, tudo);
        final volta = await s.tratarLogo('m1', tudo.copy()
          ..fundoRemovido = true
          ..tolerancia = 12);
        mesmoLugar(l, volta);
        expect(volta.larguraCm, closeTo(12, .01));
        expect(l.toJson().toString(), antes);
        expect(LogoMockup.fromJson(jsonDecode(jsonEncode(sem.toJson())) as Map<String, dynamic>).recorte, sem.recorte);

        // a pessoa moveu enquanto tratava: vale a posição nova
        final movido = l.copy()..xCm = 24;
        mesmoLugar(movido, movido.copy()..usarTratamento(sem));

        // toque em fração da folha original, mesmo com o PNG recortado; prévia inteira
        final toque = await s.tratarLogo('m1', l.copy()..toques.add((x: .875, y: .875)));
        expect(toque.pxLargura, closeTo(501, 3));
        mesmoLugar(l, toque);
        final p = img.decodePng((await s.previaLogo(toque)).png)!;
        expect((p.width, p.height, p.getPixel(875, 525).a, p.getPixel(500, 150).a), (1000, 600, 0, 255));
        await fim(s);
      });

      test('todo apagado não quebra e volta ao mesmo lugar', () async {
        final s = await socio();
        final msgs = <String>[];
        s.onToast = msgs.add;
        final l = await s.enviarLogo('m1', Face.frente, folha(), 'f.png');
        final nada = await s.tratarLogo('m1', l.copy()..toques.addAll([(x: .5, y: .25), (x: .875, y: .875)]));
        expect((nada.larguraCm, nada.pxLargura, msgs.last.contains('todo apagado')), (l.larguraCm, l.pxLargura, true));
        expect(img.decodePng((await s.repo.baixarArquivo(nada.tratadoPath!))!)!.every((p) => p.a == 0), isTrue);
        mesmoLugar(l, await s.tratarLogo('m1', nada.copy()..toques.clear()));

        final branco = await s.enviarLogo('m2', Face.frente, img.encodePng(img.Image(width: 80, height: 40)..clear(img.ColorRgb8(255, 255, 255))), 'b.png');
        expect((branco.pxLargura, branco.pxAltura, branco.larguraCm, branco.alturaCm), (80, 40, 25, 12.5));
        await fim(s);
      });

      test('na beira da área o logo inteiro encolhe para caber', () {
        final l = aplicarAtalho(logo(500, 120), kAtalhos[1])..recorte = (x: .3, y: .2, largura: .5, altura: .2);
        l.usarTratamento(logo(1000, 600));
        dentro(l);
      });
    });

    test('toques valem na prévia e no tratamento, e refazem com a tolerância', () async {
      final s = await socio();
      final l = await s.enviarLogo('m1', Face.frente, arquivo(), 'l.png');
      num meio(Uint8List b) {
        final im = img.decodePng(b)!;
        return im.getPixel(im.width ~/ 2, im.height ~/ 2).a;
      }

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
      expect(await s.aprovarOrcamento('m1'), isTrue);
      expect((s.ped('m1')!.status, s.finVendas.single.id, s.finVendas.single.precoUnit), ('novo', 'm1', sugerido));
      final linha = linhasPedidos(f()).single;
      expect((linha.receita, linha.r!.custoTotal, linha.r!.lucro), (o.total, o.custoTotal, o.lucro));
      // segundo clique: não duplica nem troca o que foi ajustado na venda
      s.put(Col.finVendas, s.finVendas.single..desconto = 5);
      expect(await s.aprovarOrcamento('m1'), isFalse);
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
      expect(await s.aprovarOrcamento('m1'), isFalse);
      s.reabrirOrcamento('m1');
      expect(s.ped('m1')!.status, 'orcamento');
      expect(await s.aprovarOrcamento('m1'), isTrue);
      s.cancelarPedido('m1');
      expect(s.orcamentoRecusado(s.ped('m1')!), isFalse);
      s.reabrirOrcamento('m1');
      expect(s.ped('m1')!.status, 'cancelado');
      await fim(s);
    });

    test('aprovar com falha no banco não aprova; a nova tentativa usa o preço de agora', () async {
      SharedPreferences.setMockInitialValues({});
      final repo = _RepoFalho(await SharedPreferences.getInstance());
      await repo.entrar(email: '', senha: '', papelDemo: Papel.socio);
      final s = AppState(repo);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      final m = Mockup(id: 'm1', grade: {'M': 10});
      await s.salvarOrcamento(m, cliente: 'Ana', precoUnit: 40);
      repo.naoSalva = Col.finVendas;
      expect(await s.aprovarOrcamento('m1'), isFalse);
      expect((s.ped('m1')!.status, s.finVendas.length), ('orcamento', 0));
      repo.naoSalva = Col.pedidos; // a venda grava, o pedido não
      expect(await s.aprovarOrcamento('m1'), isFalse);
      expect(s.ped('m1')!.status, 'orcamento');
      repo.naoSalva = null;
      await s.salvarOrcamento(m, cliente: 'Ana', precoUnit: 55);
      // toque duplo: só um aprova
      expect(await Future.wait([s.aprovarOrcamento('m1'), s.aprovarOrcamento('m1')]), [true, false]);
      expect((s.ped('m1')!.status, s.finVendas.single.precoUnit), ('novo', 55.0));
      await fim(s);
    });

    test('demonstração: logo que passa da cota avisa, guarda cópia menor e não finge que salvou', () async {
      final ruido = img.Image(width: 1600, height: 1600, numChannels: 3);
      var n = 7;
      for (final p in ruido) {
        n = (n * 1103515245 + 12345) & 0x7fffffff;
        p.setRgb(n >> 8 & 255, n >> 16 & 255, n >> 12 & 255);
      }
      final grande = img.encodeJpg(ruido, quality: 95);
      Future<(AppState, LocalRepo)> abrir(int cota) async {
        SharedPreferences.setMockInitialValues({});
        final repo = LocalRepo(_PrefsCota(await SharedPreferences.getInstance(), cota));
        await repo.entrar(email: '', senha: '', papelDemo: Papel.socio);
        await Future<void>.delayed(const Duration(milliseconds: 20));
        return (AppState(repo), repo);
      }

      // cabe só a cópia menor
      final (s, r) = await abrir(grande.length);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      await r.subirArquivo('m1/a.jpg', grande, contentType: 'image/jpeg');
      expect(r.guardado('m1/a.jpg'), Guarda.reduzido);
      expect(await r.baixarArquivo('m1/a.jpg'), grande); // nesta sessão vale o inteiro
      final volta = img.decodeImage((await LocalRepo(r.prefs).baixarArquivo('m1/a.jpg'))!)!; // recarregou
      expect(volta.width, lessThanOrEqualTo(1200));
      final m = Mockup(id: 'm1', grade: {'M': 2}, logos: [logo()..origemPath = 'm1/a.jpg']);
      expect(s.avisoGuarda(m), contains('cópia menor'));
      expect(await s.salvarOrcamento(m, cliente: 'Ana', precoUnit: 40), isNotNull);
      expect(s.avisoGuarda(s.mockup('m1')!), contains('cópia menor'));
      // abriu espaço: passa a caber inteiro e o aviso some
      (r.prefs as _PrefsCota).cota = grande.length * 3;
      await r.apagarArquivos(['m1/outro.jpg']);
      expect(s.avisoGuarda(m), isNull);
      await fim(s);

      // não cabe nada: avisa que some, e o orçamento que não coube não aparece como salvo
      final (s2, r2) = await abrir(60);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      await r2.subirArquivo('m1/a.jpg', grande, contentType: 'image/jpeg');
      expect(s2.avisoGuarda(m), contains('sumir'));
      expect(await LocalRepo(r2.prefs).baixarArquivo('m1/a.jpg'), isNull);
      expect(await s2.salvarOrcamento(m, cliente: 'Ana', precoUnit: 40), isNull);
      expect((s2.ped('m1'), s2.mockup('m1')), (null, null));
      await fim(s2);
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

    test('mockups não leram: orçamento continua reconhecido e não escapa do Aprovar', () async {
      SharedPreferences.setMockInitialValues({'pcp-dtf:papel': 'socio'});
      final prefs = await SharedPreferences.getInstance(), um = AppState(LocalRepo(prefs));
      await Future<void>.delayed(const Duration(milliseconds: 20));
      for (final id in ['aberto', 'recusado', 'cancelado']) {
        await um.salvarOrcamento(Mockup(id: id, grade: {'M': 4}), cliente: 'Ana', precoUnit: 40);
      }
      um.recusarOrcamento('recusado');
      expect(await um.aprovarOrcamento('cancelado'), isTrue);
      um.cancelarPedido('cancelado');
      await fim(um);

      final repo = _RepoFalho(prefs)..naoLe.addAll([Col.mockups, Col.finVendas]);
      final s = AppState(repo), msgs = <String>[];
      s.onToast = msgs.add;
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect((s.leu(Col.pedidos), s.falhouAoLer(Col.pedidos), s.leu(Col.mockups), s.falhouAoLer(Col.mockups), s.carregado.contains(Col.mockups)), (true, false, false, true, true));
      expect(s.falhouAoLer('nunca pedida'), isFalse);
      expect([for (final id in ['aberto', 'recusado', 'cancelado']) s.orcamentoRecusado(s.ped(id)!)], [false, true, false]);
      expect(await s.aprovarOrcamento('aberto'), isFalse);
      expect(msgs.last, contains('Não foi possível ler os mockups'));
      for (final id in ['aberto', 'recusado']) {
        final p = s.ped(id)!, era = p.status;
        expect(s.copiaDoPedido(p), isNull);
        expect(s.salvarPedido(p.copy()), isFalse);
        expect(s.salvarPedido(p.copy()..status = 'novo'), isFalse);
        // a cópia feita à mão, como a tela fazia, também não passa
        expect(s.salvarPedido(Pedido.fromJson({...p.toJson(), 'id': 'copia', 'status': 'novo'})), isFalse);
        s.put(Col.pedidos, p.copy()..status = 'novo');
        expect((s.ped(id)!.status, s.ped('copia')), (era, null));
      }
      s.reabrirPedido('recusado');
      s.reabrirPedido('cancelado');
      s.reabrirPedido('aberto');
      expect([for (final id in ['aberto', 'recusado', 'cancelado']) s.ped(id)!.status], ['orcamento', 'orcamento', 'novo']);
      final c = s.copiaDoPedido(s.ped('cancelado')!)!;
      expect((c.deMockup, c.aprovado, c.status, c.codigo, c.id != 'cancelado'), (false, false, 'novo', 'P-0004', true));
      expect(s.salvarPedido(c), isTrue);
      await fim(s);
    });

    test('formulário aberto antes do Aprovar não desfaz a aprovação', () async {
      final s = await socio();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      await s.salvarOrcamento(Mockup(id: 'm1', grade: {'M': 4}), cliente: 'Ana', precoUnit: 40);
      final velho = s.ped('m1')!.copy();
      expect(await s.aprovarOrcamento('m1'), isTrue);
      expect(s.salvarPedido(velho), isFalse);
      expect((s.ped('m1')!.status, s.ped('m1')!.aprovado), ('novo', true));
      expect(s.salvarPedido(s.ped('m1')!.copy()..obs = 'x'), isTrue); // aprovado: edita normal
      // gravado antes da marca existir
      expect(Pedido.fromJson({'id': 'v', 'status': 'orcamento'}).orcamentoPendente, isTrue);
      expect(Pedido.fromJson({'id': 'v', 'status': 'cancelado'}).orcamentoPendente, isFalse);
      await fim(s);
    });

    test('salvou pela metade: Aprovar recusa até salvar de novo', () async {
      SharedPreferences.setMockInitialValues({'pcp-dtf:papel': 'socio'});
      final repo = _RepoFalho(await SharedPreferences.getInstance()), s = AppState(repo), msgs = <String>[];
      s.onToast = msgs.add;
      await Future<void>.delayed(const Duration(milliseconds: 20));
      Mockup mk() => Mockup(id: 'm1', grade: {'M': 4}, logos: [aplicarAtalho(logo(), kAtalhos[1])]);
      final mudancas = <void Function(Mockup)>[
        (m) => m.grade = {'M': 9},
        (m) => m.grade = {'G': 4}, // mesmas peças, outra grade
        (m) => m.corId = 'preto',
        (m) => m.logos = [aplicarAtalho(logo(), kAtalhos[0])],
        (m) => m.logos = [],
        (m) => m.clienteTrazPeca = true,
      ];
      for (final muda in mudancas) {
        final base = mk()..corId = 'branco', novo = base.copy();
        muda(novo);
        expect(await s.salvarOrcamento(base, cliente: 'Ana', precoUnit: 40), isNotNull);
        repo.naoSalva = Col.pedidos;
        expect(await s.salvarOrcamento(novo, cliente: 'Ana', precoUnit: 30), isNull);
        repo.naoSalva = null;
        expect((s.mockup('m1')!.precoUnit, pedidoConfere(s.ped('m1')!, s.mockup('m1')!)), (30, false));
        expect(await s.aprovarOrcamento('m1'), isFalse);
        expect((s.ped('m1')!.status, s.finVendas.length, msgs.last.contains('toque em Salvar orçamento')), ('orcamento', 0, true));
      }
      final ultimo = s.mockup('m1')!.copy();
      expect(await s.salvarOrcamento(ultimo, cliente: 'Ana', precoUnit: 30), isNotNull);
      expect(await s.aprovarOrcamento('m1'), isTrue);
      expect((s.finVendas.single.precoUnit, s.ped('m1')!.clienteTrazPeca), (30, true));
      await fim(s);
    });

    test('código do texto é o código salvo, mesmo com pedido novo no meio', () async {
      SharedPreferences.setMockInitialValues({'pcp-dtf:papel': 'socio'});
      final repo = _RepoFalho(await SharedPreferences.getInstance()), s = AppState(repo), msgs = <String>[];
      s.onToast = msgs.add;
      final m = Mockup(id: 'm1', grade: {'M': 4});
      expect((s.codigoDoMockup('m1'), msgs.length), (null, 1)); // pedidos ainda não chegaram
      expect(await s.salvarOrcamento(m, cliente: 'Ana'), isNull);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect((s.codigoDoMockup('m1'), s.codigoDoMockup('m1'), s.proxCodigo()), ('P-0001', 'P-0001', 'P-0002'));
      s.salvarPedido(Pedido(id: 'x', codigo: s.proxCodigo(), cliente: 'Bia', criadoEm: 1));
      expect((await s.salvarOrcamento(m, cliente: 'Ana'))!.codigo, 'P-0001');
      expect((s.codigoDoMockup('m1'), s.proxCodigo()), ('P-0001', 'P-0003'));

      // não salvou e outro aparelho pegou o número: o próximo texto sai com um livre, e é ele que grava
      final m2 = Mockup(id: 'm2', grade: {'M': 4});
      expect(s.codigoDoMockup('m2'), 'P-0003');
      repo.naoSalva = Col.pedidos;
      expect(await s.salvarOrcamento(m2, cliente: 'Ana'), isNull);
      repo.naoSalva = null;
      await repo.salvar(Col.pedidos, 'y', Pedido(id: 'y', codigo: 'P-0003', criadoEm: 1).toJson());
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(s.codigoDoMockup('m2'), 'P-0004');
      expect((await s.salvarOrcamento(m2, cliente: 'Ana'))!.codigo, 'P-0004');
      await fim(s);
    });

    test('orçamento não vira venda nem entra na produção pelas ações', () async {
      final s = await socio();
      s.seed();
      s.put(Col.produtos, Produto(id: 'pr', nome: 'Camiseta', precoVenda: 45));
      final p = Pedido(id: 'o1', codigo: 'P-0001', pecas: 10, produtoId: 'pr', status: 'orcamento', aplicacoes: [Aplicacao('Frente', 25, 30)], prazo: '2020-01-01', criadoEm: agoraMs());
      expect(s.salvarPedido(p), isFalse);
      s.put(Col.pedidos, p);
      expect(s.finVendas, isEmpty);
      s.programar();
      expect(s.ops, isEmpty);
      expect(s.contexto().fim, isEmpty);
      final op = Op(id: 'x', pedidoId: 'o1', etapaId: s.etapas.first.id, seq: 0, inicio: agoraMs(), fim: agoraMs() + kMin, duracaoMin: 1, cargaOperador: 1);
      s.put(Col.ops, op);
      expect(s.iniciarOp('x'), '');
      s.moverOp('x', null, 0);
      expect((s.ops.single.status, s.ops.single.inicio, s.ped('o1')!.status), ('planejada', op.inicio, 'orcamento'));
      expect(s.salvarPedido(p.copy()..status = 'novo'), isFalse);
      expect((s.finVendas.length, s.ped('o1')!.status), (0, 'orcamento'));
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
          expect((o.mercadoMin, o.mercadoMax, o.temFaixa), (mn, mx, !traz));
          expect(o.foraDaFaixa, !traz && (o.precoUnit < mn || o.precoUnit > mx));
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

    test('cliente traz a peça: sem faixa de mercado, mas avisa abaixo do custo', () {
      final o = orcar(ctx(), mk(10, traz: true)), barato = orcar(ctx(), mk(10, traz: true), precoUnit: 1);
      expect(o.precoUnit, lessThan(o.mercadoMin));
      expect((o.temFaixa, o.foraDaFaixa, o.avisos.join().contains('faixa')), (false, false, false));
      expect(barato.avisos, [contains('abaixo do custo')]);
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
      expect(av(costas({'M': 9}, px: 1000)), contains('com 91 DPI: pode sair borrado. Máximo recomendado: 8,4 cm.'));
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
  String? naoSalva; // só esta coleção
  final naoLe = <String>{};
  _RepoFalho(super.prefs);
  @override
  Stream<Map<String, Map<String, dynamic>>> ouvir(String col) => naoLe.contains(col) ? Stream.error('sem internet') : super.ouvir(col);
  @override
  Future<void> salvar(String col, String id, Map<String, dynamic> doc) => falha || col == naoSalva ? Future.error('sem internet') : super.salvar(col, id, doc);
}

/// Imita a cota do navegador: recusa a gravação que passa do total e mantém o valor antigo, como o localStorage.
class _PrefsCota implements SharedPreferences {
  final SharedPreferences p;
  int cota;
  _PrefsCota(this.p, this.cota);
  @override
  String? getString(String k) => p.getString(k);
  @override
  Future<bool> setString(String k, String v) async {
    final outros = p.getKeys().where((x) => x != k).fold(0, (a, x) => a + (p.get(x) as String).length);
    if (outros + v.length > cota) throw StateError('QuotaExceededError');
    return p.setString(k, v);
  }

  @override
  Future<bool> remove(String k) => p.remove(k);
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}
