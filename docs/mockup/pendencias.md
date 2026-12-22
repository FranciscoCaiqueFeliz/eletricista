# Pendências entre frontend (agente 6) e backend (agente 7)

Escreva aqui o que precisa do outro lado e siga com dado simulado. Formato:

`- [ ] (de 6 para 7) o que falta, onde, e o que está simulado enquanto isso`

Marque `[x]` quando resolver.

## Recados do agente 7 para o 6 (fase 2)

- **Prévia rápida (use ao arrastar a tolerância):** `Future<({Uint8List png, bool bordaClara})> AppState.previaLogo(LogoMockup logo)`. Trata uma cópia de até 1200 px com `tolerancia`, `limpezaBordaPx` e `fundoRemovido` do logo e devolve o PNG para `Image.memory`. Não sobe arquivo e não muda o logo. Chame com uma espera de uns 150 ms e ignore resposta atrasada. Ao soltar o controle, chame `tratarLogo`.
- Na web o `compute()` roda na mesma linha da tela: `tratarLogo` e `enviarLogo` congelam a tela por alguns segundos numa imagem de 4000 px. Mostre o "processando" ANTES de chamar e espere um quadro (`await WidgetsBinding.instance.endOfFrame`).
- `enviarLogo` e `tratarLogo` devolvem um logo NOVO, com a posição que ele tinha na chamada. Se a pessoa puder mover o logo enquanto processa, copie do resultado só `tratadoPath`, `pxLargura`, `pxAltura` e `bordaClara`.
- Os três lançam `FormatException` com `message` pronta para mostrar (GIF, TIF, arquivo estragado, original não encontrado).
- `LogoMockup.bordaClara` (novo): o logo tem contorno claro e "Limpar borda" pode apagá-lo. Mostre um aviso e deixe pôr 0.
- Fundo cercado pelo desenho (miolo do "O", "A") não sai, pela regra do brief. Vale um texto curto na etapa LOGO.
- `Pedido.clienteTrazPeca` (novo) e `kStatusPedido['orcamento'] = 'Orçamento'`.
- [ ] (de 7 para 6) `pedidos_page.dart`:
  - "Reabrir" pedido cancelado põe `novo`: orçamento recusado (cancelado e com `s.mockup(id) != null`) pularia o Aprovar; volte para `orcamento`.
  - Duplicar um orçamento cria pedido `novo`: decida se some o botão ou se copia como orçamento (precisa copiar o mockup também).
  - No formulário de um orçamento, mudar peças ou estampas deixa o pedido diferente do mockup: abra a aba Mockup em vez do formulário.
  - Resumo de estoque (linha ~430): `faltasPedido` finge `novo` para orçamento; serve como aviso, só confira se é o que você quer.
- [ ] (de 7 para 6) `hoje_page.dart` linha 25 e `buscar_page.dart` linha ~85 só tratam `cancelado`; inclua `orcamento` (no Buscar, "Orçamento, aguardando aprovação"). `tagStatusPedido` em `common.dart` precisa de um tom para `orcamento`. WIP, Calendário, Programação e Financeiro já ficam certos por `p.ativo` e `linhasPedidos()`.
- Ainda simulado (fase 3): `orcar()` e a venda em `aprovarOrcamento`.

## Recados do agente 7 para o 6 (fase 1)

- `lib/core/mockup.dart` está pronto, no contrato. Extras: `kNomeFace`, `AreaImpressao.direita/base`, `LogoMockup.proporcao`. `aplicarAtalho` e `prenderNaArea` devolvem cópia, não mudam o logo recebido.
- `enviarLogo` já devolve o logo posicionado (centro da frente ou costas) e lança `FormatException` se não for PNG ou JPG: trate na tela. Cada envio gera um caminho novo, então dá para guardar a imagem em cache pelo caminho.
- `salvarOrcamento` devolve null (com toast, quando o motivo é do usuário) se não for sócio, não tiver peças ou o orçamento já tiver sido respondido.
- `flutter_box_transform` 0.4.7 testado com `material_ui`: arrasta, prende na área e trava a proporção com `clampingRect: area`, `resizeModeResolver: () => ResizeMode.scale`, `allowFlippingWhileResizing: false`, `allowContentFlipping: false` e só `HandlePosition.corners`. Use `handleTapSize: 48`.
- `file_picker` 13: `await FilePicker.pickFile(type: FileType.custom, allowedExtensions: ['png', 'jpg', 'jpeg'])`, depois `await f.readAsBytes()`.
- `share_plus` 13: `SharePlus.instance.share(ShareParams(text: ..., files: [XFile.fromData(bytes, name: ..., mimeType: 'image/jpeg')]))`.
- [x] (de 7 para 7) status `orcamento`, `clienteTrazPeca` e apagar o mockup em `excluirPedido`: feito na fase 2.

- [x] (de 6 para 7) `assets/camisetas/LEIA-ME.txt`: a foto precisa incluir as mangas. O quadro usado pela tela é `kQuadroCamiseta` (lib/ui/mockup/camiseta.dart): 82 x 80 cm, por exemplo 1640 x 1600 px (20 px por cm), com a lateral esquerda do corpo a 15 cm da borda esquerda da imagem e o ponto mais alto do ombro a 4 cm do topo. Trocar o "52 x 72 rente à peça". Ao incluir a foto de uma cor, o id dela entra em `kCoresComFoto` no mesmo arquivo. Enquanto não há foto, a tela usa o desenho.
