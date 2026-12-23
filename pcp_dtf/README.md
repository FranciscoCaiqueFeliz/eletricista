# PCP Estamparia DTF (Flutter)

App de planejamento e controle da produção de uma estamparia DTF, para **celular (Android/iPhone)**, **computador (Windows/Mac/Linux)** e **navegador**.

- **Programação por máquina** com gráfico **Gantt** (1 operador, Epson SureColor T3170 de bobina 60 cm adaptada para DTF, 2 prensas): programa sozinho e deixa arrastar barras para mudar horário ou máquina (no celular: segure e arraste).
- **Pedidos**, **tempos editáveis** por etapa e por máquina, turno e pausas.
- **Montagem do filme**: junta os pedidos aprovados numa tira de 58 cm úteis, mostra a diferença antes de aplicar, gera os PNG para o RIP e conta a separação por pedido.
- **Estoque** (estampas prontas, camisetas, bonés, insumos): entradas, saídas, ajustes, reservas por pedido e baixa automática ao concluir.
- **Produtos**: catálogo do que vocês vendem (peça base do estoque, estampas, etapas, preço e preço para 50+ peças, custo e sobra por peça). No pedido, escolher o produto já preenche tudo e o preço de venda.
- **Clientes** PF/PJ com CPF/CNPJ validados (inclui CNPJ com letras), razão social, contato, WhatsApp e aniversário.
- **WIP** (onde cada pedido está e qual é o gargalo) e **busca de produções**.
- **Calendário de prazos e marcos**: prazo, fim de cada máquina, envio ao transporte e entrega.
- **Datas comemorativas** de Boituva e região, com os aniversários dos clientes e aviso de quando começar a campanha.
- **Tela "Hoje"** simples para o operador, com frases motivacionais.
- **Financeiro** só para os 3 sócios: precificação, lucro por pedido, despesas e retorno do investimento de R$ 12 mil (com o salário de R$ 1 mil/mês do operador).

Logins separados para **sócios** e **operador**, com os dados no **Supabase** (banco na nuvem, em tempo real).

---

## 1. Testar sem banco (modo demonstração)

Sem configurar nada, o app abre em modo demonstração: os dados ficam só no aparelho e a tela de login tem os botões "Entrar como sócio" e "Entrar como operador".

```bash
flutter pub get
flutter run -d chrome        # ou: -d windows, -d macos, um celular conectado...
```

Na primeira vez, entre como sócio, toque em **Criar configuração padrão** e depois em **Carregar pedidos de exemplo**.

## 2. Banco na nuvem (Supabase)

1. Crie uma conta e um projeto em <https://supabase.com> (plano grátis serve).
2. No projeto, abra **SQL Editor**, cole todo o arquivo [`supabase/schema.sql`](supabase/schema.sql) e clique em **Run**. Isso cria as tabelas, as regras de acesso e liga o tempo real.
3. Em **Authentication > Users > Add user**, crie uma conta (e-mail e senha) para cada um dos 3 sócios e uma para o operador.
4. Volte ao **SQL Editor** e rode os comandos do fim do `schema.sql` (trocando os e-mails e nomes) para dizer quem é sócio e quem é operador. Quem não tiver perfil entra como operador.
5. Em **Project Settings > API**, copie a **Project URL** e a chave **anon / publishable**.
6. Rode o app passando esses dados:

```bash
flutter run --dart-define=SUPABASE_URL=https://SEU-PROJETO.supabase.co --dart-define=SUPABASE_ANON_KEY=SUA_CHAVE_ANON
```

> A chave anon é pública (vai dentro do app); quem protege os dados são as regras do banco.
> **Nunca** coloque a chave `service_role` no app nem no repositório.

**Já tinha o banco antes da aba Mockup?** O `schema.sql` ganhou a tabela `mockups` e um bucket privado de mesmo nome (logos e prévias).
Abra o **SQL Editor** do projeto, cole de novo o arquivo [`supabase/schema.sql`](supabase/schema.sql) inteiro e clique em **Run**. Pode rodar de novo sem problema: os dados e usuários ficam como estão.
Para conferir, veja em **Storage** se apareceu o bucket `mockups`, marcado como privado. Quem está logado lê os arquivos; só os sócios gravam. A tabela `mockups` (tem o preço do orçamento) só os sócios veem.

**Já tinha o banco antes da aba Montagem?** O `schema.sql` ganhou a tabela `tiras`. Rode o arquivo inteiro de novo no **SQL Editor**, do mesmo jeito. Sem ela, a aba avisa que não conseguiu ler as tiras e não deixa enviar.
O operador lê e grava as tiras (elas não têm preço); só os sócios apagam.

O que cada um vê:

| | Sócios | Operador |
|---|---|---|
| Hoje, Programação, Calendário, WIP, Buscar, Estoque, Montagem | ✔ | ✔ |
| Montagem: anexar PNG e usar sobras com peças de estoque | ✔ | — |
| Pedidos, Produtos, Clientes, Datas comemorativas, Financeiro, Máquinas e tempos | ✔ | — |

O bloqueio vale no próprio banco (RLS): mesmo que alguém tente ler as tabelas direto, o operador não recebe clientes, datas comerciais nem dados financeiros. O preço de venda fica numa tabela separada (`fin_vendas`) por isso.

## 3. Montagem do filme

1. **Tira de agora:** entra todo pedido aberto que ainda não foi impresso, do prazo mais perto para o mais longe. Pedido que já foi para o RIP volta só com as estampas que faltam: as que entraram depois, as marcadas com defeito ou as que saíram com o logo antigo, se ele foi trocado. Orçamento só entra depois do **Aprovar**. Quando algo muda, a aba mostra a diferença; ela só vale depois de **Aplicar**.
2. **SEM ARTE:** pedido feito à mão sem PNG trava o envio. Um sócio anexa o PNG, ou o pedido fica para a próxima tira.
3. **Enviar ao RIP:** trava a tira, conclui a etapa de arte e inicia a impressão dos pedidos na programação, reencaixando as outras operações já programadas. Depois disso a tira não muda mais: os arquivos saem sempre das posições salvas, e não saem se o logo mudou ou sumiu.
4. **Enviadas:** baixe cada pedaço pelo nome que aparece no RIP. **Falhou aqui** cria uma tira nova só do pedaço escolhido em diante e reserva o tempo dela na agenda da impressora. Se dois aparelhos enviarem ao mesmo tempo, o banco aceita só o primeiro e o outro recebe um aviso.
5. **Separação:** com todas as tiras do pedido marcadas como impressas (as reimpressões também), as estampas contadas e nenhuma faltando, ele segue sozinho para a prensa. **Defeito** tira a estampa estragada da conta e a põe na próxima tira.

**Formato de saída** (em Máquinas e tempos, sem mexer no código): DPI, tamanho máximo do pedaço, cor da faixa entre pedidos, espelhar e começo do nome do arquivo. O arquivo não tem meio-transparência: abaixo de 50% o ponto some, acima sai cheio. Assim o RIP não põe branco sob a borda; em troca, sombra suave e degradê que some no fundo ficam com corte seco, e a prévia já mostra assim. O padrão é PNG de 300 DPI com fundo transparente e pedaços de até 1 m. Ajuste quando souber como o RIP da T3170 recebe o branco. A mudança vale para as próximas tiras; as enviadas guardam o formato delas.
Ali também ficam a folga entre artes (10 mm, mínimo 6) e a largura máxima da estampa de M a XG (28,5 cm).

## 4. Gerar o app para instalar

```bash
# variáveis usadas abaixo
D="--dart-define=SUPABASE_URL=https://SEU-PROJETO.supabase.co --dart-define=SUPABASE_ANON_KEY=SUA_CHAVE_ANON"

flutter build apk $D          # Android: build/app/outputs/flutter-apk/app-release.apk
flutter build web $D          # Site: pasta build/web (publique em Netlify, Vercel, Firebase Hosting...)
flutter build windows $D      # Windows (rodar num PC com Windows)
flutter build macos $D        # Mac (rodar num Mac)
flutter build ipa $D          # iPhone (precisa de Mac e conta de desenvolvedor Apple)
```

## 5. Marca (nome, cores, fontes e logo)

Ainda não definidos. Para trocar:

1. **Nome e logo dentro do app:** edite o arquivo [`lib/brand.dart`](lib/brand.dart).
   **Cores e fontes:** ficam todas num só lugar, a classe `Tema` em [`lib/ui/theme.dart`](lib/ui/theme.dart). O visual atual é "street gráfico": fundo escuro, ciano, magenta e amarelo (as cores da tinta) só em destaques e situações, títulos em Anton e texto em Barlow (fontes livres, licença OFL, em `assets/fonts/`). Para trocar a fonte, coloque o arquivo em `assets/fonts/`, declare no `pubspec.yaml` e mude o nome em `Tema`.
   Para usar um logo em imagem, coloque o arquivo em `assets/brand/` (ex.: `assets/brand/logo.png`) e escreva o caminho em `logoAsset`.
2. **Nome embaixo do ícone:** `android/app/src/main/AndroidManifest.xml` (`android:label`), `ios/Runner/Info.plist` (`CFBundleDisplayName`), `web/index.html` (`<title>`) e `web/manifest.json`.
3. **Ícone do app:** coloque um PNG quadrado de 1024×1024 em `assets/brand/icone.png` e rode:

```bash
dart run flutter_launcher_icons   # depois de adicionar o pacote, veja abaixo
```

Para isso, adicione ao `pubspec.yaml`:

```yaml
dev_dependencies:
  flutter_launcher_icons: ^0.14.0

flutter_launcher_icons:
  image_path: assets/brand/icone.png
  android: true
  ios: true
  web: { generate: true }
  windows: { generate: true }
  macos: { generate: true }
```

## 6. Como o app está organizado

```
lib/
  brand.dart              marca (nome e logo)
  ui/theme.dart           tema: todas as cores e fontes
  config.dart             conexão com o Supabase
  main.dart               início do app
  core/                   regras de negócio, sem tela (testadas em test/)
    engine.dart           programação automática (blocos de 5 min, máquinas, atenção do operador, turno)
    montagem.dart         montagem do filme: itens, blocos, tira, pedaços, separação e histórico
    filme_png.dart        PNG de cada pedaço da tira, linha a linha
    compressor.dart       compressão do PNG (do sistema ou do navegador)
    sha256.dart           confere se o arquivo de um logo mudou
    mockup.dart           camiseta, logo, DPI e orçamento
    logo_proc.dart        fundo, limpeza e recorte do logo
    estoque.dart          saldos, reservas, faltas e baixa por pedido
    financeiro_calc.dart  custo, preço sugerido, lucro e retorno do investimento
    datas_comerciais.dart datas de Boituva e região, datas móveis (Páscoa, Dia das Mães...)
    documentos.dart       CPF/CNPJ, telefone, CEP
    marcos.dart           marcos do calendário e alertas
    frases.dart           frases motivacionais do operador
    models.dart           modelos de dados
  data/repo.dart          Supabase (nuvem) ou armazenamento local (demonstração)
  state/app_state.dart    estado do app e ações (programar, iniciar/concluir etapa...)
  state/montagem_state.dart  ações da montagem (aplicar, enviar, gerar, separar...)
  ui/                     telas
supabase/schema.sql       tabelas e regras de acesso do banco
```

Testes: `flutter test`.
