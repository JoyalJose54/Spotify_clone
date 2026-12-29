import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The password for All Songs. The user picks it on this PC, and only a hash of it is saved here,
/// so it is neither in the code nor readable from the app's files.
class LibraryLock {
  static const minLength = 4;
  static const _saltKey = 'library_lock_salt';
  static const _hashKey = 'library_lock_hash';

  static Future<bool> hasPassword() async => (await SharedPreferences.getInstance()).containsKey(_hashKey);

  static Future<void> setPassword(String password) async {
    final random = Random.secure();
    final salt = Uint8List.fromList(List.generate(16, (_) => random.nextInt(256)));
    final hash = await compute(hashPassword, (password, salt));
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_saltKey, base64Encode(salt));
    await prefs.setString(_hashKey, base64Encode(hash));
  }

  static Future<bool> isCorrect(String password) async {
    final prefs = await SharedPreferences.getInstance();
    final expected = base64Decode(prefs.getString(_hashKey) ?? '');
    final salt = base64Decode(prefs.getString(_saltKey) ?? '');
    final actual = await compute(hashPassword, (password, salt));
    if (expected.length != actual.length) return false;
    var difference = 0;
    for (var i = 0; i < actual.length; i++) {
      difference |= actual[i] ^ expected[i];
    }
    return difference == 0;
  }

  /// PBKDF2 with HMAC-SHA256, 120,000 rounds, 32 bytes: the same as the Android app.
  @visibleForTesting
  static Uint8List hashPassword((String, Uint8List) input) {
    final hmac = Hmac(sha256, utf8.encode(input.$1));
    var block = hmac.convert([...input.$2, 0, 0, 0, 1]).bytes;
    final result = Uint8List.fromList(block);
    for (var i = 1; i < 120000; i++) {
      block = hmac.convert(block).bytes;
      for (var j = 0; j < result.length; j++) {
        result[j] ^= block[j];
      }
    }
    return result;
  }
}
