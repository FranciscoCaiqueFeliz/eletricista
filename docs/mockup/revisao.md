# Revisão cruzada (fase 4)

## Agente 7 revisa o frontend

Só leitura do código, sem rodar a tela. Linhas do dia da revisão, com as mudanças da fase 4 do agente 6 já no disco (ainda sem commit); o número pode ter andado.

### Alta

1. `[x]` backend **Orçamento vira pedido sem passar pelo Aprovar** (`lib/ui/pages/pedidos_page.dart`, `abrirPedido` e rodapé de `PedidoForm`). As proteções dependem de `s.mockup(id)`. Se a lista de mockups ainda não chegou ou falhou ao ler (sem internet, ou `schema.sql` novo ainda não colado no banco):
   - orçamento abre no formulário comum, com **Duplicar**, que cria uma cópia em `novo`, sem venda;
   - orçamento recusado não é reconhecido (`orcamentoRecusado` devolve false) e **Reabrir** o põe em `novo`.
   Conserto: esconder Duplicar quando `d.status == 'orcamento'`; só oferecer Duplicar e Reabrir de cancelado depois que `Col.mockups` e `Col.finVendas` carregarem. Atenção: `carregado` também fica marcado quando a leitura FALHA, então ele sozinho não cobre esse caso.
   - Resolvido com `orcamentoPendente` e `reabrirPedido`. Provado com a leitura dos mockups falhando: o formulário só mostra Excluir, e o recusado reabre como orçamento.
   **Corrigido na raiz:** o pedido grava `deMockup` e `aprovado`, e reconhecer orçamento não depende mais da lista de mockups. `salvarPedido`, `copiaDoPedido`, `reabrirPedido` e `put` recusam pôr orçamento em produção; só `aprovarOrcamento` faz isso. `leu()` e `falhouAoLer()` separam lista vazia de leitura que falhou. Orçamento recusado antes desta correção não tem a marca e reabre em `novo`.

### Média

2. **Ajuste do logo pode não ir para a impressão** (`mockup_page.dart:229-246`, `_tratarPendentes`). A trava `ocupado` é da tela, não do rascunho. A pessoa toca em Continuar, troca de aba enquanto o arquivo sobe, volta (tela nova, destravada) e mexe na tolerância ou apaga um pedaço. `_ajustar` troca o logo por uma cópia; quando o primeiro tratamento termina, ele grava o resultado no logo antigo e tira a face de `porTratar`. O ajuste novo aparece na prévia, mas o PNG da impressão e o da camiseta ficam sem ele. Conserto: só tirar de `porTratar` se `identical(dono.m.logoDe(f), l)`.
   - Resolvido: a trava fica no rascunho e vale para a tela nova; `porTratar` só sai se o logo for o mesmo. Provado no navegador, com envio lento simulado.
3. **Edição feita durante o salvar some** (`mockup_page.dart:297-299`, `_gravar`). Mesmo caminho: salvar, trocar de aba, voltar e mudar quantidade, cor ou posição antes de o banco responder. `d.m = st.mockup(...)!.copy()` joga fora a mudança sem avisar. Conserto: guardar `ocupado` no rascunho, ou só trocar `d.m` se ele não mudou desde o início.
   - Resolvido: mesma trava, e o que for digitado durante o salvar fica como não salvo. A trava foi provada no navegador; a digitação durante o salvar, não.
4. **O preço não acompanha a quantidade depois do primeiro salvar** (`mockup_page.dart:299` e `etapa_orcamento.dart:75-96`). Salvou no sugerido com 10 peças, voltou e pôs 100: a barra continua com o preço de 10, porque salvar grava o sugerido como preço fixo. O único sinal é o "Sugerido" na última etapa (e o aviso de faixa, se sair dela). Conserto: ao mudar grade ou "Cliente traz a peça", se o preço era igual ao sugerido antes da mudança, pôr `precoUnit = 0`.
   - Resolvido: preço sugerido acompanha quantidade, "Cliente traz a peça" e tamanho do logo; digitado à mão fica, com o sugerido novo à vista. Provado no navegador.
5. **Prévia velha na etapa Logo** (`mockup_page.dart:194-219` e `365-372`). `_previas` é guardada por face e só é refeita se faltar:
   - Resolvido: a prévia guarda o ajuste que mostra e é refeita se mudar. Provado o caso de trocar de face; o do atalho, não.
   - ajustar a frente e tocar em Costas (ainda sem prévia) antes de a resposta chegar: ela é descartada, e ao voltar a frente mostra o estado anterior ao ajuste;
   - levar o logo para as costas por atalho, apagar um pedaço lá e trazê-lo de volta por atalho: a frente mostra a prévia antiga, com o pedaço ainda lá.
   O arquivo final sai certo, mas a pessoa decide olhando a imagem errada e pode tocar de novo. Conserto: guardar com a prévia a origem, a tolerância, a limpeza, o fundo e os toques, e refazer se algum mudou.
6. **Falha de internet ao abrir o logo não tem "tentar de novo"** (`mockup_page.dart:97-110` e `267`). `_abrirImagem` só roda ao entrar na tela, enviar ou tratar. Se o download falha, o erro manda remover e escolher o arquivo de novo (perde tolerância, toques e posição), e Salvar responde para sempre "O logo ainda está abrindo". Trocar de aba e voltar resolve, mas nada diz isso. Conserto: `_falta()` chamar `_abrirImagem` de novo, e o texto do erro oferecer tentar outra vez.
   - Resolvido: botão "Tentar de novo". Provado com download falhando.
7. **Logo escolhido se perde se a pessoa trocar de aba durante o envio** (`mockup_page.dart:155`). `if (!mounted || r != dono) return;` descarta o logo já enviado e tratado, sem mensagem. Conserto: pôr em `dono.m` mesmo com a tela fechada, se `dono` ainda for o rascunho atual.
   - Resolvido. Provado: trocar de aba durante o envio mantém o logo.

### Baixa

8. `[x]` **Código da mensagem pode não ser o do pedido** (`mockup_page.dart:285`, `318`, `342`). O texto usa `proxCodigo()` antes de salvar, e o salvar calcula de novo depois de subir a imagem. Se outro sócio criar um pedido nesse meio-tempo, o cliente recebe um código e o app guarda outro.
   **Backend pronto:** `codigoDoMockup(id)` reserva o código do texto e `salvarOrcamento` grava o mesmo. A tela já usa. Continua possível dois aparelhos pegarem o mesmo número ao mesmo tempo, como em qualquer pedido do app: só o banco numerando resolve.
9. **Prévia que falha deixa a roda girando** (`mockup_page.dart:213-217` e `491-492`). O aviso diz "tente de novo", mas não há botão: só refaz mudando um ajuste, a face ou a etapa.
   - Resolvido: "Tentar de novo" no lugar da roda. Não provado no navegador.
10. **Remover o logo não pede confirmação nem desfaz** (`mockup_page.dart:176-182`), ao lado de "Trocar logo". Em orçamento já salvo, abri-lo de novo em Pedidos também não traz o logo de volta, porque `abrirNoMockup` mantém o rascunho aberto (`rascunho.dart`).
   - Resolvido: pede confirmação. Não provado no navegador.
11. **Cartão do orçamento sem explicação** (`pedidos_page.dart`, `_RespostaOrcamento`). Sem o mockup carregado, preço, Aprovar e Recusar somem sem nenhum texto.
   - Resolvido. Provado com a leitura dos mockups falhando.
12. **Cliente repetido** (`etapa_orcamento.dart:160-161`). Digitar um nome que já existe em dois cadastros, ou num cadastro inativo, cai em "cliente novo" e cria mais um. E em `_gravar` o cliente é criado antes do orçamento: se este falhar e a pessoa desistir, o cadastro fica.
   - Resolvido só o nome igual a cadastro existente (oferece o que já existe). Não provado no navegador. O cadastro criado antes de um salvar que falha continua.
13. **Rascunho só na memória** (`rascunho.dart`). Recarregar a página ou fechar o app perde o mockup não salvo, sem aviso.
   - Não feito, por decisão do coordenador: fica como limite conhecido.

### Do meu lado, achado na mesma leitura

14. `[x]` **Média. Salvar pela metade** (`lib/state/app_state.dart`, `salvarOrcamento`). Grava o mockup e depois o pedido. Numa edição, se só o segundo falhar, aparece o erro e a tela trata como não salvo, mas quem aprovar em Pedidos sem salvar de novo leva o preço novo com a quantidade antiga. **Corrigido:** o Aprovar compara peças, grade, cor, estampas e quem traz a peça com o mockup; se não batem, não aprova e pede para salvar de novo. A gravação continua em dois passos: se só o preço mudou e a segunda metade falhou, vale o preço novo, que é o do mockup.

### Conferido, sem defeito

- `lib/ui/mockup/` e `mockup_page.dart` não calculam preço, metros nem DPI: tudo vem de `Orcamento` e `LogoMockup` (só arredondam o preço digitado a centavos).
- A imagem do cliente (`ImagemCliente`) não leva preço, custo nem lucro. O texto do WhatsApp leva preço, não custo nem lucro.
- Operador não vê orçamento em Hoje nem em Buscar (lista, contagem e filtro), e a aba Mockup é só de sócio.
- `comemorar` só roda se `aprovarOrcamento` devolver true. Aprovado e depois cancelado reabre em `novo`, como deve ser.
- `dispose` cancela o temporizador e as animações, e os `setState` depois de espera conferem `mounted`.

## Agente 6 revisa o backend

Só leitura do código, sem testar contra o Supabase real. Linhas de `lib/state/app_state.dart` com as correções da fase 4 do agente 7 já no disco.

### Média

1. `[x]` corrigido pelo coordenador, com teste. **Aprovar pode ficar pela metade** (`app_state.dart:653-658`, com `put` em 211-218). A venda e o pedido são dois `put` sem espera, e a função devolve true antes de o banco responder. Se só a venda falhar, o pedido entra em produção sem preço no Financeiro. Se só o pedido falhar, fica a venda de um orçamento ainda aberto. Nos dois casos a tela já mostrou "APROVADO!", e o que ficou na memória não volta atrás; só aparece um aviso de falha. Conserto: esperar as duas gravações, como `salvarOrcamento` faz, e só então devolver true.
2. `[x]` corrigido pelo coordenador, com teste. **Preço antigo na venda** (`app_state.dart:653`). Consequência do item 1: a venda gravou, o pedido não. O sócio muda o preço, salva e aprova de novo. Como já existe venda com aquele id, ela não é trocada, e o Financeiro fica com o preço velho. Conserto: na aprovação, atualizar o `precoUnit` da venda que já existe.
3. `[ ]` limite conhecido. **Dois sócios no mesmo orçamento** (`app_state.dart:590-626`). Os dois abrem o mesmo orçamento. Um refaz o logo e salva: o PNG antigo é apagado, porque nenhum mockup salvo o usa mais. O outro, que ainda tem a cópia antiga na tela, salva por cima: some a mudança do primeiro, e o mockup passa a apontar para um arquivo que não existe. Nada confere se o mockup mudou desde que foi aberto. Conserto: comparar o mockup atual com o que a tela abriu e recusar se mudou.

### Baixa

4. **Código repetido** (`app_state.dart:261-268`). `proxCodigo` usa só a lista daquele aparelho, e `schema.sql` não tem regra de código único. Dois sócios criando ao mesmo tempo recebem o mesmo P-000X. Os pedidos não se misturam (o id é outro), mas o código do cliente fica ambíguo.
5. **Só o app protege o Aprovar** (`schema.sql:53-56`). Qualquer pessoa logada, o operador inclusive, pode alterar `pedidos` no banco, então pode pôr um orçamento em `novo` por fora do app. Pelo app não dá.
6. `[x]` corrigido a pedido do juiz, com teste: guarda uma cópia menor quando dá e avisa ao salvar. **Demonstração na web** (`repo.dart:249-251`). Se o logo passar da cota do navegador, ele só vale até recarregar a página, e nada avisa. Depois o orçamento salvo abre com "O logo não abriu". Não afeta o Supabase.

### Conferido, sem defeito

- O preço é arredondado a centavos ao salvar e o mesmo valor vai para a venda: no teste, orçamento e Financeiro deram R$ 561,73.
- A tabela `mockups`, que tem o preço, só é lida e gravada por sócio. O operador lê os arquivos do bucket (logo e imagem), que não têm preço.
- O recorte rente à tinta mantém tamanho e posição quando a tolerância muda (9 x 4,5 cm antes e depois).
