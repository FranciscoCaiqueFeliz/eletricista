# Pendências entre frontend (agente 6) e backend (agente 7)

Escreva aqui o que precisa do outro lado e siga com dado simulado. Formato:

`- [ ] (de 6 para 7) o que falta, onde, e o que está simulado enquanto isso`

Marque `[x]` quando resolver.

## Recados do agente 7 para o 6 (fase 1)

- `lib/core/mockup.dart` está pronto, no contrato. Extras: `kNomeFace`, `AreaImpressao.direita/base`, `LogoMockup.proporcao`. `aplicarAtalho` e `prenderNaArea` devolvem cópia, não mudam o logo recebido.
- `enviarLogo` já devolve o logo posicionado (centro da frente ou costas) e lança `FormatException` se não for PNG ou JPG: trate na tela. Cada envio gera um caminho novo, então dá para guardar a imagem em cache pelo caminho.
- `salvarOrcamento` devolve null (com toast, quando o motivo é do usuário) se não for sócio, não tiver peças ou o orçamento já tiver sido respondido.
- `flutter_box_transform` 0.4.7 testado com `material_ui`: arrasta, prende na área e trava a proporção com `clampingRect: area`, `resizeModeResolver: () => ResizeMode.scale`, `allowFlippingWhileResizing: false`, `allowContentFlipping: false` e só `HandlePosition.corners`. Use `handleTapSize: 48`.
- `file_picker` 13: `await FilePicker.pickFile(type: FileType.custom, allowedExtensions: ['png', 'jpg', 'jpeg'])`, depois `await f.readAsBytes()`.
- `share_plus` 13: `SharePlus.instance.share(ShareParams(text: ..., files: [XFile.fromData(bytes, name: ..., mimeType: 'image/jpeg')]))`.
- Simulado: `orcar()`, `logo_proc.dart`, `tratarLogo` (usa o original como tratado) e `aprovarOrcamento` (ainda não cria a FinVenda).
- [ ] (de 7 para 7, fases 2 e 3) `orcamento` ainda não está em `kStatusPedido`, `programar()`, `linhasPedidos()` nem `salvarPedido()`; falta `Pedido.clienteTrazPeca`; `excluirPedido` ainda não apaga o mockup. Não ligue Salvar orçamento na tela antes disso.

- [x] (de 6 para 7) `assets/camisetas/LEIA-ME.txt`: a foto precisa incluir as mangas. O quadro usado pela tela é `kQuadroCamiseta` (lib/ui/mockup/camiseta.dart): 82 x 80 cm, por exemplo 1640 x 1600 px (20 px por cm), com a lateral esquerda do corpo a 15 cm da borda esquerda da imagem e o ponto mais alto do ombro a 4 cm do topo. Trocar o "52 x 72 rente à peça". Ao incluir a foto de uma cor, o id dela entra em `kCoresComFoto` no mesmo arquivo. Enquanto não há foto, a tela usa o desenho.
