// Acesso aos dados. Duas implementações:
//  * SupabaseRepo: banco na nuvem (Postgres + login + tempo real). Cada coleção é uma tabela
//    com as colunas (id text, data jsonb, updated_at). As regras de acesso ficam no banco (RLS).
//  * LocalRepo: modo demonstração, guarda só neste aparelho (sem login de verdade).
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show compute;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/logo_proc.dart';

/// Coleções (= tabelas no Supabase).
class Col {
  static const config = 'config';
  static const operadores = 'operadores';
  static const maquinas = 'maquinas';
  static const etapas = 'etapas';
  static const pedidos = 'pedidos';
  static const ops = 'ops';
  static const itensEstoque = 'itens_estoque';
  static const movimentos = 'movimentos';
  static const marcos = 'marcos';
  static const tiras = 'tiras'; // montagem do filme
  // só sócios
  static const clientes = 'clientes';
  static const datasComerciais = 'datas_comerciais';
  static const finDespesas = 'fin_despesas';
  static const finVendas = 'fin_vendas';
  static const finCustos = 'fin_custos';
  static const finConfig = 'fin_config';
  static const produtos = 'produtos';
  static const mockups = 'mockups';

  static const todas = [config, operadores, maquinas, etapas, pedidos, ops, itensEstoque, movimentos, marcos, tiras];
  static const restritas = [produtos, clientes, datasComerciais, finDespesas, finVendas, finCustos, finConfig, mockups];
}

enum Papel { socio, operador }

class Usuario {
  final String id, nome, email;
  final Papel papel;
  const Usuario(this.id, this.nome, this.email, this.papel);
  bool get socio => papel == Papel.socio;
}

/// Como um arquivo ficou guardado. Só a demonstração na web foge de [inteiro], quando passa da cota do navegador:
/// [reduzido] = ao recarregar volta uma cópia menor; [soAgora] = some ao recarregar.
enum Guarda { inteiro, reduzido, soAgora }

class SemEspaco implements Exception {
  @override
  String toString() => 'O espaço deste navegador para a demonstração acabou. Exclua orçamentos antigos ou use um logo menor.';
}

/// O id já existe: outro aparelho gravou antes.
class JaExiste implements Exception {
  @override
  String toString() => 'Outro aparelho gravou primeiro.';
}

abstract class Repo {
  /// Usuário logado (null = tela de login).
  Usuario? get usuario;
  Stream<Usuario?> get usuarioMudou;
  bool get nuvem;

  Future<void> entrar({required String email, required String senha, Papel? papelDemo});
  Future<void> sair();

  /// Lista viva da coleção: mapa id -> documento.
  Stream<Map<String, Map<String, dynamic>>> ouvir(String col);
  Future<void> salvar(String col, String id, Map<String, dynamic> doc);

  /// Só grava se o [id] ainda não existe; senão lança [JaExiste]. Quem decide é o banco.
  Future<void> criar(String col, String id, Map<String, dynamic> doc);
  Future<void> apagar(String col, String id);

  /// Arquivos dos mockups (logo original, PNG tratado e prévia). Devolve o próprio [path].
  Future<String> subirArquivo(String path, Uint8List bytes, {String contentType = 'image/png'});

  /// null = arquivo não existe.
  Future<Uint8List?> baixarArquivo(String path);
  Future<void> apagarArquivos(List<String> paths);

  /// Vale para o que foi enviado desde que o app abriu.
  Guarda guardado(String path);
}

// ---------------------------------------------------------------- Supabase
class SupabaseRepo implements Repo {
  final SupabaseClient sb;
  Usuario? _usuario;
  final _ctrl = StreamController<Usuario?>.broadcast();

  SupabaseRepo(this.sb) {
    sb.auth.onAuthStateChange.listen((ev) async {
      final u = ev.session?.user;
      if (u == null) {
        _usuario = null;
        _ctrl.add(null);
        return;
      }
      if (_usuario?.id == u.id) return;
      _usuario = await _carregarPerfil(u);
      _ctrl.add(_usuario);
    });
  }

  Future<Usuario?> _carregarPerfil(User u) async {
    try {
      final r = await sb.from('perfis').select('nome, papel').eq('id', u.id).maybeSingle();
      if (r == null) {
        // Sem perfil cadastrado: entra como operador (o menor acesso).
        return Usuario(u.id, u.email ?? 'Usuário', u.email ?? '', Papel.operador);
      }
      return Usuario(u.id, (r['nome'] as String?) ?? u.email ?? '', u.email ?? '', r['papel'] == 'socio' ? Papel.socio : Papel.operador);
    } catch (_) {
      return Usuario(u.id, u.email ?? 'Usuário', u.email ?? '', Papel.operador);
    }
  }

  @override
  bool get nuvem => true;
  @override
  Usuario? get usuario => _usuario;
  @override
  Stream<Usuario?> get usuarioMudou => _ctrl.stream;

  Future<void> iniciar() async {
    final u = sb.auth.currentUser;
    if (u != null) {
      _usuario = await _carregarPerfil(u);
      _ctrl.add(_usuario);
    }
  }

  @override
  Future<void> entrar({required String email, required String senha, Papel? papelDemo}) async {
    final r = await sb.auth.signInWithPassword(email: email.trim(), password: senha);
    if (r.user != null) {
      _usuario = await _carregarPerfil(r.user!);
      _ctrl.add(_usuario);
    }
  }

  @override
  Future<void> sair() async {
    await sb.auth.signOut();
    _usuario = null;
    _ctrl.add(null);
  }

  @override
  Stream<Map<String, Map<String, dynamic>>> ouvir(String col) => sb
      .from(col)
      .stream(primaryKey: ['id'])
      .map((rows) => {for (final r in rows) r['id'] as String: Map<String, dynamic>.from((r['data'] as Map?) ?? const {})..['id'] = r['id']});

  @override
  Future<void> salvar(String col, String id, Map<String, dynamic> doc) =>
      sb.from(col).upsert({'id': id, 'data': doc, 'updated_at': DateTime.now().toUtc().toIso8601String()});

  @override
  Future<void> criar(String col, String id, Map<String, dynamic> doc) async {
    try {
      await sb.from(col).insert({'id': id, 'data': doc, 'updated_at': DateTime.now().toUtc().toIso8601String()});
    } on PostgrestException catch (e) {
      if (e.code == '23505') throw JaExiste(); // chave repetida
      rethrow;
    }
  }

  @override
  Future<void> apagar(String col, String id) => sb.from(col).delete().eq('id', id);

  static const _bucket = 'mockups'; // privado: ver supabase/schema.sql

  @override
  Future<String> subirArquivo(String path, Uint8List bytes, {String contentType = 'image/png'}) async {
    await sb.storage.from(_bucket).uploadBinary(path, bytes, fileOptions: FileOptions(contentType: contentType, upsert: true));
    return path;
  }

  @override
  Future<Uint8List?> baixarArquivo(String path) async {
    try {
      return await sb.storage.from(_bucket).download(path);
    } on StorageException catch (e) {
      // o Storage responde 400 com "not_found" no corpo, conforme a versão
      if (e.statusCode == '404' || e.error == 'not_found' || e.message.toLowerCase().contains('not found')) return null;
      rethrow;
    }
  }

  @override
  Future<void> apagarArquivos(List<String> paths) async {
    if (paths.isNotEmpty) await sb.storage.from(_bucket).remove(paths);
  }

  @override
  Guarda guardado(String path) => Guarda.inteiro; // se o envio falha, dá erro
}

// ---------------------------------------------------------------- local (demonstração)
class LocalRepo implements Repo {
  final String _pref;
  final SharedPreferences prefs;
  final Map<String, Map<String, Map<String, dynamic>>> _dados = {};
  final Map<String, StreamController<Map<String, Map<String, dynamic>>>> _ctrls = {};
  final _userCtrl = StreamController<Usuario?>.broadcast();
  Usuario? _usuario;

  LocalRepo(this.prefs, {String prefixo = 'pcp-dtf:'}) : _pref = prefixo {
    final p = prefs.getString('${_pref}papel');
    if (p != null) _usuario = _demo(p == 'socio' ? Papel.socio : Papel.operador);
  }

  Usuario _demo(Papel p) => Usuario('demo-${p.name}', p == Papel.socio ? 'Sócio (demonstração)' : 'Operador (demonstração)', '', p);

  Map<String, Map<String, dynamic>> _col(String col) => _dados.putIfAbsent(col, () {
        final t = prefs.getString(_pref + col);
        if (t == null) return {};
        try {
          final m = jsonDecode(t) as Map<String, dynamic>;
          return m.map((k, v) => MapEntry(k, Map<String, dynamic>.from(v as Map)));
        } catch (_) {
          return {};
        }
      });

  /// Grava a coleção; se não couber, desfaz a mudança e avisa, em vez de fingir que salvou.
  Future<void> _gravar(String col, String id, Map<String, dynamic>? doc) async {
    final c = _col(col), antes = c[id];
    doc == null ? c.remove(id) : c[id] = doc;
    var ok = false;
    try {
      ok = await prefs.setString(_pref + col, jsonEncode(c));
    } catch (_) {}
    if (!ok) {
      if (identical(c[id], doc)) antes == null ? c.remove(id) : c[id] = antes;
      throw SemEspaco();
    }
    _ctrls[col]?.add(Map.of(c));
  }

  @override
  bool get nuvem => false;
  @override
  Usuario? get usuario => _usuario;
  @override
  Stream<Usuario?> get usuarioMudou => _userCtrl.stream;

  @override
  Future<void> entrar({required String email, required String senha, Papel? papelDemo}) async {
    _usuario = _demo(papelDemo ?? Papel.socio);
    await prefs.setString('${_pref}papel', _usuario!.papel.name);
    _userCtrl.add(_usuario);
  }

  @override
  Future<void> sair() async {
    _usuario = null;
    await prefs.remove('${_pref}papel');
    _userCtrl.add(null);
  }

  @override
  Stream<Map<String, Map<String, dynamic>>> ouvir(String col) {
    final c = _ctrls.putIfAbsent(col, () => StreamController<Map<String, Map<String, dynamic>>>.broadcast());
    scheduleMicrotask(() => c.add(Map.of(_col(col))));
    return c.stream;
  }

  @override
  Future<void> salvar(String col, String id, Map<String, dynamic> doc) => _gravar(col, id, jsonDecode(jsonEncode(doc)) as Map<String, dynamic>);

  @override
  Future<void> criar(String col, String id, Map<String, dynamic> doc) => _col(col).containsKey(id) ? Future.error(JaExiste()) : salvar(col, id, doc);

  @override
  Future<void> apagar(String col, String id) => _gravar(col, id, null);

  final Map<String, Uint8List> _arquivos = {};
  final Map<String, Guarda> _guarda = {}; // só os que não couberam inteiros
  String _chaveArq(String path) => '${_pref}arquivo:$path';

  @override
  Future<String> subirArquivo(String path, Uint8List bytes, {String contentType = 'image/png'}) async {
    _arquivos[path] = Uint8List.fromList(bytes);
    _guarda.remove(path);
    if (await _caber(path, bytes)) return path;
    // passou da cota do navegador: tenta uma cópia menor; se nem ela couber, o arquivo vale até recarregar
    await _esquecer(path);
    _guarda[path] = Guarda.soAgora;
    for (final px in const [1200, 600]) {
      final menor = await compute(reduzirArquivo, (bytes: bytes, maxPx: px, png: contentType == 'image/png'));
      if (menor == null || menor.length >= bytes.length || !await _caber(path, menor)) continue;
      _guarda[path] = Guarda.reduzido;
      return path;
    }
    await _esquecer(path);
    return path;
  }

  Future<bool> _caber(String path, Uint8List b) async {
    try {
      return await prefs.setString(_chaveArq(path), base64Encode(b));
    } catch (_) {
      return false;
    }
  }

  @override
  Guarda guardado(String path) => _guarda[path] ?? Guarda.inteiro;

  /// Tira a versão antiga guardada, para não voltar no lugar da nova.
  Future<void> _esquecer(String path) async {
    try {
      await prefs.remove(_chaveArq(path));
    } catch (_) {}
  }

  @override
  Future<Uint8List?> baixarArquivo(String path) async {
    final m = _arquivos[path];
    if (m != null) return m;
    try {
      final t = prefs.getString(_chaveArq(path));
      return t == null ? null : _arquivos[path] = base64Decode(t);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> apagarArquivos(List<String> paths) async {
    for (final p in paths) {
      _arquivos.remove(p);
      _guarda.remove(p);
      await _esquecer(p);
    }
    // com o espaço que abriu, o que não coube talvez caiba inteiro
    if (paths.isEmpty) return;
    for (final p in _guarda.keys.toList()) {
      final b = _arquivos[p];
      if (b != null && await _caber(p, b)) _guarda.remove(p);
    }
  }
}
