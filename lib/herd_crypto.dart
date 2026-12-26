import 'dart:convert';
import 'dart:math';

import 'package:cryptography/cryptography.dart';
import 'package:crypto/crypto.dart' as hash;

/// Lowercase, no spaces or dashes, so "K7M2-QX9R" and "k7m2qx9r" are the same herd.
String normalizeCode(String code) =>
    code.toLowerCase().replaceAll(RegExp(r'[\s\-]'), '');

const _codeAlphabet =
    'abcdefghjkmnpqrstuvwxyz23456789'; // no look-alikes: i l o 0 1

/// A random code that is safe to use with live locations (about 59 bits).
String generateHerdCode([Random? rng]) {
  final r = rng ?? Random.secure();
  final chars = List.generate(
    12,
    (_) => _codeAlphabet[r.nextInt(_codeAlphabet.length)],
  );
  return '${chars.sublist(0, 4).join()}-${chars.sublist(4, 8).join()}-${chars.sublist(8).join()}'
      .toUpperCase();
}

/// Rough check used only to warn people. Short or all-letter codes are guessable.
bool isWeakCode(String code) {
  final c = normalizeCode(code);
  if (c.length < 10) return true;
  return !RegExp(r'[0-9]').hasMatch(c) && c.length < 14;
}

/// Everything the relay needs, derived from the herd code, so the server only ever
/// sees a room id and sealed blobs. Its privacy is only as strong as the code: a guessable
/// code can be guessed (each guess costs a full key derivation, which slows but does not stop it).
class HerdCrypto {
  HerdCrypto._(this._key, this.room);
  final SecretKey _key;

  /// Opaque room id for the relay server.
  final String room;

  static const int _iterations = 60000;
  static final _aes = AesGcm.with256bits();

  static Future<HerdCrypto> derive(String code) async {
    final pbkdf2 = Pbkdf2(
      macAlgorithm: Hmac.sha256(),
      iterations: _iterations,
      bits: 512,
    );
    final out = await (await pbkdf2.deriveKeyFromPassword(
      password: normalizeCode(code),
      nonce: utf8.encode('herd-instinct-e2e-v1'),
    )).extractBytes();
    final key = SecretKey(out.sublist(0, 32));
    final room = hash.sha256.convert(out.sublist(32)).toString();
    return HerdCrypto._(key, room);
  }

  /// JSON -> base64(nonce + ciphertext + tag).
  Future<String> seal(Map<String, dynamic> message) async {
    final box = await _aes.encrypt(
      utf8.encode(jsonEncode(message)),
      secretKey: _key,
    );
    return base64Encode(box.concatenation());
  }

  /// Returns null if the blob is damaged, forged, or from another herd.
  Future<Map<String, dynamic>?> open(String sealed) async {
    try {
      final box = SecretBox.fromConcatenation(
        base64Decode(sealed),
        nonceLength: 12,
        macLength: 16,
      );
      final clear = await _aes.decrypt(box, secretKey: _key);
      return jsonDecode(utf8.decode(clear)) as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
  }
}
