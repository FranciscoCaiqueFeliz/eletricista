// Conexão com o banco na nuvem (Supabase).
//
// Preencha com os dados do seu projeto (Supabase > Project Settings > API) OU passe na hora de rodar:
//   flutter run --dart-define=SUPABASE_URL=https://xxxx.supabase.co --dart-define=SUPABASE_ANON_KEY=eyJ...
//
// A "anon key" é pública (vai dentro do app); quem protege os dados são as regras do banco
// em supabase/schema.sql. NUNCA coloque aqui a "service_role key".
//
// Se ficar em branco, o app abre em MODO DEMONSTRAÇÃO: os dados ficam só no aparelho.
class AppConfig {
  static const supabaseUrl = String.fromEnvironment('SUPABASE_URL', defaultValue: '');
  static const supabaseAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY', defaultValue: '');

  /// Versão de demonstração com 1 mês de dados de exemplo (flutter build web --dart-define=DEMO=historico).
  static const demoHistorico = String.fromEnvironment('DEMO') == 'historico';

  static bool get temNuvem => supabaseUrl.isNotEmpty && supabaseAnonKey.isNotEmpty;
}
