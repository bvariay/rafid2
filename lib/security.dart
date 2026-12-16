import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

/// Salted PBKDF2-HMAC-SHA256 hashing for user PINs. Only the hash is stored.
class PinHash {
  static const int _iterations = 20000;

  static String _hex(List<int> bytes) =>
      bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();

  static Uint8List _unhex(String s) =>
      Uint8List.fromList([for (var i = 0; i + 1 < s.length; i += 2) int.parse(s.substring(i, i + 2), radix: 16)]);

  static Uint8List _pbkdf2(String password, Uint8List salt, int iterations) {
    final hmac = Hmac(sha256, utf8.encode(password));
    var u = Uint8List.fromList(hmac.convert([...salt, 0, 0, 0, 1]).bytes);
    final out = Uint8List.fromList(u);
    for (var i = 1; i < iterations; i++) {
      u = Uint8List.fromList(hmac.convert(u).bytes);
      for (var j = 0; j < out.length; j++) {
        out[j] ^= u[j];
      }
    }
    return out;
  }

  static String create(String pin) {
    final rnd = Random.secure();
    final salt = Uint8List.fromList(List.generate(16, (_) => rnd.nextInt(256)));
    return 'p1:$_iterations:${_hex(salt)}:${_hex(_pbkdf2(pin, salt, _iterations))}';
  }

  static bool verify(String pin, String stored) {
    if (pin.isEmpty) return false;
    final parts = stored.split(':');
    if (parts.length != 4 || parts[0] != 'p1') return false;
    final iterations = int.tryParse(parts[1]);
    if (iterations == null) return false;
    final expected = _unhex(parts[3]);
    final actual = _pbkdf2(pin, _unhex(parts[2]), iterations);
    if (expected.length != actual.length) return false;
    var diff = 0;
    for (var i = 0; i < expected.length; i++) {
      diff |= expected[i] ^ actual[i];
    }
    return diff == 0;
  }
}
