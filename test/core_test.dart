import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:devops_client/core/crypto_service.dart';
import 'package:devops_client/core/models.dart';

void main() {
  test('crypto format is 0x02 and roundtrips', () async {
    final crypto = CryptoService(secretProvider: () => 'uuid:user');
    const plain = '{"token":"abc"}';
    final encrypted = await crypto.encrypt(utf8.encode(plain));
    expect(encrypted.first, CryptoService.formatV2);
    expect(encrypted.length, 1 + 16 + 12 + plain.length + 16);
    final clear = await crypto.decrypt(encrypted);
    expect(utf8.decode(clear), '{"token":"abc"}');
  });

  test('crypto rejects tampered ciphertext', () async {
    final crypto = CryptoService(secretProvider: () => 'uuid:user');
    final encrypted = await crypto.encrypt(utf8.encode('secret'));
    encrypted[encrypted.length - 1] ^= 0xFF;
    expect(await crypto.tryDecrypt(encrypted), isNull);
  });

  test('AppConfig keeps the legacy snake_case JSON shape', () {
    final cfg = AppConfig(
      serverUrl: 'https://example.test',
      token: 't',
      loginAt: '2026-01-01 00:00:00',
      username: 'u',
      password: 'p',
      nickname: 'n',
      language: 'zh',
    );
    final json = cfg.toJson();
    expect(json.keys.toList(), [
      'server_url',
      'token',
      'login_at',
      'username',
      'password',
      'nickname',
      'language',
    ]);
    final restored = AppConfig.fromJson(json);
    expect(restored.serverUrl, cfg.serverUrl);
    expect(restored.language, cfg.language);
  });
}
