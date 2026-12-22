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
        LogoMockup(face: Face.frente, origemPath: 'p1/a.jpg', tratadoPath: 'p1/a.png', pxLargura: 1200, pxAltura: 800, fundoRemovido: false, tolerancia: 20, limpezaBordaPx: 0, xCm: 13.5, yCm: 16, larguraCm: 25, alturaCm: 16.7),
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
      s.aprovarOrcamento('m1');
      expect(s.ped('m1')!.status, 'novo');
      s.recusarOrcamento('m1'); // já respondido: não muda
      expect(s.ped('m1')!.status, 'novo');
      s.excluirPedido('m1');
      expect((s.ped('m1'), s.mockup('m1')), (null, null));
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
}
