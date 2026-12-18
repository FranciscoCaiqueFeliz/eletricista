import 'dart:convert';

import 'package:flutter_localizations/flutter_localizations.dart' show GlobalWidgetsLocalizations;
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'brand.dart';
import 'config.dart';
import 'core/engine.dart' as eng;
import 'data/demo_historico.dart';
import 'data/repo.dart';
import 'state/app_state.dart';
import 'ui/app_shell.dart';
import 'ui/login_page.dart';
import 'ui/theme.dart';

final mensageiro = GlobalKey<ScaffoldMessengerState>();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  Intl.defaultLocale = 'pt_BR';
  await initializeDateFormatting('pt_BR');
  Repo repo;
  if (AppConfig.temNuvem) {
    await Supabase.initialize(url: AppConfig.supabaseUrl, publishableKey: AppConfig.supabaseAnonKey);
    final r = SupabaseRepo(Supabase.instance.client);
    await r.iniciar();
    repo = r;
  } else {
    final prefs = await SharedPreferences.getInstance();
    final prefixo = AppConfig.demoHistorico ? 'pcp-dtf-hist2:' : 'pcp-dtf:';
    await migrarImpressora(prefs, prefixo);
    if (AppConfig.demoHistorico && prefs.getString('${prefixo}maquinas') == null) {
      for (final e in historicoExemplo(DateTime.now().millisecondsSinceEpoch).entries) {
        await prefs.setString(prefixo + e.key, jsonEncode({for (final d in e.value) d.id: (d as dynamic).toJson()}));
      }
    }
    repo = LocalRepo(prefs, prefixo: prefixo);
  }
  runApp(PcpApp(state: AppState(repo)));
}

class PcpApp extends StatelessWidget {
  final AppState state;
  const PcpApp({super.key, required this.state});

  @override
  Widget build(BuildContext context) {
    state.onToast = (msg) => mensageiro.currentState
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating, duration: const Duration(seconds: 5)));
    return AppScope(
      state: state,
      child: MaterialApp(
        title: Brand.nome,
        debugShowCheckedModeBanner: false,
        scaffoldMessengerKey: mensageiro,
        theme: temaApp(Brightness.light),
        darkTheme: temaApp(Brightness.dark),
        locale: const Locale('pt', 'BR'),
        supportedLocales: const [Locale('pt', 'BR')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
        ],
        home: ListenableBuilder(
          listenable: state,
          builder: (c, _) => state.logado ? const AppShell() : const LoginPage(),
        ),
      ),
    );
  }
}

/// Dá acesso ao [AppState] em qualquer tela: `AppScope.of(context)`.
class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState state, required super.child}) : super(notifier: state);
  static AppState of(BuildContext c) => c.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;
  static AppState ler(BuildContext c) => c.getInheritedWidgetOfExactType<AppScope>()!.notifier!;
}

/// Dados salvos antes da troca de impressora: a impressora padrão antiga vira a SureColor T3170
/// (bobina 60 cm) e o filme passa a ter 60 cm. Só mexe no que ainda estava no padrão antigo.
Future<void> migrarImpressora(SharedPreferences prefs, String prefixo) async {
  final marca = '${prefixo}migracao_t3170';
  if (prefs.getBool(marca) ?? false) return; // roda uma vez só
  Future<void> ajustar(String col, void Function(Map<String, dynamic> doc) f) async {
    final txt = prefs.getString(prefixo + col);
    if (txt == null) return;
    final docs = Map<String, dynamic>.from(jsonDecode(txt) as Map);
    final antes = jsonEncode(docs);
    for (final d in docs.values) {
      if (d is Map<String, dynamic>) f(d);
    }
    final depois = jsonEncode(docs);
    if (depois != antes) await prefs.setString(prefixo + col, depois);
  }

  final nova = eng.estadoInicial().maquinas.firstWhere((m) => m.tipo == 'impressora');
  await ajustar(Col.maquinas, (m) {
    if (m['id'] == 'imp1' && m['tipo'] == 'impressora' && !'${m['nome']}'.contains('T3170')) {
      m['nome'] = nova.nome;
      m['tempos'] = nova.tempos.toJson();
    }
  });
  await ajustar(Col.config, (c) {
    final f = c['filme'];
    if (f is Map && (f['larguraUtilCm'] == 28 || f['larguraUtilCm'] == 28.0)) {
      f['larguraUtilCm'] = 58.0;
      f['perdaPct'] = 10.0;
    }
  });
  await ajustar(Col.itensEstoque, (i) {
    for (final k in ['nome', 'obs']) {
      if (i[k] is String) i[k] = (i[k] as String).replaceAll('30 cm', '60 cm');
    }
  });
  await prefs.setBool(marca, true);
}

