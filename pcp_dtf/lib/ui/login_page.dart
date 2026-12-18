import 'package:material_ui/material_ui.dart';

import '../brand.dart';
import '../data/repo.dart';
import '../main.dart';
import 'theme.dart';

/// Tela de entrada. Com banco na nuvem: e-mail e senha (cada pessoa tem o seu login, e o papel
/// — sócio ou operador — vem do cadastro no banco). Sem banco: escolhe o papel para testar.
class LoginPage extends StatefulWidget {
  const LoginPage({super.key});
  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final email = TextEditingController(), senha = TextEditingController();
  bool carregando = false, verSenha = false;
  String? erro;

  Future<void> _entrar([Papel? papel]) async {
    final s = AppScope.ler(context);
    setState(() {
      carregando = true;
      erro = null;
    });
    try {
      await s.repo.entrar(email: email.text, senha: senha.text, papelDemo: papel);
    } catch (e) {
      final t = e.toString();
      setState(() => erro = t.contains('Invalid login') ? 'E-mail ou senha errados.' : 'Não foi possível entrar: $t');
    } finally {
      if (mounted) setState(() => carregando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final nuvem = AppScope.of(context).repo.nuvem;
    final t = Theme.of(context).textTheme;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: AutofillGroup(
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  const Align(alignment: Alignment.centerLeft, child: BrandLogo(size: 64)),
                  const SizedBox(height: 22),
                  if (Brand.prefixo.isNotEmpty) Text(Brand.prefixo, style: Tema.titulo(30, cor: Tema.destaque)),
                  Text(Brand.nome.toUpperCase(), style: Tema.titulo(58).copyWith(height: .98)),
                  const SizedBox(height: 12),
                  const SizedBox(
                    height: 6,
                    child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Expanded(child: ColoredBox(color: Tema.ciano)),
                      Expanded(child: ColoredBox(color: Tema.magenta)),
                      Expanded(child: ColoredBox(color: Tema.amarelo)),
                    ]),
                  ),
                  const SizedBox(height: 12),
                  Text(Brand.slogan.toUpperCase(), style: Tema.rotulo(17)),
                  const SizedBox(height: 32),
                  if (nuvem) ...[
                    TextField(
                      controller: email,
                      keyboardType: TextInputType.emailAddress,
                      autofillHints: const [AutofillHints.email],
                      decoration: const InputDecoration(labelText: 'E-mail'),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: senha,
                      obscureText: !verSenha,
                      autofillHints: const [AutofillHints.password],
                      onSubmitted: (_) => _entrar(),
                      decoration: InputDecoration(
                        labelText: 'Senha',
                        suffixIcon: IconButton(
                            onPressed: () => setState(() => verSenha = !verSenha),
                            tooltip: verSenha ? 'Esconder senha' : 'Mostrar senha',
                            icon: Icon(verSenha ? Icons.visibility_off : Icons.visibility)),
                      ),
                    ),
                    const SizedBox(height: 16),
                    SizedBox(
                        height: 56,
                        child: FilledButton(
                            onPressed: carregando ? null : () => _entrar(),
                            child: Text(carregando ? 'ENTRANDO…' : 'ENTRAR', style: Tema.titulo(22, cor: Tema.textoSobreDestaque)))),
                    const SizedBox(height: 12),
                    Text('O acesso é criado pelos sócios. Esqueceu a senha? Peça para um sócio redefinir.',
                        textAlign: TextAlign.center, style: t.bodySmall),
                  ] else ...[
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                          color: Tema.superficie, borderRadius: BorderRadius.circular(Tema.raio), border: const Border(left: BorderSide(color: Tema.amarelo, width: 4))),
                      child: const Text('Modo demonstração: o banco na nuvem ainda não foi configurado, então os dados ficam só neste aparelho. '
                          'Escolha como quer entrar para testar.'),
                    ),
                    const SizedBox(height: 16),
                    SizedBox(
                      height: 60,
                      child: FilledButton.icon(
                          onPressed: carregando ? null : () => _entrar(Papel.socio),
                          icon: const Icon(Icons.business_center),
                          label: Text('ENTRAR COMO SÓCIO', style: Tema.titulo(22, cor: Tema.textoSobreDestaque))),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      height: 60,
                      child: OutlinedButton.icon(
                          onPressed: carregando ? null : () => _entrar(Papel.operador),
                          icon: const Icon(Icons.handyman),
                          label: Text('ENTRAR COMO OPERADOR', style: Tema.titulo(22))),
                    ),
                  ],
                  if (erro != null) ...[const SizedBox(height: 12), Text(erro!, style: const TextStyle(color: Cores.bad))],
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
