import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as sync_crypto;
import 'package:cryptography/cryptography.dart';

import 'config_service.dart';
import 'crypto_service.dart';
import 'machine.dart';

class DeviceIdentity {
  final String fingerprint;
  final String publicKey;
  final Uint8List seed;
  const DeviceIdentity({
    required this.fingerprint,
    required this.publicKey,
    required this.seed,
  });
}

/// Reads/writes `device.key` in the same format as the Rust client:
/// JSON `{"seed": base64url-nopad, "pub": base64url-nopad}`, encrypted with
/// the machine-bound AES-GCM format (legacy plaintext files are migrated).
class IdentityService {
  static final _ed25519 = Ed25519();
  static final _random = Random.secure();
  static const String buildVersion = '0.2.0';

  final ConfigService configService;
  final String dir;
  final CryptoService crypto;

  DeviceIdentity? _cached;
  Uint8List? _unpersistedKeyFile;

  IdentityService({
    required this.configService,
    String? dir,
    CryptoService? crypto,
  }) : dir = dir ?? configService.dir,
       crypto = crypto ?? configService.crypto;

  String get _keyPath => '$dir${Platform.pathSeparator}device.key';

  static String b64u(List<int> bytes) =>
      base64Url.encode(bytes).replaceAll('=', '');

  static Uint8List b64uDecode(String s) {
    final normalized = s.replaceAll('-', '+').replaceAll('_', '/');
    final padded = normalized + '=' * ((4 - normalized.length % 4) % 4);
    return base64.decode(padded);
  }

  Future<Uint8List> _pubFromSeed(Uint8List seed) async {
    final pair = await _ed25519.newKeyPairFromSeed(seed);
    final pub = await pair.extractPublicKey();
    return Uint8List.fromList(pub.bytes);
  }

  /// Decode a key payload (plaintext JSON), verifying that `pub` matches `seed`.
  Future<Uint8List?> _decodeKeyFile(
    List<int> plain, {
    required Uint8List seedOut,
    required Uint8List pubOut,
  }) async {
    try {
      final decoded = jsonDecode(utf8.decode(plain));
      if (decoded is! Map) return null;
      final seedStr = decoded['seed'];
      final pubStr = decoded['pub'];
      if (seedStr is! String || pubStr is! String) return null;
      final seed = b64uDecode(seedStr);
      final pub = b64uDecode(pubStr);
      if (seed.length != 32 || pub.length != 32) return null;
      final derived = await _pubFromSeed(seed);
      var equal = true;
      for (var i = 0; i < 32; i++) {
        if (derived[i] != pub[i]) equal = false;
      }
      if (!equal) return null;
      seedOut.setAll(0, seed);
      pubOut.setAll(0, pub);
      return seed;
    } catch (_) {
      return null;
    }
  }

  Future<bool> _isRestorable(List<int> data) async {
    List<int> plain;
    final decrypted = await crypto.tryDecrypt(data);
    plain = decrypted ?? data;
    final seed = Uint8List(32);
    final pub = Uint8List(32);
    return (await _decodeKeyFile(plain, seedOut: seed, pubOut: pub)) != null;
  }

  Future<Uint8List> _writeKeyFile(List<int> data) async {
    try {
      await Directory(dir).create(recursive: true);
      if (!Platform.isWindows) {
        try {
          Process.runSync('chmod', ['700', dir]);
        } catch (_) {}
      }
      await File(_keyPath).writeAsBytes(data, flush: true);
      if (!Platform.isWindows) {
        try {
          Process.runSync('chmod', ['600', _keyPath]);
        } catch (_) {}
      }
    } catch (e) {
      configService.logError('fingerprint', 'failed to write device.key: $e');
    }
    return Uint8List.fromList(data);
  }

  Future<DeviceIdentity> getOrCreate() async {
    final cached = _cached;
    if (cached != null) return cached;

    final keyFile = File(_keyPath);
    final seed = Uint8List(32);
    final pub = Uint8List(32);
    var haveKey = false;
    var wasEncrypted = false;

    if (await keyFile.exists()) {
      try {
        final data = await keyFile.readAsBytes();
        final decrypted = await crypto.tryDecrypt(data);
        final plain = decrypted ?? data;
        wasEncrypted = decrypted != null;
        haveKey =
            (await _decodeKeyFile(plain, seedOut: seed, pubOut: pub)) != null;
      } catch (e) {
        configService.logError('fingerprint', 'read device.key failed: $e');
      }
    }

    if (!haveKey) {
      // Keep a backup of an unreadable/corrupt key file before replacing it.
      if (await keyFile.exists()) {
        try {
          final bak = '$dir${Platform.pathSeparator}device.key.bak';
          await File(_keyPath).copy(bak);
          if (!Platform.isWindows) {
            try {
              Process.runSync('chmod', ['600', bak]);
            } catch (_) {}
          }
        } catch (_) {}
      }
      for (var i = 0; i < 32; i++) {
        seed[i] = _random.nextInt(256);
      }
      final derived = await _pubFromSeed(seed);
      pub.setAll(0, derived);
      final json = jsonEncode({'seed': b64u(seed), 'pub': b64u(pub)});
      try {
        final encrypted = await crypto.encrypt(utf8.encode(json));
        _unpersistedKeyFile = encrypted;
        await _writeKeyFile(encrypted);
      } catch (e) {
        // Never persist a plaintext private seed: keep this identity in memory
        // for the lifetime of the process instead.
        configService.logError(
          'fingerprint',
          'device key not persisted: encryption unavailable: $e',
        );
        _unpersistedKeyFile = Uint8List.fromList(utf8.encode(json));
      }
    } else if (!wasEncrypted) {
      // Migrate legacy plaintext device.key to encrypted storage once.
      final json = jsonEncode({'seed': b64u(seed), 'pub': b64u(pub)});
      try {
        final encrypted = await crypto.encrypt(utf8.encode(json));
        _unpersistedKeyFile = encrypted;
        await _writeKeyFile(encrypted);
      } catch (e) {
        configService.logError(
          'fingerprint',
          'failed to migrate device key: $e',
        );
      }
    }

    final pubB64 = b64u(pub);
    final raw = '${Machine.systemUuid()}/${Machine.hostname()}/$pubB64';
    final digest = sync_crypto.sha256.convert(utf8.encode(raw)).toString();
    final result = DeviceIdentity(
      fingerprint: digest,
      publicKey: pubB64,
      seed: seed,
    );
    _cached = result;
    return result;
  }

  /// Raw device.key file encoded as standard Base64 (same as Rust export_device_key).
  Future<String> exportKeyBase64() async {
    try {
      final data = await File(_keyPath).readAsBytes();
      return base64.encode(data);
    } catch (_) {
      final mem = _unpersistedKeyFile;
      if (mem != null) return base64.encode(mem);
      rethrow;
    }
  }

  /// Restore from Base64 payload; validates before overwriting and returns the
  /// refreshed identity (fingerprint changes with the key).
  Future<DeviceIdentity> importKeyBase64(String b64) async {
    List<int> data;
    try {
      data = base64.decode(b64.trim());
    } catch (e) {
      throw const FormatException('Invalid base64');
    }
    if (!await _isRestorable(data)) {
      throw const FormatException('Not a usable device key');
    }
    try {
      await Directory(dir).create(recursive: true);
    } catch (_) {}
    final keyFile = File(_keyPath);
    if (await keyFile.exists()) {
      try {
        await keyFile.copy('$dir${Platform.pathSeparator}device.key.bak');
      } catch (_) {}
    }
    await _writeKeyFile(data);
    _cached = null;
    return getOrCreate();
  }
}
