// Ações da montagem do filme: rascunho, envio, arquivos, separação e PCP. Contrato: docs/montagem-contrato.md.
// Posição, metros e DPI vêm sempre de core/montagem.dart.
part of 'app_state.dart';

const _kOutroEnviou = 'Outro aparelho acabou de enviar uma tira. Nada foi enviado daqui: espere a lista atualizar e confira de novo.';

extension MontagemState on AppState {
  // ---------------------------------------------------------------- rascunho
  /// O rascunho salvo comparado com a fila de agora.
  PropostaTira propostaTira() => _m('proposta', () => proporTira(tira(kRascunho), filaMontagem(estado, tiras, mockup), mockup, config, enviadas: tiras));

  /// Sem estas listas, gravar passaria por cima do rascunho dos outros. false = o aviso já apareceu.
  bool _leuParaMontar() {
    for (final (c, nome) in const [(Col.tiras, 'as tiras'), (Col.pedidos, 'os pedidos'), (Col.ops, 'a programação'), (Col.etapas, 'as etapas'), (Col.maquinas, 'as máquinas'), (Col.config, 'os ajustes')]) {
      if (leu(c)) continue;
      toast(!falhouAoLer(c)
          ? 'O app ainda está carregando $nome. Tente de novo em instantes.'
          : 'Não foi possível ler $nome. Confira a internet e abra o app de novo.${c == Col.tiras ? ' Se a aba Montagem é nova, rode o schema.sql outra vez (README).' : ''}');
      return false;
    }
    return true;
  }

  /// Mostra na hora e grava uma de cada vez. Se o banco recusar, volta ao que ele tem. false = não gravou, com aviso.
  Future<bool> _gravarTira(Tira t) async {
    final id = t.id, j = t.toJson(), vez = _gravandoTira, fim = Completer<void>();
    final c = _confirmada[id] ?? (naFila: 0, doc: _raw[Col.tiras]?[id]);
    _confirmada[id] = (naFila: c.naFila + 1, doc: c.doc);
    _gravandoTira = fim.future;
    _aplicarLocal(Col.tiras, id, j);
    var ok = false;
    try {
      await vez;
      await repo.salvar(Col.tiras, id, j);
      ok = true;
    } catch (e) {
      toast('Não foi possível salvar a tira agora. $e');
    }
    final (:naFila, :doc) = _confirmada[id]!;
    final certo = ok ? j : doc;
    if (naFila > 1) {
      _confirmada[id] = (naFila: naFila - 1, doc: certo);
    } else {
      _confirmada.remove(id);
      if (!ok) _aplicarLocal(Col.tiras, id, certo);
    }
    fim.complete();
    return ok;
  }

  void _salvarRascunho(Tira t) {
    // pedido antigo: a arte só está no mockup, que o operador não lê
    if (socio) {
      for (final b in t.blocos) {
        final p = ped(b.pedidoId), novo = p == null ? null : _comArteDoMockup(p);
        if (novo != null) put(Col.pedidos, novo);
      }
    }
    unawaited(_gravarTira(t));
  }

  /// Cópia do pedido com a arte e a grade que só estavam no mockup. null = nada a completar.
  Pedido? _comArteDoMockup(Pedido p) {
    final m = mockup(p.id), n = p.copy();
    if (m == null) return null;
    var mudou = false;
    for (final a in n.aplicacoes.where((a) => a.artePath == null)) {
      final l = m.logos.where((l) => kNomeFace[l.face] == a.local).firstOrNull;
      if (l?.tratadoPath == null) continue;
      a
        ..artePath = l!.tratadoPath
        ..pxLargura = l.pxLargura
        ..pxAltura = l.pxAltura;
      mudou = true;
    }
    if (n.grade.isEmpty && m.grade.isNotEmpty) {
      n.grade = {...m.grade};
      mudou = true;
    }
    return mudou ? n : null;
  }

  void aplicarProposta() {
    if (!_leuParaMontar()) return;
    final p = propostaTira();
    if (p.temMudanca) _salvarRascunho(p.nova);
  }

  /// Só este pedido sai do rascunho salvo (ou volta para ele); as outras diferenças continuam esperando o Aplicar.
  void adiarPedido(String pedidoId, bool adiar) {
    if (!_leuParaMontar()) return;
    final fila = filaMontagem(estado, tiras, mockup), p = fila.where((p) => p.id == pedidoId).firstOrNull, r = propostaTira().atual;
    if (p == null || r.adiados.contains(pedidoId) == adiar) return;
    final blocos = r.blocos.where((b) => b.pedidoId != pedidoId).toList();
    if (!adiar) {
      final ordem = {for (final (i, x) in fila.indexed) x.id: i};
      final i = blocos.indexWhere((b) => (ordem[b.pedidoId] ?? -1) > ordem[pedidoId]!);
      blocos.insert(i < 0 ? blocos.length : i, blocoDoPedido(p, mockup(pedidoId), config, tiras));
    }
    _salvarRascunho(r.com(
      params: r.blocos.isEmpty ? ParamsMontagem.de(config) : null,
      blocos: blocos,
      adiados: [...r.adiados.where((x) => x != pedidoId), if (adiar) pedidoId],
      versao: blocos.length == r.blocos.length ? null : r.versao + 1,
    ));
  }

  /// Preenche os vãos do bloco com as peças fixas de estoque, ou tira.
  void usarSobras(String pedidoId, bool usar) {
    if (!socio) return toast('Só um sócio pode usar as sobras com peças de estoque.');
    if (!_leuParaMontar()) return;
    final r = propostaTira().atual, b = r.blocos.where((b) => b.pedidoId == pedidoId).firstOrNull;
    if (b == null) return toast('Toque em Aplicar antes de usar as sobras deste pedido.');
    if (b.temEstoque == usar) return;
    final pecas = config.montagem.estoque;
    if (usar && !pecas.any((e) => e.pronta)) return toast('Nenhuma peça de estoque tem arte. Envie o PNG em Máquinas e tempos.');
    final n = usar ? comEstoque(b, pecas, r.params) : semEstoque(b);
    if (usar && !n.temEstoque) return toast('Nenhuma peça de estoque cabe nas sobras do ${b.codigo}.');
    _salvarRascunho(r.com(blocos: [for (final x in r.blocos) x.pedidoId == pedidoId ? n : x], versao: r.versao + 1));
  }

  // ---------------------------------------------------------------- envio
  /// O rascunho salvo, se já dá para enviar. null = o motivo já apareceu.
  Tira? _prontaParaEnviar() {
    final p = propostaTira(), t = p.nova.com(versao: p.atual.versao);
    if (p.temMudanca) {
      toast('A tira mudou. Confira a diferença e toque em Aplicar antes de enviar.');
      return null;
    }
    if (t.travas.isEmpty) return t;
    toast('A tira não pode ser enviada. ${t.travas.join(' ')}');
    return null;
  }

  Future<Map<String, Uint8List>> _artesDe(Tira t) async {
    final ps = artesDaTira(t).toList(), bs = await Future.wait(ps.map(_arte));
    return {for (final (i, p) in ps.indexed) p: ?bs[i]};
  }

  Future<Uint8List?> _arte(String path) => _ultimos(_artes, path, () => repo.baixarArquivo(path), 12);

  /// Trava o rascunho e move os pedidos para a impressão. Só devolve a tira depois que o banco confirmou.
  Future<Tira?> enviarTira() async {
    if (_enviando || !_leuParaMontar()) return null;
    _enviando = true;
    try {
      await _gravandoTira; // o Aplicar que acabou de ser tocado
      final r = _prontaParaEnviar();
      if (r == null) return null;
      final artes = await _artesDe(r), hashes = <String, String>{};
      for (final a in artesDaTira(r)) {
        final b = artes[a], h = b == null ? null : await compute(_hashSeAbre, b);
        if (h == null) {
          final quem = [for (final x in r.blocos) if (x.itens.any((i) => i.artePath == a)) x.codigo].join(', ');
          toast('O logo de $quem ${b == null ? 'não foi encontrado' : 'não abriu'}. Anexe o PNG de novo ou deixe o pedido para a próxima tira.');
          return null;
        }
        hashes[a] = h;
      }
      final agora = _prontaParaEnviar(); // alguém pode ter mexido enquanto os logos desciam
      if (agora == null) return null;
      if (jsonEncode(agora.toJson()) != jsonEncode(r.toJson())) {
        toast('A tira mudou enquanto os logos eram conferidos. Confira e envie de novo.');
        return null;
      }
      final m = _impressoraDa(r);
      final minutos = [for (final b in r.blocos) if ((ped(b.pedidoId), _etapaImpressao(ped(b.pedidoId))) case (final p?, final e?)) _jaFoi(p.id) ? _minutosDoBloco(b, m) : eng.duracaoEtapa(p, e, m, config)];
      final t = fecharTira(r, tiras, id: idProximaTira(tiras), agora: agoraMs(), hashes: hashes, previstoMin: minutos.fold(0, (s, x) => s + x));
      final outras = tiras;
      await repo.criar(Col.tiras, t.id, t.toJson());
      _aplicarLocal(Col.tiras, t.id, t.toJson());
      unawaited(_gravarTira(Tira(id: kRascunho, params: t.params)));
      _moverParaImpressao(t, m, outras);
      toast('Tira ${t.codigo} enviada: ${t.pedacos.length} ${t.pedacos.length == 1 ? 'arquivo' : 'arquivos'} para o RIP.');
      return t;
    } on JaExiste {
      toast(_kOutroEnviou);
      return null;
    } catch (e) {
      toast('Não foi possível enviar a tira agora. ${e is StateError ? e.message : e}');
      return null;
    } finally {
      _enviando = false;
    }
  }

  /// PNG do pedaço, das posições salvas. null = não gerou, e o motivo já apareceu.
  Future<Uint8List?> gerarArquivo(String tiraId, String pedaco) async {
    final t = tira(tiraId), n = t?.pedacos.indexWhere((p) => p.nome == pedaco) ?? -1;
    if (t == null || n < 0) {
      toast('O pedaço $pedaco não foi encontrado.');
      return null;
    }
    try {
      return await compute(gerarPedacoCompute, (tira: t.toJson(), pedaco: n, artes: await _artesDe(t)));
    } on ArteMudou catch (e) {
      toast('$e');
    } catch (e) {
      toast('Não foi possível gerar o arquivo agora. ${e is StateError ? e.message : e is FormatException ? e.message : e}');
    }
    return null;
  }

  /// Tira nova, já enviada, só com as fileiras do pedaço em diante, com a vez dela na agenda da impressora.
  /// A original fica como está.
  Future<Tira?> falhouAqui(String tiraId, String pedaco) async {
    if (_enviando || !_leuParaMontar()) return null;
    final o = tira(tiraId);
    if (o == null || !o.pedacos.any((p) => p.nome == pedaco)) {
      toast('O pedaço $pedaco não foi encontrado.');
      return null;
    }
    _enviando = true;
    try {
      final r = refazerDesde(o, pedaco);
      final m = _impressoraDa(r), outras = tiras;
      final t = fecharTira(r, outras, id: idProximaTira(outras), agora: agoraMs(), hashes: o.hashes, previstoMin: r.blocos.fold(0, (s, b) => s + _minutosDoBloco(b, m)));
      await repo.criar(Col.tiras, t.id, t.toJson());
      _aplicarLocal(Col.tiras, t.id, t.toJson());
      _moverParaImpressao(t, m, outras);
      toast('Tira ${t.codigo} pronta para reimprimir: ${nf(t.alturaMm / 1000)} m.');
      return t;
    } on JaExiste {
      toast(_kOutroEnviou);
      return null;
    } catch (e) {
      toast('Não foi possível refazer a tira agora. ${e is StateError ? e.message : e}');
      return null;
    } finally {
      _enviando = false;
    }
  }

  // ---------------------------------------------------------------- impressa e separação
  Future<bool> marcarImpressa(String tiraId, {double? metrosReais}) async {
    final t = tira(tiraId);
    if (t == null || !t.enviada || t.impressa) {
      toast(t?.impressa ?? false ? 'A tira ${t!.codigo} já está marcada como impressa.' : 'A tira ainda não foi enviada.');
      return false;
    }
    if (metrosReais != null && !(metrosReais > 0 && metrosReais.isFinite)) {
      toast('Informe os metros impressos em número.');
      return false;
    }
    final agora = agoraMs(), n = t.com(status: 'impressa', impressaEm: agora, realMm: metrosReais == null ? t.previstoMm : (metrosReais * 1000).round());
    if (!await _gravarTira(n)) return false;
    // a impressora está livre; o resto do pedido espera a separação
    for (final b in n.blocos) {
      final p = ped(b.pedidoId), e = _etapaImpressao(p);
      if (p == null || e == null) continue;
      final extra = ops.where((o) => o.id == _idReimpressao(p, e, n)).firstOrNull;
      if (extra != null) {
        _concluirOps([extra], agora);
      } else if (p.ativo && _primeiraDe(p.id)?.id == n.id) {
        _concluirEtapas(p, [e], agora);
      }
    }
    await _avancar([for (final b in n.blocos) b.pedidoId]);
    return true;
  }

  /// A tira em que o pedido é contado. null = o aviso já apareceu.
  Tira? _paraContar(String tiraId, String pedidoId) {
    final t = tira(tiraId);
    if (t != null && t.enviada && !t.reimpressao && t.tem(pedidoId)) return t;
    toast(t?.reimpressao ?? false ? 'Conte as peças na tira original, não na reimpressão.' : 'Este pedido não está numa tira enviada.');
    return null;
  }

  /// Grava quantas peças do pedido já foram separadas.
  Future<bool> separar(String tiraId, String pedidoId, int quantas) async {
    final t = _paraContar(tiraId, pedidoId);
    if (t == null) return false;
    final c = contagemDe(t, pedidoId), n = quantas.clamp(0, c.total);
    // contou depois da troca do logo: as velhas viram descarte de vez, mesmo que o logo antigo volte
    final nova = c.velhas == 0 ? t : _comDefeitos(t, pedidoId, const []);
    if ((n != c.separadas || c.velhas > 0) && !await _gravarTira(nova.com(separadas: {...t.separadas, pedidoId: n}))) return false;
    await _avancar([pedidoId]);
    return true;
  }

  /// Estampas estragadas do pedido nesta tira, na ordem dos itens do bloco. Elas saem da conta da separação e entram
  /// sozinhas na próxima tira; o pedido só segue depois que as novas forem impressas e separadas.
  Future<bool> marcarDefeitos(String tiraId, String pedidoId, List<int> quantas) async {
    final t = _paraContar(tiraId, pedidoId), p = ped(pedidoId);
    if (t == null) return false;
    if (p == null || !p.ativo) {
      toast('Este pedido já foi encerrado. Para reimprimir, reabra ou faça um pedido novo.');
      return false;
    }
    final n = _comDefeitos(t, pedidoId, quantas), c = contagemDe(t, pedidoId);
    if (!await _gravarTira(n.com(separadas: {...t.separadas, pedidoId: min(c.separadas, n.boas(pedidoId))}))) return false;
    final mais = n.totalDefeitos(pedidoId) - t.totalDefeitos(pedidoId) - c.velhas; // as de logo trocado já iam de novo
    if (mais > 0) toast(mais == 1 ? 'A estampa com defeito de ${p.codigo} vai de novo na próxima tira.' : '$mais estampas com defeito de ${p.codigo} vão de novo na próxima tira.');
    await _avancar([pedidoId]);
    return true;
  }

  /// Os defeitos do pedido nesta tira passam a ser [quantas] por item; as de logo trocado entram todas.
  /// O que não vier em [quantas] fica como estava.
  Tira _comDefeitos(Tira t, String pedidoId, List<int> quantas) {
    final itens = t.blocos.firstWhere((b) => b.pedidoId == pedidoId).itens, velhos = logosTrocados(t, pedidoId);
    return t.com(defeitos: {
      ...t.defeitos,
      pedidoId: [for (final (i, it) in itens.indexed) velhos.contains(i) ? it.qtd : (quantas.elementAtOrNull(i) ?? t.defeitosDe(pedidoId, i)).clamp(0, it.qtd)],
    });
  }

  /// Quantas estampas separar do pedido nesta tira, quantas já foram, e quantas têm o logo de antes da troca.
  ({int total, int separadas, int velhas}) contagemDe(Tira t, String pedidoId) => contagem(t, pedidoId, ped(pedidoId), mockup(pedidoId), config);

  /// Itens do bloco cujo logo foi trocado no pedido depois do envio.
  Set<int> logosTrocados(Tira t, String pedidoId) {
    final p = ped(pedidoId), b = t.blocos.where((b) => b.pedidoId == pedidoId).firstOrNull;
    return p == null || !p.ativo || b == null ? const {} : itensComLogoVelho(b, itensDoPedido(p, mockup(pedidoId), config));
  }

  /// Estampas que ainda não foram para o RIP, num pedido que já teve tira enviada.
  int faltamNoFilme(String pedidoId) {
    final p = ped(pedidoId);
    return p == null || !p.ativo ? 0 : faltaReimprimir(p, mockup(pedidoId), config, tiras);
  }

  /// Por que o pedido, já separado, ainda não segue. null = nada o segura fora da contagem.
  String? esperaDoPedido(String pedidoId) {
    final n = faltamNoFilme(pedidoId);
    if (n > 0) return n == 1 ? 'Falta 1 estampa: ela vai na próxima tira.' : 'Faltam $n estampas: elas vão na próxima tira.';
    final minhas = tiras.where((t) => t.enviada && t.tem(pedidoId)), t = minhas.where((t) => !t.impressa).firstOrNull;
    if (t != null) return 'Falta marcar a tira ${t.codigo} como impressa.';
    final s = minhas.where((t) => !t.reimpressao).where((t) {
      final n = contagemDe(t, pedidoId);
      return n.separadas < n.total;
    }).firstOrNull;
    return s == null ? null : 'Falta separar na tira ${s.codigo}.';
  }

  // ---------------------------------------------------------------- PCP
  Etapa? _etapaImpressao(Pedido? p) => p == null ? null : etapas.where((e) => e.recursoTipo == 'impressora' && !p.etapasPuladas.contains(e.id)).firstOrNull;

  /// A impressora em que o primeiro pedido já estava programado, senão a primeira ligada.
  Maquina? _impressoraDa(Tira t) {
    final ligadas = maqAtivas('impressora'), ids = {for (final b in t.blocos) for (final o in opsDoPedido(b.pedidoId)) if (o.recursoTipo == 'impressora') o.maquinaId};
    return ligadas.where((m) => m.id == ids.firstOrNull).firstOrNull ?? ligadas.firstOrNull;
  }

  /// O pedido já foi numa tira enviada?
  bool _jaFoi(String pid) => _primeiraDe(pid) != null;

  /// A primeira tira enviada com o pedido: a impressão dele na agenda é a etapa normal. As outras têm operação própria.
  Tira? _primeiraDe(String pid) => (tiras.where((t) => t.enviada && !t.reimpressao && t.tem(pid)).toList()..sort((a, b) => a.enviadaEm!.compareTo(b.enviadaEm!))).firstOrNull;

  /// Impressão a mais do pedido (reimpressão ou estampas que faltavam) na agenda, uma por tira.
  static String _idReimpressao(Pedido p, Etapa e, Tira t) => '${p.id}:${e.id}:${t.id}';

  /// A tira desta operação e o bloco do pedido nela. null = operação normal, do pedido inteiro.
  (Tira, Bloco)? reimpressaoDaOp(Op o) {
    final prefixo = '${o.pedidoId}:${o.etapaId}:';
    final t = o.id.startsWith(prefixo) ? tira(o.id.substring(prefixo.length)) : null, b = t?.blocos.where((b) => b.pedidoId == o.pedidoId).firstOrNull;
    return b == null ? null : (t!, b);
  }

  /// Tempo da impressora só para este bloco.
  double _minutosDoBloco(Bloco b, Maquina? m) {
    final t = m?.tempos ?? Tempos();
    return eng.arredondaSlot(t.setupMin + t.porMetroMin * b.alturaMm / 1000 + (t.porAplicacaoMin + t.porPecaMin) * b.pecas, config);
  }

  /// Conclui as operações e libera o tempo que sobrou delas.
  void _concluirOps(Iterable<Op> quais, int agora) {
    final x = agora - (agora - sod(agora)) % (config.slotMin * kMin); // começo do bloco de tempo de agora
    for (final o in quais.toList()) {
      if (o.status == 'concluida' && o.fim <= x) continue;
      put(Col.ops, o.copy()
        ..status = 'concluida'
        ..inicio = min(o.inicio, x)
        ..fim = min(o.fim, x)
        ..inicioReal ??= agora
        ..fimReal ??= agora);
    }
  }

  /// Conclui as etapas (criando a operação que faltar, para ela não voltar à agenda) e libera o tempo que sobrou delas.
  void _concluirEtapas(Pedido p, Iterable<Etapa> quais, int agora) {
    final x = agora - (agora - sod(agora)) % (config.slotMin * kMin); // começo do bloco de tempo de agora
    for (final e in quais) {
      if (p.etapasPuladas.contains(e.id)) continue;
      final l = opsDoPedido(p.id).where((o) => o.etapaId == e.id && reimpressaoDaOp(o) == null).toList();
      final o = l.firstOrNull ??
          Op(id: '${p.id}:${e.id}', pedidoId: p.id, etapaId: e.id, seq: etapas.indexWhere((y) => y.id == e.id), recursoTipo: e.recursoTipo, inicio: x, fim: x, duracaoMin: eng.duracaoEtapa(p, e, null, config), cargaOperador: e.cargaOperador ?? 1);
      _concluirOps([o], agora);
    }
  }

  /// Conclui o que vem antes da impressão, inicia a impressão de cada pedido, uma depois da outra na [m], e reencaixa
  /// o resto da agenda. Pedido de fora da tira que não estava programado continua sem programar.
  /// Pedido que já foi numa das [outras] ganha uma impressão a mais, só do tamanho do bloco: a primeira fica como está.
  void _moverParaImpressao(Tira t, Maquina? m, List<Tira> outras) {
    final foram = {for (final x in outras) if (x.enviada) for (final b in x.blocos) b.pedidoId};
    final agora = agoraMs(), meus = [for (final b in t.blocos) if (!foram.contains(b.pedidoId)) ?ped(b.pedidoId)], ids = {for (final p in meus) p.id};
    final imp = {for (final p in meus) p.id: _etapaImpressao(p)?.id};
    for (final p in meus) {
      _concluirEtapas(p, etapas.takeWhile((e) => e.id != imp[p.id] && imp[p.id] != null), agora);
    }
    for (final o in _acharLugar(meus, m, agora)) {
      put(Col.ops, o
        ..status = 'em_andamento'
        ..inicioReal = agora);
    }
    for (final b in t.blocos.where((b) => foram.contains(b.pedidoId))) {
      final p = ped(b.pedidoId), e = _etapaImpressao(p);
      if (p == null || m == null || e == null) continue;
      final o = _acharLugar([p], m.copy()..tempos = Tempos(setupMin: _minutosDoBloco(b, m)), agora, extra: true).firstOrNull;
      if (o == null) {
        toast('A reimpressão de ${p.codigo} não coube na agenda da impressora.');
        continue;
      }
      put(Col.ops, Op.fromJson({...o.toJson(), 'id': _idReimpressao(p, e, t)})
        ..status = 'em_andamento'
        ..inicioReal = agora);
    }
    for (final p in meus) {
      put(Col.pedidos, p.copy()..status = 'em_producao');
    }
    _programar(estado.comPedidos([for (final p in pedidos) if (ids.contains(p.id) || opsDoPedido(p.id).isNotEmpty) p]), 'A tira ${t.codigo} foi para a impressão.');
  }

  /// O motor acha o lugar da impressão destes pedidos na [m], em volta do que já está fixo na agenda.
  /// [extra] = impressão a mais: as que o pedido já tem também ficam no lugar.
  List<Op> _acharLugar(List<Pedido> meus, Maquina? m, int agora, {bool extra = false}) {
    final ids = {for (final p in meus) p.id}, imp = {for (final p in meus) p.id: _etapaImpressao(p)?.id};
    const outro = '~'; // dono emprestado das operações que não mudam de lugar
    final r = eng.programar(
        eng.Estado(
          config: config,
          operadores: operadores,
          maquinas: [for (final x in maquinas) if (x.tipo != 'impressora') x, ?m],
          etapas: etapas,
          pedidos: [
            if (extra) Pedido(id: outro, codigo: '', status: 'concluido', criadoEm: 0),
            for (final p in pedidos) if (!ids.contains(p.id) && opsDoPedido(p.id).isNotEmpty && p.status != 'orcamento') p.copy()..status = 'concluido',
            for (final (i, p) in meus.indexed)
              p.copy()
                ..status = 'novo'
                ..prioridade = i
                ..liberadoEm = null
                ..etapasPuladas = [for (final e in etapas) if (e.id != imp[p.id]) e.id],
          ],
          ops: extra ? [for (final o in ops) ids.contains(o.pedidoId) ? (o.copy()..pedidoId = outro) : o] : ops.where((o) => imp[o.pedidoId] != o.etapaId).toList(),
          itensEstoque: [],
          movimentos: [],
        ),
        agora);
    return r.ops.where((o) => imp[o.pedidoId] == o.etapaId).toList();
  }

  /// Impressões de tira ainda na máquina que já passaram da hora e têm outra depois na mesma impressora. Só a última
  /// pode estar atrasada: sem isto o motor esticaria todas até agora, uma por cima da outra.
  Set<String> _jaPassouNaTira(int agora) {
    final out = <String>{}, naFila = <String?, Map<String, Op>>{};
    for (final t in tiras.where((t) => t.enviada && !t.impressa)) {
      for (final b in t.blocos) {
        for (final o in opsDoPedido(b.pedidoId)) {
          if (o.recursoTipo == 'impressora' && o.status == 'em_andamento') (naFila[o.maquinaId] ??= {})[o.id] = o;
        }
      }
    }
    for (final m in naFila.values) {
      final l = m.values.toList()..sort((a, b) => a.fim.compareTo(b.fim));
      out.addAll([for (final o in l.take(max(0, l.length - 1))) if (o.fim <= agora) o.id]);
    }
    return out;
  }

  /// Pedido impresso e todo separado, em todas as tiras dele: conclui tudo até a prensa, uma vez só.
  Future<void> _avancar(Iterable<String> ids) async {
    final feitos = <String>{}, agora = agoraMs();
    for (final id in ids) {
      final p = ped(id);
      if (p == null || !p.ativo || !prontoParaAvancar(p, mockup(id), config, tiras)) continue;
      feitos.add(id);
      final i = etapas.indexWhere((e) => e.id == _etapaImpressao(p)?.id), f = etapas.indexWhere((e) => e.recursoTipo == 'prensa', max(0, i));
      if (i >= 0) _concluirEtapas(p, etapas.take(f < 0 ? etapas.length : f), agora);
      final prontas = {for (final o in opsDoPedido(id)) if (o.status == 'concluida') o.etapaId};
      final falta = etapas.where((e) => !p.etapasPuladas.contains(e.id) && !prontas.contains(e.id)).firstOrNull;
      if (falta == null) {
        toast(_concluirPedido(p, agora));
      } else {
        if (p.status != 'em_producao') put(Col.pedidos, p.copy()..status = 'em_producao');
        toast('${p.codigo} separado. Próxima etapa: ${falta.nome}.');
      }
    }
    // marca em todas de uma vez, antes de esperar o banco: outro toque não avança de novo
    await Future.wait([
      for (final t in tiras.where((t) => t.enviada && !t.reimpressao).toList())
        if ([for (final b in t.blocos) if (feitos.contains(b.pedidoId) && !t.avancados.contains(b.pedidoId)) b.pedidoId] case final l when l.isNotEmpty)
          _gravarTira(t.com(avancados: [...t.avancados, ...l]))
    ]);
  }

  // ---------------------------------------------------------------- arte
  /// Bytes do logo para a prévia. null = não achou ou sem internet.
  Future<Uint8List?> imagemArte(String path) async {
    try {
      return await _arte(path);
    } catch (_) {
      return null;
    }
  }

  /// Recorta rente à tinta, sem mexer no fundo, e sobe. null = o motivo já apareceu.
  /// [enviadas] = SHA-256 -> arquivo: se for a mesma arte de uma tira enviada, usa o que já existe em vez de subir outro.
  Future<({String path, int largura, int altura})?> _subirArte(String pasta, Uint8List bytes, String nomeArquivo, {Map<String, String> enviadas = const {}}) async {
    try {
      final r = await compute(_recortarArte, (bytes: bytes, maxPx: kIsWeb ? AppState.kMaxPxWeb : null));
      if (r == null) {
        toast('O arquivo $nomeArquivo não abriu ou está todo transparente. Use PNG ou JPG.');
        return null;
      }
      final igual = enviadas.isEmpty ? null : enviadas[await compute(sha256Hex, r.png)];
      return (path: igual ?? await _subir(pasta, 'arte', 'png', r.png), largura: r.largura, altura: r.altura);
    } catch (e) {
      toast('Não foi possível enviar o arquivo $nomeArquivo agora. $e');
      return null;
    }
  }

  /// Põe o PNG na aplicação do pedido. A largura fica; a altura segue a proporção do PNG.
  Future<bool> anexarArte(String pedidoId, int aplicacao, Uint8List bytes, String nomeArquivo) async {
    Aplicacao? alvo(Pedido? p) => p == null || p.orcamentoPendente || aplicacao < 0 || aplicacao >= p.aplicacoes.length ? null : p.aplicacoes[aplicacao];
    final antes = alvo(ped(pedidoId));
    if (!socio || antes == null || antes.larguraCm <= 0) {
      toast(!socio
          ? 'Só um sócio pode anexar a arte.'
          : antes == null
              ? 'Esta estampa não foi encontrada no pedido.'
              : 'Informe a largura da estampa no pedido antes de anexar a arte.');
      return false;
    }
    // anexar de novo o mesmo PNG não é troca: não faz reimprimir
    final r = await _subirArte(pedidoId, bytes, nomeArquivo, enviadas: {
      for (final t in tiras) if (t.enviada) for (final b in t.blocos) if (b.pedidoId == pedidoId) for (final i in b.itens) ?t.hashes[i.artePath]: i.artePath!
    });
    if (r == null) return false;
    final p = ped(pedidoId)?.copy(), a = alvo(p); // o pedido pode ter mudado enquanto subia
    try {
      if (a == null || a.local != antes.local) throw 'O pedido mudou enquanto o arquivo subia.';
      final velho = a.artePath;
      a
        ..artePath = r.path
        ..pxLargura = r.largura
        ..pxAltura = r.altura
        ..alturaCm = max(.1, r1(a.larguraCm * r.altura / r.largura));
      await repo.salvar(Col.pedidos, pedidoId, p!.toJson());
      _aplicarLocal(Col.pedidos, pedidoId, p.toJson());
      if (velho != null) unawaited(_apagarSemUso({velho}));
      final falta = faltamNoFilme(pedidoId);
      toast('${antes.artePath == null ? 'Arte anexada ao' : 'Arte trocada no'} pedido ${p.codigo}.${falta > 0 ? ' Parte dele já tinha ido para o RIP: ${falta == 1 ? '1 estampa vai' : '$falta estampas vão'} na próxima tira.' : ''}');
      if (_jaFoi(pedidoId)) await _avancar([pedidoId]);
      return true;
    } catch (e) {
      unawaited(_apagarSemUso({r.path}));
      toast('Não foi possível anexar a arte agora. $e');
      return false;
    }
  }

  /// Sobe a arte da peça de estoque e devolve a peça preenchida; a tela salva com os ajustes.
  Future<PecaEstoque?> enviarArteEstoque(PecaEstoque peca, Uint8List bytes, String nomeArquivo) async {
    if (!socio) {
      toast('Só um sócio pode mudar as peças de estoque.');
      return null;
    }
    final r = await _subirArte('estoque', bytes, nomeArquivo);
    return r == null ? null : PecaEstoque(peca.id, peca.nome, peca.larguraCm, artePath: r.path, pxLargura: r.largura, pxAltura: r.altura, ativa: peca.ativa);
  }
}

// ---------------------------------------------------------------- corpos do compute
/// SHA-256 do arquivo; null = o PNG não abre.
String? _hashSeAbre(Uint8List b) {
  try {
    return img.decodePng(b) == null ? null : sha256Hex(b);
  } catch (_) {
    return null;
  }
}

/// PNG rente à tinta. null = não é PNG nem JPG, ou não tem nada visível.
({Uint8List png, int largura, int altura})? _recortarArte(({Uint8List bytes, int? maxPx}) r) {
  var im = abrirLogo(r.bytes);
  if (im == null) return null;
  if (r.maxPx != null) im = reduzirSeMaior(im, r.maxPx!);
  final a = areaDaTinta(im);
  if (a == null) return null;
  if (a.largura < im.width || a.altura < im.height) im = img.copyCrop(im, x: a.x, y: a.y, width: a.largura, height: a.altura);
  return (png: img.encodePng(im, level: 4, singleFrame: true), largura: im.width, altura: im.height);
}
