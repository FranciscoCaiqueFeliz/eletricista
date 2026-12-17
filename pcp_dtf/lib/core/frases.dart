// Frases motivacionais da tela do operador. {nome} = primeiro nome do operador.
// Linguagem leve, sem palavrão, sem pressão abusiva e sem promessa de dinheiro.
import 'util.dart';

const Map<String, List<String>> kFrases = {
  'inicio': [
    'Bom dia é pra quem faz acontecer. Bora que bora, {nome}!',
    'Papo reto, {nome}: um passo de cada vez e o dia rende.',
    'Pega a visão: café tomado, prensa quente, o corre começa agora.',
    'O corre não para, mas é no capricho. Tamo junto, {nome}!',
    'Hoje é dia de subir de nível. Bora, {nome}!',
    'Começou o turno. Arrasta pra cima que hoje vai ser bom!',
    'Sem caô: cada peça bem feita é a nossa marca na rua.',
    'Foco, calma e capricho. É nóis, {nome}!',
    'Mais um dia pra mostrar trampo de respeito. Vamo que vamo!',
  ],
  'iniciar': [
    'Bora que bora!',
    'Agora é com você, {nome}. No capricho!',
    'Foco na missão, o resto é detalhe.',
    'Mão na massa. Tamo junto!',
    'Começou! Pega a visão e vai no seu ritmo.',
    'Vai com calma que sai perfeito.',
    'Partiu! Arrasta pra cima essa etapa.',
    'Sem pressa e sem caô: faz bem feito.',
    'Pode ir que essa é tua, {nome}.',
  ],
  'concluir': [
    'Feito! Subiu de nível, {nome}.',
    'Mais uma na conta. É nóis!',
    'Etapa concluída. Arrasta pra cima e bora pra próxima!',
    'Mandou bem, {nome}. Papo reto.',
    'Concluído no capricho. Tamo junto!',
    'Uma a menos na lista. O corre não para!',
    'Ficou top! Bora pra próxima.',
    'Check! Tá voando hoje, {nome}.',
    'É disso que eu tô falando! Próxima missão.',
  ],
  'pedido': [
    'Pedido pronto! O cliente vai ficar de cara, {nome}.',
    'Fechou o pedido! Isso aqui é trabalho de respeito.',
    'Mais um pedido no capricho. É nóis!',
    'Pedido finalizado. Subiu de nível, {nome}!',
    'Pronto pra entregar! Papo reto: ficou brabo.',
    'Missão cumprida nesse pedido. Tamo junto!',
    'Pedido na conta! Arrasta pra cima que vem mais.',
  ],
  'meta': [
    'Meta do dia batida! Arrasta pra cima, {nome}!',
    'Zerou a lista de hoje! Respeita o trampo.',
    'Dia fechado com chave de ouro. É nóis, {nome}!',
    'Tudo feito! Subiu de nível de vez.',
    'Bateu a meta, {nome}! Agora respira, você mereceu.',
    'Meta batida. Papo reto: hoje foi brabo!',
  ],
  'tarde': [
    'Reta final, {nome}! Segura o capricho até o fim.',
    'Fim de tarde chegando. Fecha bonito que amanhã tem mais.',
    'O turno tá acabando. Organiza a bancada e bora fechar o dia.',
    'O sol tá baixando e o corre tá em dia. Tamo junto!',
    'Última volta do dia. Sem caô, você mandou bem.',
    'Fim de tarde é hora de conferir tudo. Pega a visão!',
  ],
  'pesado': [
    'Dia puxado hoje, {nome}. Uma etapa de cada vez que dá bom.',
    'Lista grande? Calma: foco na próxima e o resto vem.',
    'Hoje o corre tá forte. Respira, organiza e bora.',
    'Dia cheio, mas a gente dá conta junto. Tamo junto, {nome}!',
    'Muita coisa? Pega a visão: prioridade primeiro, pausa na hora certa.',
    'Se apertar, chama um dos sócios. Aqui ninguém corre sozinho.',
  ],
  'vazio': [
    'Nada programado agora. Aproveita pra organizar a bancada, {nome}.',
    'Tela limpa! Hora boa pra conferir o estoque e o filme.',
    'Sem tarefa por enquanto. Dá um confere nas prensas e no material.',
    'Calmaria. Pega a visão com os sócios do que dá pra adiantar.',
    'Lista zerada por agora. Respira que já já chega mais.',
  ],
};

/// Frases do progresso de peças (prensagem).
const kFrasesProgresso = [
  'Compromisso é compromisso: bora!',
  'Uma de cada vez, no capricho.',
  'Tá rendendo! Segue o ritmo.',
  'Olho na peça e mão firme.',
];

int _hash(String s) {
  var h = 5381;
  for (final c in s.codeUnits) {
    h = ((h << 5) + h + c) & 0xffffffff;
  }
  return h;
}

/// Mesma frase o dia todo para a mesma categoria ([desloc] > 0 para variar).
String frase(String cat, String nomeCompleto, [int desloc = 0]) {
  final arr = kFrases[cat] ?? kFrases['inicio']!;
  final i = (_hash('${ymd(agoraMs())}|$cat') + desloc) % arr.length;
  final nome = nomeCompleto.trim().split(RegExp(r'\s+')).first;
  return arr[i].replaceAll('{nome}', nome.isEmpty ? 'Operador' : nome);
}

String saudacao() {
  final h = DateTime.now().hour;
  return h < 5 ? 'Boa noite' : h < 12 ? 'Bom dia' : h < 18 ? 'Boa tarde' : 'Boa noite';
}
