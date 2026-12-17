// ============================================================================
//  MARCA DO APP — troque aqui o nome, as cores e o logo.
//  Este é o ÚNICO arquivo que precisa mudar quando a marca for definida.
//  (O ícone do app no celular é trocado à parte: veja o README, seção "Marca".)
// ============================================================================
import 'package:material_ui/material_ui.dart';

class Brand {
  /// Nome que aparece no topo, na tela de login e na aba do navegador.
  static const String nome = 'Estamparia DTF';

  /// Linha curta embaixo do nome no login.
  static const String slogan = 'Planejamento e controle da produção';

  /// Texto curto mostrado no topo antes do nome (ex.: "PCP"). Deixe '' para não mostrar.
  static const String prefixo = 'PCP';

  /// Cor principal (botões, destaques). Ex.: Color(0xFFFF4A1C) = laranja.
  static const Color corPrimaria = Color(0xFFFF4A1C);

  /// Cor de apoio (chips, detalhes).
  static const Color corSecundaria = Color(0xFF1F6FEB);

  /// Logo: coloque o arquivo em assets/brand/ e escreva o caminho aqui
  /// (ex.: 'assets/brand/logo.png'). Deixe null para usar o logo de texto provisório.
  static const String? logoAsset = null;
}

/// Logo da marca: a imagem, se houver, ou um selo com as iniciais.
class BrandLogo extends StatelessWidget {
  final double size;
  const BrandLogo({super.key, this.size = 40});

  @override
  Widget build(BuildContext context) {
    if (Brand.logoAsset != null) {
      return Image.asset(Brand.logoAsset!, height: size, fit: BoxFit.contain);
    }
    final ini = Brand.nome.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).take(2).map((w) => w[0].toUpperCase()).join();
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: Brand.corPrimaria, borderRadius: BorderRadius.circular(size * 0.24)),
      alignment: Alignment.center,
      child: Text(ini, style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: size * 0.42)),
    );
  }
}
