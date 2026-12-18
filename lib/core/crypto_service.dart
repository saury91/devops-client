import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

import 'machine.dart';

/// Binary-compatible replacement for the old Rust `crypto.rs`.
///
/// Layout: `0x02 | salt(16) | nonce(12) | ciphertext | gcm-tag(16)`
/// Key: Argon2id(secret = `systemUUID:username`, salt, m=19456 KiB, t=2, p=1, len=32)
class CryptoService {
  static const int formatV2 = 0x02;
  static const int saltSize = 16;
  static const int nonceSize = 12;
  static const int tagSize = 16;

  final String Function() _secretProvider;

  CryptoService({String Function()? secretProvider})
    : _secretProvider =
          secretProvider ??
          (() => '${Machine.systemUuid()}:${Machine.usernameForSecret()}');

  static final _aes = AesGcm.with256bits();
  static final _random = Random.secure();

  Uint8List _randomBytes(int n) {
    final out = Uint8List(n);
    for (var i = 0; i < n; i++) {
      out[i] = _random.nextInt(256);
    }
    return out;
  }

  Future<SecretKey> _deriveKey(List<int> salt) async {
    final argon = Argon2id(
      parallelism: 1,
      memory: 19456,
      iterations: 2,
      hashLength: 32,
    );
    return argon.deriveKey(
      secretKey: SecretKey(utf8.encode(_secretProvider())),
      nonce: salt,
    );
  }

  Future<Uint8List> encrypt(List<int> plaintext) async {
    final salt = _randomBytes(saltSize);
    final nonce = _randomBytes(nonceSize);
    final key = await _deriveKey(salt);
    final box = await _aes.encrypt(plaintext, secretKey: key, nonce: nonce);
    final out = BytesBuilder(copy: false)
      ..addByte(formatV2)
      ..add(salt)
      ..add(nonce)
      ..add(box.cipherText)
      ..add(box.mac.bytes);
    return out.toBytes();
  }

  Future<Uint8List> decrypt(List<int> data) async {
    if (data.isEmpty) throw const FormatException('empty data');
    if (data[0] != formatV2) {
      throw const FormatException('unsupported format version');
    }
    if (data.length < 1 + saltSize + nonceSize + tagSize) {
      throw const FormatException('data too short');
    }
    final salt = data.sublist(1, 1 + saltSize);
    final nonce = data.sublist(1 + saltSize, 1 + saltSize + nonceSize);
    final body = data.sublist(1 + saltSize + nonceSize);
    final cipherText = body.sublist(0, body.length - tagSize);
    final mac = body.sublist(body.length - tagSize);
    final key = await _deriveKey(salt);
    final clear = await _aes.decrypt(
      SecretBox(cipherText, nonce: nonce, mac: Mac(mac)),
      secretKey: key,
    );
    return Uint8List.fromList(clear);
  }

  Future<Uint8List?> tryDecrypt(List<int> data) async {
    try {
      return await decrypt(data);
    } catch (_) {
      return null;
    }
  }
}
