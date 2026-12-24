// Estado do app: dados vindos do banco (em tempo real), quem está logado e as ações principais.
import 'dart:async';
import 'dart:convert';
import 'dart:math' show max, min;

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

import '../core/engine.dart' as eng;
import '../core/estoque.dart' as est;
import '../core/filme_png.dart';
import '../core/financeiro_calc.dart';
import '../core/frases.dart';
import '../core/logo_proc.dart';
import '../core/mockup.dart';
import '../core/models.dart';
import '../core/montagem.dart';
import '../core/sha256.dart';
import '../core/util.dart';
import '../data/repo.dart';

part 'montagem_state.dart';

class Contexto {
  final Map<String, int> atrasa; // pedidoId -> fim previsto (quando passa do prazo)
  final Map<String, List<est.Falta>> faltas;
  final Map<String, int?> fim;
  Contexto(this.atrasa, this.faltas, this.fim);
}

class AppState extends ChangeNotifier {
  final Repo repo;
  void Function(String msg)? onToast;

  AppState(this.repo) {
    _subUser = repo.usuarioMudou.listen((_) => _reconectar());
    _reconectar();
  }

  StreamSubscription? _subUser;
  final List<StreamSubscription> _subs = [];
  final Map<String, Map<String, Map<String, dynamic>>> _raw = {};
  final Set<String> carregado = {}; // já respondeu, com dados ou com erro
  final Set<String> _lidas = {};
  int _rev = 0; // muda a cada alteração de dados (para memorizar cálculos)

  Usuario? get usuario => repo.usuario;
  bool get socio => usuario?.socio ?? false;
  bool get logado => usuario != null;
  bool get pronto => carregado.containsAll([Col.maquinas, Col.etapas, Col.config]);

  /// Os dados da coleção chegaram pelo menos uma vez.
  bool leu(String col) => _lidas.contains(col);

  /// Tentou ler e nunca conseguiu: lista vazia aqui não quer dizer que não há nada.
  bool falhouAoLer(String col) => carregado.contains(col) && !leu(col);

  // ---------------------------------------------------------------- assinaturas
  void _reconectar() {
    for (final s in _subs) {
      s.cancel();
    }
    _subs.clear();
    _raw.clear();
    carregado.clear();
    _lidas.clear();
    _codigos.clear();
    _cache.clear();
    _origens.clear();
    _pequenas.clear();
    _artes.clear();
    _subidos.clear();
    resultado = null;
    if (usuario == null) {
      notifyListeners();
      return;
    }
    final cols = [...Col.todas, if (socio) ...Col.restritas];
    for (final c in cols) {
      _subs.add(repo.ouvir(c).listen((m) {
        // tira ainda gravando: o eco de uma gravação anterior não pode voltar o contador na tela
        _raw[c] = c == Col.tiras && _confirmada.isNotEmpty ? {...m, for (final id in _confirmada.keys) id: ?_raw[c]?[id]} : m;
        carregado.add(c);
        _lidas.add(c);
        _mudou();
      }, onError: (Object e) {
        carregado.add(c);
        toast('Falha ao ler $c: $e');
        _mudou();
      }));
    }
    notifyListeners();
  }

  Timer? _tNotif;
  void _mudou() {
    _rev++;
    _cache.clear();
    _tNotif ??= Timer(const Duration(milliseconds: 16), () {
      _tNotif = null;
      notifyListeners();
    });
  }

  @override
  void dispose() {
    _subUser?.cancel();
    for (final s in _subs) {
      s.cancel();
    }
    super.dispose();
  }

  void toast(String msg) => onToast?.call(msg);

  // ---------------------------------------------------------------- leitura tipada (memorizada)
  final Map<String, Object?> _cache = {};
  T _m<T>(String k, T Function() f) => (_cache.containsKey(k) ? _cache[k] : (_cache[k] = f())) as T;

  List<T> _lista<T>(String col, T Function(Map<String, dynamic>) f) =>
      _m('L$col', () => (_raw[col]?.values ?? const <Map<String, dynamic>>[]).map(f).toList());

  Config get config => _m('config', () {
        final d = _raw[Col.config]?['geral'];
        return d == null ? Config.padrao() : Config.fromJson(d);
      });
  List<Operador> get operadores => _lista(Col.operadores, Operador.fromJson)..sort((a, b) => a.nome.compareTo(b.nome));
  List<Maquina> get maquinas => _lista(Col.maquinas, Maquina.fromJson)..sort((a, b) => a.ordem != b.ordem ? a.ordem.compareTo(b.ordem) : a.id.compareTo(b.id));
  List<Etapa> get etapas => _lista(Col.etapas, Etapa.fromJson)..sort((a, b) => a.ordem != b.ordem ? a.ordem.compareTo(b.ordem) : a.id.compareTo(b.id));
  List<Pedido> get pedidos => _lista(Col.pedidos, Pedido.fromJson);
  List<Op> get ops => _lista(Col.ops, Op.fromJson);
  List<ItemEstoque> get itensEstoque => _lista(Col.itensEstoque, ItemEstoque.fromJson);
  List<Movimento> get movimentos => _lista(Col.movimentos, Movimento.fromJson);
  List<Marco> get marcos => _lista(Col.marcos, Marco.fromJson);
  List<Tira> get tiras => _lista(Col.tiras, Tira.fromJson);
  List<Cliente> get clientes => _lista(Col.clientes, Cliente.fromJson);
  List<Produto> get produtos => _lista(Col.produtos, Produto.fromJson)..sort((a, b) => semAcento(a.nome).compareTo(semAcento(b.nome)));
  Produto? produto(String? id) => id == null ? null : produtos.where((x) => x.id == id).firstOrNull;
  List<Mockup> get mockups => _lista(Col.mockups, Mockup.fromJson);
  Mockup? mockup(String? id) => id == null ? null : mockups.where((x) => x.id == id).firstOrNull;
  List<DataComercial> get datasComerciais => _lista(Col.datasComerciais, DataComercial.fromJson);
  List<FinDespesa> get finDespesas => _lista(Col.finDespesas, FinDespesa.fromJson);
  List<FinVenda> get finVendas => _lista(Col.finVendas, FinVenda.fromJson);
  List<FinCusto> get finCustos => _lista(Col.finCustos, FinCusto.fromJson);
  FinParams? get finParamsSalvos => _m('finp', () {
        final d = _raw[Col.finConfig]?['financeiro'];
        return d == null ? null : FinParams(d);
      });
  FinParams get finParams => finParamsSalvos ?? FinParams();

  eng.Estado get estado => _m(
      'estado',
      () => eng.Estado(
            config: config,
            operadores: operadores,
            maquinas: maquinas,
            etapas: etapas,
            pedidos: pedidos,
            ops: ops,
            itensEstoque: itensEstoque,
            movimentos: movimentos,
          ));

  Maquina? maq(String? id) => id == null ? null : maquinas.where((m) => m.id == id).firstOrNull;
  Etapa? etp(String? id) => etapas.where((x) => x.id == id).firstOrNull;
  Pedido? ped(String? id) => id == null ? null : _m('pedMap', () => {for (final p in pedidos) p.id: p})[id];
  ItemEstoque? itemE(String? id) => itensEstoque.where((x) => x.id == id).firstOrNull;
  Cliente? cliente(String? id) => id == null ? null : clientes.where((x) => x.id == id).firstOrNull;
  List<Maquina> maqAtivas([String? tipo]) => maquinas.where((m) => m.ativa && (tipo == null || m.tipo == tipo)).toList();
  int get nOperadores => operadores.where((o) => o.ativo).length.clamp(1, 99);
  String get nomeOperador => operadores.where((o) => o.ativo).firstOrNull?.nome ?? 'Operador';

  List<Op> opsDoPedido(String pid) => _m('opsPed', () {
        final m = <String, List<Op>>{};
        for (final o in ops) {
          m.putIfAbsent(o.pedidoId, () => []).add(o);
        }
        for (final l in m.values) {
          l.sort((a, b) => a.seq != b.seq ? a.seq.compareTo(b.seq) : a.inicio.compareTo(b.inicio));
        }
        return m;
      })[pid] ??
      const [];

  String nomeOp(Op o) {
    final p = ped(o.pedidoId), et = etp(o.etapaId);
    return '${p?.codigo ?? '?'} · ${et?.nome ?? o.etapaId}${switch (reimpressaoDaOp(o)) { (final t, _) => ' (tira ${t.codigo})', null => '' }} · ${p?.cliente ?? ''}';
  }

  /// Atrasos, faltas de material e fim previsto dos pedidos em aberto.
  Contexto contexto() => _m('ctx', () {
        final e = estado;
        final atrasa = <String, int>{}, faltas = <String, List<est.Falta>>{}, fim = <String, int?>{};
        for (final p in e.pedidos) {
          if (!p.ativo) continue;
          final f = eng.fimPrevisto(e, p.id);
          fim[p.id] = f;
          final lim = parseYmd(p.prazo);
          if (f != null && lim != null && f > addDays(lim, 1)) atrasa[p.id] = f;
          final fl = est.faltasPedido(e, p.id);
          if (fl.isNotEmpty) faltas[p.id] = fl;
        }
        return Contexto(atrasa, faltas, fim);
      });

  List<eng.Conflito> conflitos() => _m('confl', () => eng.validar(estado));
  List<est.Saldo> saldos() => _m('saldos', () => est.saldos(estado));
  int get rev => _rev;

  // ---------------------------------------------------------------- gravação
  void _aplicarLocal(String col, String id, Map<String, dynamic>? doc) {
    final m = Map<String, Map<String, dynamic>>.of(_raw[col] ?? {});
    if (doc == null) {
      m.remove(id);
    } else {
      m[id] = doc;
    }
    _raw[col] = m;
    _mudou();
  }

  void put(String col, Doc d) {
    if (d is Pedido && d.orcamentoPendente && d.status != 'orcamento' && d.status != 'cancelado') {
      return toast('O orçamento ${d.codigo} só entra na produção pelo botão Aprovar.');
    }
    final j = d.toJson();
    _aplicarLocal(col, d.id, j);
    repo.salvar(col, d.id, j).catchError((Object e) => toast('Não foi possível salvar agora. $e'));
  }

  void del(String col, String id) {
    _aplicarLocal(col, id, null);
    repo.apagar(col, id).catchError((Object e) => toast('Não foi possível apagar agora. $e'));
  }

  void putConfig(Config c) => put(Col.config, c);
  void putFinParams(FinParams p) => put(Col.finConfig, p);

  // ---------------------------------------------------------------- ações gerais
  /// Cria a configuração padrão (máquinas, etapas, operador e turno).
  void seed() {
    final ini = eng.estadoInicial();
    putConfig(ini.config);
    for (final m in ini.maquinas) {
      put(Col.maquinas, m);
    }
    for (final e in ini.etapas) {
      put(Col.etapas, e);
    }
    for (final o in ini.operadores) {
      put(Col.operadores, o);
    }
    toast('Configuração padrão criada.');
  }

  void carregarExemplos() {
    final now = agoraMs();
    final ex = est.estoqueExemplo(now);
    for (final it in ex.itens) {
      if (itemE(it.id) == null) put(Col.itensEstoque, it);
    }
    for (final m in ex.movimentos) {
      if (!movimentos.any((x) => x.id == m.id)) put(Col.movimentos, m);
    }
    final peds = eng.exemplos(now);
    for (final p in peds) {
      if (ped(p.id) == null) put(Col.pedidos, p);
    }
    toast('${peds.length} pedidos e ${ex.itens.length} itens de estoque de exemplo carregados.');
  }

  String proxCodigo() {
    var mx = 0;
    for (final c in [for (final p in pedidos) p.codigo, ..._codigos.values]) {
      final m = RegExp(r'(\d+)').firstMatch(c);
      if (m != null) mx = mx > int.parse(m[1]!) ? mx : int.parse(m[1]!);
    }
    return 'P-${(mx + 1).toString().padLeft(4, '0')}';
  }

  // ---------------------------------------------------------------- programação
  eng.ResultadoProgramacao? resultado;
  int? resultadoQuando;
  String? ultimoMov;

  void programar([String? msg]) => _programar(estado, msg);

  void _programar(eng.Estado e, [String? msg]) {
    final agora = agoraMs(), passou = _jaPassouNaTira(agora);
    final r = eng.programar(e.comOps([for (final o in ops) passou.contains(o.id) ? (o.copy()..status = 'concluida') : o]), agora);
    for (final o in r.ops) {
      if (passou.contains(o.id)) o.status = 'em_andamento';
    }
    final ids = r.ops.map((o) => o.id).toSet();
    final atuais = {for (final o in ops) o.id: o};
    for (final o in r.ops) {
      final a = atuais[o.id];
      if (a == null || !mapEquals(a.toJson(), o.toJson())) put(Col.ops, o);
    }
    for (final o in ops.toList()) {
      if (!ids.contains(o.id)) del(Col.ops, o.id);
    }
    final com = r.ops.map((o) => o.pedidoId).toSet();
    for (final p in pedidos.toList()) {
      if (p.status == 'novo' && com.contains(p.id)) put(Col.pedidos, p.copy()..status = 'programado');
    }
    resultado = r;
    resultadoQuando = agoraMs();
    ultimoMov = msg;
    notifyListeners();
  }

  /// Move a operação (arrastando no Gantt ou pelo painel) e trava no lugar.
  void moverOp(String opId, String? maquinaId, int inicio) {
    final o0 = ops.where((o) => o.id == opId).firstOrNull;
    if (o0 == null) return;
    final o = o0.copy();
    final p = ped(o.pedidoId);
    if (p?.status == 'orcamento') return; // só entra na agenda depois de aprovado
    final et = etp(o.etapaId);
    if (o.recursoTipo != null) {
      final m = maq(maquinaId);
      if (m != null && m.tipo == o.recursoTipo) {
        if (m.id != o.maquinaId && p != null && et != null) {
          o.duracaoMin = switch (reimpressaoDaOp(o)) { (_, final b) => _minutosDoBloco(b, m), null => eng.duracaoEtapa(p, et, m, config) };
          o.cargaOperador = et.cargaOperador ?? m.cargaOperador;
        }
        o.maquinaId = m.id;
      }
    }
    o.inicio = inicio;
    o.fim = eng.fimDe(estado, o, inicio);
    o.travada = true;
    put(Col.ops, o);
    final m = maq(o.maquinaId);
    final confl = conflitos().where((c) => c.opId == o.id).map((c) => c.msg).toList();
    ultimoMov = '${nomeOp(o)} foi para ${dmhm(o.inicio)}${m != null ? ' na ${m.nome}' : ''} e ficou travada.'
        '${confl.isNotEmpty ? ' Atenção: ${confl.join('; ')}' : ''}';
    notifyListeners();
  }

  void destravar(String opId, {bool reprogramar = false}) {
    final o = ops.where((x) => x.id == opId).firstOrNull;
    if (o == null) return;
    put(Col.ops, o.copy()..travada = false);
    if (reprogramar) {
      programar('${nomeOp(o)} voltou para o automático.');
    } else {
      toast('Destravada. Ela muda de lugar na próxima programação.');
    }
  }

  // ---------------------------------------------------------------- tela do operador
  String iniciarOp(String id) {
    final o0 = ops.where((o) => o.id == id).firstOrNull;
    if (o0 == null || o0.status != 'planejada') return '';
    final p = ped(o0.pedidoId);
    if (p?.status == 'orcamento') return '';
    put(Col.ops, o0.copy()
      ..status = 'em_andamento'
      ..inicioReal = agoraMs());
    if (p != null && (p.status == 'novo' || p.status == 'programado')) put(Col.pedidos, p.copy()..status = 'em_producao');
    final msg = 'Iniciado: ${nomeOp(o0)}. ${frase('iniciar', nomeOperador, agoraMs() % 7)}';
    toast(msg);
    return msg;
  }

  void concluirOp(String id) {
    final o0 = ops.where((o) => o.id == id).firstOrNull;
    if (o0 == null || o0.status == 'concluida') return;
    final now = agoraMs();
    put(Col.ops, o0.copy()
      ..status = 'concluida'
      ..fimReal = now
      ..inicioReal = o0.inicioReal ?? now);
    final p = ped(o0.pedidoId);
    var msg = 'Concluído: ${nomeOp(o0)}. ${frase('concluir', nomeOperador, now % 9)}';
    if (p != null && opsDoPedido(p.id).every((x) => x.status == 'concluida')) {
      final falta = faltamNoFilme(p.id);
      msg = falta == 0 ? _concluirPedido(p, now) : '${p.codigo} continua aberto: ${falta == 1 ? 'falta 1 estampa' : 'faltam $falta estampas'} para imprimir na Montagem.';
    }
    toast(msg);
  }

  /// Fecha o pedido, baixa o estoque e devolve o que dizer.
  String _concluirPedido(Pedido p, int now) {
    put(Col.pedidos, p.copy()
      ..status = 'concluido'
      ..concluidoEm = now);
    final movs = est.baixarPedido(estado, p.id, now);
    for (final m in movs) {
      put(Col.movimentos, m);
    }
    return 'Pedido ${p.codigo} pronto.${movs.isNotEmpty ? ' Estoque baixado (${movs.length} itens).' : ''} ${frase('pedido', nomeOperador, now % 7)}';
  }

  /// Progresso parcial (peças feitas) de uma operação em andamento.
  int totalOp(Op o) {
    final p = ped(o.pedidoId);
    if (p == null) return 0;
    return p.pecas;
  }

  void setFeitas(String opId, int Function(int atual, int tot) f) {
    final o = ops.where((x) => x.id == opId).firstOrNull;
    if (o == null || o.status == 'concluida') return;
    final tot = totalOp(o), atual = (o.feitas ?? 0).clamp(0, tot);
    final n = f(atual, tot).clamp(0, tot);
    if (n == atual && o.feitas != null) return;
    put(Col.ops, o.copy()..feitas = n);
  }

  // ---------------------------------------------------------------- pedidos
  /// false = não salvou, e o motivo já apareceu. Orçamento só muda na aba Mockup e só vira pedido pelo Aprovar.
  bool salvarPedido(Pedido d) {
    final antigo = ped(d.id);
    if (d.orcamentoPendente || (antigo?.orcamentoPendente ?? false)) {
      toast(antigo != null && !antigo.orcamentoPendente
          ? 'O orçamento ${d.codigo} foi aprovado enquanto estava aberto aqui. Feche e abra de novo.'
          : 'O ${d.codigo} é um orçamento: mude na aba Mockup e use o botão Aprovar.');
      return false;
    }
    final mudouTempo = antigo != null &&
        (antigo.pecas != d.pecas ||
            antigo.aplicacoes.map((a) => a.toJson()).toString() != d.aplicacoes.map((a) => a.toJson()).toString() ||
            antigo.etapasPuladas.join(',') != d.etapasPuladas.join(',') ||
            antigo.liberadoEm != d.liberadoEm ||
            antigo.prioridade != d.prioridade ||
            antigo.prazo != d.prazo);
    put(Col.pedidos, d);
    if (antigo != null && _jaFoi(d.id)) unawaited(_avancar([d.id])); // diminuiu para o que já está separado
    final prod = produto(d.produtoId);
    if (socio && d.status != 'orcamento' && prod != null && prod.precoPara(d.pecas) > 0 && !finVendas.any((v) => v.id == d.id)) {
      put(Col.finVendas, FinVenda(id: d.id, precoUnit: prod.precoPara(d.pecas)));
    }
    toast('Pedido ${d.codigo} salvo.${d.ativo && (antigo == null || mudouTempo) ? ' Toque em Programar automaticamente para encaixar na agenda.' : ''}');
    return true;
  }

  /// Cópia para um pedido novo, ainda sem salvar. null = é orçamento, e o aviso já apareceu.
  Pedido? copiaDoPedido(Pedido p) {
    if (p.orcamentoPendente || (ped(p.id)?.orcamentoPendente ?? false)) {
      toast('O ${p.codigo} é um orçamento ainda não aprovado e não pode ser duplicado.');
      return null;
    }
    return Pedido.fromJson(
        {...(_comArteDoMockup(p) ?? p).toJson(), 'id': uid('p'), 'codigo': proxCodigo(), 'status': 'novo', 'deMockup': false, 'aprovado': false, 'criadoEm': agoraMs(), 'concluidoEm': null});
  }

  /// Cancelado volta para 'novo'; orçamento recusado volta para 'orcamento'.
  void reabrirPedido(String id) {
    final p = ped(id);
    if (!socio || p == null || p.status != 'cancelado') return;
    put(Col.pedidos, p.copy()..status = p.orcamentoRecusado ? 'orcamento' : 'novo');
    toast('${p.orcamentoRecusado ? 'Orçamento' : 'Pedido'} ${p.codigo} reaberto.');
  }

  void cancelarPedido(String id) {
    final p = ped(id);
    if (p == null) return;
    put(Col.pedidos, p.copy()..status = 'cancelado');
    for (final o in opsDoPedido(id).toList()) {
      if (o.status == 'planejada') del(Col.ops, o.id);
    }
    toast('Pedido ${p.codigo} cancelado.');
  }

  void excluirPedido(String id) {
    final p = ped(id);
    if (p == null) return;
    for (final o in opsDoPedido(id).toList()) {
      del(Col.ops, o.id);
    }
    _aplicarLocal(Col.pedidos, id, null);
    final artes = {for (final a in p.aplicacoes) ?a.artePath};
    repo.apagar(Col.pedidos, id).then((_) => socio ? _apagarSemUso(artes) : null, onError: (Object e) => toast('Não foi possível apagar agora. $e'));
    if (socio && finVendas.any((v) => v.id == id)) del(Col.finVendas, id);
    if (socio && (p.deMockup || mockup(id) != null)) _excluirMockup(id);
    toast('Pedido ${p.codigo} excluído.');
  }

  // ---------------------------------------------------------------- mockup e orçamento
  static const kMaxPxWeb = 4000, kMaxPxPrevia = 1200;

  // Últimos arquivos usados, para não baixar de novo a cada ajuste: original e cópia pequena, pelo caminho.
  final Map<String, Future<Uint8List?>> _origens = {}, _pequenas = {};
  Future<Uint8List?> _ultimos(Map<String, Future<Uint8List?>> m, String k, Future<Uint8List?> Function() f, [int guarda = 2]) {
    final v = m.remove(k) ?? f();
    m[k] = v; // volta para o fim da fila
    while (m.length > guarda) {
      m.remove(m.keys.first);
    }
    void tira() => identical(m[k], v) ? m.remove(k) : null;
    v.then((x) => x == null ? tira() : null, onError: (_) => tira()); // falhou: tenta de novo na próxima
    return v;
  }

  Future<Uint8List> _origem(LogoMockup l) async {
    final p = l.origemPath, b = p == null ? null : await _ultimos(_origens, p, () => repo.baixarArquivo(p));
    if (b == null) throw const FormatException('O arquivo original do logo não foi encontrado. Envie o logo de novo.');
    return b;
  }

  Future<LogoTratado> _tratar(Uint8List b, LogoMockup l, int? maxPx, String nome, {bool recortar = true}) async {
    final r = await compute(tratarBytes, (bytes: b, fundoRemovido: l.fundoRemovido, tolerancia: l.tolerancia, limpezaBordaPx: l.limpezaBordaPx, toques: l.toques, maxPx: maxPx, recortar: recortar));
    if (r == null) throw FormatException('$nome não abriu: use só PNG ou JPG. Se for GIF, TIF, PDF ou outro, salve como PNG e envie de novo.');
    return r;
  }

  Future<LogoMockup> _guardarTratado(String mockupId, LogoMockup l, LogoTratado r) async {
    // nome novo a cada tratamento: a tela pode guardar a imagem em cache pelo caminho
    final path = await _subir(mockupId, '${l.face.name}-tratado', 'png', r.png), c = r.recorte;
    if (c == null) toast('O logo ficou todo apagado. Diminua a tolerância, desfaça um toque ou ligue "Manter fundo".');
    // todo apagado e já medido antes: mantém as medidas, para a tinta voltar ao mesmo lugar quando reaparecer
    if (c == null && l.pxLargura > 0) return l.copy()..tratadoPath = path;
    return l.copy()
      ..usarTratamento(l.copy()
        ..tratadoPath = path
        ..pxLargura = r.largura
        ..pxAltura = r.altura
        ..bordaClara = r.bordaClara
        ..recorte = c ?? kImagemInteira);
  }

  /// Guarda o original intacto e o PNG tratado e devolve o logo já no atalho padrão da face.
  /// FormatException se não for PNG ou JPG.
  Future<LogoMockup> enviarLogo(String mockupId, Face face, Uint8List bytes, String nomeArquivo) async {
    final l = LogoMockup(face: face);
    final r = await _tratar(bytes, l, kIsWeb ? kMaxPxWeb : null, 'O arquivo $nomeArquivo');
    final path = l.origemPath = await _subir(mockupId, '${face.name}-original', r.origemPng ? 'png' : 'jpg', bytes);
    _ultimos(_origens, path, () async => bytes);
    return aplicarAtalho(await _guardarTratado(mockupId, l, r), kAtalhos.firstWhere((a) => a.id == (face == Face.frente ? 'centro_frente' : 'costas')));
  }

  /// Refaz o PNG tratado, recortado rente à tinta, a partir do original, com tolerancia, limpezaBordaPx, fundoRemovido e toques do [logo].
  /// Os pixels (e o DPI) devolvidos são os da imagem que vai para a impressão; a tinta continua no mesmo lugar da camiseta.
  Future<LogoMockup> tratarLogo(String mockupId, LogoMockup logo) async {
    final l = logo.copy(); // a tela pode mexer no logo enquanto processa
    return _guardarTratado(mockupId, l, await _tratar(await _origem(l), l, kIsWeb ? kMaxPxWeb : null, 'O arquivo do logo'));
  }

  /// Prévia rápida do tratamento numa cópia de até 1200 px, sem subir nada
  /// (para arrastar a tolerância e tocar para apagar). Mostra a imagem inteira, sem o recorte.
  Future<({Uint8List png, bool bordaClara})> previaLogo(LogoMockup logo) async {
    final b = await _origem(logo), path = logo.origemPath!;
    final peq = await _ultimos(_pequenas, path, () => compute(_reduzirParaPrevia, b));
    if (peq == null) throw const FormatException('O arquivo do logo não abriu. Envie o logo de novo, em PNG ou JPG.');
    // a borda é medida em pixels da imagem final: na cópia menor vale proporcionalmente menos (mínimo 1)
    final w = logo.pxLargura / logo.recorte.largura, h = logo.pxAltura / logo.recorte.altura, maior = w > h ? w : h;
    final escala = maior > kMaxPxPrevia ? kMaxPxPrevia / maior : 1.0;
    final r = await _tratar(peq, logo.copy()..limpezaBordaPx = (logo.limpezaBordaPx * escala).ceil(), null, 'O arquivo do logo', recortar: false);
    return (png: r.png, bordaClara: r.bordaClara);
  }

  // ---------- arquivos: só apaga o que nenhum mockup, pedido, tira ou peça de estoque usa
  final Map<String, Set<String>> _subidos = {}; // mockup -> arquivos enviados nesta sessão

  Future<String> _subir(String mockupId, String nome, String ext, Uint8List b) async {
    final path = await repo.subirArquivo('$mockupId/${uid(nome)}.$ext', b, contentType: ext == 'png' ? 'image/png' : 'image/jpeg');
    _subidos.putIfAbsent(mockupId, () => {}).add(path);
    return path;
  }

  Set<String> _arquivosDe(Mockup? m) => {
        if (m?.previewPath != null) m!.previewPath!,
        for (final l in m?.logos ?? const <LogoMockup>[]) ...[?l.origemPath, ?l.tratadoPath],
      };

  /// O que dizer se algum logo não coube inteiro no navegador (só na demonstração). null = tudo guardado.
  String? avisoGuarda(Mockup m) {
    final g = {for (final l in m.logos) for (final p in [?l.origemPath, ?l.tratadoPath]) repo.guardado(p)};
    if (g.contains(Guarda.soAgora)) return 'O logo é grande demais para a demonstração neste navegador e vai sumir ao recarregar a página. Envie um arquivo menor.';
    if (g.contains(Guarda.reduzido)) return 'O logo é grande demais para a demonstração neste navegador: ao recarregar a página, volta uma cópia menor, com menos definição.';
    return null;
  }

  /// Falhar aqui não atrapalha ninguém: sobra um arquivo sem uso.
  Future<void> _apagarSemUso(Set<String> paths) async {
    if (![Col.mockups, Col.pedidos, Col.tiras, Col.config].every(leu)) return; // sem as listas não dá para saber o que está em uso
    final emUso = {
      for (final m in mockups) ..._arquivosDe(m),
      for (final p in pedidos) if (!p.orcamentoPendente) for (final a in p.aplicacoes) ?a.artePath, // no orçamento vale o mockup
      for (final t in tiras) for (final b in t.blocos) for (final i in b.itens) ?i.artePath,
      for (final e in config.montagem.estoque) ?e.artePath,
    };
    final sai = paths.difference(emUso).toList();
    if (sai.isEmpty) return;
    for (final s in _subidos.values) {
      s.removeAll(sai);
    }
    try {
      await repo.apagarArquivos(sai);
    } catch (_) {}
  }

  /// Mockup abandonado sem salvar: apaga os arquivos que subiram para ele.
  void descartarMockup(String id) => unawaited(_apagarSemUso({...?_subidos[id]}));

  void _excluirMockup(String id) {
    final paths = {..._arquivosDe(mockup(id)), ...?_subidos[id]};
    _aplicarLocal(Col.mockups, id, null);
    repo.apagar(Col.mockups, id).then((_) => _apagarSemUso(paths), onError: (Object e) => toast('Não foi possível apagar agora. $e'));
  }

  // ---------- orçamento
  FinCtx get _finCtx => FinCtx(estado, finDespesas, finVendas, finCustos, finParams);

  /// Preço, custo, lucro e avisos do mockup, com as contas da aba Financeiro.
  Orcamento orcamentoDe(Mockup m, {double? precoUnit}) => orcar(_finCtx, m, precoUnit: precoUnit);

  final Map<String, String> _codigos = {}; // mockup -> código já usado num texto, até o pedido ser salvo

  /// O código que o pedido deste mockup tem ou vai ter. Chame ao montar o texto do cliente: [salvarOrcamento]
  /// grava este mesmo. null = a lista de pedidos ainda não chegou, e o aviso já apareceu.
  String? codigoDoMockup(String id) {
    if (!leu(Col.pedidos)) {
      toast('A lista de pedidos ainda não chegou. Confira a internet e tente de novo.');
      return null;
    }
    final salvo = ped(id)?.codigo;
    if (salvo != null) return salvo;
    final c = _codigos.remove(id);
    return _codigos[id] = c != null && !pedidos.any((p) => p.codigo == c) ? c : proxCodigo();
  }

  /// Salva o pedido (status 'orcamento', sem preço) e o mockup (com o preço combinado), com o mesmo id.
  /// Espera o banco confirmar. null = não salvou, e o motivo já apareceu na tela.
  Future<Pedido?> salvarOrcamento(Mockup m, {required String cliente, String? clienteId, String? prazo, double? precoUnit, Uint8List? previewJpg}) async {
    if (!socio) return null;
    if (m.pecas == 0) {
      toast('Escolha a quantidade de peças.');
      return null;
    }
    if (!leu(Col.pedidos)) {
      toast('A lista de pedidos ainda não chegou. Confira a internet e tente de novo.');
      return null;
    }
    final antigo = ped(m.id);
    if (antigo != null && antigo.status != 'orcamento') {
      toast('O orçamento ${antigo.codigo} já foi respondido e não muda mais.');
      return null;
    }
    final mk = m.copy()..precoUnit = r2(orcamentoDe(m, precoUnit: precoUnit).precoUnit);
    // o que pode sobrar; tirado agora, para não pegar um logo que a pessoa trate enquanto salva
    final velhos = {..._arquivosDe(mockup(m.id)), ...?_subidos[m.id]};
    final Pedido p;
    try {
      if (previewJpg != null) mk.previewPath = await _subir(m.id, 'previa', 'jpg', previewJpg);
      final atual = ped(m.id);
      if (atual != null && atual.status != 'orcamento') throw 'o orçamento foi respondido enquanto salvava.';
      p = pedidoDoMockup(mk,
          codigo: atual?.codigo ?? _codigos[m.id] ?? proxCodigo(), cliente: cliente, clienteId: clienteId, prazo: prazo, obs: atual?.obs ?? '', criadoEm: atual?.criadoEm ?? agoraMs());
      // o mockup primeiro: pedido sem mockup ficaria sem preço
      for (final (c, d) in <(String, Doc)>[(Col.mockups, mk), (Col.pedidos, p)]) {
        try {
          await repo.salvar(c, d.id, d.toJson());
        } on SemEspaco {
          // abre espaço com as versões do logo que ninguém usa e tenta mais uma vez
          await _apagarSemUso(velhos.difference(_arquivosDe(mk)));
          await repo.salvar(c, d.id, d.toJson());
        }
        _aplicarLocal(c, d.id, d.toJson());
      }
    } catch (e) {
      toast('Não foi possível salvar o orçamento agora. $e');
      return null;
    } finally {
      _codigos.remove(m.id); // salvo: vale o do pedido; falhou: o próximo texto confere de novo
    }
    final limpando = _apagarSemUso(velhos);
    repo.nuvem ? unawaited(limpando) : await limpando; // na demonstração, muda o que [avisoGuarda] diz
    toast('Orçamento ${p.codigo} salvo.');
    return p;
  }

  final Set<String> _aprovando = {}; // contra toque duplo

  /// Vira pedido 'novo' e cria a venda com o preço do orçamento. false = nada mudou (já respondido, por exemplo).
  /// Só devolve true depois que o banco confirmou a venda e o pedido, nessa ordem.
  Future<bool> aprovarOrcamento(String id) async {
    final p = ped(id), m = mockup(id);
    if (!socio || p == null || p.status != 'orcamento' || _aprovando.contains(id)) return false;
    for (final (c, nome) in [(Col.mockups, 'os mockups'), (Col.finVendas, 'as vendas')]) {
      if (leu(c)) continue;
      toast(falhouAoLer(c) ? 'Não foi possível ler $nome. Confira a internet e abra o app de novo.' : 'O app ainda está carregando $nome. Tente de novo em instantes.');
      return false;
    }
    if (m == null) {
      toast('O mockup do orçamento ${p.codigo} não foi encontrado. Refaça o orçamento na aba Mockup.');
      return false;
    }
    if (!pedidoConfere(p, m)) {
      toast('O orçamento ${p.codigo} foi salvo pela metade: o pedido e o mockup não batem. Abra na aba Mockup, toque em Salvar orçamento e aprove de novo.');
      return false;
    }
    final preco = orcamentoDe(m).precoUnit;
    if (preco <= 0) {
      toast('Defina o preço do orçamento ${p.codigo} antes de aprovar.');
      return false;
    }
    // venda que sobrou de uma aprovação pela metade: vale o preço de agora
    final venda = FinVenda.fromJson({...?_raw[Col.finVendas]?[id], 'id': id, 'precoUnit': preco});
    // orçamento salvo antes da montagem não tem a arte nem a grade no pedido
    final doMockup = pedidoDoMockup(m, codigo: p.codigo, criadoEm: p.criadoEm);
    final novo = p.copy()
      ..status = 'novo'
      ..aprovado = true
      ..aplicacoes = doMockup.aplicacoes
      ..grade = doMockup.grade;
    _aprovando.add(id);
    try {
      for (final (c, d) in <(String, Doc)>[(Col.finVendas, venda), (Col.pedidos, novo)]) {
        await repo.salvar(c, id, d.toJson());
      }
      _aplicarLocal(Col.finVendas, id, venda.toJson());
      _aplicarLocal(Col.pedidos, id, novo.toJson());
    } catch (e) {
      toast('Não foi possível aprovar o orçamento ${p.codigo} agora. Tente de novo. $e');
      return false;
    } finally {
      _aprovando.remove(id);
    }
    toast('Orçamento ${p.codigo} aprovado. Toque em Programar automaticamente para encaixar na agenda.');
    return true;
  }

  void recusarOrcamento(String id) {
    final p = ped(id);
    if (!socio || p == null || p.status != 'orcamento') return;
    put(Col.pedidos, p.copy()..status = 'cancelado');
    toast('Orçamento ${p.codigo} recusado.');
  }

  bool orcamentoRecusado(Pedido p) => p.orcamentoRecusado;

  void reabrirOrcamento(String id) {
    if (ped(id)?.orcamentoRecusado ?? false) reabrirPedido(id);
  }

  // ---------------------------------------------------------------- montagem do filme (ações em montagem_state.dart)
  Tira? tira(String? id) => id == null ? null : tiras.where((t) => t.id == id).firstOrNull;
  final Map<String, Future<Uint8List?>> _artes = {}; // últimos logos baixados
  bool _enviando = false; // contra toque duplo
  Future<void> _gravandoTira = Future.value(); // uma gravação por vez, para o contador não voltar
  final Map<String, ({int naFila, Map<String, dynamic>? doc})> _confirmada = {}; // tira como o banco tem, enquanto grava

  Future<void> sair() => repo.sair();
}

/// Cópia pequena em PNG, sem tratar. Fora da classe para o compute().
Uint8List? _reduzirParaPrevia(Uint8List b) => tratarBytes((bytes: b, fundoRemovido: false, tolerancia: 0, limpezaBordaPx: 0, toques: const [], maxPx: AppState.kMaxPxPrevia, recortar: false))?.png;
