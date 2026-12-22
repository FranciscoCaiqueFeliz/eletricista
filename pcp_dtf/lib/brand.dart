// ============================================================================
//  MARCA DO APP — troque aqui o nome e o logo.
//  As CORES e as FONTES ficam todas em lib/ui/theme.dart (classe Tema).
//  (O ícone do app no celular é trocado à parte: veja o README, seção "Marca".)
// ============================================================================
import 'package:material_ui/material_ui.dart';

import 'ui/theme.dart';

class Brand {
  /// PROVISÓRIO até a marca sair. Aparece no topo, na tela de login, na aba do navegador
  /// e na imagem do mockup que vai para o cliente.
  static const String nome = 'Estamparia DTF';

  /// Linha curta embaixo do nome no login.
  static const String slogan = 'Planejamento e controle da produção';

  /// Texto curto mostrado no topo antes do nome (ex.: "PCP"). Deixe '' para não mostrar.
  static const String prefixo = 'PCP';

  /// Frase no rodapé da imagem do mockup que vai para o cliente.
  static const String avisoMockup = 'Prévia ilustrativa: a cor pode variar';

  /// Logo: coloque o arquivo em assets/brand/ e escreva o caminho aqui
  /// (ex.: 'assets/brand/logo.png'). Deixe null para usar o logo de texto provisório.
  static const String? logoAsset = null;
}

/// Logo da marca: a imagem, se houver, ou um selo provisório com as iniciais
/// e as três cores da tinta.
class BrandLogo extends StatelessWidget {
  final double size;
  const BrandLogo({super.key, this.size = 40});

  @override
  Widget build(BuildContext context) {
    if (Brand.logoAsset != null) {
      return Image.asset(Brand.logoAsset!, height: size, fit: BoxFit.contain);
    }
    final ini = Brand.nome.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).take(2).map((w) => w[0].toUpperCase()).join();
    final faixa = size * .09;
    return SizedBox(
      width: size,
      height: size,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(size * .14),
        child: Container(
          color: Tema.destaque,
          child: Stack(children: [
            Center(child: Padding(padding: EdgeInsets.only(bottom: faixa), child: Text(ini, style: Tema.titulo(size * .46, cor: Tema.textoSobreDestaque)))),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: faixa,
              child: const Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Expanded(child: ColoredBox(color: Tema.ciano)),
                Expanded(child: ColoredBox(color: Tema.magenta)),
                Expanded(child: ColoredBox(color: Tema.fundo)),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}
