// Mockup de camiseta: cor, grade, posição do logo e orçamento. Dart puro, sem tela.
// Coordenadas em cm a partir do canto superior esquerdo da camiseta M (52 x 72): x para a direita, y para baixo.
import 'dart:math';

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
class LogoMockup {
  Face face;
  String? origemPath, tratadoPath; // arquivo enviado e PNG tratado (Repo.baixarArquivo)
  int pxLargura, pxAltura;
  bool fundoRemovido; // false = chave "Manter fundo"
  double tolerancia; // 0 a 40 (%)
  int limpezaBordaPx; // 0 a 3 (0 = desligada)
  bool bordaClara; // o logo tem contorno claro: limpar a borda pode apagá-lo (preenchido por tratarLogo)
  double xCm, yCm, larguraCm, alturaCm; // x,y = canto superior esquerdo
  LogoMockup({
    required this.face,
    this.origemPath,
    this.tratadoPath,
    this.pxLargura = 0,
    this.pxAltura = 0,
    this.fundoRemovido = true,
    this.tolerancia = 12,
    this.limpezaBordaPx = 1,
    this.bordaClara = false,
    this.xCm = 0,
    this.yCm = 0,
    this.larguraCm = 0,
    this.alturaCm = 0,
  });
  double get dpi => dpiDe(pxLargura, larguraCm);

  /// Altura ÷ largura do arquivo (ou do tamanho atual, sem os pixels).
  double get proporcao => pxLargura > 0 && pxAltura > 0 ? pxAltura / pxLargura : larguraCm > 0 && alturaCm > 0 ? alturaCm / larguraCm : 1;

  factory LogoMockup.fromJson(Map<String, dynamic> j) => LogoMockup(
        face: faceDe(j['face']),
        origemPath: toSn(j['origemPath']),
        tratadoPath: toSn(j['tratadoPath']),
        pxLargura: toI(j['pxLargura']),
        pxAltura: toI(j['pxAltura']),
        fundoRemovido: toB(j['fundoRemovido'], true),
        tolerancia: toD(j['tolerancia'], 12).clamp(0, 40).toDouble(),
        limpezaBordaPx: toI(j['limpezaBordaPx'], 1).clamp(0, 3),
        bordaClara: toB(j['bordaClara']),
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
        'fundoRemovido': fundoRemovido,
        'tolerancia': tolerancia,
        'limpezaBordaPx': limpezaBordaPx,
        'bordaClara': bordaClara,
        'xCm': xCm,
        'yCm': yCm,
        'larguraCm': larguraCm,
        'alturaCm': alturaCm,
      };
  LogoMockup copy() => LogoMockup.fromJson(toJson());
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
      aplicacoes: [for (final l in m.logos) Aplicacao(kNomeFace[l.face]!, r1(l.larguraCm), r1(l.alturaCm))],
      prazo: prazo,
      status: 'orcamento',
      clienteTrazPeca: m.clienteTrazPeca,
      obs: obs,
      criadoEm: criadoEm,
    );

/// SIMULADO: valores fixos. Na fase 3 usa demanda(), calcular(), faixaMercado() e duracaoEtapa().
Orcamento orcar(FinCtx f, Mockup m, {double? precoUnit}) {
  const sugerido = 45.0, custo = 24.0, minimo = 35.0, maximo = 60.0; // SIMULADO
  final n = m.pecas, preco = precoUnit ?? (m.precoUnit > 0 ? m.precoUnit : sugerido);
  return Orcamento(
    pecas: n,
    metrosFilme: 4.8, // SIMULADO
    minutosImpressao: 90, // SIMULADO
    minutosTotal: 240, // SIMULADO
    custoTotal: custo * n,
    precoSugeridoUnit: sugerido,
    precoUnit: preco,
    total: preco * n,
    mercadoMin: minimo,
    mercadoMax: maximo,
    lucro: (preco - custo) * n,
    foraDaFaixa: preco < minimo || preco > maximo,
    avisos: const ['Valores simulados: a conta real entra na fase 3.'], // SIMULADO
  );
}
