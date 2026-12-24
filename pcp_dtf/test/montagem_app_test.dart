import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:pcp_dtf/core/engine.dart' as eng;
import 'package:pcp_dtf/core/mockup.dart';
import 'package:pcp_dtf/core/models.dart';
import 'package:pcp_dtf/core/montagem.dart';
import 'package:pcp_dtf/core/util.dart';
import 'package:pcp_dtf/data/repo.dart';
import 'package:pcp_dtf/state/app_state.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// [w] x [h] de tinta com [borda] transparente em volta.
Uint8List arte(int w, int h, {int borda = 0, int cor = 200}) {
  final im = img.Image(width: w + 2 * borda, height: h + 2 * borda, numChannels: 4);
  return img.encodePng(img.fillRect(im, x1: borda, y1: borda, x2: borda + w - 1, y2: borda + h - 1, color: img.ColorRgba8(cor, 30, 60, 255)));
}

Future<void> espera([int ms = 20]) => Future<void>.delayed(Duration(milliseconds: ms));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final msgs = <String>[];

  Future<(AppState, _RepoFalho)> abrir({Papel papel = Papel.socio, bool limpa = true, bool diaTodo = false}) async {
    if (limpa) SharedPreferences.setMockInitialValues({});
    final repo = _RepoFalho(await SharedPreferences.getInstance());
    await repo.entrar(email: '', senha: '', papelDemo: papel);
    final s = AppState(repo);
    msgs.clear();
    s.onToast = msgs.add;
    await espera();
    if (limpa) {
      s.seed();
      final c = s.config.copy()..montagem.saida.dpi = 72;
      if (diaTodo) c.turno = Janela(dias: [0, 1, 2, 3, 4, 5, 6], inicio: '00:00', fim: '24:00', pausas: []);
      s.putConfig(c);
      await espera();
    }
    return (s, repo);
  }

  Future<void> fim(AppState s) async {
    await espera(50);
    s.dispose();
  }

  String dia(int n) => ymd(addDays(agoraMs(), n));

  /// Pedido feito à mão, com a arte já no lugar (uma por pedido, em a/id.png).
  Future<Pedido> pedido(AppState s, String id, {int pecas = 4, double w = 25, double h = 30, int prazo = 5, List<String>? pula, bool comArte = true}) async {
    if (comArte) await s.repo.subirArquivo('a/$id.png', arte((w * 10).round(), (h * 10).round()));
    final p = Pedido(
        id: id,
        codigo: 'P-$id',
        pecas: pecas,
        prazo: dia(prazo),
        etapasPuladas: pula,
        aplicacoes: [Aplicacao('Costas', w, h, artePath: comArte ? 'a/$id.png' : null, pxLargura: comArte ? (w * 10).round() : 0, pxAltura: comArte ? (h * 10).round() : 0)],
        criadoEm: 1);
    s.salvarPedido(p);
    await espera(); // o banco devolve o que acabou de ser salvo
    return p;
  }

  Future<Tira> enviar(AppState s) async {
    await espera();
    s.aplicarProposta();
    final t = await s.enviarTira();
    expect(t, isNotNull, reason: msgs.join(' | '));
    await espera();
    return t!;
  }

  List<String> fila(AppState s) => [for (final p in filaMontagem(s.estado, s.tiras)) p.id];
  Op? op(AppState s, String pid, String et) => s.opsDoPedido(pid).where((o) => o.etapaId == et).firstOrNull;
  String posicoes(Tira t) => jsonEncode([t.params.toJson(), for (final b in t.blocos) b.toJson(), for (final p in t.pedacos) p.toJson(), t.hashes]);
  void semConflito(AppState s) => expect([for (final c in eng.validar(s.estado)) c.msg], isEmpty);

  group('fila', () {
    test('orçamento só entra depois do Aprovar; recusado e cancelado ficam fora', () async {
      final (s, _) = await abrir();
      final l = await s.enviarLogo('m1', Face.costas, arte(300, 400), 'l.png');
      await s.salvarOrcamento(Mockup(id: 'm1', grade: {'P': 1, 'M': 3}, logos: [l]), cliente: 'Ana', precoUnit: 40);
      List<Object> visto() => [fila(s), [for (final b in s.propostaTira().nova.blocos) b.pedidoId]];
      expect(visto(), [[], []]);
      s.recusarOrcamento('m1');
      expect(visto(), [[], []]);
      s.reabrirOrcamento('m1');
      expect(visto(), [[], []]);
      expect(await s.aprovarOrcamento('m1'), isTrue);
      expect(visto(), [['m1'], ['m1']]);
      expect(s.propostaTira().nova.travas, isEmpty);
      s.aplicarProposta();
      s.cancelarPedido('m1');
      expect(visto(), [[], []]);
      expect(s.propostaTira().mudancas.single.tipo, TipoMudanca.saiu);
      expect(await s.enviarTira(), isNull); // saiu, mas ainda não aplicado
      await fim(s);
    });

    test('orçamento salvo antes da montagem ganha a arte e a grade no Aprovar', () async {
      final (s, repo) = await abrir();
      final l = await s.enviarLogo('m1', Face.costas, arte(300, 400), 'l.png');
      await s.salvarOrcamento(Mockup(id: 'm1', grade: {'P': 1, 'M': 3}, logos: [l]), cliente: 'Ana', precoUnit: 40);
      final velho = s.ped('m1')!.toJson()..remove('grade');
      for (final a in velho['aplicacoes'] as List) {
        (a as Map).removeWhere((k, _) => ['artePath', 'pxLargura', 'pxAltura'].contains(k));
      }
      await repo.salvar(Col.pedidos, 'm1', velho);
      await espera();
      expect((s.ped('m1')!.aplicacoes.single.artePath, s.ped('m1')!.grade.length), (null, 0));
      expect(await s.aprovarOrcamento('m1'), isTrue);
      expect([s.ped('m1')!.aplicacoes.single.artePath, s.ped('m1')!.grade], [l.tratadoPath, {'P': 1, 'M': 3}]);

      // o que já estava aprovado antes: o sócio aplica e o operador passa a ter a arte
      await repo.salvar(Col.pedidos, 'm1', {...velho, 'status': 'novo', 'aprovado': true});
      await espera();
      s.aplicarProposta();
      expect(s.propostaTira().temMudanca, isFalse);
      await fim(s);
      final (o, _) = await abrir(papel: Papel.operador, limpa: false);
      expect((o.mockups.length, o.propostaTira().temMudanca, o.propostaTira().nova.travas.length), (0, false, 0));
      await fim(o);
    });

    test('pedido à mão entra SEM ARTE e trava; adiar ou anexar o PNG destrava', () async {
      final (s, repo) = await abrir();
      await pedido(s, '1');
      await pedido(s, '2', w: 20, h: 5, comArte: false, prazo: 1);
      s.aplicarProposta();
      expect(s.propostaTira().nova.travas, ['P-2: SEM ARTE.']);
      expect(await s.enviarTira(), isNull);
      expect((msgs.last.contains('SEM ARTE'), s.tiras.length), (true, 1));

      // adiar tira só ele: a outra diferença continua esperando
      s.salvarPedido(s.ped('1')!.copy()..pecas = 6);
      s.adiarPedido('2', true);
      expect([for (final b in s.tira(kRascunho)!.blocos) (b.pedidoId, b.pecas)], [('1', 4)]);
      expect([for (final m in s.propostaTira().mudancas) (m.tipo, m.pedidoId)], [(TipoMudanca.mudou, '1')]);
      expect(s.propostaTira().nova.travas, isEmpty);
      s.adiarPedido('2', false);
      expect([for (final b in s.tira(kRascunho)!.blocos) (b.pedidoId, b.pecas)], [('2', 4), ('1', 4)]); // no lugar da fila

      expect(await s.anexarArte('2', 0, Uint8List(9), 'x.gif'), isFalse);
      expect(await s.anexarArte('2', 0, arte(400, 200, borda: 50), 'logo.png'), isTrue);
      final a = s.ped('2')!.aplicacoes.single;
      expect((a.pxLargura, a.pxAltura, a.larguraCm, a.alturaCm), (402, 202, 20, 10)); // rente à tinta, com 1 px de folga
      final im = img.decodePng((await repo.baixarArquivo(a.artePath!))!)!;
      expect((im.width, im.height), (402, 202));
      final t = await enviar(s);
      expect((t.blocos.length, t.pecas), (2, 10));
      expect(fila(s), isEmpty);
      await fim(s);
    });

    test('PNG errado: troca antes de enviar, refaz a tira e só o certo vai para o RIP', () async {
      final (s, repo) = await abrir();
      await pedido(s, '1', w: 20, h: 5, comArte: false);
      expect(await s.anexarArte('1', 0, arte(200, 300), 'errado.png'), isTrue);
      s.aplicarProposta();
      await espera();
      final errado = s.ped('1')!.aplicacoes.single.artePath!, antes = s.tira(kRascunho)!;
      expect([for (final (i, n) in estampasComArte(s.ped('1')!, antes.blocos.single)) (i, n)], [(0, 'Costas')]);

      expect(await s.anexarArte('1', 0, arte(400, 200, cor: 90), 'certo.png'), isTrue);
      final a = s.ped('1')!.aplicacoes.single, prop = s.propostaTira();
      expect((a.larguraCm, a.alturaCm, a.artePath == errado, msgs.last), (20, 10, false, 'Arte trocada no pedido P-1.'));
      expect((prop.mudancas.single.tipo, prop.nova.alturaMm < antes.alturaMm), (TipoMudanca.mudou, true));
      expect(await s.enviarTira(), isNull); // a tira com o errado não sai: falta aplicar
      // e dá para trocar quantas vezes precisar
      expect(await s.anexarArte('1', 0, arte(400, 200, cor: 120), 'certo2.png'), isTrue);
      final certo = s.ped('1')!.aplicacoes.single.artePath!;
      final t = await enviar(s);
      expect([for (final i in t.blocos.single.itens) i.artePath], [certo]);
      expect(t.hashes.keys, [certo]);
      expect(await repo.baixarArquivo(a.artePath!), isNull); // o do meio não ficou solto
      await fim(s);
    });

    test('adiado volta sozinho para a tira seguinte', () async {
      final (s, _) = await abrir();
      await pedido(s, '1');
      await pedido(s, '2');
      s.adiarPedido('2', true);
      expect((await enviar(s)).blocos.single.pedidoId, '1');
      expect([for (final b in s.propostaTira().nova.blocos) b.pedidoId], ['2']);
      final t2 = await enviar(s);
      expect((t2.codigo.split('-').last, t2.blocos.single.bandeja, t2.versao), ('2', 2, 1));
      await fim(s);
    });

    test('sobras: só sócio, só no bloco aplicado, e o vão é o que recebe', () async {
      final (s, repo) = await abrir();
      await pedido(s, '1');
      s.usarSobras('1', true);
      expect(msgs.last, contains('Aplicar'));
      s.aplicarProposta();
      s.usarSobras('1', true);
      expect(msgs.last, contains('Nenhuma peça de estoque tem arte'));
      final c = s.config.copy();
      c.montagem.estoque[0] = (await s.enviarArteEstoque(c.montagem.estoque[0]..larguraCm = 5, arte(100, 50), 'e.png'))!;
      s.putConfig(c);
      final antes = s.tira(kRascunho)!.alturaMm;
      s.usarSobras('1', true);
      final r = s.tira(kRascunho)!;
      expect((r.blocos.single.temEstoque, r.alturaMm, r.pecas, s.propostaTira().temMudanca), (true, antes, 4, false));
      final t = await enviar(s);
      expect(t.hashes.keys.toSet(), {'a/1.png', c.montagem.estoque[0].artePath});
      await fim(s);
      final o = AppState(repo..entrar(email: '', senha: '', papelDemo: Papel.operador));
      o.onToast = msgs.add;
      await espera();
      o.usarSobras('1', false);
      expect(msgs.last, contains('Só um sócio'));
      await fim(o);
    });
  });

  group('envio', () {
    test('diferença pendente ou tiras não lidas: não envia nem mexe no rascunho', () async {
      final (s, repo) = await abrir();
      await pedido(s, '1');
      expect(await s.enviarTira(), isNull);
      expect(msgs.last, contains('Aplicar'));
      await fim(s);
      repo.naoLe.add(Col.tiras);
      final s2 = AppState(repo)..onToast = msgs.add;
      await espera();
      s2.aplicarProposta();
      s2.adiarPedido('1', true);
      expect(await s2.enviarTira(), isNull);
      expect((s2.tiras.length, msgs.last.contains('schema.sql')), (0, true));
      await fim(s2);
    });

    test('enviada não muda mais, nem com pedido, ajustes e fila novos; toque duplo envia uma', () async {
      final (s, _) = await abrir();
      await pedido(s, '1', pecas: 9);
      await pedido(s, '2', w: 9, h: 9);
      s.aplicarProposta();
      final r = s.tira(kRascunho)!;
      final ts = await Future.wait([s.enviarTira(), s.enviarTira()]);
      expect((ts[0] != null, ts[1]), (true, null));
      final t = ts[0]!, antes = posicoes(t);
      expect(jsonEncode([for (final b in t.blocos) b.com(bandeja: 0).toJson()]), jsonEncode([for (final b in r.blocos) b.toJson()]));
      expect((t.previstoMm, t.previstoMin > 0, s.tira(kRascunho)!.blocos.length), (r.alturaMm, true, 0));
      s.salvarPedido(s.ped('1')!.copy()..pecas = 40);
      s.putConfig(s.config.copy()
        ..montagem.folgaMm = 6
        ..montagem.saida.dpi = 150
        ..filme.larguraUtilCm = 50);
      await pedido(s, '3');
      s.aplicarProposta();
      await espera();
      expect(posicoes(s.tira(t.id)!), antes);
      expect([for (final b in s.tira(kRascunho)!.blocos) '${b.pedidoId}: ${b.pecas}'], ['1: 31', '3: 4']); // do 1, só as que faltam
      await fim(s);
      final (s2, _) = await abrir(limpa: false); // como ficou no banco
      expect(posicoes(s2.tira(t.id)!), antes);
      await fim(s2);
    });

    for (final diaTodo in [false, true]) {
      test('move para a impressão sem conflito${diaTodo ? ', com o turno aberto agora' : ', no turno normal'}', () async {
        final (s, _) = await abrir(diaTodo: diaTodo);
        for (final id in ['1', '2', '3', '4']) {
          await pedido(s, id, pecas: 12, prazo: int.parse(id));
        }
        s.adiarPedido('4', true);
        s.adiarPedido('3', true);
        s.programar();
        await pedido(s, '5', prazo: 2); // nunca programado, vai na tira
        await pedido(s, '6', prazo: 9, pula: ['arte']);
        s.adiarPedido('6', true);
        final t = await enviar(s);
        void confere() {
          semConflito(s);
          final imp = [for (final b in t.blocos) op(s, b.pedidoId, 'impressao')!];
          expect(imp.map((o) => o.status), everyElement('em_andamento'));
          expect({for (final o in imp) o.maquinaId}, {'imp1'});
          for (var i = 1; i < imp.length; i++) {
            expect(imp[i].inicio, greaterThanOrEqualTo(imp[i - 1].fim));
          }
          for (final b in t.blocos) {
            expect((s.ped(b.pedidoId)!.status, op(s, b.pedidoId, 'arte')!.status, op(s, b.pedidoId, 'cura')!.status), ('em_producao', 'concluida', 'planejada'));
          }
        }

        expect([for (final b in t.blocos) b.pedidoId], ['1', '2', '5']);
        confere();
        // quem ficou de fora: o programado continua, o nunca programado não entra na agenda sozinho
        expect((s.ped('3')!.status, op(s, '3', 'arte')!.status, s.opsDoPedido('6').length, s.ped('6')!.status), ('programado', 'planejada', 0, 'novo'));
        s.programar();
        confere();
        // outra tira logo atrás, na mesma impressora
        s.adiarPedido('3', false);
        s.adiarPedido('4', false);
        await enviar(s);
        semConflito(s);
        s.programar();
        semConflito(s);
        await fim(s);
      });
    }

    test('Programar no meio da impressão não empilha os pedidos da tira', () async {
      final (s, _) = await abrir(diaTodo: true);
      await pedido(s, '1');
      await pedido(s, '2');
      await enviar(s);
      // passou o tempo: as duas impressões já deviam ter acabado
      final a = op(s, '1', 'impressao')!, b = op(s, '2', 'impressao')!, recuo = b.fim - agoraMs() + 30 * kMin, slot = 5 * kMin, r = (recuo / slot).ceil() * slot;
      for (final o in [a, b, op(s, '1', 'arte')!, op(s, '2', 'arte')!]) {
        s.put(Col.ops, o.copy()
          ..inicio = o.inicio - r
          ..fim = o.fim - r);
      }
      s.programar();
      semConflito(s);
      expect((op(s, '1', 'impressao')!.status, op(s, '1', 'impressao')!.fim, op(s, '2', 'impressao')!.fim > agoraMs()), ('em_andamento', a.fim - r, true));
      await fim(s);
    });

    test('banco falhou ao gravar a tira: pedido, agenda e rascunho ficam como estavam', () async {
      final (s, repo) = await abrir();
      await pedido(s, '1');
      s.programar();
      s.aplicarProposta();
      await espera();
      String tudo() => jsonEncode([for (final p in s.pedidos) p.toJson(), for (final o in s.ops) o.toJson(), for (final t in s.tiras) t.toJson()]);
      final antes = tudo();
      repo.naoSalva = Col.tiras;
      expect(await s.enviarTira(), isNull);
      expect((tudo() == antes, msgs.last.startsWith('Não foi possível enviar')), (true, true));
      s.adiarPedido('1', true); // rascunho recusado também volta
      await espera();
      expect(tudo(), antes);
      repo.naoSalva = null;
      expect(await s.enviarTira(), isNotNull);
      await fim(s);
    });

    test('logo que sumiu ou não abre: não envia', () async {
      final (s, repo) = await abrir();
      await pedido(s, '1');
      s.aplicarProposta();
      await repo.apagarArquivos(['a/1.png']);
      expect(await s.enviarTira(), isNull);
      expect(msgs.last, allOf(contains('P-1'), contains('não foi encontrado')));
      await repo.subirArquivo('a/1.png', Uint8List.fromList([1, 2, 3]));
      expect(await s.enviarTira(), isNull);
      expect(msgs.last, contains('não abriu'));
      expect(s.ped('1')!.status, 'novo');
      await fim(s);
    });

    test('operador envia, gera, marca impressa e separa sem ver os mockups', () async {
      final (s, _) = await abrir();
      final l = await s.enviarLogo('m1', Face.costas, arte(300, 400), 'l.png');
      await s.salvarOrcamento(Mockup(id: 'm1', grade: {'M': 3}, logos: [l]), cliente: 'Ana', precoUnit: 40);
      expect(await s.aprovarOrcamento('m1'), isTrue);
      await fim(s);
      final (o, _) = await abrir(papel: Papel.operador, limpa: false);
      expect((o.mockups.length, o.leu(Col.mockups)), (0, false));
      final t = await enviar(o);
      expect(img.decodePng((await o.gerarArquivo(t.id, t.pedacos.first.nome))!), isNotNull);
      expect([await o.marcarImpressa(t.id), await o.separar(t.id, 'm1', 3)], [true, true]);
      expect([op(o, 'm1', 'recorte')!.status, o.tira(t.id)!.avancados], ['concluida', ['m1']]);
      await fim(o);
    });
  });

  group('depois do envio', () {
    test('arquivo trava se o logo mudou ou sumiu; sem mudança sai igual', () async {
      final (s, repo) = await abrir();
      await pedido(s, '1');
      final t = await enviar(s), nome = t.pedacos.first.nome, png = await s.gerarArquivo(t.id, nome);
      expect(png, isNotNull);
      expect(await s.gerarArquivo(t.id, 'outro'), isNull);
      await fim(s);
      Future<Uint8List?> deNovo() async {
        final (x, _) = await abrir(limpa: false);
        final r = await x.gerarArquivo(t.id, nome);
        await fim(x);
        return r;
      }

      expect(await deNovo(), png);
      final certo = (await repo.baixarArquivo('a/1.png'))!;
      await repo.subirArquivo('a/1.png', arte(250, 300, cor: 90));
      expect((await deNovo(), msgs.last.contains('P-1 mudou')), (null, true));
      await repo.apagarArquivos(['a/1.png']);
      expect((await deNovo(), msgs.last.contains('não foi encontrado')), (null, true));
      await repo.subirArquivo('a/1.png', certo);
      expect(await deNovo(), png);
    });

    test('Falhou aqui: tira nova só do pedaço em diante, com lugar na agenda; original e impressão dela iguais', () async {
      final (s, repo) = await abrir();
      await pedido(s, '1', pecas: 8, prazo: 1);
      await pedido(s, '2', pecas: 8, prazo: 2);
      final t = await enviar(s);
      expect(t.pedacos.length, greaterThan(1));
      String pcp() => jsonEncode([for (final p in s.pedidos) p.toJson(), for (final id in ['1', '2']) op(s, id, 'impressao')!.toJson(), s.tira(t.id)!.toJson(), s.tira(kRascunho)!.toJson()]);
      final antes = pcp(), corte = t.pedacos[1];
      repo.naoSalva = Col.tiras;
      expect((await s.falhouAqui(t.id, corte.nome), s.tiras.length), (null, 2));
      repo.naoSalva = null;
      final n = (await s.falhouAqui(t.id, corte.nome))!;
      List<String> fileiras(Tira t, [int de = 0]) =>
          [for (final (k, b) in t.blocos.indexed) for (final f in b.fileiras) if (t.iniciosMm[k] + f.yMm >= de) '${b.pedidoId} ${b.bandeja} ${jsonEncode(f.pecas)}'];
      expect(fileiras(n), fileiras(t, corte.deMm));
      expect(fileiras(n).length, lessThan(fileiras(t).length));
      expect((pcp(), n.enviada, n.origemId, n.origemPedaco, n.previstoMin < t.previstoMin), (antes, true, t.id, corte.nome, true));
      expect(await s.gerarArquivo(n.id, n.pedacos.first.nome), isNotNull);
      // um lugar na impressora por pedido refeito, depois das impressões normais e sem conflito
      List<Op> extras() => [for (final o in s.ops) if (s.reimpressaoDaOp(o)?.$1.id == n.id) o];
      expect({for (final o in extras()) o.pedidoId}, {for (final b in n.blocos) b.pedidoId});
      final fimNormal = [for (final id in ['1', '2']) op(s, id, 'impressao')!.fim].reduce((a, b) => a > b ? a : b);
      expect([for (final o in extras()) (o.status, o.maquinaId, o.inicio >= fimNormal, o.duracaoMin > 0)], everyElement(('em_andamento', 'imp1', true, true)));
      semConflito(s);
      s.programar(); // programar de novo não some com ela, e a cura espera por ela
      semConflito(s);
      expect(extras().length, n.blocos.length);
      expect(op(s, '2', 'cura')!.inicio, greaterThanOrEqualTo(extras().firstWhere((o) => o.pedidoId == '2').fim));
      // a contagem é na original; o pedido só segue com as duas tiras impressas
      expect(await s.separar(n.id, '2', 8), isFalse);
      expect(await s.separar(t.id, '2', 8), isTrue);
      await s.marcarImpressa(t.id);
      expect([op(s, '2', 'impressao')!.status, s.tira(t.id)!.avancados, s.esperaDoPedido('2')], ['concluida', [], contains(n.codigo)]);
      expect(await s.marcarImpressa(n.id), isTrue);
      expect([for (final o in extras()) o.status], everyElement('concluida'));
      expect([op(s, '2', 'recorte')!.status, s.tira(t.id)!.avancados], ['concluida', ['2']]);
      await fim(s);
    });

    test('só avança impressa e toda separada, em qualquer ordem, e uma vez só', () async {
      final (s, _) = await abrir(diaTodo: true);
      await pedido(s, '1', pecas: 5);
      await pedido(s, '2', pecas: 3);
      final t = await enviar(s);
      String? st(String id, String et) => op(s, id, et)?.status;
      await s.separar(t.id, '1', 99); // passa do total: para no total
      expect([s.tira(t.id)!.separadas, st('1', 'recorte'), s.tira(t.id)!.avancados], [{'1': 5}, 'planejada', []]);
      expect(await s.marcarImpressa(t.id, metrosReais: 0), isFalse);
      expect(await s.marcarImpressa(t.id, metrosReais: 2.35), isTrue);
      await espera();
      expect([s.tira(t.id)!.realMm, s.tira(t.id)!.avancados], [2350, ['1']]);
      expect([for (final e in ['impressao', 'cura', 'recorte', 'prensagem']) st('1', e)], ['concluida', 'concluida', 'concluida', 'planejada']);
      expect([for (final e in ['impressao', 'cura', 'recorte']) st('2', e)], ['concluida', 'planejada', 'planejada']); // impresso, falta separar
      expect(await s.marcarImpressa(t.id), isFalse);
      // toques rápidos: vale o último
      await Future.wait([s.separar(t.id, '2', 1), s.separar(t.id, '2', 2)]);
      expect((s.tira(t.id)!.separadas['2'], st('2', 'recorte')), (2, 'planejada'));
      final feito = op(s, '1', 'recorte')!.toJson();
      await Future.wait([s.separar(t.id, '2', 3), s.separar(t.id, '2', 3)]);
      await s.separar(t.id, '1', 4);
      await s.separar(t.id, '1', 5);
      await espera();
      expect([s.tira(t.id)!.avancados, st('2', 'recorte'), op(s, '1', 'recorte')!.toJson()], [['1', '2'], 'concluida', feito]);
      semConflito(s);
      s.programar();
      semConflito(s);
      expect([for (final id in ['1', '2']) (s.ped(id)!.status, st(id, 'recorte'), st(id, 'prensagem'))], everyElement(('em_producao', 'concluida', 'planejada')));
      await fim(s);
    });

    test('pedido que cresceu depois do envio: as novas vão na próxima tira e ele espera por elas', () async {
      final (s, _) = await abrir(diaTodo: true);
      await pedido(s, '1', pecas: 9);
      final t1 = await enviar(s);
      expect(fila(s), isEmpty);
      s.salvarPedido(s.ped('1')!.copy()..pecas = 40);
      await espera();
      expect([fila(s), s.propostaTira().nova.pecas, s.faltamNoFilme('1')], [['1'], 31, 31]);
      // 9 de 9 separadas, mas o pedido não está completo
      await s.marcarImpressa(t1.id);
      await s.separar(t1.id, '1', 9);
      expect([s.tira(t1.id)!.avancados, op(s, '1', 'recorte')!.status, s.esperaDoPedido('1')], [[], 'planejada', contains('31')]);
      final t2 = await enviar(s);
      expect([t2.pecas, fila(s), s.faltamNoFilme('1')], [31, [], 0]);
      final extra = s.ops.singleWhere((o) => s.reimpressaoDaOp(o) != null);
      expect((extra.status, s.reimpressaoDaOp(extra)!.$2.pecas), ('em_andamento', 31));
      semConflito(s);
      await s.marcarImpressa(t2.id);
      await s.separar(t2.id, '1', 30);
      expect(op(s, '1', 'recorte')!.status, 'planejada');
      await s.separar(t2.id, '1', 31);
      expect([op(s, '1', 'recorte')!.status, s.tira(t1.id)!.avancados, s.tira(t2.id)!.avancados], ['concluida', ['1'], ['1']]);
      semConflito(s);
      // cresceu de novo, já na prensa: nem concluir as etapas à mão fecha o pedido sem as que faltam
      s.salvarPedido(s.ped('1')!.copy()..pecas = 41);
      for (final o in s.opsDoPedido('1').toList()) {
        s.concluirOp(o.id);
      }
      expect((s.ped('1')!.status, msgs.last.contains('falta 1 estampa')), ('em_producao', true));
      // voltou ao que já saiu e está separado: nada mais falta
      s.salvarPedido(s.ped('1')!.copy()..pecas = 40);
      expect([fila(s), s.faltamNoFilme('1')], [[], 0]);
      await fim(s);
    });

    test('pedido que diminuiu para o que já está separado segue sozinho', () async {
      final (s, _) = await abrir();
      await pedido(s, '1', pecas: 4);
      final t = await enviar(s);
      s.salvarPedido(s.ped('1')!.copy()..pecas = 6);
      await s.marcarImpressa(t.id);
      await s.separar(t.id, '1', 4);
      expect(s.tira(t.id)!.avancados, isEmpty);
      s.salvarPedido(s.ped('1')!.copy()..pecas = 4);
      await espera();
      expect((s.tira(t.id)!.avancados.single, op(s, '1', 'recorte')!.status), ('1', 'concluida'));
      await fim(s);
    });

    test('Defeito: sai da conta, volta na próxima tira, e o pedido espera a nova', () async {
      final (s, repo) = await abrir(diaTodo: true);
      await pedido(s, '1', pecas: 5);
      final t = await enviar(s);
      await s.marcarImpressa(t.id);
      await s.separar(t.id, '1', 4);
      repo.naoSalva = Col.tiras;
      expect((await s.marcarDefeitos(t.id, '1', [1]), s.tira(t.id)!.totalDefeitos('1')), (false, 0));
      repo.naoSalva = null;
      expect(await s.marcarDefeitos(t.id, '1', [1]), isTrue);
      expect([s.tira(t.id)!.boas('1'), s.tira(t.id)!.separadas, s.tira(t.id)!.avancados, fila(s), s.propostaTira().nova.pecas], [4, {'1': 4}, [], ['1'], 1]);
      expect(posicoes(s.tira(t.id)!), posicoes(t)); // a tira enviada não muda
      final n = await enviar(s);
      expect((n.pecas, n.reimpressao, s.ops.where((o) => s.reimpressaoDaOp(o)?.$1.id == n.id).length), (1, false, 1));
      semConflito(s);
      // a nova também saiu ruim
      await s.marcarImpressa(n.id);
      await s.marcarDefeitos(n.id, '1', [1]);
      expect((s.faltamNoFilme('1'), s.tira(n.id)!.avancados.length), (1, 0));
      final n2 = await enviar(s);
      await s.marcarImpressa(n2.id);
      expect(s.tira(t.id)!.avancados, isEmpty);
      await s.separar(n2.id, '1', 1);
      expect([for (final x in [t, n, n2]) s.tira(x.id)!.avancados], everyElement(['1']));
      expect(op(s, '1', 'recorte')!.status, 'concluida');
      await fim(s);
    });

    test('Defeito marcado por engano: voltar a zero libera; reimpressão e pedido encerrado não aceitam', () async {
      final (s, _) = await abrir();
      await pedido(s, '1');
      final t = await enviar(s);
      await s.marcarImpressa(t.id);
      await s.marcarDefeitos(t.id, '1', [1]);
      await s.separar(t.id, '1', 3);
      expect(s.tira(t.id)!.avancados, isEmpty);
      await s.marcarDefeitos(t.id, '1', [0]);
      expect((s.tira(t.id)!.avancados.length, fila(s).length), (0, 0));
      await s.separar(t.id, '1', 4);
      expect(s.tira(t.id)!.avancados, ['1']);
      final r = (await s.falhouAqui(t.id, t.pedacos.first.nome))!;
      expect(await s.marcarDefeitos(r.id, '1', [1]), isFalse);
      s.cancelarPedido('1');
      expect((await s.marcarDefeitos(t.id, '1', [1]), msgs.last.contains('encerrado')), (false, true));
      await fim(s);
    });

    test('logo trocado depois do envio: as novas voltam para a fila e o pedido espera por elas', () async {
      final (s, _) = await abrir(diaTodo: true);
      await pedido(s, '1', pecas: 4);
      expect(await s.anexarArte('1', 0, arte(250, 300), 'x.png'), isTrue);
      final t = await enviar(s), velho = s.ped('1')!.aplicacoes.single.artePath;
      await s.separar(t.id, '1', 3);
      // o mesmo PNG de novo não é troca
      expect(await s.anexarArte('1', 0, arte(250, 300), 'x.png'), isTrue);
      expect([fila(s), s.ped('1')!.aplicacoes.single.artePath, s.contagemDe(s.tira(t.id)!, '1').separadas], [[], velho, 3]);

      expect(await s.anexarArte('1', 0, arte(250, 300, cor: 90), 'novo.png'), isTrue);
      expect([fila(s), s.propostaTira().nova.pecas, s.faltamNoFilme('1'), msgs.last.contains('4 estampas')], [['1'], 4, 4, true]);
      final c = s.contagemDe(s.tira(t.id)!, '1');
      expect((c.total, c.separadas, c.velhas), (0, 0, 4));
      await s.marcarImpressa(t.id);
      await s.separar(t.id, '1', 4);
      expect((s.tira(t.id)!.avancados.length, op(s, '1', 'recorte')!.status), (0, 'planejada'));
      expect(posicoes(s.tira(t.id)!), posicoes(t)); // a tira enviada não muda, e sai igual
      expect(await s.gerarArquivo(t.id, t.pedacos.first.nome), isNotNull);

      final n = await enviar(s), novo = s.ped('1')!.aplicacoes.single.artePath;
      expect([n.pecas, n.blocos.single.itens.single.artePath == novo, novo == velho, fila(s)], [4, true, false, []]);
      semConflito(s);
      await s.marcarImpressa(n.id);
      expect(op(s, '1', 'recorte')!.status, 'planejada');
      await s.separar(n.id, '1', 4);
      expect([op(s, '1', 'recorte')!.status, s.tira(t.id)!.avancados, s.tira(n.id)!.avancados], ['concluida', ['1'], ['1']]);
      await fim(s);
    });

    test('dois aparelhos ao mesmo tempo: só um envia, e só um refaz', () async {
      final (a, banco) = await abrir();
      await pedido(a, '1', pecas: 8);
      a.aplicarProposta();
      await espera();
      final lento = _RepoLento(await SharedPreferences.getInstance(), banco), b = AppState(lento)..onToast = msgs.add;
      await espera();
      lento.parado = true; // o que o outro grava ainda não chegou aqui
      String tudo() => jsonEncode([for (final p in b.pedidos) p.toJson(), for (final o in b.ops) o.toJson(), for (final t in b.tiras) t.toJson()]);
      final antes = tudo(), ts = [await a.enviarTira(), await b.enviarTira()];
      expect([ts[0] != null, ts[1], msgs.any((m) => m.contains('Outro aparelho')), tudo() == antes], [true, null, true, true]);
      lento.volta();
      await pedido(a, '2', prazo: 9);
      expect([for (final s in [a, b]) (s.tiras.where((t) => t.enviada).length, s.ops.where((o) => o.etapaId == 'impressao').length, fila(s).join())], everyElement((1, 1, '2')));

      final t = ts[0]!, pedaco = t.pedacos.last.nome;
      lento.parado = true;
      final rs = await Future.wait([b.falhouAqui(t.id, pedaco), a.falhouAqui(t.id, pedaco)]);
      expect(rs.nonNulls.length, 1);
      expect((await banco.ouvir(Col.tiras).first).values.where((t) => t['origemId'] != null).length, 1);
      // com a lista em dia, o outro aparelho envia normalmente
      lento.volta();
      await pedido(a, '3', prazo: 9);
      expect((await enviar(b)).codigo, endsWith('-3'));
      await fim(b);
      await fim(a);
    });

    test('contador que o banco recusou volta ao valor gravado', () async {
      final (s, repo) = await abrir();
      await pedido(s, '1');
      final t = await enviar(s);
      expect(await s.separar(t.id, '1', 1), isTrue);
      repo.naoSalva = Col.tiras;
      expect(await Future.wait([s.separar(t.id, '1', 2), s.separar(t.id, '1', 3)]), [false, false]);
      expect(s.tira(t.id)!.separadas, {'1': 1});
      expect((await s.marcarImpressa(t.id), s.tira(t.id)!.status), (false, 'enviada'));
      await fim(s);
    });

    test('sem mais etapas, o pedido conclui e baixa o estoque uma vez; só a estampa ainda passa na conferência', () async {
      final (s, _) = await abrir();
      s.put(Col.itensEstoque, ItemEstoque(id: 'filme', nome: 'Filme', unidade: 'm', auto: 'filme'));
      await pedido(s, '1', pula: ['prensagem', 'conferencia']);
      await pedido(s, '2', pula: ['prensagem']);
      final t = await enviar(s);
      await s.marcarImpressa(t.id);
      await s.separar(t.id, '1', 4);
      await s.separar(t.id, '2', 4);
      await s.separar(t.id, '1', 3);
      await s.separar(t.id, '1', 4);
      expect([s.ped('1')!.status, s.ped('1')!.concluidoEm != null, for (final m in s.movimentos) m.pedidoId], ['concluido', true, '1']);
      expect((s.ped('2')!.status, op(s, '2', 'conferencia')!.status), ('em_producao', 'planejada'));
      await fim(s);
    });

    test('pedido cancelado depois do envio não avança', () async {
      final (s, _) = await abrir();
      await pedido(s, '1');
      final t = await enviar(s);
      s.cancelarPedido('1');
      await s.marcarImpressa(t.id);
      await s.separar(t.id, '1', 4);
      expect([s.ped('1')!.status, s.tira(t.id)!.avancados], ['cancelado', []]);
      await fim(s);
    });
  });

  group('arquivos em uso', () {
    test('logo da tira fica ao excluir o pedido e o mockup; o que ninguém usa sai', () async {
      final (s, repo) = await abrir();
      final l = await s.enviarLogo('m1', Face.costas, arte(300, 400), 'l.png');
      await s.salvarOrcamento(Mockup(id: 'm1', grade: {'M': 3}, logos: [l]), cliente: 'Ana', precoUnit: 40);
      await s.aprovarOrcamento('m1');
      final t = await enviar(s);
      await pedido(s, '9');
      s.excluirPedido('m1');
      s.excluirPedido('9');
      await espera(50);
      expect((s.ped('m1'), s.mockup('m1')), (null, null));
      Future<bool> tem(String p) async => await repo.baixarArquivo(p) != null;
      expect([await tem(l.tratadoPath!), await tem(l.origemPath!), await tem('a/9.png')], [true, false, false]);
      await fim(s);
      final (s2, _) = await abrir(limpa: false);
      expect(await s2.gerarArquivo(t.id, t.pedacos.first.nome), isNotNull);
      await fim(s2);
    });

    test('cópia do pedido usa a mesma arte: excluir ou trocar a de um não quebra o outro', () async {
      final (s, repo) = await abrir();
      final l = await s.enviarLogo('m1', Face.costas, arte(300, 400), 'l.png');
      await s.salvarOrcamento(Mockup(id: 'm1', grade: {'M': 3}, logos: [l]), cliente: 'Ana', precoUnit: 40);
      await s.aprovarOrcamento('m1');
      final c = s.copiaDoPedido(s.ped('m1')!)!;
      expect([c.aplicacoes.single.artePath, c.grade], [l.tratadoPath, {'M': 3}]);
      s.salvarPedido(c);
      s.excluirPedido('m1');
      await espera(50);
      expect(await repo.baixarArquivo(l.tratadoPath!), isNotNull);
      final d = s.copiaDoPedido(s.ped(c.id)!)!;
      s.salvarPedido(d);
      expect(await s.anexarArte(c.id, 0, arte(100, 100), 'n.png'), isTrue);
      await espera(50);
      expect((s.ped(d.id)!.aplicacoes.single.artePath, await repo.baixarArquivo(l.tratadoPath!) != null), (l.tratadoPath, true));
      await fim(s);
    });

    test('anexar que o banco recusou não troca a arte nem deixa arquivo solto', () async {
      final (s, repo) = await abrir();
      await pedido(s, '1');
      await espera();
      final prefs = await SharedPreferences.getInstance(), antes = prefs.getKeys().where((k) => k.contains('arquivo:')).toSet();
      repo.naoSalva = Col.pedidos;
      expect(await s.anexarArte('1', 0, arte(100, 100), 'n.png'), isFalse);
      await espera();
      expect([s.ped('1')!.aplicacoes.single.artePath, prefs.getKeys().where((k) => k.contains('arquivo:')).toSet()], ['a/1.png', antes]);
      await fim(s);
    });
  });
}

class _RepoFalho extends LocalRepo {
  String? naoSalva; // só esta coleção
  final naoLe = <String>{};
  _RepoFalho(super.prefs);
  @override
  Stream<Map<String, Map<String, dynamic>>> ouvir(String col) => naoLe.contains(col) ? Stream.error('sem internet') : super.ouvir(col);
  @override
  Future<void> salvar(String col, String id, Map<String, dynamic> doc) => col == naoSalva ? Future.error('sem internet') : super.salvar(col, id, doc);
}

/// Outro aparelho no mesmo [banco]; [parado] = as novidades não chegam nele.
class _RepoLento extends LocalRepo {
  final LocalRepo banco;
  bool parado = false;
  _RepoLento(super.prefs, this.banco);

  /// Voltou a internet: recebe tudo o que perdeu.
  void volta() {
    parado = false;
    Col.todas.forEach(banco.ouvir);
  }

  @override
  Stream<Map<String, Map<String, dynamic>>> ouvir(String col) => banco.ouvir(col).where((_) => !parado);
  @override
  Future<void> salvar(String col, String id, Map<String, dynamic> doc) => banco.salvar(col, id, doc);
  @override
  Future<void> criar(String col, String id, Map<String, dynamic> doc) => banco.criar(col, id, doc);
  @override
  Future<Uint8List?> baixarArquivo(String path) => banco.baixarArquivo(path);
}
