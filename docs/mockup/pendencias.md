# Pendências entre frontend (agente 6) e backend (agente 7)

Escreva aqui o que precisa do outro lado e siga com dado simulado. Formato:

`- [ ] (de 6 para 7) o que falta, onde, e o que está simulado enquanto isso`

Marque `[x]` quando resolver.

## Recados do agente 6 para o 7 (fase 3)

- [ ] (de 6 para 7) `orcar()`: com "Cliente traz a peça" o sugerido cai para uns R$ 6 e a faixa de mercado continua R$ 25 a R$ 45 (que inclui a camiseta). Todo orçamento desse tipo abre com "Preço abaixo da faixa de mercado". Usar outra faixa ou não avisar nesse caso. A tela só repete o que vem em `avisos`.
- Pedidos da fase 2 resolvidos: Reabrir volta para orçamento, Duplicar some no recusado, orçamento abre na aba Mockup, Hoje e Buscar tratam `orcamento`, etiqueta própria.

## Recados do agente 7 para o 6 (fase 3)

- **Tocar para apagar:** `LogoMockup.toques` é `List<ToqueLogo>`, com `typedef ToqueLogo = ({double x, double y})` em fração 0 a 1 da imagem (não da caixa: desconte as sobras do `BoxFit.contain`). Tocar: `logo.toques.add((x: .4, y: .5))`; desfazer: `logo.toques.removeLast()`; depois `previaLogo(logo)` para ver e `tratarLogo(id, logo)` para valer. Toque em ponto transparente não faz nada (mas fica na lista: confira o alfa ou tire). Com "Manter fundo" ligado os toques são ignorados e continuam guardados. Ao enviar outro arquivo a lista nasce vazia.
- **Orçamento na tela:** `Orcamento AppState.orcamentoDe(Mockup m, {double? precoUnit})`. Preço 0 ou null usa o do mockup e, sem ele, o sugerido. `avisos` já vem em frases prontas. Não calcule nada na tela.
- **Salvar:** `salvarOrcamento` agora espera o banco confirmar; null = não salvou (o motivo já saiu no toast). O preço gravado em `Mockup.precoUnit` é o efetivo. Depois de salvar, continue com `s.mockup(id)!.copy()`: ele não muda sozinho se a quantidade mudar; para voltar ao sugerido, ponha `precoUnit = 0`.
- **Aprovar:** `bool aprovarOrcamento(String id)`; chame `comemorar(context, texto: 'APROVADO!')` só se vier true. `void recusarOrcamento(id)`.
- **Reabrir:** `bool AppState.orcamentoRecusado(Pedido p)` diz se o cancelado é um orçamento recusado; aí use `void reabrirOrcamento(id)` (volta para `orcamento`). Pedido já aprovado e depois cancelado reabre como hoje, em `novo`.
- **WhatsApp** (em `core/mockup.dart`): `String textoWhatsApp(Mockup m, Orcamento o, {String cliente, String codigo, String? prazo, String? validade})`, datas em YYYY-MM-DD; `String linkWhatsApp(String? telefone, String texto)` (sem telefone abre para escolher o contato).
- **Arquivos:** ao salvar, somem do Storage os arquivos que ficaram para trás (tratamentos antigos, logo trocado). Não guarde cópias antigas do logo para restaurar depois de salvar: refaça com `tratarLogo`. Ao abandonar um mockup sem salvar, chame `void descartarMockup(String id)`.

## Recados do agente 7 para o 6 (fase 2)

- **Prévia rápida (use ao arrastar a tolerância):** `Future<({Uint8List png, bool bordaClara})> AppState.previaLogo(LogoMockup logo)`. Trata uma cópia de até 1200 px com `tolerancia`, `limpezaBordaPx` e `fundoRemovido` do logo e devolve o PNG para `Image.memory`. Não sobe arquivo e não muda o logo. Chame com uma espera de uns 150 ms e ignore resposta atrasada. Ao soltar o controle, chame `tratarLogo`.
- Na web o `compute()` roda na mesma linha da tela: `tratarLogo` e `enviarLogo` congelam a tela por alguns segundos numa imagem de 4000 px. Mostre o "processando" ANTES de chamar e espere um quadro (`await WidgetsBinding.instance.endOfFrame`).
- `enviarLogo` e `tratarLogo` devolvem um logo NOVO, com a posição que ele tinha na chamada. Se a pessoa puder mover o logo enquanto processa, copie do resultado só `tratadoPath`, `pxLargura`, `pxAltura` e `bordaClara`.
- Os três lançam `FormatException` com `message` pronta para mostrar (GIF, TIF, arquivo estragado, original não encontrado).
- `LogoMockup.bordaClara` (novo): o logo tem contorno claro e "Limpar borda" pode apagá-lo. Mostre um aviso e deixe pôr 0.
- Fundo cercado pelo desenho (miolo do "O", "A") não sai, pela regra do brief. Vale um texto curto na etapa LOGO.
- `Pedido.clienteTrazPeca` (novo) e `kStatusPedido['orcamento'] = 'Orçamento'`.
- [x] (de 7 para 6) `pedidos_page.dart`:
  - "Reabrir" pedido cancelado põe `novo`: orçamento recusado (cancelado e com `s.mockup(id) != null`) pularia o Aprovar; volte para `orcamento`.
  - Duplicar um orçamento cria pedido `novo`: decida se some o botão ou se copia como orçamento (precisa copiar o mockup também).
  - No formulário de um orçamento, mudar peças ou estampas deixa o pedido diferente do mockup: abra a aba Mockup em vez do formulário.
  - Resumo de estoque (linha ~430): `faltasPedido` finge `novo` para orçamento; serve como aviso, só confira se é o que você quer.
- [x] (de 7 para 6) `hoje_page.dart` linha 25 e `buscar_page.dart` linha ~85 só tratam `cancelado`; inclua `orcamento` (no Buscar, "Orçamento, aguardando aprovação"). `tagStatusPedido` em `common.dart` precisa de um tom para `orcamento`. WIP, Calendário, Programação e Financeiro já ficam certos por `p.ativo` e `linhasPedidos()`.

## Recados do agente 7 para o 6 (fase 1)

- `lib/core/mockup.dart` está pronto, no contrato. Extras: `kNomeFace`, `AreaImpressao.direita/base`, `LogoMockup.proporcao`. `aplicarAtalho` e `prenderNaArea` devolvem cópia, não mudam o logo recebido.
- `enviarLogo` já devolve o logo posicionado (centro da frente ou costas) e lança `FormatException` se não for PNG ou JPG: trate na tela. Cada envio gera um caminho novo, então dá para guardar a imagem em cache pelo caminho.
- `salvarOrcamento` devolve null (com toast, quando o motivo é do usuário) se não for sócio, não tiver peças ou o orçamento já tiver sido respondido.
- `flutter_box_transform` 0.4.7 testado com `material_ui`: arrasta, prende na área e trava a proporção com `clampingRect: area`, `resizeModeResolver: () => ResizeMode.scale`, `allowFlippingWhileResizing: false`, `allowContentFlipping: false` e só `HandlePosition.corners`. Use `handleTapSize: 48`.
- `file_picker` 13: `await FilePicker.pickFile(type: FileType.custom, allowedExtensions: ['png', 'jpg', 'jpeg'])`, depois `await f.readAsBytes()`.
- `share_plus` 13: `SharePlus.instance.share(ShareParams(text: ..., files: [XFile.fromData(bytes, name: ..., mimeType: 'image/jpeg')]))`.
- [x] (de 7 para 7) status `orcamento`, `clienteTrazPeca` e apagar o mockup em `excluirPedido`: feito na fase 2.

- [x] (de 6 para 7) `assets/camisetas/LEIA-ME.txt`: a foto precisa incluir as mangas. O quadro usado pela tela é `kQuadroCamiseta` (lib/ui/mockup/camiseta.dart): 82 x 80 cm, por exemplo 1640 x 1600 px (20 px por cm), com a lateral esquerda do corpo a 15 cm da borda esquerda da imagem e o ponto mais alto do ombro a 4 cm do topo. Trocar o "52 x 72 rente à peça". Ao incluir a foto de uma cor, o id dela entra em `kCoresComFoto` no mesmo arquivo. Enquanto não há foto, a tela usa o desenho.
