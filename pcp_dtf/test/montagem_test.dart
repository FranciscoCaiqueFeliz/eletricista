import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:pcp_dtf/core/engine.dart';
import 'package:pcp_dtf/core/filme_png.dart';
import 'package:pcp_dtf/core/mockup.dart';
import 'package:pcp_dtf/core/models.dart';
import 'package:pcp_dtf/core/montagem.dart';
import 'package:pcp_dtf/core/sha256.dart';

/// PNG com degradê e um buraco transparente, para notar giro, corte e troca.
Uint8List arte(int w, int h, [int cor = 0]) {
  final im = img.Image(width: w, height: h, numChannels: 4);
  for (final p in im) {
    final furo = (p.x - w * .3).abs() < w * .1 && (p.y - h * .3).abs() < h * .1;
    p.setRgba(p.x * 255 ~/ w, p.y * 255 ~/ h, cor, furo ? 0 : 255);
  }
  return img.encodePng(im);
}

void main() {
  final cfg = Config.padrao(), agora = DateTime(2027, 1, 4, 9).millisecondsSinceEpoch;
  Pedido ped(String id, List<Aplicacao> as, int pecas, {String? prazo, Map<String, int>? grade, String status = 'novo'}) =>
      Pedido(id: id, codigo: 'P-$id', cliente: 'Zé', pecas: pecas, aplicacoes: as, prazo: prazo, grade: grade, status: status, criadoEm: 0);
  Aplicacao ap(String local, double w, double h, {String? path, int px = 1000}) =>
      Aplicacao(local, w, h, artePath: path ?? 'a/$local.png', pxLargura: px, pxAltura: (px * h / w).round());
  Tira tiraDe(List<Pedido> ps, [Config? c]) => proporTira(null, ps, (_) => null, c ?? cfg).nova;

  void confere(Bloco b, ParamsMontagem pr) {
    var y = pr.faixaMm;
    for (final f in b.fileiras) {
      expect(f.yMm, y);
      var x = 0;
      for (final p in f.pecas) {
        expect(p.xMm, x);
        x += p.larguraMm + pr.folgaMm;
        expect(p.xMm + p.larguraMm, lessThanOrEqualTo(pr.larguraMm));
        expect(p.alturaMm, lessThanOrEqualTo(f.alturaMm));
      }
      y = f.fimMm + pr.folgaMm;
    }
    // giro igual para todas as peças do mesmo item, e a quantidade certa
    for (var i = 0; i < b.itens.length; i++) {
      final ps = [for (final f in b.fileiras) for (final p in f.pecas) if (p.item == i) p];
      expect(ps.length, b.itens[i].qtd);
      expect({for (final p in ps) p.girada}.length, lessThanOrEqualTo(1));
    }
  }

  test('SHA-256 bate com os valores de referência', () {
    expect(sha256Hex(Uint8List(0)), 'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855');
    expect(sha256Hex(ascii.encode('abc')), 'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad');
    expect(sha256Hex(ascii.encode('abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq')), '248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1');
  });

  group('itens', () {
    test('uma faixa por largura máxima, com a soma da grade e a proporção do PNG', () {
      final p = ped('1', [ap('Costas', 30, 40, px: 3000)], 10, grade: {'PP': 1, 'P': 2, 'M': 3, 'XG': 4});
      final i = itensDoPedido(p, null, cfg);
      expect(i.map((x) => (x.larguraMm, x.alturaMm, x.qtd)), [(240, 320, 1), (260, 347, 2), (285, 380, 7)]);
      expect(i.last.dpi, dpiDe(3000, 28.5)); // função do mockup
      expect(i.last.nome, 'Costas · M, XG');
    });

    test('logo menor que o limite não se divide; largura M a XG é ajustável', () {
      final p = ped('1', [ap('Costas', 30, 40)], 6, grade: {'P': 2, 'M': 4});
      expect(itensDoPedido(ped('1', [ap('Frente', 9, 9)], 6, grade: {'P': 2, 'M': 4}), null, cfg).single.qtd, 6);
      final c = cfg.copy()..montagem.larguraMaxCm = 30;
      expect(itensDoPedido(p, null, Config.fromJson(c.toJson())).map((x) => x.larguraMm), [260, 300]);
      expect(itensDoPedido(p, null, cfg).map((x) => x.larguraMm), [260, 285]);
    });

    test('grade que não bate com as peças não vale; mockup completa a arte que falta', () {
      final p = ped('1', [Aplicacao('Frente', 30, 30)], 9, grade: {'PP': 2});
      expect(itensDoPedido(p, null, cfg).map((x) => (x.larguraMm, x.qtd, x.semArte)), [(300, 9, true)]);
      final m = Mockup(id: '1', logos: [LogoMockup(face: Face.frente, tratadoPath: 'x.png', pxLargura: 100, pxAltura: 100)]);
      expect(itensDoPedido(p, m, cfg).single.artePath, 'x.png');
    });

    test('aviso de DPI: abaixo de 250 amarelo, abaixo de 200 vermelho', () {
      expect([250.0, 249.0, 200.0, 199.0].map(avisoDpi), [AvisoDpi.ok, AvisoDpi.amarelo, AvisoDpi.amarelo, AvisoDpi.vermelho]);
    });
  });

  group('bloco', () {
    test('duas artes de 285 mm com folga de 10 mm cabem na mesma fileira', () {
      final b = blocoDoPedido(ped('1', [ap('Costas', 28.5, 40)], 2), null, cfg);
      expect(b.fileiras.length, 1);
      expect(b.fileiras.single.pecas.map((p) => p.xMm), [0, 295]);
    });

    test('30 costas de 30x40: 9,30 m com folga de 10 mm e 9,19 m com 6 mm', () {
      final p = ped('1', [ap('Costas', 30, 40)], 30)..deMockup = true;
      expect(blocoDoPedido(p, null, cfg).alturaMm, 30 * 300 + 29 * 10 + 12);
      expect(demanda(p, cfg).metrosFilme, 9.30);
      expect(demanda(p, cfg.copy()..montagem.folgaMm = 6).metrosFilme, 9.19);
    });

    test('a mesma arte num pedido com grade M sai com 28,5 cm: duas por fileira, 5,85 m', () {
      final p = ped('1', [ap('Costas', 30, 40)], 30, grade: {'M': 30})..deMockup = true;
      expect(blocoDoPedido(p, null, cfg).fileiras.first.pecas.length, 2);
      expect(demanda(p, cfg).metrosFilme, 5.85); // 15 x 380 + 14 x 10 + 12
      expect(demanda(p, cfg.copy()..montagem.larguraMaxCm = 30).metrosFilme, 9.30);
    });

    test('estampa que não cabe vira problema, sem quebrar as contas', () {
      final p = ped('1', [ap('Bandeira', 70, 80), ap('Frente', 10, 10)], 2)..deMockup = true;
      final b = blocoDoPedido(p, null, cfg);
      expect(b.problemas.single, contains('não cabe no filme'));
      expect(b.pecas, 2);
      expect(demanda(p, cfg).metrosFilme, greaterThan(0));
      expect(blocoDoPedido(ped('2', [], 5), null, cfg).problemas, isNotEmpty);
    });

    test('sorteados: sem sobrepor, dentro do filme, giro por tipo e sempre igual', () {
      final r = Random(7);
      for (var k = 0; k < 150; k++) {
        final p = ped('$k', [for (var i = 0; i <= r.nextInt(6); i++) ap('A$i', 3 + r.nextInt(300) / 10, 3 + r.nextInt(400) / 10)], 1 + r.nextInt(40));
        final b = blocoDoPedido(p, null, cfg);
        confere(b, ParamsMontagem.de(cfg));
        expect(jsonEncode(blocoDoPedido(p, null, cfg).toJson()), jsonEncode(b.toJson()));
        expect(jsonEncode(Bloco.fromJson(jsonDecode(jsonEncode(b.toJson())) as Map<String, dynamic>).toJson()), jsonEncode(b.toJson()));
      }
    });

    test('peças de estoque ocupam só o vão e dá para tirar', () {
      final e = PecaEstoque('etiqueta', 'Etiqueta', 5, artePath: 'e.png', pxLargura: 600, pxAltura: 300);
      final b = blocoDoPedido(ped('1', [ap('Costas', 25, 30)], 3), null, cfg), c = comEstoque(b, [e], ParamsMontagem.de(cfg));
      expect((c.alturaMm, c.pecas), (b.alturaMm, b.pecas));
      expect(c.temEstoque, isTrue);
      for (final f in c.fileiras) {
        for (var i = 1; i < f.pecas.length; i++) {
          expect(f.pecas[i].xMm - f.pecas[i - 1].xMm - f.pecas[i - 1].larguraMm, 10);
        }
        expect(f.pecas.last.xMm + f.pecas.last.larguraMm, lessThanOrEqualTo(580));
      }
      expect(jsonEncode(semEstoque(c).toJson()), jsonEncode(b.toJson()));
    });
  });

  group('fila e proposta', () {
    test('só pedido aberto e aprovado, na ordem do prazo e do código', () {
      final e = estadoInicial();
      final a = [ap('Frente', 10, 10)];
      e.pedidos = [
        ped('5', a, 1),
        ped('3', a, 1, prazo: '2027-01-10'),
        ped('2', a, 1, prazo: '2027-01-10', status: 'em_producao'),
        ped('4', a, 1, prazo: '2027-01-02'),
        ped('6', a, 1, status: 'orcamento'),
        ped('7', a, 1, status: 'cancelado'),
        ped('8', a, 1, status: 'concluido'),
        ped('9', a, 1)..etapasPuladas = ['impressao'],
      ];
      final f = filaMontagem(e, []);
      expect(f.map((p) => p.id), ['4', '2', '3', '5']);
      expect(tiraDe(f).blocos.map((b) => b.vencido(agora)), [true, false, false, false]);
    });

    test('refaz só o bloco que mudou e diz o que mudou', () {
      final a = ped('1', [ap('Costas', 25, 30)], 4, prazo: '2027-01-05'), b = ped('2', [ap('Frente', 10, 10)], 8, prazo: '2027-01-06');
      final salvo = tiraDe([a, b]);
      expect(proporTira(salvo, [a, b], (_) => null, cfg).temMudanca, isFalse);
      final p = proporTira(salvo, [a, b.copy()..pecas = 40, ped('3', [Aplicacao('X', 5, 5)], 1)], (_) => null, cfg);
      expect(p.mudancas.map((m) => (m.tipo, m.pedidoId)), [(TipoMudanca.mudou, '2'), (TipoMudanca.entrou, '3')]);
      expect(identical(p.nova.blocos.first.fileiras, salvo.blocos.first.fileiras), isTrue);
      expect(p.nova.travas, ['P-3: SEM ARTE.']);
      final q = proporTira(salvo.com(adiados: ['1']), [b, a], (_) => null, cfg);
      expect(q.mudancas.single.tipo, TipoMudanca.saiu);
      expect(proporTira(salvo, [b..prazo = '2027-01-01', a], (_) => null, cfg).mudancas.map((m) => m.tipo), everyElement(TipoMudanca.mudouDeLugar));
      expect(proporTira(salvo, [a, b], (_) => null, cfg.copy()..montagem.folgaMm = 6).mudancas.length, 2);
    });
  });

  group('arquivo', () {
    // 60 DPI-equivalente: o teste usa DPI baixo para ser rápido; as posições são as mesmas
    Config baixa() => Config.fromJson(cfg.toJson())..montagem.saida.dpi = 72;
    final artes = {'a/Costas.png': arte(300, 400), 'a/Frente.png': arte(200, 100, 200)};
    Map<String, String> hashes() => {for (final e in artes.entries) e.key: sha256Hex(e.value)};
    Tira enviada([Config? c]) => fecharTira(
        tiraDe([
          ped('1', [ap('Costas', 30, 40), ap('Frente', 20, 10)], 5, prazo: '2027-01-05'),
          ped('2', [ap('Costas', 25, 33.3)], 6, prazo: '2027-01-06'),
        ], c ?? baixa()),
        [],
        id: 't1',
        agora: agora,
        hashes: hashes());

    void semCorte(Tira t) {
      final mx = t.params.saida.pedacoMaxMm, ys = t.iniciosMm;
      expect(t.pedacos.first.deMm, 0);
      expect(t.pedacos.last.ateMm, t.alturaMm);
      for (var i = 0; i < t.pedacos.length; i++) {
        final p = t.pedacos[i];
        expect(p.ateMm - p.deMm, inInclusiveRange(1, mx));
        if (i > 0) expect(p.deMm, t.pedacos[i - 1].ateMm);
        for (var k = 0; k < t.blocos.length; k++) {
          for (final f in t.blocos[k].fileiras) {
            expect(ys[k] + f.yMm < p.ateMm && ys[k] + f.fimMm > p.ateMm, isFalse, reason: '${p.nome} corta uma fileira');
          }
        }
      }
    }

    test('pedaço nunca corta arte', () {
      final r = Random(3);
      for (var k = 0; k < 60; k++) {
        final t = fecharTira(
            tiraDe([for (var j = 0; j < 1 + r.nextInt(5); j++) ped('$j', [for (var i = 0; i <= r.nextInt(4); i++) ap('A$i', 3 + r.nextInt(300) / 10, 3 + r.nextInt(400) / 10)], 1 + r.nextInt(30))]),
            [],
            id: 't',
            agora: agora,
            hashes: {});
        semCorte(t);
      }
      semCorte(enviada());
    });

    test('nomes, bandejas do dia e versão', () {
      final t = enviada();
      expect(t.codigo, '20270104-1');
      expect(t.pedacos.first.nome, 'T20270104-1_V1_P01de${t.pedacos.length.toString().padLeft(2, '0')}');
      expect(t.blocos.map((b) => b.bandeja), [1, 2]);
      final t2 = fecharTira(tiraDe([ped('3', [ap('Costas', 30, 40)], 1)]), [t], id: 't2', agora: agora, hashes: {});
      expect((t2.codigo, t2.blocos.single.bandeja), ('20270104-2', 3));
      expect(textoFaixa(t, 0), 'PEDIDO P-1   BANDEJA 1   TIRA 20270104-1 V1   METRO 0,03');
      expect(() => fecharTira(tiraDe([ped('9', [Aplicacao('X', 5, 5)], 1)]), [], id: 'x', agora: agora, hashes: {}), throwsStateError);
    });

    test('tira enviada sai de novo pixel a pixel, mesmo depois de ir e voltar do banco e com ajustes novos', () async {
      final t = enviada();
      final volta = Tira.fromJson(jsonDecode(jsonEncode(t.toJson())) as Map<String, dynamic>);
      for (var i = 0; i < t.pedacos.length; i++) {
        final a = img.decodePng(await gerarPedaco(t, i, artes))!, b = img.decodePng(await gerarPedaco(volta, i, artes))!;
        expect((a.width, a.height), (mmPx(580, 72), mmPx(t.pedacos[i].ateMm, 72) - mmPx(t.pedacos[i].deMm, 72)));
        expect(a.toUint8List(), b.toUint8List());
        expect(a.toUint8List().any((x) => x != 0), isTrue);
      }
    });

    test('estampa no lugar certo, girada e em pé, sem esticar', () async {
      final t = enviada();
      final base = img.decodePng(artes['a/Costas.png']!)!;
      var vistas = 0;
      for (var i = 0; i < t.pedacos.length; i++) {
        final im = img.decodePng(await gerarPedaco(t, i, artes))!;
        for (final (k, b) in t.blocos.indexed) {
          for (final f in b.fileiras) {
            final y = t.iniciosMm[k] + f.yMm;
            if (y < t.pedacos[i].deMm || y >= t.pedacos[i].ateMm) continue;
            for (final p in f.pecas.where((p) => b.itens[p.item].artePath == 'a/Costas.png')) {
              vistas++;
              for (final (u, v) in const [(.1, .1), (.8, .2), (.3, .3), (.6, .9)]) {
                final s = base.getPixel((u * base.width).floor(), (v * base.height).floor());
                final (ox, oy) = p.girada ? (1 - v, u) : (u, v);
                final d = im.getPixel(mmPx(p.xMm, 72) + (ox * mmPx(p.larguraMm, 72)).floor(), mmPx(y, 72) - mmPx(t.pedacos[i].deMm, 72) + (oy * mmPx(p.alturaMm, 72)).floor());
                expect(d.a, s.a);
                if (s.a > 0) {
                  expect(d.r, closeTo(s.r, 4));
                  expect(d.g, closeTo(s.g, 4));
                }
              }
            }
          }
        }
      }
      expect(vistas, 11);
    });

    test('trava se o logo mudou ou sumiu', () async {
      final t = enviada();
      await expectLater(gerarPedaco(t, 0, {...artes, 'a/Costas.png': arte(300, 400, 1)}), throwsA(isA<ArteMudou>().having((e) => e.sumiu, 'sumiu', false)));
      await expectLater(gerarPedaco(t, 0, {...artes}..remove('a/Frente.png')), throwsA(isA<ArteMudou>().having((e) => e.sumiu, 'sumiu', true)));
    });

    test('Falhou aqui: só do pedaço escolhido em diante, com as mesmas posições e bandejas', () async {
      final t = enviada();
      expect(t.pedacos.length, greaterThan(2));
      for (final (i, p) in t.pedacos.indexed) {
        final r = refazerDesde(t, p.nome), f = fecharTira(r, [t], id: 'r$i', agora: agora, hashes: t.hashes);
        semCorte(f);
        final esperadas = [
          for (final (k, b) in t.blocos.indexed) for (final x in b.fileiras) if (t.iniciosMm[k] + x.yMm >= p.deMm) (b.pedidoId, b.bandeja, jsonEncode(x.pecas))
        ];
        expect([for (final b in f.blocos) for (final x in b.fileiras) (b.pedidoId, b.bandeja, jsonEncode(x.pecas))], esperadas);
        for (final b in f.blocos) {
          expect(b.fileiras.first.yMm, 12);
          expect(b.alturaMm, b.fileiras.last.fimMm);
        }
        expect((f.origemId, f.origemPedaco), ('t1', p.nome));
      }
      final ultimo = fecharTira(refazerDesde(t, t.pedacos.last.nome), [t], id: 'z', agora: agora, hashes: t.hashes);
      expect(ultimo.alturaMm, lessThan(t.alturaMm));
      expect(await gerarPedaco(ultimo, 0, artes), isNotEmpty);
    });

    test('espelhar só inverte da esquerda para a direita', () async {
      final a = img.decodePng(await gerarPedaco(enviada(), 0, artes))!;
      final b = img.decodePng(await gerarPedaco(enviada(baixa()..montagem.saida.espelhar = true), 0, artes))!;
      expect(img.flipHorizontal(b).toUint8List(), a.toUint8List());
    });

    test('300 DPI de verdade: 1 m com o tamanho certo gravado no arquivo', () async {
      final t = enviada(cfg), sw = Stopwatch()..start();
      final png = await gerarPedaco(t, 0, artes);
      // ignore: avoid_print
      print('pedaço de ${t.pedacos[0].ateMm} mm: ${png.length ~/ 1024} KB em ${sw.elapsedMilliseconds} ms');
      final d = ByteData.sublistView(png);
      expect((d.getUint32(16), d.getUint32(20)), (6850, mmPx(t.pedacos[0].ateMm, 300)));
      expect(ascii.decode(png.sublist(37, 41)), 'pHYs');
      expect(d.getUint32(41), 11811); // pixels por metro
      expect(img.decodePng(png), isNotNull);
    });
  });

  test('histórico por semana separa a reimpressão', () {
    final p = ParamsMontagem.de(cfg);
    Tira t(String id, DateTime d, {String? o}) => Tira(id: id, status: 'enviada', params: p, enviadaEm: d.millisecondsSinceEpoch, previstoMm: 1000, origemId: o);
    final h = historicoSemanal([t('a', DateTime(2027, 1, 4)), t('b', DateTime(2027, 1, 10, 23)), t('c', DateTime(2027, 1, 11), o: 'a')]);
    expect(h.map((s) => (s.tiras.length, s.previstoMm, s.reimpressoMm)), [(1, 0, 1000), (2, 2000, 0)]);
    expect(h.last.inicio, DateTime(2027, 1, 4).millisecondsSinceEpoch);
  });
}
