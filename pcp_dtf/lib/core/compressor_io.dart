import 'dart:io';
import 'dart:typed_data';

import 'compressor.dart';

Compressor criar() => _Io();

class _Io implements Compressor {
  final _f = RawZLibFilter.deflateFilter(level: 4);
  final _out = <Uint8List>[];

  void _tira({bool fim = false}) {
    for (var b = _f.processed(flush: fim, end: fim); b != null; b = _f.processed(flush: fim, end: fim)) {
      _out.add(Uint8List.fromList(b));
    }
  }

  @override
  Future<void> add(Uint8List b) async {
    _f.process(b, 0, b.length);
    _tira();
  }

  @override
  Future<List<Uint8List>> fim() async {
    _tira(fim: true);
    return _out;
  }
}
