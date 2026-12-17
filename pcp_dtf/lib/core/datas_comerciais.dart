// Datas comemorativas de Boituva e região, datas do comércio e aniversários de clientes.
import 'models.dart';
import 'util.dart';

String _ymd(int a, int m, int d) => '$a-${pad(m)}-${pad(d)}';
String _somaDias(String s, int n) {
  final t = parseYmd(s)!;
  final d = dt(t);
  final x = DateTime(d.year, d.month, d.day + n);
  return _ymd(x.year, x.month, x.day);
}

/// Domingo de Páscoa (algoritmo de Meeus/Jones/Butcher).
String pascoa(int ano) {
  final a = ano % 19, b = ano ~/ 100, c = ano % 100, d = b ~/ 4, e = b % 4, f = (b + 8) ~/ 25, g = (b - f + 1) ~/ 3;
  final h = (19 * a + b - d - g + 15) % 30, i = c ~/ 4, k = c % 4, l = (32 + 2 * e + 2 * i - h - k) % 7, m = (a + 11 * h + 22 * l) ~/ 451;
  final mes = (h + l - 7 * m + 114) ~/ 31, dia = ((h + l - 7 * m + 114) % 31) + 1;
  return _ymd(ano, mes, dia);
}

/// n-ésimo dia da semana (0 = domingo) do mês.
String nesimo(int ano, int mes, int dw, int n) {
  final d1 = DateTime(ano, mes, 1).weekday % 7;
  return _ymd(ano, mes, 1 + ((dw - d1 + 7) % 7) + (n - 1) * 7);
}

class Movel {
  final String nome;
  final String Function(int) f;
  const Movel(this.nome, this.f);
}

final Map<String, Movel> kMoveis = {
  'carnaval': Movel('Carnaval (terça-feira, 47 dias antes da Páscoa)', (a) => _somaDias(pascoa(a), -47)),
  'sextasanta': Movel('Sexta-feira Santa (2 dias antes da Páscoa)', (a) => _somaDias(pascoa(a), -2)),
  'pascoa': Movel('Páscoa (domingo)', pascoa),
  'corpuschristi': Movel('Corpus Christi (60 dias depois da Páscoa)', (a) => _somaDias(pascoa(a), 60)),
  'maes': Movel('Dia das Mães (2º domingo de maio)', (a) => nesimo(a, 5, 0, 2)),
  'pais': Movel('Dia dos Pais (2º domingo de agosto)', (a) => nesimo(a, 8, 0, 2)),
  'blackfriday': Movel('Black Friday (sexta depois da 4ª quinta de novembro)', (a) => _somaDias(nesimo(a, 11, 4, 4), 1)),
  'voltaaulas': Movel('Volta às aulas (estimada: 1ª segunda de fevereiro)', (a) => nesimo(a, 2, 1, 1)),
};

bool _bissexto(int a) => (a % 4 == 0 && a % 100 != 0) || a % 400 == 0;
int diasNoMes(int a, int m) => DateTime(a, m + 1, 0).day;

/// "YYYY-MM-DD" da regra naquele ano, ou null.
String? dataDaRegra(Regra r, int ano) {
  switch (r.tipo) {
    case 'fixa':
      if (r.mes < 1 || r.mes > 12 || r.dia < 1 || r.dia > 31) return null;
      if (r.mes == 2 && r.dia == 29 && !_bissexto(ano)) return _ymd(ano, 2, 28);
      if (r.dia > diasNoMes(ano, r.mes)) return null;
      return _ymd(ano, r.mes, r.dia);
    case 'movel':
      return kMoveis[r.chave]?.f(ano);
    case 'unica':
      return RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(r.data) && r.data.startsWith('$ano') ? r.data : null;
  }
  return null;
}

String descRegra(Regra r) {
  switch (r.tipo) {
    case 'fixa':
      return 'Todo ano em ${pad(r.dia)}/${pad(r.mes)}';
    case 'movel':
      return kMoveis[r.chave]?.nome ?? 'Data móvel';
    case 'unica':
      final t = parseYmd(r.data);
      return t == null ? '—' : 'Só em ${dm(t)}/${dt(t).year}';
  }
  return '—';
}

const kTiposData = {
  'cidade': 'Cidade',
  'festa': 'Festa',
  'comercio': 'Comércio',
  'outro': 'Outro',
  'aniversario': 'Aniversário de cliente',
};
const int kAntecCliente = 7;

DataComercial _d(String id, String titulo, String tipo, Regra regra, String cidade, int antec, String ideia, String fonte) =>
    DataComercial(id: 'dc_$id', titulo: titulo, tipo: tipo, regra: regra, cidade: cidade, antecedenciaDias: antec, ideia: ideia, fonte: fonte);
Regra _f(int m, int d) => Regra(tipo: 'fixa', mes: m, dia: d);
Regra _m(String c) => Regra(tipo: 'movel', chave: c);

/// Datas pesquisadas (gravadas no banco só quando um sócio clica em "Carregar datas de Boituva e região").
final List<DataComercial> kDatasPadrao = [
  _d('boituva-aniv', 'Aniversário de Boituva', 'cidade', _f(9, 6), 'Boituva', 60,
      'Camisetas comemorativas, uniformes para o desfile cívico e para a Boituvana (rodeio da festa de aniversário).',
      'https://www.boituva.sp.gov.br/imprensa/noticias/boituva-faz-aniversario-em-setembro-mas-a-programacao-comeca-em-agosto'),
  _d('boituva-saoroque', 'Dia de São Roque, padroeiro de Boituva (feriado)', 'festa', _f(8, 16), 'Boituva', 30,
      'Camisetas da festa do padroeiro, canecas e brindes para a paróquia e barracas.',
      'https://www.boituva.sp.gov.br/imprensa/noticias/prefeitura-informa-feriado-municipal'),
  _d('tatui-aniv', 'Aniversário de Tatuí', 'cidade', _f(8, 11), 'Tatuí', 45, 'Camisetas de desfile e de empresas que participam da festa da cidade.',
      'https://portal.tatui.sp.gov.br/'),
  _d('ipero-aniv', 'Aniversário de Iperó', 'cidade', _f(3, 21), 'Iperó', 45, 'Camisetas comemorativas e brindes para o comércio local.',
      'http://ipero.sp.gov.br/ipero-comemora-seus-55-anos-de-portas-abertas-para-o-futuro/'),
  _d('portofeliz-aniv', 'Aniversário de Porto Feliz', 'cidade', _f(10, 13), 'Porto Feliz', 45,
      'Camisetas "Terra das Monções" e uniformes para eventos da festa.', 'https://portofeliz.sp.gov.br/cidade/historia'),
  _d('cerquilho-aniv', 'Aniversário de Cerquilho', 'cidade', _f(4, 3), 'Cerquilho', 45, 'Camisetas comemorativas e kits para empresas da cidade.',
      'https://www.al.sp.gov.br/spl/2017/04/Acessorio/1000036815_1000057828_Acessorio.pdf'),
  _d('cesario-aniv', 'Aniversário de Cesário Lange', 'cidade', _f(5, 3), 'Cesário Lange', 45,
      'Camisetas do desfile e da Festa do Peão, que acontece junto com o aniversário.', 'http://www.cesariolange.sp.gov.br/conteudo/plano_diretor_turismo.pdf'),
  _d('cesario-santacruz', 'Festa de Santa Cruz (Cesário Lange)', 'festa', _f(9, 14), 'Cesário Lange', 30, 'Camisetas para a equipe da festa e da paróquia.',
      'http://www.cesariolange.sp.gov.br/conteudo/plano_diretor_turismo.pdf'),
  _d('itu-aniv', 'Aniversário de Itu (feriado)', 'cidade', _f(2, 2), 'Itu', 45, 'Camisetas comemorativas e brindes para o comércio turístico.',
      'https://itu.sp.gov.br/itu-comemora-416-anos-com-programacao-especial/'),
  _d('salto-aniv', 'Aniversário de Salto', 'cidade', _f(6, 16), 'Salto', 45, 'Camisetas comemorativas e uniformes de eventos.',
      'https://www.al.sp.gov.br/noticia/?id=260440'),
  _d('sorocaba-aniv', 'Aniversário de Sorocaba', 'cidade', _f(8, 15), 'Sorocaba', 45, 'Camisetas para empresas e grupos que participam das festas da cidade.',
      'https://noticias.sorocaba.sp.gov.br/'),
  _d('capela-aniv', 'Aniversário de Capela do Alto', 'cidade', _f(3, 26), 'Capela do Alto', 45,
      'Camisetas da Festa do Milho Verde e da Festa do Peão, que acontecem no aniversário.', 'https://www.capeladoalto.sp.gov.br/calendario'),
  _d('capela-saofrancisco', 'Festa de São Francisco de Assis, padroeiro de Capela do Alto', 'festa', _f(10, 4), 'Capela do Alto', 30,
      'Camisetas e brindes para a festa do padroeiro.', 'https://www.capeladoalto.sp.gov.br/calendario'),
  _d('aracoiaba-aniv', 'Aniversário de Araçoiaba da Serra', 'cidade', _f(11, 30), 'Araçoiaba da Serra', 45,
      'Camisetas comemorativas; junte com a campanha de fim de ano.', 'https://www.al.sp.gov.br/'),
  _d('tiete-aniv', 'Aniversário de Tietê', 'cidade', _f(3, 8), 'Tietê', 45, 'Camisetas comemorativas e brindes para o comércio local.', 'https://www.al.sp.gov.br/'),
  _d('voltaaulas', 'Volta às aulas (data estimada, confira o calendário da escola)', 'comercio', _m('voltaaulas'), '', 30,
      'Uniformes escolares, camisetas de turma, canecas para professores.', ''),
  _d('carnaval', 'Carnaval', 'comercio', _m('carnaval'), '', 30, 'Abadás, camisetas de bloco, bonés e viseiras.', ''),
  _d('pascoa', 'Páscoa', 'comercio', _m('pascoa'), '', 30, 'Xícaras e canecas personalizadas para presente com chocolate.', ''),
  _d('trabalhador', 'Dia do Trabalhador (feriado)', 'comercio', _f(5, 1), '', 30, 'Camisetas para equipes e brindes que empresas dão aos funcionários.', ''),
  _d('maes', 'Dia das Mães', 'comercio', _m('maes'), '', 30, 'Canecas e xícaras com foto, camisetas "mãe de...", brindes para lojas darem às clientes.', ''),
  _d('namorados', 'Dia dos Namorados', 'comercio', _f(6, 12), '', 30, 'Camisetas de casal e canecas personalizadas.', ''),
  _d('copa-fem-2027', 'Copa do Mundo Feminina 2027 no Brasil (abertura; final em 25/07)', 'outro', Regra(tipo: 'unica', data: '2027-06-24'), '', 60,
      'Camisetas de torcida para empresas, bares e escolas.', ''),
  _d('pais', 'Dia dos Pais', 'comercio', _m('pais'), '', 30, 'Canecas, bonés e camisetas para presente; kits para lojas.', ''),
  _d('cliente', 'Dia do Cliente', 'comercio', _f(9, 15), '', 30, 'Brindes que lojas dão aos clientes: canecas, bonés, ecobags estampadas.', ''),
  _d('criancas', 'Dia das Crianças', 'comercio', _f(10, 12), '', 40, 'Camisetas infantis, canecas de personagem, kits para escolas.', ''),
  _d('professor', 'Dia do Professor', 'comercio', _f(10, 15), '', 30, 'Canecas e camisetas para escolas presentearem professores.', ''),
  _d('comerciario', 'Dia do Comerciário', 'comercio', _f(10, 30), '', 20, 'Camisetas e brindes para lojas homenagearem a equipe.', ''),
  _d('blackfriday', 'Black Friday', 'comercio', _m('blackfriday'), '', 45, 'Promoção de pacotes de camisetas e brindes; uniformes para lojas.', ''),
  _d('natal', 'Natal', 'comercio', _f(12, 25), '', 60, 'Brindes de fim de ano para empresas (canecas, camisetas, bonés), uniformes da confraternização.', ''),
];

/// Um evento do calendário comercial já com a data do ano.
class EventoComercial {
  final String ymd, id, titulo, tipo, cidade, ideia, fonte;
  final int antec;
  final String? clienteId, whats, nome;
  final int anos;
  final bool pj;
  EventoComercial({
    required this.ymd,
    required this.id,
    required this.titulo,
    required this.tipo,
    this.cidade = '',
    this.antec = 0,
    this.ideia = '',
    this.fonte = '',
    this.clienteId,
    this.whats,
    this.nome,
    this.anos = 0,
    this.pj = false,
  });
}

String _numWhatsLocal(Cliente c) {
  for (final v in [c.whatsapp, c.telefone]) {
    var d = digitos(v);
    if (d.isEmpty) continue;
    if (d.length >= 12 && d.startsWith('55')) d = d.substring(2);
    if (d.length == 10 || d.length == 11) return d;
  }
  return '';
}

/// Eventos de um ano: datas cadastradas ativas + aniversários de clientes ativos.
List<EventoComercial> eventosAno(List<DataComercial> datas, List<Cliente> clientes, int ano) {
  final out = <EventoComercial>[];
  for (final it in datas) {
    if (!it.ativo) continue;
    final d = dataDaRegra(it.regra, ano);
    if (d == null) continue;
    out.add(EventoComercial(
      ymd: d,
      id: it.id,
      titulo: it.titulo.isEmpty ? '(sem título)' : it.titulo,
      tipo: kTiposData.containsKey(it.tipo) && it.tipo != 'aniversario' ? it.tipo : 'outro',
      cidade: it.cidade,
      antec: it.antecedenciaDias < 0 ? 0 : it.antecedenciaDias,
      ideia: it.ideia,
      fonte: it.fonte,
    ));
  }
  for (final c in clientes) {
    final a = c.aniversario;
    if (!c.ativo || a == null || !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(a)) continue;
    final m = int.parse(a.substring(5, 7)), dd = int.parse(a.substring(8, 10)), anoN = int.parse(a.substring(0, 4));
    final d = dataDaRegra(Regra(tipo: 'fixa', mes: m, dia: dd), ano);
    if (d == null) continue;
    final pj = c.tipo == 'PJ';
    out.add(EventoComercial(
      ymd: d,
      id: 'cli:${c.id}',
      clienteId: c.id,
      tipo: 'aniversario',
      cidade: c.cidade,
      antec: kAntecCliente,
      titulo: '${pj ? 'Aniversário de fundação: ' : 'Aniversário: '}${c.nomeExibicao}',
      anos: anoN >= 1800 && ano - anoN > 0 ? ano - anoN : 0,
      pj: pj,
      whats: _numWhatsLocal(c),
      nome: c.nomeExibicao,
    ));
  }
  out.sort((a, b) => a.ymd != b.ymd ? a.ymd.compareTo(b.ymd) : a.titulo.compareTo(b.titulo));
  return out;
}

/// Eventos entre duas datas YYYY-MM-DD (inclusivo).
List<EventoComercial> eventosEntre(List<DataComercial> datas, List<Cliente> clientes, String de, String ate) {
  final a0 = int.parse(de.substring(0, 4)), a1 = int.parse(ate.substring(0, 4));
  return [
    for (var a = a0; a <= a1; a++) ...eventosAno(datas, clientes, a).where((e) => e.ymd.compareTo(de) >= 0 && e.ymd.compareTo(ate) <= 0)
  ];
}
