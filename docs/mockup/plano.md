# Plano do mockup de camisetas

Brief do Francisco, na íntegra. As notas do coordenador ficam no fim.

---

Você é o agente 5 do mockup de camisetas do app Flutter da estamparia DTF (pasta pcp_dtf, branch claude/eloquent-euler-tp34vr). Crie um branch novo a partir dele. Você coordena dois subagentes que trabalham em paralelo: agente 6 (frontend, dono de lib/ui/) e agente 7 (backend, dono de lib/core, lib/data, lib/state, supabase/, pubspec.yaml, test/). Você decide quando cada fase começa, roda `flutter analyze` e `flutter test` ao fim de cada fase e só libera a próxima com os dois limpos. Cada subagente só mexe nas suas pastas; pedidos ao outro lado vão em docs/mockup/pendencias.md, seguindo com dado simulado. Grave este brief em docs/mockup/plano.md no primeiro commit.

FERRAMENTAS (aprovadas pelo Francisco): instale no início o MCP do Dart e Flutter (`claude mcp add --transport stdio dart -- dart mcp-server`, confirme Dart 3.9+), os plugins frontend-design e Playwright do diretório da Anthropic, e o plugin oficial do Supabase. Login e criação de conta no Supabase são do Francisco: não faça, peça a ele. Não aplique SQL no banco real; escreva no schema.sql e explique no README onde colar.

DECISÕES
1. Quem usa a tela é o sócio, dentro do app (aba nova "Mockup", só sócios em app_shell.dart). O cliente recebe a imagem e o orçamento pelo WhatsApp. Link público é versão 2.
2. O mockup gera só ORÇAMENTO: Pedido com status novo `orcamento`, fora de kAtivos, programação, WIP, calendário e financeiro. Atenção: linhasPedidos() em financeiro_calc.dart só exclui `cancelado`; exclua `orcamento` também. Só o botão Aprovar (aba Pedidos, filtro Orçamentos) muda para `novo`, cria FinVenda com o preço do orçamento e chama comemorar(context, texto: 'APROVADO!'). Recusar = `cancelado`.
3. Orçamento reaproveita as contas que já existem: demanda() (engine.dart, 58 cm úteis, 10% perda), calcular() e faixaMercado() (financeiro_calc.dart), duracaoEtapa() da T3170. Nenhuma fórmula nova; o frontend nunca calcula preço, metros ou DPI.
4. Sem rotação do logo, só 2D, só PNG e JPG.
5. Camiseta desenhada por código (CamisetaPainter) em centímetros reais (M ~52x72 cm), frente e costas, 3 camadas: silhueta na cor, sombras em multiply, brilhos em screen, força por cor. Em camiseta escura, desenhar a camada branca do DTF por baixo do logo. Textura de tecido a 8% sobre o logo. Encaixe CamisetaBase com CamisetaDesenhada e CamisetaFoto (assets/camisetas/{cor}-{face}.png) para fotos reais depois. Cores: preto, branco, cinza mescla, marinho, vermelho, verde bandeira, amarelo ouro, azul royal. Prévia sempre em M.

FLUXO (4 etapas no topo + barra de preço fixa embaixo, total e preço/peça em Anton)
- LOGO: file_picker; tira o fundo branco por "balde de tinta" a partir da borda (só o branco ligado à borda sai; tolerância 12%, 0 a 40%); limpar borda de 0 a 3 px (padrão 1: apaga pixels claros e pouco saturados junto ao transparente); chave Manter fundo; prévia sobre xadrez e sobre preto; até 2 logos (frente e costas). Processar em compute(); na web limitar a 4000 px e prévia em cópia de 1200 px. Guardar original e PNG tratado.
- POSIÇÃO: flutter_box_transform preso à área de impressão, proporção travada, guia de centro. Atalhos: peito esquerdo 9 cm, centro frente 25 cm, costas 28 cm, nuca 7 cm. Tamanho em cm sempre visível. Selo de DPI ao vivo (dpi = px ÷ (cm ÷ 2,54)): 300+ ciano, 150 a 299 amarelo, abaixo de 150 magenta, com "máximo recomendado".
- COR E TAMANHO: bolinhas de 48 px, grade PP a XG com + e −, chave "Cliente traz a peça".
- ORÇAMENTO: prévia frente e costas, cliente da lista ou novo, prazo, preço sugerido editável com faixa de mercado (aviso amarelo fora da faixa), lucro estimado, avisos. Botões Salvar orçamento e Mandar no WhatsApp (RepaintBoundary → JPG → share_plus com o texto; opção wa.me).

VISUAL: tema de lib/ui/theme.dart, sem cor nova. Assinatura obrigatória: área de impressão como recorte do filme DTF (brilho do PET, marcas de registro nos cantos, régua em cm, tamanho em Anton) e faixa C, M, Y e branco como marca do app. No máximo 3 animações: revelação circular da cor (380 ms), efeito adesivo do logo, comemorar() ao Aprovar. Resto: fade até 150 ms. Respeitar "reduzir movimento". Toque de 48 px; funciona a 360 px e no computador (acima de 900 px, camiseta à esquerda).

CONTRATO (agente 7 escreve no commit 1, funções simuladas): lib/core/mockup.dart com CorCamiseta, kTamanhos, AreaImpressao (frente 11,12,30x40; costas 11,10,30x42 cm), Atalho, LogoMockup (face, origemPath, tratadoPath, px, fundoRemovido, tolerancia, limpezaBordaPx, xCm, yCm, larguraCm, alturaCm, dpi), Mockup implements Doc (id = id do Pedido, corId, grade, logos, clienteTrazPeca, previewPath), Orcamento, pedidoDoMockup() e orcar(). lib/core/logo_proc.dart só com o pacote image: removerFundo, limparBorda, temBordaClara, reduzirSeMaior, miniatura. Col.mockups no repo.dart; bucket privado `mockups` (autenticado lê, só sócio grava); Repo.subirArquivo/baixarArquivo; ações no AppState: enviarLogo, tratarLogo, salvarOrcamento, aprovarOrcamento, recusarOrcamento.

FASES
1: backend pubspec (image, flutter_box_transform, file_picker, share_plus) + contrato + Col.mockups / frontend camiseta preta e branca + área de filme. PARE e mande prints (Playwright, 360 e 1280 px) da camiseta preta e branca para o Francisco aprovar antes da fase 2.
2: logo_proc + testes + status orcamento / editor do logo e seletor de cor.
3: orcar real + Storage + ações / etapas LOGO e ORÇAMENTO, barra de preço, compartilhar, aba e filtro Orçamentos.
4: revisão cruzada, prints para o juiz.

CONDIÇÕES DO JUIZ (agente 8)
1. Camiseta por código é o maior risco: prints dela ao fim da fase 1.
2. Logo de 28 cm pode não caber em PP ou P: aviso no orçamento.
3. Conferir se o atalho "nuca" cai dentro da área das costas.
4. Limpar borda pode apagar contorno branco do logo: teste para esse caso e opção de desligar por logo.
5. Compartilhar imagem não funciona em alguns navegadores: opção de baixar a imagem e abrir o WhatsApp com o texto.

PRONTO QUANDO: JPG de WhatsApp perde o fundo sem halo sobre preto e mantém o branco interno; DPI muda ao vivo; logo não gira nem sai da área; orçamento bate com a aba Financeiro; orçamento salvo fica fora de programação, WIP, calendário e financeiro até Aprovar; imagem sai pelo compartilhar; analyze limpo, testes passando, página de teste web abrindo. Faça push no GitHub ao fim de cada fase e responda curto em português.

---

## Notas do coordenador (agente 5)

- Branch de trabalho: `claude/nice-lovelace-creyb1`, criado a partir de `claude/eloquent-euler-tp34vr` (repositório eletricista).
- Flutter 3.50.3 / Dart 3.14.3 (o `pubspec.yaml` exige Dart 3.14.3 ou mais novo).
- Os subagentes não fazem commit; quem faz commit e push é o agente 5, ao fim de cada fase.

Pontos do código atual que o brief não cita e que precisam ser tratados:

1. `programar()` em `engine.dart` só pula `concluido` e `cancelado`, em dois lugares. Precisa pular `orcamento` também, senão o orçamento entra na agenda.
2. `salvarPedido()` em `app_state.dart` cria FinVenda quando o pedido tem produto com preço. Não pode criar para `orcamento`.
3. O operador lê a tabela `pedidos`. O preço do orçamento fica no `Mockup` (`precoUnit`, tabela só de sócios), nunca no Pedido.
4. "Cliente traz a peça": a aba Financeiro chama `calcular(f, p)` sem `pecaCusto`, e cobraria a peça padrão. O Pedido ganha o campo `clienteTrazPeca`, e `calcular()` usa custo 0 de peça quando ele é verdadeiro. Assim orçamento e Financeiro batem.

## Decisões depois do brief

- **Tocar para apagar (aprovado pelo Francisco, fase 3):** na etapa LOGO, tocar numa parte de fundo cercada pelo desenho (que o balde de tinta da borda não alcança) apaga só aquele pedaço, com a mesma tolerância. Tem desfazer. Os pontos tocados ficam guardados no `LogoMockup`, em fração da imagem, para que mudar a tolerância refaça o tratamento sem perder os toques. O arquivo original continua intacto.
- **Aviso de "tratando":** na web o `compute()` roda na mesma linha da tela; mostrar o aviso antes de começar a tratar imagens grandes.
- **Largura máxima de estampa por tamanho:** ainda não definida pela estamparia (pendência registrada em `PENDENCIAS.md` do repositório DTF). Ficam os valores aproximados de `kLarguraMaxLogoCm`, só como aviso.
