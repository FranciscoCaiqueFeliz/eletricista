// SHA-256 (FIPS 180-4), para saber se o arquivo de um logo mudou. Só operações de 32 bits: dá igual no navegador.
import 'dart:typed_data';

const _k = [
  0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5, 0xd807aa98, 0x12835b01, 0x243185be, //
  0x550c7dc3, 0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174, 0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa,
  0x5cb0a9dc, 0x76f988da, 0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967, 0x27b70a85,
  0x2e1b2138, 0x4d2c6dfc, 0x53380d13, 0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85, 0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3,
  0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070, 0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f,
  0x682e6ff3, 0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208, 0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2,
];

String sha256Hex(Uint8List dados) {
  const m = 0xffffffff;
  final h = Uint32List.fromList([0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a, 0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19]);
  final w = Uint32List(64), n = dados.length;
  int gira(int x, int r) => ((x >>> r) | (x << (32 - r))) & m;

  void bloco(Uint8List d, int o) {
    for (var i = 0; i < 16; i++, o += 4) {
      w[i] = d[o] << 24 | d[o + 1] << 16 | d[o + 2] << 8 | d[o + 3];
    }
    for (var i = 16; i < 64; i++) {
      final x = w[i - 15], y = w[i - 2];
      w[i] = (w[i - 16] + (gira(x, 7) ^ gira(x, 18) ^ (x >>> 3)) + w[i - 7] + (gira(y, 17) ^ gira(y, 19) ^ (y >>> 10))) & m;
    }
    var a = h[0], b = h[1], c = h[2], e = h[4], f = h[5], g = h[6], dd = h[3], hh = h[7];
    for (var i = 0; i < 64; i++) {
      final t1 = hh + (gira(e, 6) ^ gira(e, 11) ^ gira(e, 25)) + ((e & f) ^ ((~e & m) & g)) + _k[i] + w[i];
      final t2 = (gira(a, 2) ^ gira(a, 13) ^ gira(a, 22)) + ((a & b) ^ (a & c) ^ (b & c));
      hh = g;
      g = f;
      f = e;
      e = (dd + t1) & m;
      dd = c;
      c = b;
      b = a;
      a = (t1 + t2) & m;
    }
    for (final (i, v) in [a, b, c, dd, e, f, g, hh].indexed) {
      h[i] = (h[i] + v) & m;
    }
  }

  final cheios = n ~/ 64;
  for (var i = 0; i < cheios; i++) {
    bloco(dados, i * 64);
  }
  // fim: 0x80, zeros e o tamanho em bits (64 bits)
  final resto = n - cheios * 64, fim = Uint8List(resto < 56 ? 64 : 128);
  fim.setRange(0, resto, dados, cheios * 64);
  fim[resto] = 0x80;
  ByteData.sublistView(fim)
    ..setUint32(fim.length - 8, n ~/ 0x20000000)
    ..setUint32(fim.length - 4, (n % 0x20000000) * 8);
  for (var i = 0; i < fim.length; i += 64) {
    bloco(fim, i);
  }
  return [for (final x in h) x.toRadixString(16).padLeft(8, '0')].join();
}
