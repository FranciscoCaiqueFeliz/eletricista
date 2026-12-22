// Mockup de camiseta: cor, grade, posição do logo e orçamento. Dart puro, sem tela.
// Coordenadas em cm a partir do canto superior esquerdo da camiseta M (52 x 72): x para a direita, y para baixo.
import 'dart:math';

import 'documentos.dart';
import 'financeiro_calc.dart';
import 'models.dart';
import 'util.dart';

enum Face { frente, costas }

const kNomeFace = {Face.frente: 'Frente', Face.costas: 'Costas'};
Face faceDe(dynamic v) => v == Face.costas.name ? Face.costas : Face.frente;

// ---------------------------------------------------------------- camiseta
class CorCamiseta {
  final String id, nome, hex;
  final bool escura; // escura = leva a camada branca do DTF por baixo do logo
  const CorCamiseta(this.id, this.nome, this.hex, {this.escura = false});
}

const kCoresCamiseta = [
  CorCamiseta('preto', 'Preto', '#17171a', escura: true),
  CorCamiseta('branco', 'Branco', '#f4f4f2'),
  CorCamiseta('cinza-mescla', 'Cinza mescla', '#b3b5b8'),
  CorCamiseta('marinho', 'Marinho', '#1b2540', escura: true),
  CorCamiseta('vermelho', 'Vermelho', '#b81f2b', escura: true),
  CorCamiseta('verde-bandeira', 'Verde bandeira', '#0b7a3b', escura: true),
  CorCamiseta('amarelo-ouro', 'Amarelo ouro', '#f2b01e'),
  CorCamiseta('azul-royal', 'Azul royal', '#1f4bb0', escura: true),
];
CorCamiseta corCamiseta(String id) => kCoresCamiseta.firstWhere((c) => c.id == id, orElse: () => kCoresCamiseta.first);

const kTamanhos = ['PP', 'P', 'M', 'G', 'GG', 'XG'];

/// Maior largura de logo que cabe bem em cada tamanho, usada pelo orçamento e pela montagem do filme
/// (sempre por AjustesMontagem.maxCm: M a XG podem mudar nos ajustes). Valores aproximados, a confirmar com o
/// Francisco medindo as camisetas de verdade.
const kLarguraMaxLogoCm = {'PP': 24.0, 'P': 26.0, 'M': 30.0, 'G': 30.0, 'GG': 30.0, 'XG': 30.0};
const kCamisetaLarguraCm = 52.0, kCamisetaAlturaCm = 72.0; // M

class AreaImpressao {
  final Face face;
  final double xCm, yCm, larguraCm, alturaCm;
  const AreaImpressao(this.face, this.xCm, this.yCm, this.larguraCm, this.alturaCm);
  double get centroX => xCm + larguraCm / 2;
  double get direita => xCm + larguraCm;
  double get base => yCm + alturaCm;
  static AreaImpressao de(Face f) => f == Face.frente ? kAreaFrente : kAreaCostas;
}

const kAreaFrente = AreaImpressao(Face.frente, 11, 12, 30, 40);
const kAreaCostas = AreaImpressao(Face.costas, 11, 10, 30, 42);

class Atalho {
  final String id, nome;
  final Face face;
  final double larguraCm, centroXCm, topoYCm;
  const Atalho(this.id, this.nome, this.face, this.larguraCm, this.centroXCm, this.topoYCm);
}

const kAtalhos = [
  // esquerdo de quem veste: na imagem da frente aparece à direita
  Atalho('peito_esquerdo', 'Peito esquerdo', Face.frente, 9, 34, 18),
  Atalho('centro_frente', 'Centro frente', Face.frente, 25, 26, 16),
  Atalho('costas', 'Costas', Face.costas, 28, 26, 15),
  Atalho('nuca', 'Nuca', Face.costas, 7, 26, 10.5),
];

// ---------------------------------------------------------------- DPI
enum NivelDpi { bom, medio, baixo } // 300+, 150 a 299, abaixo de 150

double dpiDe(int px, double cm) => cm > 0 ? px / (cm / 2.54) : 0;

/// Usa o valor arredondado, o mesmo que aparece na tela (299,99 conta como 300).
NivelDpi nivelDpi(double dpi) => dpi.round() >= 300 ? NivelDpi.bom : dpi.round() >= 150 ? NivelDpi.medio : NivelDpi.baixo;

/// "Máximo recomendado": maior largura que ainda imprime em [dpi].
double larguraMaximaCm(int pxLargura, {double dpi = 300}) => pxLargura / dpi * 2.54;

// ---------------------------------------------------------------- logo
/// Ponto tocado para apagar, em fração da imagem (0 a 1): x da esquerda, y do topo.
typedef ToqueLogo = ({double x, double y});

/// Pedaço da imagem original que virou o PNG tratado (rente à tinta), em fração de 0 a 1.
typedef RecorteLogo = ({double x, double y, double largura, double altura});
const RecorteLogo kImagemInteira = (x: 0, y: 0, largura: 1, altura: 1);

class LogoMockup {
  Face face;
  String? origemPath, tratadoPath; // arquivo enviado e PNG tratado (Repo.baixarArquivo)
  int pxLargura, pxAltura; // do PNG tratado, já recortado rente à tinta
  RecorteLogo recorte;
  bool fundoRemovido; // false = chave "Manter fundo"
  double tolerancia; // 0 a 40 (%)
  int limpezaBordaPx; // 0 a 3 (0 = desligada)
  bool bordaClara; // o logo tem contorno claro: limpar a borda pode apagá-lo (preenchido por tratarLogo)
  List<ToqueLogo> toques; // pedaços de fundo cercados que a pessoa tocou para apagar, na ordem (desfazer = tirar o último)
  double xCm, yCm, larguraCm, alturaCm; // x,y = canto superior esquerdo
  LogoMockup({
    required this.face,
    this.origemPath,
    this.tratadoPath,
    this.pxLargura = 0,
    this.pxAltura = 0,
    this.recorte = kImagemInteira,
    this.fundoRemovido = true,
    this.tolerancia = 12,
    this.limpezaBordaPx = 1,
    this.bordaClara = false,
    List<ToqueLogo>? toques,
    this.xCm = 0,
    this.yCm = 0,
    this.larguraCm = 0,
    this.alturaCm = 0,
  }) : toques = toques ?? [];
  double get dpi => dpiDe(pxLargura, larguraCm);

  /// Largura em que ainda imprime com 300 DPI, arredondada para baixo no milímetro (selo e avisos usam esta).
  double get maximoRecomendadoCm => (larguraMaximaCm(pxLargura) * 10).floor() / 10;

  /// Altura ÷ largura do arquivo (ou do tamanho atual, sem os pixels).
  double get proporcao => pxLargura > 0 && pxAltura > 0 ? pxAltura / pxLargura : larguraCm > 0 && alturaCm > 0 ? alturaCm / larguraCm : 1;

  factory LogoMockup.fromJson(Map<String, dynamic> j) => LogoMockup(
        face: faceDe(j['face']),
        origemPath: toSn(j['origemPath']),
        tratadoPath: toSn(j['tratadoPath']),
        pxLargura: toI(j['pxLargura']),
        pxAltura: toI(j['pxAltura']),
        recorte: _recorteDe(j['recorte']),
        fundoRemovido: toB(j['fundoRemovido'], true),
        tolerancia: toD(j['tolerancia'], 12).clamp(0, 40).toDouble(),
        limpezaBordaPx: toI(j['limpezaBordaPx'], 1).clamp(0, 3),
        bordaClara: toB(j['bordaClara']),
        toques: [for (final t in toListMap(j['toques'])) (x: toD(t['x']).clamp(0, 1).toDouble(), y: toD(t['y']).clamp(0, 1).toDouble())],
        xCm: toD(j['xCm']),
        yCm: toD(j['yCm']),
        larguraCm: toD(j['larguraCm']),
        alturaCm: toD(j['alturaCm']),
      );
  Map<String, dynamic> toJson() => {
        'face': face.name,
        'origemPath': origemPath,
        'tratadoPath': tratadoPath,
        'pxLargura': pxLargura,
        'pxAltura': pxAltura,
        'recorte': {'x': recorte.x, 'y': recorte.y, 'largura': recorte.largura, 'altura': recorte.altura},
        'fundoRemovido': fundoRemovido,
        'tolerancia': tolerancia,
        'limpezaBordaPx': limpezaBordaPx,
        'bordaClara': bordaClara,
        'toques': [for (final t in toques) {'x': t.x, 'y': t.y}],
        'xCm': xCm,
        'yCm': yCm,
        'larguraCm': larguraCm,
        'alturaCm': alturaCm,
      };
  LogoMockup copy() => LogoMockup.fromJson(toJson());

  /// Traz do logo tratado o arquivo, os pixels e o recorte. O tamanho e a posição mudam só o necessário para a tinta
  /// ficar no mesmo lugar e na mesma escala na camiseta (ou menor, se não couber na área).
  void usarTratamento(LogoMockup t) {
    final a = recorte, b = t.recorte;
    tratadoPath = t.tratadoPath;
    pxLargura = t.pxLargura;
    pxAltura = t.pxAltura;
    bordaClara = t.bordaClara;
    recorte = b;
    if (a == b || larguraCm <= 0 || alturaCm <= 0) return;
    final ex = larguraCm / a.largura, ey = alturaCm / a.altura; // cm da imagem original inteira
    xCm += (b.x - a.x) * ex;
    yCm += (b.y - a.y) * ey;
    larguraCm = b.largura * ex;
    alturaCm = b.altura * ey;
    final p = prenderNaArea(this);
    xCm = p.xCm;
    yCm = p.yCm;
    larguraCm = p.larguraCm;
    alturaCm = p.alturaCm;
  }
}

RecorteLogo _recorteDe(dynamic v) {
  if (v is! Map) return kImagemInteira; // salvo antes do recorte: o PNG tem a imagem toda
  final r = (x: toD(v['x']), y: toD(v['y']), largura: toD(v['largura']), altura: toD(v['altura']));
  return r.largura > 0 && r.altura > 0 ? r : kImagemInteira;
}

/// Tamanho com a proporção do arquivo, reduzido se não couber na área.
(double, double) _tamanhoNaArea(LogoMockup l, double largura, AreaImpressao a) {
  final w = min(max(largura, 0.0), min(a.larguraCm, a.alturaCm / l.proporcao));
  return (w, min(w * l.proporcao, a.alturaCm));
}

/// Cópia do logo com a proporção travada e inteiro dentro da área de impressão da face.
LogoMockup prenderNaArea(LogoMockup l) {
  final a = AreaImpressao.de(l.face);
  final (w, h) = _tamanhoNaArea(l, l.larguraCm, a);
  return l.copy()
    ..larguraCm = w
    ..alturaCm = h
    ..xCm = min(max(l.xCm, a.xCm), a.direita - w)
    ..yCm = min(max(l.yCm, a.yCm), a.base - h);
}

/// Cópia do logo na face, no tamanho e no lugar do atalho (menor, se não couber na área).
LogoMockup aplicarAtalho(LogoMockup l, Atalho a) {
  final (w, h) = _tamanhoNaArea(l, a.larguraCm, AreaImpressao.de(a.face));
  return prenderNaArea(l.copy()
    ..face = a.face
    ..larguraCm = w
    ..alturaCm = h
    ..xCm = a.centroXCm - w / 2
    ..yCm = a.topoYCm);
}

// ---------------------------------------------------------------- mockup
class Mockup implements Doc {
  @override
  final String id; // = id do Pedido
  String corId;
  Map<String, int> grade; // tamanho -> peças
  List<LogoMockup> logos; // no máximo 1 por face
  bool clienteTrazPeca;
  String? previewPath;
  double precoUnit; // 0 = usar o sugerido. Fica aqui (só sócios), nunca no Pedido
  Mockup({
    required this.id,
    this.corId = 'preto',
    Map<String, int>? grade,
    List<LogoMockup>? logos,
    this.clienteTrazPeca = false,
    this.previewPath,
    this.precoUnit = 0,
  })  : grade = grade ?? {},
        logos = logos ?? [];
  int get pecas => grade.values.fold(0, (s, n) => s + n);
  LogoMockup? logoDe(Face f) => logos.where((l) => l.face == f).firstOrNull;

  factory Mockup.fromJson(Map<String, dynamic> j) {
    final g = j['grade'], ls = toListMap(j['logos']).map(LogoMockup.fromJson);
    return Mockup(
      id: toS(j['id']),
      corId: corCamiseta(toS(j['corId'])).id,
      grade: {if (g is Map) for (final t in kTamanhos) if (toI(g[t]) > 0) t: toI(g[t])},
      logos: [for (final f in Face.values) ...ls.where((l) => l.face == f).take(1)],
      clienteTrazPeca: toB(j['clienteTrazPeca']),
      previewPath: toSn(j['previewPath']),
      precoUnit: toD(j['precoUnit']),
    );
  }
  @override
  Map<String, dynamic> toJson() => {
        'id': id,
        'corId': corId,
        'grade': {...grade},
        'logos': logos.map((l) => l.toJson()).toList(),
        'clienteTrazPeca': clienteTrazPeca,
        'previewPath': previewPath,
        'precoUnit': precoUnit,
      };
  Mockup copy() => Mockup.fromJson(toJson());
}

// ---------------------------------------------------------------- orçamento
class Orcamento {
  final int pecas;
  final double metrosFilme, minutosImpressao, minutosTotal, custoTotal, precoSugeridoUnit, precoUnit, total, mercadoMin, mercadoMax, lucro;
  final bool temFaixa; // false = cliente traz a peça: a faixa de mercado é da camiseta completa e não vale
  final bool foraDaFaixa;
  final List<String> avisos;
  const Orcamento({
    required this.pecas,
    required this.metrosFilme,
    required this.minutosImpressao,
    required this.minutosTotal,
    required this.custoTotal,
    required this.precoSugeridoUnit,
    required this.precoUnit,
    required this.total,
    required this.mercadoMin,
    required this.mercadoMax,
    required this.lucro,
    required this.temFaixa,
    required this.foraDaFaixa,
    this.avisos = const [],
  });
}

/// Pedido com status 'orcamento' (mesmo id do mockup). O preço não vai aqui: o operador lê os pedidos.
Pedido pedidoDoMockup(Mockup m,
        {required String codigo, String cliente = '', String? clienteId, String? prazo, String obs = '', required int criadoEm}) =>
    Pedido(
      id: m.id,
      codigo: codigo,
      cliente: cliente,
      clienteId: clienteId,
      descricao: ['Camiseta ${corCamiseta(m.corId).nome.toLowerCase()}', for (final t in kTamanhos) if ((m.grade[t] ?? 0) > 0) '${m.grade[t]} $t'].join(' · '),
      pecas: m.pecas,
      aplicacoes: [
        for (final l in m.logos)
          Aplicacao(kNomeFace[l.face]!, r1(l.larguraCm), r1(l.alturaCm), artePath: l.tratadoPath, pxLargura: l.pxLargura, pxAltura: l.pxAltura)
      ],
      grade: {...m.grade},
      prazo: prazo,
      status: 'orcamento',
      deMockup: true,
      clienteTrazPeca: m.clienteTrazPeca,
      obs: obs,
      criadoEm: criadoEm,
    );

/// O pedido ainda descreve este mockup (cor, grade, peças, estampas e quem traz a peça)?
bool pedidoConfere(Pedido p, Mockup m) {
  String ficha(Pedido x) => [x.pecas, x.descricao, x.clienteTrazPeca, for (final a in x.aplicacoes) '${a.local} ${a.larguraCm} ${a.alturaCm}'].join('|');
  return ficha(p) == ficha(pedidoDoMockup(m, codigo: '', criadoEm: 0));
}

/// Orçamento com as mesmas contas da aba Financeiro: é o que linhasPedidos() mostra depois de aprovar.
/// Preço: [precoUnit], senão o do mockup, senão o sugerido (0 conta como "sem preço").
Orcamento orcar(FinCtx f, Mockup m, {double? precoUnit}) {
  final p = pedidoDoMockup(m, codigo: '', criadoEm: 0), n = p.pecas;
  final (mn, mx) = faixaMercado(f.pr, n);
  if (n <= 0) {
    return Orcamento(pecas: 0, metrosFilme: 0, minutosImpressao: 0, minutosTotal: 0, custoTotal: 0, precoSugeridoUnit: 0, precoUnit: max(0, precoUnit ?? m.precoUnit), total: 0,
        mercadoMin: mn, mercadoMax: mx, lucro: 0, temFaixa: !m.clienteTrazPeca, foraDaFaixa: false, avisos: ['Escolha a quantidade de peças.', ..._avisosLogo(m, f.e.config)]);
  }
  final c = calcular(f, p), sugerido = r2(c.precoUnit);
  final preco = (precoUnit ?? 0) > 0 ? precoUnit! : m.precoUnit > 0 ? m.precoUnit : sugerido;
  final total = preco * n, r = comPreco(c, total, f.pr, cartaoDe(null)); // venda nova: conta a taxa do cartão, como no Financeiro
  final fora = !m.clienteTrazPeca && (preco < mn || preco > mx);
  return Orcamento(
    pecas: n,
    metrosFilme: c.metros,
    minutosImpressao: c.minImp,
    minutosTotal: c.minTotal,
    custoTotal: r.custoTotal,
    precoSugeridoUnit: sugerido,
    precoUnit: preco,
    total: total,
    mercadoMin: mn,
    mercadoMax: mx,
    lucro: r.lucro,
    temFaixa: !m.clienteTrazPeca,
    foraDaFaixa: fora,
    avisos: [
      if (preco <= 0) 'Defina o preço por peça.',
      if (preco > 0 && r.lucro < 0) 'Preço abaixo do custo: prejuízo de ${brl(-r.lucro)}.',
      if (preco > 0 && fora) 'Preço ${preco < mn ? 'abaixo' : 'acima'} da faixa de mercado (${brl(mn)} a ${brl(mx)}).',
      ..._avisosLogo(m, f.e.config),
      for (final it in c.semCusto) '${it.nome} está sem custo cadastrado.',
    ],
  );
}

List<String> _avisosLogo(Mockup m, Config c) {
  final out = <String>[if (m.logos.isEmpty) 'Nenhum logo na camiseta.'];
  for (final l in m.logos) {
    final onde = l.face == Face.frente ? 'da frente' : 'das costas';
    final apertado = [for (final t in kTamanhos) if ((m.grade[t] ?? 0) > 0 && l.larguraCm > c.montagem.maxCm(t) + 1e-6) t];
    if (apertado.isNotEmpty) out.add('Logo $onde (${nf(l.larguraCm, 1)} cm) pode não caber em ${_lista(apertado)}.');
    if (l.pxLargura > 0 && l.larguraCm > 0 && nivelDpi(l.dpi) == NivelDpi.baixo) {
      out.add('Logo $onde com ${l.dpi.round()} DPI: pode sair borrado. Máximo recomendado: ${nf(l.maximoRecomendadoCm, 1)} cm. Reduza ou peça um arquivo maior.');
    }
  }
  return out;
}

/// "a", "a e b", "a, b e c".
String _lista(List<String> l) => l.length < 2 ? l.join() : '${l.sublist(0, l.length - 1).join(', ')} e ${l.last}';

// ---------------------------------------------------------------- WhatsApp
/// Texto do orçamento para o cliente (sem custo, lucro nem termos internos). [prazo] e [validade] em YYYY-MM-DD.
String textoWhatsApp(Mockup m, Orcamento o, {String cliente = '', String codigo = '', String? prazo, String? validade}) {
  String? data(String? s) {
    final t = parseYmd(s);
    return t == null ? null : '${dm(t)}/${dt(t).year}';
  }

  final n = o.pecas, nome = cliente.trim(), d1 = data(prazo), d2 = data(validade);
  final grade = [for (final t in kTamanhos) if ((m.grade[t] ?? 0) > 0) '${m.grade[t]} $t'];
  return [
    'Olá${nome.isEmpty ? '' : ', $nome'}! Segue o orçamento${codigo.isEmpty ? '' : ' $codigo'}:',
    '',
    '$n ${n == 1 ? 'camiseta' : 'camisetas'}, cor ${corCamiseta(m.corId).nome.toLowerCase()}',
    if (grade.isNotEmpty) 'Tamanhos: ${_lista(grade)}',
    for (final l in m.logos) 'Estampa ${l.face == Face.frente ? 'na frente' : 'nas costas'}: ${nf(l.larguraCm, 1)} x ${nf(l.alturaCm, 1)} cm',
    if (m.clienteTrazPeca) 'Camisetas fornecidas por você',
    '',
    'Preço por peça: ${brl(o.precoUnit)}',
    '*Total: ${brl(o.total)}*',
    if (d1 != null) 'Prazo de entrega: $d1',
    if (d2 != null) 'Orçamento válido até $d2',
    '',
    'Podemos produzir?',
  ].join('\n');
}

/// Link do WhatsApp com o texto pronto. Telefone vazio ou incompleto: abre para escolher o contato.
String linkWhatsApp(String? telefone, String texto) =>
    'https://wa.me/${numWhats(digitos(telefone).replaceFirst(RegExp(r'^0+'), ''), null)}?text=${Uri.encodeComponent(texto)}';
