import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:pcp_dtf/core/mockup.dart';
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

    test('envia logo, salva e responde o orçamento', () async {
      SharedPreferences.setMockInitialValues({'pcp-dtf:papel': 'socio'});
      final s = AppState(LocalRepo(await SharedPreferences.getInstance()));
      final l = await s.enviarLogo('m1', Face.costas, img.encodePng(img.Image(width: 40, height: 20)), 'logo.png');
      expect((l.face, l.pxLargura, l.pxAltura, l.larguraCm), (Face.costas, 40, 20, 28.0));
      expect(await s.repo.baixarArquivo(l.tratadoPath!), isNotNull);
      await expectLater(s.enviarLogo('m1', Face.frente, Uint8List.fromList([1, 2, 3]), 'x.gif'), throwsFormatException);

      expect(await s.salvarOrcamento(Mockup(id: 'm1'), cliente: 'Ana'), isNull); // sem peças
      final p = await s.salvarOrcamento(Mockup(id: 'm1', grade: {'M': 4}, logos: [l]), cliente: 'Ana', precoUnit: 40, previewJpg: Uint8List(3));
      expect((p!.id, s.ped('m1')!.status, s.mockup('m1')!.precoUnit), ('m1', 'orcamento', 40.0));
      expect(s.mockup('m1')!.previewPath, isNotNull);
      s.aprovarOrcamento('m1');
      expect(s.ped('m1')!.status, 'novo');
      s.recusarOrcamento('m1'); // já respondido: não muda
      expect(s.ped('m1')!.status, 'novo');
      await Future<void>.delayed(const Duration(milliseconds: 50));
      s.dispose();
    });
  });
}
