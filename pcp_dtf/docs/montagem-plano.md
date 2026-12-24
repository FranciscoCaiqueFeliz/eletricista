# Montagem do filme DTF: brief e plano

## Brief do Francisco (texto original, 22/12/2026)

Montagem do filme DTF no app pcp_dtf (Flutter). Trabalhe a partir do branch claude/nice-lovelace-creyb1 (mockup, PR #1, que parte de claude/eloquent-euler-tp34vr). Não faça merge. Esta sessão é o agente 10: você decide quando o frontend (11) e o backend (12) começam e como trabalham juntos, e roda os dois aqui (subagentes em paralelo quando fizer sentido). Comece salvando este brief em pcp_dtf/docs/montagem-plano.md.

### FASE 1 (só esta agora)

Entrada: só pedido aprovado (status a partir de 'novo', kAtivos). Orçamento nunca entra. Pedido recusado/cancelado sai da fila. Pedido feito à mão no PCP também entra; sem PNG da arte o bloco aparece cinza "SEM ARTE" e trava a geração do arquivo.

itensDoPedido(Pedido, Mockup?, Config): cada logo vira um item por faixa de tamanho usando a mesma tabela de largura máxima do mockup (PP 24, P 26, M a XG 30 cm, numa constante única usada pelos dois; 30 cm é padrão editável nos ajustes). Quantidade = soma da grade da faixa. Retângulo = PNG sem o transparente em volta. DPI pela função do mockup, nunca recalculado. Aviso de DPI: abaixo de 250 amarelo, abaixo de 200 vermelho.

Regras fixas: filme 60 cm, 58 cm úteis. Tudo em milímetros inteiros (int) na montagem; cm só na tela; conversão (cm*10).round() uma vez em itensDoPedido. Folga entre artes 10 mm no primeiro mês (ajustável para 6 mm), 12 mm entre pedidos, 20 mm no começo e no fim da tira. Um bloco por pedido, corte reto de borda a borda entre pedidos. Ordem: prazo mais perto primeiro, empate pelo código, vencidos no topo com marca vermelha. Retângulo envolvente, sem recorte por contorno. Determinístico.

Bloco = pilha de fileiras que atravessam os 58 cm; primeiro corte sempre horizontal.

Algoritmo fase 1: prateleira com giro 90° travado por tipo de arte (todas daquela arte deitadas ou em pé, nunca peça a peça). Por pedido, teste giro livre e cada um dos até 4 tipos de maior área travado deitado/em pé, com 4 ordens (área, altura, largura, lado maior); fique com o bloco mais curto. Fileira fecha quando a próxima peça não cabe; altura = peça mais alta. Código escrito no próprio app, sem dependência de fora.

Faixa de 12 mm entre pedidos: código do pedido, número da bandeja (sequencial do dia, sem limite), versão da tira e metro, na cor mais escura disponível. Peças de pedidos diferentes nunca se misturam.

Arquivo: PNG 300 DPI gerado em pedaços de até 1 m; cada pedaço só termina numa linha reta sem arte entre fileiras, para nenhuma estampa sair partida. Nomes de pedaço que aparecem no RIP. Tira de teste de bicos no começo.

Tira: antes de enviar ao RIP, se refaz sozinha só no bloco que mudou e mostra a diferença antes de Aplicar. Ao enviar, trava. Tira enviada só é gerada de novo pelas posições salvas, nunca rodando a montagem outra vez; guarde um hash de cada logo e trave a regeração se o logo mudou.

"Falhou aqui": o Murilo escolhe o pedaço pelo nome do RIP; o app refaz só as fileiras desse pedaço em diante.

Separação com contador por pedido; histórico semanal; números de previsto x real guardados desde o primeiro dia (tela fica para v2).

PCP: enviar a tira move o pedido para impressão; impresso e separado, o pedido avança.

Orçamento passa a usar os metros da montagem (itensDoPedido + montarBloco com os mesmos parâmetros). Hoje o app cobra filme de menos: 30 costas de 30x40 deveriam dar 9,19 m e o app calcula 6,83 m.

Prévia mostra % de aproveitamento. Sobras: só 3 peças fixas de estoque nos ajustes (etiqueta, logo de peito, amostra), com aprovação do sócio; nunca peças de outro pedido.

### Testes obrigatórios

orçamento salvo não aparece na fila e aparece depois do Aprovar; duas artes de 285 mm com folga de 10 mm cabem na mesma fileira; mesma entrada dá a mesma tira; pedaço de arquivo nunca corta arte; regeração de tira enviada bate pixel a pixel com a original e trava se o logo mudou; "Falhou aqui" refaz só do pedaço escolhido em diante; os 63 testes atuais continuam passando. Teste na tela de celular real.

### FORA desta fase

guilhotina dentro da fileira (fase 2, só se ganhar no comparador), montagem em degrau, QR na margem, sobras com peças de outros pedidos, uso sem internet, tela da prensa, layout salvo por cliente, cadastro completo de estoque, tela previsto x real.

### Pendências do Francisco, não decida por ele

largura M a XG (28,5 ou 30 cm; use 30 como padrão configurável); sim para o plugin oficial do Dart/Flutter e para copiar o guillotine.dart do panel_cutting (MIT). Não instale nada novo sem ele. Pergunta ao vendedor: como o branco entra na T3170 (4 canais) e qual RIP vem junto; deixe o formato de saída fácil de ajustar.

No fim, abra um PR para claude/nice-lovelace-creyb1 e resuma em português o que entrou, os testes e o que ficou pendente.

---

## Plano do coordenador (agente 10)

- O app fica no repositório `eletricista`. Branch de trabalho: `claude/relaxed-heisenberg-xdtzf8`, criado a partir de `claude/nice-lovelace-creyb1`.
- Ordem: o agente 10 escreve o núcleo e o contrato (`lib/core/montagem.dart`, `lib/core/filme_png.dart`, campos novos em `models.dart`). Com o núcleo testado, 11 (telas) e 12 (estado, banco, PCP, testes) trabalham **em paralelo**. Depois: revisão, teste no navegador em tamanho de celular e PR.
- Donos: 11 = `lib/ui/`; 12 = `lib/state/`, `lib/data/`, `supabase/`, `test/`. `lib/core/` é do 10. Nenhum dos dois faz commit.

### Decisões de projeto

1. **O pedido leva a arte.** O operador não lê a tabela `mockups` (tem preço). Por isso `Aplicacao` ganha `artePath`, `pxLargura` e `pxAltura`, e `Pedido` ganha `grade`. Nada disso é preço. O pedido manda no tamanho e na quantidade; o mockup só completa a arte que faltar.
2. **Tabela nova `tiras`** (produção: operador lê e grava). Guarda posições, parâmetros, textos das faixas, pedaços e hash dos logos. Os PNG gerados não são guardados: saem de novo das posições salvas.
3. **Rascunho único** (`id = rascunho`). A proposta é recalculada na hora; bloco com a mesma assinatura (itens + parâmetros) é reaproveitado, o resto é refeito. Só vale depois de Aplicar.
4. **Deixar para a próxima:** um pedido SEM ARTE trava a tira inteira. Para não parar a produção, dá para adiar o pedido desta tira ou anexar o PNG.
5. **Corte dos pedaços** no meio da folga entre fileiras ou no começo da faixa de um pedido. Cada pedaço tem no máximo 1 m.
6. **PNG escrito linha a linha** (um pedaço de 1 m tem 81 milhões de pixels e não cabe na memória do celular), com o compressor do próprio sistema ou do navegador. Sem pacote novo.
7. **PCP:** enviar conclui "Arte e montagem" e inicia a impressão. Com a tira impressa e todas as peças do pedido separadas, conclui impressão, pó e cura e recorte: o pedido fica pronto para a prensa.

### Pontos em que o brief não fecha

- **9,19 m:** 30 costas de 30x40 deitadas dão uma por fileira. Com folga de 6 mm: 30×300 + 29×6 + 12 = 9.186 mm = **9,19 m**. Com a folga de 10 mm do primeiro mês: 30×300 + 29×10 + 12 = 9.302 mm = **9,30 m**. O orçamento usa a folga configurada, então hoje mostra 9,30 m.
- **Pedido feito à mão:** um dos 63 testes (`demanda e duração seguem as fórmulas`) fixa a fórmula antiga de área para esse caso. Para ele continuar passando sem mexer, os metros da montagem valem para pedido que nasceu de orçamento; o feito à mão segue a fórmula antiga em `demanda()`. A decisão de mudar os dois é do Francisco (**decidido em 23/12/2026, ver o fim**).

### Decisões do Francisco depois do brief

- **22/12/2026, largura máxima de M a XG: 28,5 cm** (no lugar dos 30 cm do brief). Tabela única `kLarguraMaxLogoCm`: PP 24, P 26, M a XG 28,5, com M a XG ainda configurável nos ajustes. Duas artes de 28,5 cm com folga de 10 mm ocupam exatamente os 58 cm. Efeito nas 30 costas de 30x40: com grade de M a XG a arte sai com 28,5x38, duas por fileira, e gasta **5,85 m**. Os 9,30 m (folga 10) e 9,19 m (folga 6) valem para a arte em 30x40 de verdade, sem grade ou com o limite em 30 cm.
- **23/12/2026:** sim para o plugin oficial do Dart/Flutter e para copiar o `guillotine.dart`. Ainda não foram usados: o encaixe é da fase 2. (Antes estava em aberto, como segue.)
- **Em aberto em 22/12:** o sim para o plugin oficial do Dart/Flutter e para copiar o `guillotine.dart` do panel_cutting. Nada disso foi instalado ou copiado.

### Correções de 23/12/2026 (revisão do PR #2)

1. **Estampas que faltam.** O que entra na tira é o pedido menos as estampas boas já enviadas, contadas por estampa e tamanho da camiseta (`itensFaltando`). Pedido que cresceu volta só com a diferença. Mudar a largura nos ajustes não faz reimprimir; trocar um tamanho por outro no pedido faz. O pedido só segue com tudo impresso, separado e nada faltando, e também não conclui pela tela Hoje se faltar estampa.
2. **Borda dura no PNG.** Alfa abaixo de 50% vira transparente e acima vira cheio, já no tamanho final. A prévia usa a mesma regra.
3. **Defeito.** Marcado por estampa na separação. Reaproveita a regra 1: a estampa ruim deixa de contar e entra na próxima tira.
4. **Reimpressão na agenda.** "Falhou aqui", estampas que faltavam e defeitos ganham uma operação própria na impressora, com o tempo só do bloco. A operação original não muda.
5. **Dois aparelhos.** O id da tira é o próximo número da lista (`tira-12`), e a gravação só vale se ele ainda não existe. Quem perde não muda nada. Não precisa de SQL novo.
6. **Metros da montagem em todo pedido** (decisão do Francisco). O feito à mão também usa a montagem de verdade no filme, no custo, no estoque e no tempo de impressão. A conta por área com perda só vale quando a montagem não fecha. O teste `demanda e duração seguem as fórmulas` mudou por isso: de 4,84 m para 5,31 m.
7. **Logo trocado depois do envio.** Estampa enviada com outro arquivo de arte não conta como feita: volta à fila com o logo novo, e a tela manda descartar a antiga. Na contagem parcial, o app supõe que as já contadas eram antigas. Anexar de novo o mesmo PNG não é troca (compara o SHA-256).
8. **PNG errado não dava para trocar (24/12/2026).** O botão de anexar só aparecia na estampa sem arte e sumia depois do primeiro PNG. Agora há "Trocar PNG" por estampa, só para sócio: em Tira de agora (a tira é refeita e pede Aplicar) e em Enviadas (com aviso; as estampas voltam à fila, como no item 7).
