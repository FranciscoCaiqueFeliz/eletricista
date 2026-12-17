// CPF, CNPJ (inclusive o alfanumérico, emitido desde jul/2026), telefone e CEP: validação e máscara.
import 'util.dart';

String cnpjLimpo(String? v) {
  final s = (v ?? '').toUpperCase().replaceAll(RegExp(r'[^0-9A-Z]'), '');
  return s.length > 14 ? s.substring(0, 14) : s;
}

bool validarCPF(String? v) {
  final d = digitos(v);
  if (d.length != 11 || RegExp(r'^(\d)\1{10}$').hasMatch(d)) return false;
  for (var t = 9; t < 11; t++) {
    var s = 0;
    for (var i = 0; i < t; i++) {
      s += int.parse(d[i]) * (t + 1 - i);
    }
    if ((s * 10) % 11 % 10 != int.parse(d[t])) return false;
  }
  return true;
}

int _valCar(String c) => c.codeUnitAt(0) - 48; // '0'..'9' -> 0..9, 'A' -> 17...

int _dvCNPJ(String base, int n) {
  var s = 0, p = n - 7;
  for (var i = 0; i < n; i++) {
    s += _valCar(base[i]) * p--;
    if (p < 2) p = 9;
  }
  final r = s % 11;
  return r < 2 ? 0 : 11 - r;
}

bool validarCNPJ(String? v) {
  final d = cnpjLimpo(v);
  if (!RegExp(r'^[0-9A-Z]{12}\d{2}$').hasMatch(d) || RegExp(r'^(\d)\1{13}$').hasMatch(d)) return false;
  return _dvCNPJ(d, 12) == int.parse(d[12]) && _dvCNPJ(d, 13) == int.parse(d[13]);
}

String gerarCNPJ(String base12) {
  var d = digitos(base12).substring(0, 12);
  d += '${_dvCNPJ(d, 12)}';
  d += '${_dvCNPJ(d, 13)}';
  return d;
}

String gerarCPF(String base9) {
  var d = digitos(base9).substring(0, 9);
  for (var t = 9; t < 11; t++) {
    var s = 0;
    for (var i = 0; i < t; i++) {
      s += int.parse(d[i]) * (t + 1 - i);
    }
    d += '${(s * 10) % 11 % 10}';
  }
  return d;
}

String _mascarar(String raw, String padrao) {
  final out = StringBuffer();
  var i = 0;
  for (final ch in padrao.split('')) {
    if (i >= raw.length) break;
    if (ch == '0') {
      out.write(raw[i++]);
    } else {
      out.write(ch);
    }
  }
  return out.toString();
}

/// Só os caracteres que contam, no tamanho máximo do campo.
String limparCampo(String tipo, String? v) {
  if (tipo == 'cnpj') {
    final c = cnpjLimpo(v);
    return c.length <= 12 ? c : c.substring(0, 12) + digitos(c.substring(12));
  }
  final mx = tipo == 'cpf' ? 11 : tipo == 'cep' ? 8 : 11;
  final d = digitos(v);
  return d.length > mx ? d.substring(0, mx) : d;
}

String formatarCampo(String tipo, String? v) {
  final r = limparCampo(tipo, v);
  switch (tipo) {
    case 'tel':
      return r.length > 10 ? _mascarar(r, '(00) 00000-0000') : _mascarar(r, '(00) 0000-0000');
    case 'cpf':
      return _mascarar(r, '000.000.000-00');
    case 'cnpj':
      return _mascarar(r, '00.000.000/0000-00');
    case 'cep':
      return _mascarar(r, '00000-000');
  }
  return r;
}

String formatarDoc(String? v) {
  final c = cnpjLimpo(v);
  if (RegExp(r'^\d{11}$').hasMatch(c)) return formatarCampo('cpf', c);
  if (c.length == 14) return formatarCampo('cnpj', c);
  return v ?? '';
}

String formatarTel(String? v) => digitos(v).isEmpty ? '' : formatarCampo('tel', v);

/// Número para link do WhatsApp (com 55), usando o WhatsApp ou um celular.
String numWhats(String? whatsapp, String? telefone) {
  var d = digitos(whatsapp);
  if (d.isEmpty && digitos(telefone).length == 11) d = digitos(telefone);
  if (d.isEmpty) return '';
  if (d.length == 10 || d.length == 11) d = '55$d';
  return d.length >= 12 ? d : '';
}

bool emailOk(String? v) => RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]{2,}$').hasMatch(v ?? '');

const kUFs = [
  'AC', 'AL', 'AP', 'AM', 'BA', 'CE', 'DF', 'ES', 'GO', 'MA', 'MT', 'MS', 'MG', 'PA',
  'PB', 'PR', 'PE', 'PI', 'RJ', 'RN', 'RS', 'RO', 'RR', 'SC', 'SP', 'SE', 'TO'
];
