// Acesso aos dados. Duas implementações:
//  * SupabaseRepo: banco na nuvem (Postgres + login + tempo real). Cada coleção é uma tabela
//    com as colunas (id text, data jsonb, updated_at). As regras de acesso ficam no banco (RLS).
//  * LocalRepo: modo demonstração, guarda só neste aparelho (sem login de verdade).
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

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
  // só sócios
  static const clientes = 'clientes';
  static const datasComerciais = 'datas_comerciais';
  static const finDespesas = 'fin_despesas';
  static const finVendas = 'fin_vendas';
  static const finCustos = 'fin_custos';
  static const finConfig = 'fin_config';
  static const produtos = 'produtos';
  static const mockups = 'mockups';

  static const todas = [config, operadores, maquinas, etapas, pedidos, ops, itensEstoque, movimentos, marcos];
  static const restritas = [produtos, clientes, datasComerciais, finDespesas, finVendas, finCustos, finConfig, mockups];
}

enum Papel { socio, operador }

class Usuario {
  final String id, nome, email;
  final Papel papel;
  const Usuario(this.id, this.nome, this.email, this.papel);
  bool get socio => papel == Papel.socio;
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
  Future<void> apagar(String col, String id);

  /// Arquivos dos mockups (logo original, PNG tratado e prévia). Devolve o próprio [path].
  Future<String> subirArquivo(String path, Uint8List bytes, {String contentType = 'image/png'});

  /// null = arquivo não existe.
  Future<Uint8List?> baixarArquivo(String path);
  Future<void> apagarArquivos(List<String> paths);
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

  void _emitir(String col) {
    prefs.setString(_pref + col, jsonEncode(_col(col)));
    _ctrls[col]?.add(Map.of(_col(col)));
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
  Future<void> salvar(String col, String id, Map<String, dynamic> doc) async {
    _col(col)[id] = jsonDecode(jsonEncode(doc)) as Map<String, dynamic>;
    _emitir(col);
  }

  @override
  Future<void> apagar(String col, String id) async {
    _col(col).remove(id);
    _emitir(col);
  }

  final Map<String, Uint8List> _arquivos = {};
  String _chaveArq(String path) => '${_pref}arquivo:$path';

  @override
  Future<String> subirArquivo(String path, Uint8List bytes, {String contentType = 'image/png'}) async {
    _arquivos[path] = Uint8List.fromList(bytes);
    try {
      if (!await prefs.setString(_chaveArq(path), base64Encode(bytes))) await _esquecer(path);
    } catch (_) {
      await _esquecer(path); // passou da cota do navegador: vale até fechar o app
    }
    return path;
  }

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
      await _esquecer(p);
    }
  }
}
