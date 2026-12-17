// Utilidades de data, número e texto usadas no app todo.
// Datas/horas são sempre no horário local, guardadas como milissegundos (int).
import 'dart:math';

import 'package:intl/intl.dart';

const int kMin = 60000;
const int kDiaMs = 24 * 60 * kMin;

const List<String> kDS = ['dom', 'seg', 'ter', 'qua', 'qui', 'sex', 'sáb'];
const List<String> kDSL = ['Domingo', 'Segunda', 'Terça', 'Quarta', 'Quinta', 'Sexta', 'Sábado'];
const List<String> kMeses = [
  'janeiro', 'fevereiro', 'março', 'abril', 'maio', 'junho',
  'julho', 'agosto', 'setembro', 'outubro', 'novembro', 'dezembro'
];

/// Dia da semana no padrão JS (0 = domingo).
int dow(int ms) => DateTime.fromMillisecondsSinceEpoch(ms).weekday % 7;

DateTime dt(int ms) => DateTime.fromMillisecondsSinceEpoch(ms);
int agoraMs() => DateTime.now().millisecondsSinceEpoch;

String pad(int n) => n.toString().padLeft(2, '0');

/// Início do dia (00:00) de [ms].
int sod(int ms) {
  final d = dt(ms);
  return DateTime(d.year, d.month, d.day).millisecondsSinceEpoch;
}

int addDays(int ms, int n) {
  final d = dt(ms);
  return DateTime(d.year, d.month, d.day + n, d.hour, d.minute, d.second, d.millisecond).millisecondsSinceEpoch;
}

/// [dia] (qualquer hora) às [min] minutos depois da meia-noite.
int atMin(int dia, num min) {
  final d = dt(dia);
  return DateTime(d.year, d.month, d.day).millisecondsSinceEpoch + (min * kMin).round();
}

String ymd(int ms) {
  final d = dt(ms);
  return '${d.year}-${pad(d.month)}-${pad(d.day)}';
}

/// "YYYY-MM-DD" -> ms da meia-noite local, ou null.
int? parseYmd(String? s, [int h = 0, int m = 0]) {
  if (s == null) return null;
  final r = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch(s);
  if (r == null) return null;
  return DateTime(int.parse(r[1]!), int.parse(r[2]!), int.parse(r[3]!), h, m).millisecondsSinceEpoch;
}

int hmToMin(String? s) {
  final r = RegExp(r'^(\d{1,2}):(\d{2})').firstMatch(s ?? '');
  return r == null ? 0 : int.parse(r[1]!) * 60 + int.parse(r[2]!);
}

String minToHm(int m) => '${pad(m ~/ 60)}:${pad(m % 60)}';

double minDoDia(int ms) {
  final d = dt(ms);
  return d.hour * 60 + d.minute + d.second / 60;
}

String hm(int ms) {
  final d = dt(ms);
  return '${pad(d.hour)}:${pad(d.minute)}';
}

String dm(int ms) {
  final d = dt(ms);
  return '${pad(d.day)}/${pad(d.month)}';
}

String dmhm(int? ms) => ms == null ? '—' : '${dm(ms)} ${hm(ms)}';
String dmYmd(String? s) {
  final t = parseYmd(s);
  return t == null ? '—' : dm(t);
}

String dataLonga(int ms) {
  final d = dt(ms);
  return '${kDSL[d.weekday % 7]}, ${d.day} de ${kMeses[d.month - 1]} de ${d.year}';
}

final _nf2 = NumberFormat.decimalPatternDigits(locale: 'pt_BR', decimalDigits: 2);
final _nf1 = NumberFormat.decimalPatternDigits(locale: 'pt_BR', decimalDigits: 1);
final _nf0 = NumberFormat.decimalPatternDigits(locale: 'pt_BR', decimalDigits: 0);
final _brl = NumberFormat.currency(locale: 'pt_BR', symbol: r'R$');
final _brl0 = NumberFormat.currency(locale: 'pt_BR', symbol: r'R$', decimalDigits: 0);

/// Número no formato brasileiro, sem zeros finais desnecessários.
String nf(num? n, [int dig = 2]) {
  final v = (n ?? 0).toDouble();
  final f = dig == 0 ? _nf0 : dig == 1 ? _nf1 : _nf2;
  var s = f.format(v);
  if (dig > 0 && s.contains(',')) {
    s = s.replaceAll(RegExp(r',?0+$'), '');
  }
  return s;
}

String brl(num? n) => _brl.format((n ?? 0).toDouble());
String brl0(num? n) => _brl0.format((n ?? 0).toDouble());
String pctTxt(num? n) => n == null || !n.isFinite ? '—' : '${nf(n, 1)}%';

String durTxt(num? min) {
  final m0 = (min ?? 0).round();
  final h = m0 ~/ 60, m = m0 % 60;
  return h > 0 ? '${h}h${m > 0 ? pad(m) : ''}' : '$m min';
}

final _rnd = Random();
String uid(String p) =>
    '${p}_${DateTime.now().millisecondsSinceEpoch.toRadixString(36)}${_rnd.nextInt(1 << 30).toRadixString(36)}';

/// Lê número em formato brasileiro ou internacional ("1.234,5", "1234.5", "R$ 10").
double? parseNum(String? v) {
  var s = (v ?? '').trim().replaceAll(RegExp(r'R\$|\s|%'), '');
  if (s.isEmpty) return null;
  if (s.contains(',')) s = s.replaceAll('.', '').replaceAll(',', '.');
  return double.tryParse(s);
}

double r2(num? n) => ((n ?? 0) * 100).round() / 100;
double r1(num? n) => ((n ?? 0) * 10).round() / 10;

// ---------- leitura tolerante de JSON ----------
double toD(dynamic v, [double def = 0]) {
  if (v is num) return v.toDouble();
  if (v is String) return double.tryParse(v.replaceAll(',', '.')) ?? def;
  return def;
}

double? toDn(dynamic v) {
  if (v == null || v == '') return null;
  if (v is num) return v.toDouble();
  if (v is String) return double.tryParse(v.replaceAll(',', '.'));
  return null;
}

int toI(dynamic v, [int def = 0]) {
  if (v is int) return v;
  if (v is num) return v.round();
  if (v is String) return int.tryParse(v) ?? double.tryParse(v)?.round() ?? def;
  return def;
}

int? toIn(dynamic v) {
  if (v == null || v == '') return null;
  if (v is num) return v.round();
  if (v is String) return int.tryParse(v);
  return null;
}

String toS(dynamic v, [String def = '']) => v == null ? def : v.toString();
String? toSn(dynamic v) => v == null || v == '' ? null : v.toString();
bool toB(dynamic v, [bool def = false]) => v is bool ? v : def;

List<Map<String, dynamic>> toListMap(dynamic v) =>
    v is List ? v.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList() : <Map<String, dynamic>>[];

/// Remove acentos e põe em minúsculas (para busca).
String semAcento(String? s) {
  const de = 'áàâãäéèêëíìîïóòôõöúùûüçñÁÀÂÃÄÉÈÊËÍÌÎÏÓÒÔÕÖÚÙÛÜÇÑ';
  const para = 'aaaaaeeeeiiiiooooouuuucnAAAAAEEEEIIIIOOOOOUUUUCN';
  final b = StringBuffer();
  for (final ch in (s ?? '').split('')) {
    final i = de.indexOf(ch);
    b.write(i >= 0 ? para[i] : ch);
  }
  return b.toString().toLowerCase();
}

String digitos(String? v) => (v ?? '').replaceAll(RegExp(r'\D'), '');

/// Cor "#rrggbb" válida ou cinza.
String corOk(String? c) =>
    RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(c ?? '') ? c! : '#6b7280';
