# Contrato da montagem (11 telas, 12 estado e banco)

Leia antes: `montagem-plano.md` (brief e decisões) e `lib/core/montagem.dart` (tipos). A regra de montagem, os cortes e o PNG já estão prontos e testados no núcleo: **ninguém calcula posição, metros ou DPI fora dele**.

Donos: 11 = `lib/ui/`; 12 = `lib/state/`, `lib/data/`, `supabase/`, `test/montagem_app_test.dart`, `README.md`. `lib/core/` é do agente 10: se precisar mudar, avise no relatório final. Nenhum faz commit, push nem instala pacote. Não mexer nos testes que já existem.

## AppState (12 implementa, 11 usa)

Regras gerais: mensagens de erro prontas saem por `toast`; `null`/`false` = não fez e o motivo já apareceu. Ação que trava algo só devolve sucesso depois que o banco confirmou.

| Membro | O que faz |
|---|---|
| `List<Tira> tiras`, `Tira? tira(id)` | Inclui o rascunho (`kRascunho`). |
| `PropostaTira propostaTira()` | Memorizada em `_m`. `proporTira(rascunho salvo, filaMontagem(estado, tiras), mockup, config)`. |
| `aplicarProposta()` | Salva `proposta.nova` como rascunho. Nada a fazer se `!temMudanca`. |
| `adiarPedido(id, bool)` | Põe ou tira de `adiados` no rascunho e aplica só isso: o pedido sai do (ou volta ao) rascunho salvo sem aplicar as outras diferenças pendentes. |
| `usarSobras(id, bool)` | Só sócio. `comEstoque`/`semEstoque` no bloco do rascunho salvo. Avisa se nada couber ou se nenhuma peça de estoque tiver arte. |
| `enviarTira()` | Recusa se há diferença pendente, `travas`, ou se a leitura de pedidos/tiras não chegou. Baixa os logos (`artesDaTira`), confere que abrem, calcula `sha256Hex` (em `compute`), `fecharTira` com id novo, espera o banco gravar a tira, zera o rascunho e só então move os pedidos: conclui a etapa anterior à impressão, inicia a etapa da impressora (cria a operação se o pedido não estava programado; uma depois da outra na mesma impressora, sem conflito em `validar`) e põe `em_producao`. Protegido contra toque duplo. `previstoMin` = soma dos minutos de impressão. |
| `gerarArquivo(tiraId, nome)` | PNG do pedaço, por `compute(gerarPedacoCompute, ...)`. `ArteMudou` vira toast e null. Guarda em memória os logos baixados por último (poucos). |
| `falhouAqui(tiraId, nome)` | `refazerDesde` + `fecharTira` com os hashes da tira de origem. Grava a tira nova já enviada e cria uma impressão a mais na agenda para cada pedido dela (`pedido:etapa:tira`). Não mexe na original. |
| `marcarDefeitos(tiraId, pedidoId, [n por item])` | Estampas estragadas: saem da conta da separação e entram na próxima tira. |
| `faltamNoFilme(id)`, `esperaDoPedido(id)`, `reimpressaoDaOp(op)` | Estampas que faltam ir para o RIP; por que o pedido ainda não segue; a tira e o bloco de uma impressão a mais. |
| `marcarImpressa(id, {metrosReais})` | status `impressa`, `impressaEm`, `realMm` (padrão: o previsto). Depois tenta avançar os pedidos. |
| `separar(tiraId, pedidoId, n)` | Grava o contador (0 até o total do pedido na tira). Vale na tira original, não na reimpressão. Depois tenta avançar. |
| avançar (interno) | Com `prontoParaAvancar` (todas as tiras do pedido, e nada faltando): conclui as etapas do pedido até a impressora e as manuais entre ela e a primeira prensa (pó e cura, recorte), e anota em `avancados`. Se não sobrar etapa, o pedido conclui com baixa de estoque, como em `concluirOp`. |
| `imagemArte(path)` | Bytes do logo para a prévia, com cache. |
| `anexarArte(pedidoId, índice da aplicação, bytes, nome)` | Só sócio (o Storage exige). Trata com `fundoRemovido: false`, recorta, sobe e grava `artePath`, `pxLargura`, `pxAltura` na aplicação. Altura da aplicação acompanha a proporção do PNG. |
| `enviarArteEstoque(peca, bytes, nome)` | Só sócio. Sobe e devolve a peça preenchida; a tela salva junto com os ajustes. |

Também do 12: `aprovarOrcamento` atualiza `aplicacoes` e `grade` do pedido a partir do mockup (orçamento salvo antes desta fase não tem `artePath`); `_apagarSemUso` nunca apaga arquivo usado por tira, por aplicação de pedido ou por peça de estoque; duplicar pedido mantém a arte sem quebrar a do outro; `schema.sql` ganha `tiras` como tabela de produção.

## Telas (11)

1. **Aba "Montagem"** (sócio e operador), com três partes: *Tira de agora*, *Enviadas*, *Histórico*. No celular do operador ela fica na barra de baixo no lugar de Estoque (que vai para "Mais").
2. **Tira de agora:** resumo (metros, % de aproveitamento, pedidos, peças, pedaços); quando `temMudanca`, cartão com a diferença (entrou, mudou, saiu, mudou de lugar, metros antes → depois) e o botão **Aplicar**; prévia em escala da `nova` (`CustomPainter`, com as artes de `imagemArte`; sem arte = bloco cinza "SEM ARTE"); lista de blocos com código, cliente, prazo, metros, peças, marca **vermelha** nos vencidos, avisos de DPI (amarelo/vermelho), "Deixar para a próxima", "Anexar PNG" (sócio) e "Usar sobras com estoque" (sócio, mostrando o que entra). **Enviar ao RIP** só sem diferença pendente e sem travas; as travas aparecem escritas. Pede confirmação: depois de enviar não muda mais.
3. **Enviadas:** por tira, os pedaços pelo nome do RIP, com Baixar (`FilePicker.saveFile`/compartilhar, como em `mockup_page.dart`) e **Falhou aqui** (confirma dizendo quantos metros vão ser refeitos); Marcar impressa (metros reais, já preenchido); separação por pedido com bandeja, contador grande (−, +, todas).
4. **Histórico:** por semana: pedidos, peças, metros, reimpresso.
5. **Ajustes** em `maquinas_page.dart`: folga (6 a 30 mm), largura máxima M a XG, formato de saída (DPI, pedaço máximo, cor da faixa, espelhar, começo do nome) e as 3 peças de estoque (nome, largura, PNG, ligada). Diga que "Perda / espaçamento" só vale quando a montagem não fecha.

Toque mínimo de 48 px, 360 px de largura sem estouro, tema de `lib/ui/theme.dart` sem cor nova, textos curtos em português simples. Gerar arquivo demora: mostre "Gerando…" e espere um quadro antes de chamar. Números sempre de `lib/core/montagem.dart`.
