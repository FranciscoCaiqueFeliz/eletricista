import 'dart:js_interop';
import 'dart:typed_data';

import 'compressor.dart';

@JS('CompressionStream')
extension type _Cs._(JSObject _) implements JSObject {
  external _Cs(String formato);
  external _Saida get readable;
  external _Entrada get writable;
}

extension type _Entrada._(JSObject _) implements JSObject {
  external _Escritor getWriter();
}

extension type _Escritor._(JSObject _) implements JSObject {
  external JSPromise<JSAny?> write(JSUint8Array b);
  external JSPromise<JSAny?> close();
}

extension type _Saida._(JSObject _) implements JSObject {
  external _Leitor getReader();
}

extension type _Leitor._(JSObject _) implements JSObject {
  external JSPromise<_Lido> read();
}

extension type _Lido._(JSObject _) implements JSObject {
  external bool get done;
  external JSUint8Array? get value;
}

Compressor criar() => _Web();

class _Web implements Compressor {
  final _Escritor _w;
  final Future<List<Uint8List>> _saida;
  _Web._(this._w, this._saida);
  factory _Web() {
    final cs = _Cs('deflate'); // zlib, o formato do PNG
    return _Web._(cs.writable.getWriter(), _ler(cs.readable.getReader()));
  }

  static Future<List<Uint8List>> _ler(_Leitor r) async {
    final out = <Uint8List>[];
    while (true) {
      final x = await r.read().toDart;
      if (x.done) return out;
      out.add(x.value!.toDart);
    }
  }

  @override
  Future<void> add(Uint8List b) => _w.write(Uint8List.fromList(b).toJS).toDart; // cópia: quem chama reaproveita o buffer

  @override
  Future<List<Uint8List>> fim() async {
    await _w.close().toDart;
    return _saida;
  }
}
