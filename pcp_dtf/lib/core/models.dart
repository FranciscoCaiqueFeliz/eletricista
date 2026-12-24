// Modelos de dados. Cada um vira um documento JSON no banco (coluna `data`).
import 'mockup.dart' show kLarguraMaxLogoCm, kTamanhos;
import 'util.dart';

abstract class Doc {
  String get id;
  Map<String, dynamic> toJson();
}

// ---------------------------------------------------------------- configuração
class Pausa {
  String inicio, fim;
  Pausa(this.inicio, this.fim);
  factory Pausa.fromJson(Map<String, dynamic> j) => Pausa(toS(j['inicio'], '12:00'), toS(j['fim'], '13:00'));
  Map<String, dynamic> toJson() => {'inicio': inicio, 'fim': fim};
}

/// Turno do operador ou janela própria de uma máquina.
class Janela {
  List<int> dias; // 0 = domingo
  String inicio, fim;
  List<Pausa>? pausas; // null na janela da máquina = herda as pausas do turno
  Janela({required this.dias, required this.inicio, required this.fim, this.pausas});
  factory Janela.fromJson(Map<String, dynamic> j) => Janela(
        dias: (j['dias'] is List ? (j['dias'] as List) : const [1, 2, 3, 4, 5]).map((e) => toI(e)).toList(),
        inicio: toS(j['inicio'], '08:00'),
        fim: toS(j['fim'], '17:00'),
        pausas: j['pausas'] is List ? toListMap(j['pausas']).map(Pausa.fromJson).toList() : null,
      );
  Map<String, dynamic> toJson() => {
        'dias': dias,
        'inicio': inicio,
        'fim': fim,
        if (pausas != null) 'pausas': pausas!.map((p) => p.toJson()).toList(),
      };
  Janela copy() => Janela.fromJson(toJson());
}

class Filme {
  double larguraUtilCm, perdaPct;
  Filme({this.larguraUtilCm = 58, this.perdaPct = 10});
  factory Filme.fromJson(Map<String, dynamic> j) =>
      Filme(larguraUtilCm: toD(j['larguraUtilCm'], 58), perdaPct: toD(j['perdaPct'], 10));
  Map<String, dynamic> toJson() => {'larguraUtilCm': larguraUtilCm, 'perdaPct': perdaPct};
}

/// Como o arquivo sai para o RIP. Tudo aqui depende da impressora e do RIP: mude nos ajustes, sem mexer na montagem.
class FormatoSaida {
  int dpi, pedacoMaxMm;
  String corMarca; // faixa entre pedidos: a cor mais escura disponível
  bool espelhar; // só se o RIP não espelhar sozinho
  String prefixo; // começo do nome dos pedaços
  FormatoSaida({this.dpi = 300, this.pedacoMaxMm = 1000, this.corMarca = '#000000', this.espelhar = false, this.prefixo = 'T'});
  factory FormatoSaida.fromJson(Map<String, dynamic> j) => FormatoSaida(
        dpi: toI(j['dpi'], 300).clamp(72, 1440),
        pedacoMaxMm: toI(j['pedacoMaxMm'], 1000).clamp(650, 1000),
        corMarca: RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(toS(j['corMarca'])) ? toS(j['corMarca']) : '#000000',
        espelhar: toB(j['espelhar']),
        prefixo: prefixoOk(toS(j['prefixo'], 'T')),
      );
  static String prefixoOk(String s) {
    final t = s.replaceAll(RegExp(r'[^A-Za-z0-9]'), '');
    return t.isEmpty ? 'T' : t.substring(0, t.length > 8 ? 8 : t.length);
  }

  Map<String, dynamic> toJson() => {'dpi': dpi, 'pedacoMaxMm': pedacoMaxMm, 'corMarca': corMarca, 'espelhar': espelhar, 'prefixo': prefixo};
}

/// Peça fixa do estoque para ocupar sobra de filme (só entra com aprovação do sócio).
class PecaEstoque {
  final String id;
  String nome;
  double larguraCm;
  String? artePath;
  int pxLargura, pxAltura;
  bool ativa;
  PecaEstoque(this.id, this.nome, this.larguraCm, {this.artePath, this.pxLargura = 0, this.pxAltura = 0, this.ativa = true});
  bool get pronta => ativa && artePath != null && pxLargura > 0 && pxAltura > 0 && larguraCm > 0;
  Map<String, dynamic> toJson() =>
      {'id': id, 'nome': nome, 'larguraCm': larguraCm, 'artePath': artePath, 'pxLargura': pxLargura, 'pxAltura': pxAltura, 'ativa': ativa};

  /// Sempre as 3 fixas, na ordem.
  static List<PecaEstoque> ler(dynamic v) {
    final m = {for (final j in toListMap(v)) toS(j['id']): j};
    return [
      for (final (id, nome, cm) in const [('etiqueta', 'Etiqueta', 5.0), ('peito', 'Logo de peito', 9.0), ('amostra', 'Amostra', 7.0)])
        PecaEstoque(id, toS(m[id]?['nome'], nome), toD(m[id]?['larguraCm'], cm),
            artePath: toSn(m[id]?['artePath']), pxLargura: toI(m[id]?['pxLargura']), pxAltura: toI(m[id]?['pxAltura']), ativa: toB(m[id]?['ativa'], true)),
    ];
  }
}

/// Ajustes da montagem do filme. Medidas da montagem em milímetros inteiros.
class AjustesMontagem {
  int folgaMm, faixaMm, margemMm, testeBicosMm;
  double larguraMaxCm; // M a XG; PP e P vêm de kLarguraMaxLogoCm
  FormatoSaida saida;
  List<PecaEstoque> estoque;
  AjustesMontagem({this.folgaMm = 10, this.faixaMm = 12, this.margemMm = 20, this.testeBicosMm = 10, double? larguraMaxCm, FormatoSaida? saida, List<PecaEstoque>? estoque})
      : larguraMaxCm = larguraMaxCm ?? kLarguraMaxLogoCm['M']!,
        saida = saida ?? FormatoSaida(),
        estoque = estoque ?? PecaEstoque.ler(null);
  factory AjustesMontagem.fromJson(Map<String, dynamic> j) => AjustesMontagem(
        folgaMm: toI(j['folgaMm'], 10).clamp(6, 30),
        larguraMaxCm: toD(j['larguraMaxCm']) > 0 ? toD(j['larguraMaxCm']) : null,
        saida: j['saida'] is Map ? FormatoSaida.fromJson(Map<String, dynamic>.from(j['saida'])) : null,
        estoque: PecaEstoque.ler(j['estoque']),
      ); // faixa, margem e teste de bicos são regra fixa
  Map<String, dynamic> toJson() =>
      {'folgaMm': folgaMm, 'larguraMaxCm': larguraMaxCm, 'saida': saida.toJson(), 'estoque': estoque.map((e) => e.toJson()).toList()};

  /// Largura máxima da estampa no tamanho [tam].
  double maxCm(String tam) => tam == 'PP' || tam == 'P' ? kLarguraMaxLogoCm[tam]! : larguraMaxCm;
}

class Config implements Doc {
  @override
  String get id => 'geral';
  Janela turno;
  int slotMin;
  int horizonteDias;
  Filme filme;
  AjustesMontagem montagem;
  Config({required this.turno, this.slotMin = 5, this.horizonteDias = 60, required this.filme, AjustesMontagem? montagem})
      : montagem = montagem ?? AjustesMontagem();
  factory Config.padrao() => Config(
        turno: Janela(dias: [1, 2, 3, 4, 5], inicio: '08:00', fim: '17:00', pausas: [Pausa('12:00', '13:00')]),
        filme: Filme(),
      );
  factory Config.fromJson(Map<String, dynamic> j) {
    final t = j['turno'] is Map ? Janela.fromJson(Map<String, dynamic>.from(j['turno'])) : Config.padrao().turno;
    t.pausas ??= [];
    return Config(
      turno: t,
      slotMin: toI(j['slotMin'], 5) > 0 ? toI(j['slotMin'], 5) : 5,
      horizonteDias: toI(j['horizonteDias'], 60) > 0 ? toI(j['horizonteDias'], 60) : 60,
      filme: j['filme'] is Map ? Filme.fromJson(Map<String, dynamic>.from(j['filme'])) : Filme(),
      montagem: j['montagem'] is Map ? AjustesMontagem.fromJson(Map<String, dynamic>.from(j['montagem'])) : null,
    );
  }
  @override
  Map<String, dynamic> toJson() =>
      {'turno': turno.toJson(), 'slotMin': slotMin, 'horizonteDias': horizonteDias, 'filme': filme.toJson(), 'montagem': montagem.toJson()};
  Config copy() => Config.fromJson(toJson());
}

class Operador implements Doc {
  @override
  final String id;
  String nome;
  bool ativo;
  Operador({required this.id, required this.nome, this.ativo = true});
  factory Operador.fromJson(Map<String, dynamic> j) =>
      Operador(id: toS(j['id']), nome: toS(j['nome'], 'Operador'), ativo: j['ativo'] != false);
  @override
  Map<String, dynamic> toJson() => {'id': id, 'nome': nome, 'ativo': ativo};
}

/// Tempos de uma máquina ou etapa manual (minutos).
class Tempos {
  double setupMin, porMetroMin, porAplicacaoMin, porPecaMin, fixoMin;
  Tempos({this.setupMin = 0, this.porMetroMin = 0, this.porAplicacaoMin = 0, this.porPecaMin = 0, this.fixoMin = 0});
  factory Tempos.fromJson(Map<String, dynamic>? j) => j == null
      ? Tempos()
      : Tempos(
          setupMin: toD(j['setupMin']),
          porMetroMin: toD(j['porMetroMin']),
          porAplicacaoMin: toD(j['porAplicacaoMin']),
          porPecaMin: toD(j['porPecaMin']),
          fixoMin: toD(j['fixoMin']),
        );
  Map<String, dynamic> toJson() => {
        'setupMin': setupMin,
        'porMetroMin': porMetroMin,
        'porAplicacaoMin': porAplicacaoMin,
        'porPecaMin': porPecaMin,
        'fixoMin': fixoMin,
      };
}

class Maquina implements Doc {
  @override
  final String id;
  String nome;
  String tipo; // impressora | prensa
  bool ativa;
  String cor;
  Janela? janela;
  double? limiteHorasDia;
  double cargaOperador; // 0..1: quanto da atenção do operador a máquina pede
  Tempos tempos;
  int ordem;
  Maquina({
    this.ordem = 0,
    required this.id,
    required this.nome,
    required this.tipo,
    this.ativa = true,
    this.cor = '#1f6feb',
    this.janela,
    this.limiteHorasDia,
    this.cargaOperador = 0.5,
    required this.tempos,
  });
  factory Maquina.fromJson(Map<String, dynamic> j) => Maquina(
        id: toS(j['id']),
        nome: toS(j['nome'], 'Máquina'),
        tipo: toS(j['tipo'], 'prensa'),
        ativa: j['ativa'] != false,
        cor: corOk(toS(j['cor'])),
        janela: j['janela'] is Map ? Janela.fromJson(Map<String, dynamic>.from(j['janela'])) : null,
        limiteHorasDia: toDn(j['limiteHorasDia']),
        cargaOperador: toD(j['cargaOperador']),
        tempos: Tempos.fromJson(j['tempos'] is Map ? Map<String, dynamic>.from(j['tempos']) : null),
        ordem: toI(j['ordem']),
      );
  @override
  Map<String, dynamic> toJson() => {
        'id': id,
        'ordem': ordem,
        'nome': nome,
        'tipo': tipo,
        'ativa': ativa,
        'cor': cor,
        'janela': janela?.toJson(),
        'limiteHorasDia': limiteHorasDia,
        'cargaOperador': cargaOperador,
        'tempos': tempos.toJson(),
      };
  Maquina copy() => Maquina.fromJson(toJson());
}

class Etapa implements Doc {
  @override
  final String id;
  String nome;
  String? recursoTipo; // null = manual
  double? cargaOperador;
  Tempos tempos;
  int ordem;
  Etapa({this.ordem = 0, required this.id, required this.nome, this.recursoTipo, this.cargaOperador, required this.tempos});
  factory Etapa.fromJson(Map<String, dynamic> j) => Etapa(
        id: toS(j['id']),
        nome: toS(j['nome'], 'Etapa'),
        recursoTipo: toSn(j['recursoTipo']),
        cargaOperador: toDn(j['cargaOperador']),
        tempos: Tempos.fromJson(j['tempos'] is Map ? Map<String, dynamic>.from(j['tempos']) : null),
        ordem: toI(j['ordem']),
      );
  @override
  Map<String, dynamic> toJson() => {
        'id': id,
        'ordem': ordem,
        'nome': nome,
        'recursoTipo': recursoTipo,
        'cargaOperador': cargaOperador,
        'tempos': tempos.toJson(),
      };
  Etapa copy() => Etapa.fromJson(toJson());
}

// ---------------------------------------------------------------- pedidos
class Aplicacao {
  String local;
  double larguraCm, alturaCm;
  String? artePath; // PNG recortado rente à tinta (Repo.baixarArquivo); null = SEM ARTE na montagem
  int pxLargura, pxAltura; // do PNG
  Aplicacao(this.local, this.larguraCm, this.alturaCm, {this.artePath, this.pxLargura = 0, this.pxAltura = 0});
  factory Aplicacao.fromJson(Map<String, dynamic> j) => Aplicacao(toS(j['local'], 'Aplicação'), toD(j['larguraCm']), toD(j['alturaCm']),
      artePath: toSn(j['artePath']), pxLargura: toI(j['pxLargura']), pxAltura: toI(j['pxAltura']));
  Map<String, dynamic> toJson() => {
        'local': local,
        'larguraCm': larguraCm,
        'alturaCm': alturaCm,
        if (artePath != null) ...{'artePath': artePath, 'pxLargura': pxLargura, 'pxAltura': pxAltura},
      };
}

class MaterialPedido {
  String itemId;
  double qtd;
  MaterialPedido(this.itemId, this.qtd);
  factory MaterialPedido.fromJson(Map<String, dynamic> j) => MaterialPedido(toS(j['itemId']), toD(j['qtd']));
  Map<String, dynamic> toJson() => {'itemId': itemId, 'qtd': qtd};
}

/// Marco ligado a um pedido (entrega, envio para transporte, fim de máquina...).
class MarcoPedido {
  String id, tipoId, data; // data YYYY-MM-DD
  String hora; // HH:MM ou '' (fim do dia)
  String obs;
  MarcoPedido({required this.id, required this.tipoId, required this.data, this.hora = '', this.obs = ''});
  factory MarcoPedido.fromJson(Map<String, dynamic> j) => MarcoPedido(
      id: toS(j['id']), tipoId: toS(j['tipoId'], 'entrega'), data: toS(j['data']), hora: toS(j['hora']), obs: toS(j['obs']));
  Map<String, dynamic> toJson() => {'id': id, 'tipoId': tipoId, 'data': data, 'hora': hora, 'obs': obs};
}

const kStatusPedido = {
  'orcamento': 'Orçamento', // do mockup: fora de kAtivos até o sócio aprovar
  'novo': 'Novo',
  'programado': 'Programado',
  'em_producao': 'Em produção',
  'concluido': 'Concluído',
  'cancelado': 'Cancelado',
};
const kAtivos = ['novo', 'programado', 'em_producao'];
const kPrioridade = {1: 'Alta', 2: 'Normal', 3: 'Baixa'};

class Pedido implements Doc {
  @override
  final String id;
  String codigo, cliente, descricao, obs, status;
  String? clienteId, prazo, liberadoEm, produtoId;
  int pecas, prioridade, criadoEm;
  int? concluidoEm;
  List<Aplicacao> aplicacoes;
  Map<String, int> grade; // tamanho -> peças; vazia no pedido feito à mão
  List<String> etapasPuladas;
  List<MaterialPedido> materiais;
  List<MarcoPedido> marcos;
  bool clienteTrazPeca; // sem custo de peça base no Financeiro
  bool deMockup, aprovado; // nasceu como orçamento na aba Mockup; já passou pelo Aprovar
  Pedido({
    required this.id,
    required this.codigo,
    this.cliente = '',
    this.clienteId,
    this.produtoId,
    this.descricao = '',
    this.pecas = 10,
    List<Aplicacao>? aplicacoes,
    Map<String, int>? grade,
    this.prazo,
    this.liberadoEm,
    this.prioridade = 2,
    this.status = 'novo',
    List<String>? etapasPuladas,
    List<MaterialPedido>? materiais,
    List<MarcoPedido>? marcos,
    this.obs = '',
    this.clienteTrazPeca = false,
    this.deMockup = false,
    this.aprovado = false,
    required this.criadoEm,
    this.concluidoEm,
  })  : aplicacoes = aplicacoes ?? [],
        grade = grade ?? {},
        etapasPuladas = etapasPuladas ?? [],
        materiais = materiais ?? [],
        marcos = marcos ?? [];
  bool get ativo => kAtivos.contains(status);

  /// Orçamento aberto ou recusado: só vai para a produção pelo Aprovar.
  bool get orcamentoPendente => status == 'orcamento' || (deMockup && !aprovado);
  bool get orcamentoRecusado => status == 'cancelado' && orcamentoPendente;
  factory Pedido.fromJson(Map<String, dynamic> j) => Pedido(
        id: toS(j['id']),
        codigo: toS(j['codigo']),
        cliente: toS(j['cliente']),
        clienteId: toSn(j['clienteId']),
        produtoId: toSn(j['produtoId']),
        descricao: toS(j['descricao']),
        pecas: toI(j['pecas']),
        aplicacoes: toListMap(j['aplicacoes']).map(Aplicacao.fromJson).toList(),
        grade: {if (j['grade'] is Map) for (final t in kTamanhos) if (toI(j['grade'][t]) > 0) t: toI(j['grade'][t])},
        prazo: toSn(j['prazo']),
        liberadoEm: toSn(j['liberadoEm']),
        prioridade: toI(j['prioridade'], 2),
        status: toS(j['status'], 'novo'),
        etapasPuladas: (j['etapasPuladas'] is List ? j['etapasPuladas'] as List : const []).map((e) => e.toString()).toList(),
        materiais: toListMap(j['materiais']).map(MaterialPedido.fromJson).toList(),
        marcos: toListMap(j['marcos']).map(MarcoPedido.fromJson).toList(),
        obs: toS(j['obs']),
        clienteTrazPeca: toB(j['clienteTrazPeca']),
        deMockup: toB(j['deMockup'], j['status'] == 'orcamento'),
        aprovado: toB(j['aprovado']),
        criadoEm: toI(j['criadoEm']),
        concluidoEm: toIn(j['concluidoEm']),
      );
  @override
  Map<String, dynamic> toJson() => {
        'id': id,
        'codigo': codigo,
        'cliente': cliente,
        'clienteId': clienteId,
        'produtoId': produtoId,
        'descricao': descricao,
        'pecas': pecas,
        'aplicacoes': aplicacoes.map((a) => a.toJson()).toList(),
        if (grade.isNotEmpty) 'grade': {...grade},
        'prazo': prazo,
        'liberadoEm': liberadoEm,
        'prioridade': prioridade,
        'status': status,
        'etapasPuladas': etapasPuladas,
        'materiais': materiais.map((m) => m.toJson()).toList(),
        'marcos': marcos.map((m) => m.toJson()).toList(),
        'obs': obs,
        'clienteTrazPeca': clienteTrazPeca,
        'deMockup': deMockup,
        'aprovado': aprovado,
        'criadoEm': criadoEm,
        'concluidoEm': concluidoEm,
      };
  Pedido copy() => Pedido.fromJson(toJson());
}

// ---------------------------------------------------------------- produtos
const kCatProduto = {
  'camiseta': 'Camiseta',
  'regata': 'Regata',
  'moletom': 'Moletom',
  'polo': 'Polo',
  'bone': 'Boné',
  'caneca': 'Caneca / xícara',
  'ecobag': 'Ecobag / sacola',
  'avental': 'Avental',
  'estampa': 'Só a estampa (transfer)',
  'outro': 'Outro',
};

/// Produto que a estamparia vende: base + estampas padrão + preço. Preenche o pedido sozinho.
class Produto implements Doc {
  @override
  final String id;
  String nome, categoria, obs;
  String? pecaItemId; // item do estoque usado como peça base (null = cliente traz ou não usa peça)
  List<Aplicacao> aplicacoes;
  List<String> etapasPuladas;
  double precoVenda, precoVenda50; // por peça; 50+ peças (0 = igual)
  bool ativo;
  Produto({
    required this.id,
    required this.nome,
    this.categoria = 'camiseta',
    this.pecaItemId,
    List<Aplicacao>? aplicacoes,
    List<String>? etapasPuladas,
    this.precoVenda = 0,
    this.precoVenda50 = 0,
    this.obs = '',
    this.ativo = true,
  })  : aplicacoes = aplicacoes ?? [],
        etapasPuladas = etapasPuladas ?? [];
  factory Produto.fromJson(Map<String, dynamic> j) => Produto(
        id: toS(j['id']),
        nome: toS(j['nome']),
        categoria: toS(j['categoria'], 'camiseta'),
        pecaItemId: toSn(j['pecaItemId']),
        aplicacoes: toListMap(j['aplicacoes']).map(Aplicacao.fromJson).toList(),
        etapasPuladas: (j['etapasPuladas'] is List ? j['etapasPuladas'] as List : const []).map((e) => e.toString()).toList(),
        precoVenda: toD(j['precoVenda']),
        precoVenda50: toD(j['precoVenda50']),
        obs: toS(j['obs']),
        ativo: j['ativo'] != false,
      );
  @override
  Map<String, dynamic> toJson() => {
        'id': id,
        'nome': nome,
        'categoria': categoria,
        'pecaItemId': pecaItemId,
        'aplicacoes': aplicacoes.map((a) => a.toJson()).toList(),
        'etapasPuladas': etapasPuladas,
        'precoVenda': precoVenda,
        'precoVenda50': precoVenda50,
        'obs': obs,
        'ativo': ativo,
      };
  Produto copy() => Produto.fromJson(toJson());

  /// Preço por peça para a quantidade (0 = sem preço cadastrado).
  double precoPara(int pecas) => pecas >= 50 && precoVenda50 > 0 ? precoVenda50 : precoVenda;

  /// Copia para o pedido: descrição, estampas, peça base do estoque e etapas puladas.
  /// [anterior] = produto que estava no pedido antes (a peça base dele sai dos materiais).
  void aplicarEm(Pedido p, [Produto? anterior]) {
    p.produtoId = id;
    if (p.descricao.trim().isEmpty || p.descricao == anterior?.nome) p.descricao = nome;
    p.aplicacoes = aplicacoes.map((a) => Aplicacao(a.local, a.larguraCm, a.alturaCm)).toList();
    p.etapasPuladas = [...etapasPuladas];
    p.materiais = [
      if (pecaItemId != null) MaterialPedido(pecaItemId!, p.pecas.toDouble()),
      ...p.materiais.where((m) => m.itemId != pecaItemId && m.itemId != anterior?.pecaItemId),
    ];
  }
}

/// Operação = uma etapa de um pedido programada numa máquina (ou manual) num horário.
class Op implements Doc {
  @override
  final String id;
  String pedidoId, etapaId;
  int seq;
  String? recursoTipo, maquinaId;
  int inicio, fim;
  double duracaoMin, cargaOperador;
  bool travada;
  String status; // planejada | em_andamento | concluida
  int? inicioReal, fimReal, feitas;
  Op({
    required this.id,
    required this.pedidoId,
    required this.etapaId,
    this.seq = 0,
    this.recursoTipo,
    this.maquinaId,
    required this.inicio,
    required this.fim,
    required this.duracaoMin,
    required this.cargaOperador,
    this.travada = false,
    this.status = 'planejada',
    this.inicioReal,
    this.fimReal,
    this.feitas,
  });
  factory Op.fromJson(Map<String, dynamic> j) => Op(
        id: toS(j['id']),
        pedidoId: toS(j['pedidoId']),
        etapaId: toS(j['etapaId']),
        seq: toI(j['seq']),
        recursoTipo: toSn(j['recursoTipo']),
        maquinaId: toSn(j['maquinaId']),
        inicio: toI(j['inicio']),
        fim: toI(j['fim']),
        duracaoMin: toD(j['duracaoMin']),
        cargaOperador: toD(j['cargaOperador'], 1),
        travada: j['travada'] == true,
        status: toS(j['status'], 'planejada'),
        inicioReal: toIn(j['inicioReal']),
        fimReal: toIn(j['fimReal']),
        feitas: toIn(j['feitas']),
      );
  @override
  Map<String, dynamic> toJson() => {
        'id': id,
        'pedidoId': pedidoId,
        'etapaId': etapaId,
        'seq': seq,
        'recursoTipo': recursoTipo,
        'maquinaId': maquinaId,
        'inicio': inicio,
        'fim': fim,
        'duracaoMin': duracaoMin,
        'cargaOperador': cargaOperador,
        'travada': travada,
        'status': status,
        'inicioReal': inicioReal,
        'fimReal': fimReal,
        'feitas': feitas,
      };
  Op copy() => Op.fromJson(toJson());
}

// ---------------------------------------------------------------- estoque
const kCategorias = {'produto': 'Produto', 'estampa': 'Estampa', 'insumo': 'Insumo'};
const kTiposMov = {'entrada': 'Entrada', 'saida': 'Saída', 'ajuste': 'Ajuste'};

class ItemEstoque implements Doc {
  @override
  final String id;
  String nome, categoria, unidade, obs;
  double minimo;
  String? auto; // 'filme' = baixa automática pelos metros do pedido
  bool ativo;
  ItemEstoque({
    required this.id,
    required this.nome,
    this.categoria = 'produto',
    this.unidade = 'un',
    this.minimo = 0,
    this.auto,
    this.ativo = true,
    this.obs = '',
  });
  factory ItemEstoque.fromJson(Map<String, dynamic> j) => ItemEstoque(
        id: toS(j['id']),
        nome: toS(j['nome']),
        categoria: toS(j['categoria'], 'produto'),
        unidade: toS(j['unidade'], 'un'),
        minimo: toD(j['minimo']),
        auto: toSn(j['auto']),
        ativo: j['ativo'] != false,
        obs: toS(j['obs']),
      );
  @override
  Map<String, dynamic> toJson() => {
        'id': id,
        'nome': nome,
        'categoria': categoria,
        'unidade': unidade,
        'minimo': minimo,
        'auto': auto,
        'ativo': ativo,
        'obs': obs,
      };
  ItemEstoque copy() => ItemEstoque.fromJson(toJson());
}

class Movimento implements Doc {
  @override
  final String id;
  String itemId, tipo, obs;
  double qtd;
  int data;
  String? pedidoId;
  Movimento({required this.id, required this.itemId, required this.tipo, required this.qtd, required this.data, this.pedidoId, this.obs = ''});
  factory Movimento.fromJson(Map<String, dynamic> j) => Movimento(
        id: toS(j['id']),
        itemId: toS(j['itemId']),
        tipo: toS(j['tipo'], 'entrada'),
        qtd: toD(j['qtd']),
        data: toI(j['data']),
        pedidoId: toSn(j['pedidoId']),
        obs: toS(j['obs']),
      );
  @override
  Map<String, dynamic> toJson() =>
      {'id': id, 'itemId': itemId, 'tipo': tipo, 'qtd': qtd, 'data': data, 'pedidoId': pedidoId, 'obs': obs};
}

// ---------------------------------------------------------------- clientes
class Cliente implements Doc {
  @override
  final String id;
  String tipo; // PF | PJ
  String nome, razaoSocial, cpf, cnpj, ie, contatoNome, telefone, whatsapp, email;
  String cep, endereco, numero, complemento, bairro, cidade, uf, obs;
  String? aniversario; // nascimento (PF) ou fundação (PJ), YYYY-MM-DD
  bool ativo;
  int criadoEm;
  Cliente({
    required this.id,
    this.tipo = 'PJ',
    this.nome = '',
    this.razaoSocial = '',
    this.cpf = '',
    this.cnpj = '',
    this.ie = '',
    this.contatoNome = '',
    this.telefone = '',
    this.whatsapp = '',
    this.email = '',
    this.cep = '',
    this.endereco = '',
    this.numero = '',
    this.complemento = '',
    this.bairro = '',
    this.cidade = 'Boituva',
    this.uf = 'SP',
    this.aniversario,
    this.obs = '',
    this.ativo = true,
    required this.criadoEm,
  });
  String get nomeExibicao => nome.isNotEmpty ? nome : (razaoSocial.isNotEmpty ? razaoSocial : '(sem nome)');
  String get documento => tipo == 'PJ' ? cnpj : cpf;
  factory Cliente.fromJson(Map<String, dynamic> j) => Cliente(
        id: toS(j['id']),
        tipo: toS(j['tipo'], 'PJ') == 'PF' ? 'PF' : 'PJ',
        nome: toS(j['nome']),
        razaoSocial: toS(j['razaoSocial']),
        cpf: toS(j['cpf']),
        cnpj: toS(j['cnpj']),
        ie: toS(j['ie']),
        contatoNome: toS(j['contatoNome']),
        telefone: toS(j['telefone']),
        whatsapp: toS(j['whatsapp']),
        email: toS(j['email']),
        cep: toS(j['cep']),
        endereco: toS(j['endereco']),
        numero: toS(j['numero']),
        complemento: toS(j['complemento']),
        bairro: toS(j['bairro']),
        cidade: toS(j['cidade']),
        uf: toS(j['uf'], 'SP'),
        aniversario: toSn(j['aniversario']),
        obs: toS(j['obs']),
        ativo: j['ativo'] != false,
        criadoEm: toI(j['criadoEm']),
      );
  @override
  Map<String, dynamic> toJson() => {
        'id': id,
        'tipo': tipo,
        'nome': nome,
        'razaoSocial': razaoSocial,
        'cpf': cpf,
        'cnpj': cnpj,
        'ie': ie,
        'contatoNome': contatoNome,
        'telefone': telefone,
        'whatsapp': whatsapp,
        'email': email,
        'cep': cep,
        'endereco': endereco,
        'numero': numero,
        'complemento': complemento,
        'bairro': bairro,
        'cidade': cidade,
        'uf': uf,
        'aniversario': aniversario,
        'obs': obs,
        'ativo': ativo,
        'criadoEm': criadoEm,
      };
  Cliente copy() => Cliente.fromJson(toJson());
}

// ---------------------------------------------------------------- calendário
/// Marco "solto" (não preso a um pedido específico, ou ligado opcionalmente).
class Marco implements Doc {
  @override
  final String id;
  String tipoId, titulo, data, hora, obs;
  String? maquinaId, pedidoId;
  Marco({required this.id, this.tipoId = 'outro', this.titulo = '', required this.data, this.hora = '12:00', this.maquinaId, this.pedidoId, this.obs = ''});
  factory Marco.fromJson(Map<String, dynamic> j) => Marco(
        id: toS(j['id']),
        tipoId: toS(j['tipoId'], 'outro'),
        titulo: toS(j['titulo']),
        data: toS(j['data']),
        hora: toS(j['hora']),
        maquinaId: toSn(j['maquinaId']),
        pedidoId: toSn(j['pedidoId']),
        obs: toS(j['obs']),
      );
  @override
  Map<String, dynamic> toJson() => {
        'id': id,
        'tipoId': tipoId,
        'titulo': titulo,
        'data': data,
        'hora': hora,
        'maquinaId': maquinaId,
        'pedidoId': pedidoId,
        'obs': obs,
      };
}

/// Regra de data comemorativa: fixa (dia/mês), móvel (Páscoa, Dia das Mães...) ou única (uma data).
class Regra {
  String tipo; // fixa | movel | unica
  int mes, dia;
  String chave, data;
  Regra({this.tipo = 'fixa', this.mes = 1, this.dia = 1, this.chave = '', this.data = ''});
  factory Regra.fromJson(Map<String, dynamic>? j) => j == null
      ? Regra()
      : Regra(tipo: toS(j['tipo'], 'fixa'), mes: toI(j['mes'], 1), dia: toI(j['dia'], 1), chave: toS(j['chave']), data: toS(j['data']));
  Map<String, dynamic> toJson() => {
        'tipo': tipo,
        if (tipo == 'fixa') ...{'mes': mes, 'dia': dia},
        if (tipo == 'movel') 'chave': chave,
        if (tipo == 'unica') 'data': data,
      };
}

class DataComercial implements Doc {
  @override
  final String id;
  String titulo, tipo, cidade, ideia, fonte;
  Regra regra;
  int antecedenciaDias;
  bool ativo;
  DataComercial({
    required this.id,
    required this.titulo,
    this.tipo = 'comercio',
    required this.regra,
    this.cidade = '',
    this.antecedenciaDias = 30,
    this.ideia = '',
    this.fonte = '',
    this.ativo = true,
  });
  factory DataComercial.fromJson(Map<String, dynamic> j) => DataComercial(
        id: toS(j['id']),
        titulo: toS(j['titulo']),
        tipo: toS(j['tipo'], 'comercio'),
        regra: Regra.fromJson(j['regra'] is Map ? Map<String, dynamic>.from(j['regra']) : null),
        cidade: toS(j['cidade']),
        antecedenciaDias: toI(j['antecedenciaDias'], 30),
        ideia: toS(j['ideia']),
        fonte: toS(j['fonte']),
        ativo: j['ativo'] != false,
      );
  @override
  Map<String, dynamic> toJson() => {
        'id': id,
        'titulo': titulo,
        'tipo': tipo,
        'regra': regra.toJson(),
        'cidade': cidade,
        'antecedenciaDias': antecedenciaDias,
        'ideia': ideia,
        'fonte': fonte,
        'ativo': ativo,
      };
}

// ---------------------------------------------------------------- financeiro (só sócios)
const kCatDespesa = {
  'aluguel': 'Aluguel',
  'energia': 'Energia',
  'salario': 'Salário',
  'insumos': 'Insumos',
  'manutencao': 'Manutenção',
  'parcela': 'Parcela do investimento',
  'impostos': 'Impostos',
  'marketing': 'Marketing',
  'outros': 'Outros',
};
const kFormasPgto = {
  '': '—',
  'pix': 'Pix',
  'dinheiro': 'Dinheiro',
  'cartao': 'Cartão',
  'boleto': 'Boleto',
  'transferencia': 'Transferência',
  'outro': 'Outro',
};

class FinDespesa implements Doc {
  @override
  final String id;
  String data; // YYYY-MM-DD (mês de início se recorrente)
  String descricao, categoria, forma, obs;
  double valor;
  bool recorrente, pago;
  String? ate; // YYYY-MM (último mês, se recorrente)
  FinDespesa({
    this.pago = false,
    required this.id,
    required this.data,
    this.descricao = '',
    this.categoria = 'outros',
    required this.valor,
    this.recorrente = false,
    this.ate,
    this.forma = '',
    this.obs = '',
  });
  factory FinDespesa.fromJson(Map<String, dynamic> j) => FinDespesa(
        id: toS(j['id']),
        data: toS(j['data']),
        descricao: toS(j['descricao']),
        categoria: toS(j['categoria'], 'outros'),
        valor: toD(j['valor']),
        recorrente: j['recorrente'] == true,
        pago: j['pago'] == true,
        ate: toSn(j['ate']),
        forma: toS(j['forma']),
        obs: toS(j['obs']),
      );
  @override
  Map<String, dynamic> toJson() => {
        'id': id,
        'data': data,
        'descricao': descricao,
        'categoria': categoria,
        'valor': valor,
        'recorrente': recorrente,
        'pago': pago,
        'ate': ate,
        'forma': forma,
        'obs': obs,
      };
}

/// Preço de venda de um pedido (id = id do pedido). Fica separado do pedido para o operador não ver.
class FinVenda implements Doc {
  @override
  final String id;
  double precoUnit, desconto, frete;
  String formaPagamento, obs;
  bool recebido;
  String? recebidoEm;
  FinVenda({required this.id, this.precoUnit = 0, this.desconto = 0, this.frete = 0, this.formaPagamento = '', this.recebido = false, this.recebidoEm, this.obs = ''});
  factory FinVenda.fromJson(Map<String, dynamic> j) => FinVenda(
        id: toS(j['id']),
        precoUnit: toD(j['precoUnit']),
        desconto: toD(j['desconto']),
        frete: toD(j['frete']),
        formaPagamento: toS(j['formaPagamento']),
        recebido: j['recebido'] == true,
        recebidoEm: toSn(j['recebidoEm']),
        obs: toS(j['obs']),
      );
  @override
  Map<String, dynamic> toJson() => {
        'id': id,
        'precoUnit': precoUnit,
        'desconto': desconto,
        'frete': frete,
        'formaPagamento': formaPagamento,
        'recebido': recebido,
        'recebidoEm': recebidoEm,
        'obs': obs,
      };
}

/// Custo unitário de um item do estoque (id = id do item).
class FinCusto implements Doc {
  @override
  final String id;
  double custoUnit;
  FinCusto({required this.id, required this.custoUnit});
  factory FinCusto.fromJson(Map<String, dynamic> j) => FinCusto(id: toS(j['id']), custoUnit: toD(j['custoUnit']));
  @override
  Map<String, dynamic> toJson() => {'id': id, 'custoUnit': custoUnit};
}

/// Parâmetros financeiros. Valores de partida: ajuste na aba Financeiro.
class FinParams implements Doc {
  @override
  String get id => 'financeiro';
  static const Map<String, dynamic> padrao = {
    'investimento': 12000.0,
    'invForma': 'parcelado',
    'invParcelas': 4.0,
    'inicio': '2027-01',
    'salarioOperador': 1000.0,
    'salarioAuto': true,
    'metaLucroMensal': 0.0,
    'metaMeses': 12.0,
    'filmeRm': 14.0,
    'tintaMlM2': 40.0,
    'tintaRL': 120.0,
    'poGM2': 25.0,
    'poRKg': 90.0,
    'energiaPrensaH': 1.2,
    'energiaImpH': 0.6,
    'horasMes': 0.0,
    'custoPecaPadrao': 18.0,
    'embalagemPeca': 0.3,
    'perdaPct': 3.0,
    'impostosPct': 6.0,
    'cartaoPct': 3.0,
    'margemPct': 40.0,
    'mercadoMin': 25.0,
    'mercadoMax': 45.0,
    'mercadoMin50': 17.0,
    'mercadoMax50': 30.0,
  };
  final Map<String, dynamic> v;
  FinParams([Map<String, dynamic>? j]) : v = {...padrao, ...?j};
  double n(String k) => toD(v[k], toD(padrao[k]));
  String s(String k) => toS(v[k], toS(padrao[k]));
  bool b(String k) => v[k] is bool ? v[k] as bool : padrao[k] == true;

  double get investimento => n('investimento');
  String get invForma => s('invForma');
  int get invParcelas => n('invParcelas').round().clamp(1, 240);
  String get inicio => RegExp(r'^\d{4}-\d{2}$').hasMatch(s('inicio')) ? s('inicio') : '2027-01';
  double get salarioOperador => n('salarioOperador');
  bool get salarioAuto => b('salarioAuto');
  double get metaLucroMensal => n('metaLucroMensal');
  int get metaMeses => n('metaMeses').round().clamp(1, 240);

  @override
  Map<String, dynamic> toJson() => Map<String, dynamic>.from(v);
}
