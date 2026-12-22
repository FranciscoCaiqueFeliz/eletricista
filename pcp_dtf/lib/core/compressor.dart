// Compressão zlib em fluxo, com o que o sistema já tem: dart:io no aparelho, CompressionStream no navegador.
import 'dart:typed_data';

import 'compressor_web.dart' if (dart.library.io) 'compressor_io.dart' as impl;

abstract class Compressor {
  factory Compressor() => impl.criar();
  Future<void> add(Uint8List b);

  /// Fecha e devolve tudo o que foi comprimido.
  Future<List<Uint8List>> fim();
}
