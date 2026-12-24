// O que as partes da montagem usam em comum: medidas na tela, aviso de "ocupado" e artes da prévia.
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/montagem.dart';
import '../../core/util.dart';
import '../../state/app_state.dart';
import '../theme.dart';

/// 9302 -> "9,30 m".
String metros(int mm) => '${((mm / 10).round() / 100).toStringAsFixed(2).replaceAll('.', ',')} m';
String cm(int mm) => nf(mm / 10, 1);
String plural(int n, String um, String varios) => '$n ${n == 1 ? um : varios}';
Color corAviso(AvisoDpi a) => switch (a) { AvisoDpi.ok => Tema.ok, AvisoDpi.amarelo => Tema.aviso, AvisoDpi.vermelho => Tema.ruim };

/// Peças de estoque do bloco: "4 Etiqueta, 1 Amostra". Vazio = nenhuma.
String sobrasDe(Bloco b) {
  final n = <int, int>{};
  for (final f in b.fileiras) {
    for (final p in f.pecas) {
      if (p.estoque) n[p.item] = (n[p.item] ?? 0) + 1;
    }
  }
  return [for (final e in n.entries) '${e.value} ${b.itens[e.key].nome.replaceFirst('Estoque: ', '')}'].join(', ');
}

/// Tarefa demorada em andamento. Vale mesmo se a pessoa trocar de aba e voltar.
final ocupadoMontagem = ValueNotifier<String?>(null);

/// Mostra [texto] e só então começa: na web o trabalho pesado divide a linha da tela, e o aviso precisa já estar pintado.
Future<T?> ocupar<T>(AppState s, String texto, Future<T> Function() f) async {
  if (ocupadoMontagem.value != null) return null;
  ocupadoMontagem.value = texto;
  try {
    await WidgetsBinding.instance.endOfFrame;
    await Future<void>.delayed(const Duration(milliseconds: 40));
    return await f();
  } on FormatException catch (e) {
    s.toast(e.message);
  } catch (_) {
    s.toast('Não deu certo agora. Confira a internet e tente de novo.');
  } finally {
    ocupadoMontagem.value = null;
  }
  return null;
}

/// null = desistiu ou o aparelho não abriu a escolha (o aviso já apareceu).
Future<PlatformFile?> escolherPng(AppState s) async {
  try {
    return await FilePicker.pickFile(type: FileType.custom, allowedExtensions: ['png']);
  } catch (_) {
    s.toast('Não foi possível abrir a escolha de arquivos.');
    return null;
  }
}

/// Escolhe um PNG e põe na estampa [i] do pedido, no lugar do que estiver lá.
Future<void> anexarPng(AppState s, String pedidoId, int i) async {
  final arq = await escolherPng(s);
  if (arq == null) return;
  await ocupar(s, 'Tratando a arte…', () async => s.anexarArte(pedidoId, i, await arq.readAsBytes(), arq.name));
}

/// Artes da prévia, em tamanho de tela. Só abre a que um trecho visível pedir.
class ArtesPrevia extends ChangeNotifier {
  static const _lado = 512, _maximo = 60;
  final _imagens = <String, ui.Image>{};
  final _abrindo = <String>{}, _falhas = <String>{};
  bool _fechada = false;

  ui.Image? de(String path) => _imagens[path];
  bool falhou(String path) => _falhas.contains(path);

  Future<void> pedir(AppState s, String path) async {
    if (_imagens.containsKey(path) || !_abrindo.add(path)) return;
    try {
      final b = await s.imagemArte(path);
      if (b == null) throw StateError('arquivo não encontrado');
      final codec = await ui.instantiateImageCodecWithSize(await ui.ImmutableBuffer.fromUint8List(b), getTargetSize: (w, h) {
        final f = math.min(1.0, _lado / math.max(w, h));
        return ui.TargetImageSize(width: math.max(1, (w * f).round()), height: math.max(1, (h * f).round()));
      });
      final im = (await codec.getNextFrame()).image;
      codec.dispose();
      if (_imagens.length >= _maximo) _imagens.remove(_imagens.keys.first);
      _imagens[path] = im;
      _falhas.remove(path);
    } catch (_) {
      _falhas.add(path); // tenta de novo quando o trecho voltar para a tela
    } finally {
      _abrindo.remove(path);
    }
    if (!_fechada) notifyListeners();
  }

  @override
  void dispose() {
    _fechada = true;
    super.dispose();
  }
}
