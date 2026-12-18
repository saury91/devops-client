import 'dart:convert';
import 'dart:io';

import 'paths.dart';
import 'crypto_service.dart';
import 'models.dart';
import 'machine.dart';

/// Encrypted config store plus the rolling `error.log`, both living in
/// `~/.devops-client` so existing installations keep working.
class ConfigService {
  static const int logMaxBytes = 1024 * 1024;
  static const List<String> supportedLanguages = ['zh', 'en'];

  final String dir;
  final CryptoService crypto;

  ConfigService({String? dir, CryptoService? crypto})
    : dir = dir ?? AppPaths.dir(),
      crypto = crypto ?? CryptoService();

  String get _configPath => '$dir${Platform.pathSeparator}config.json';
  String get errorLogPath => '$dir${Platform.pathSeparator}error.log';

  void _restrictDir(String path) {
    if (Platform.isWindows) return;
    try {
      Process.runSync('chmod', ['700', path]);
    } catch (_) {}
  }

  void _restrictFile(String path) {
    if (Platform.isWindows) return;
    try {
      Process.runSync('chmod', ['600', path]);
    } catch (_) {}
  }

  Future<AppConfig?> load() async {
    final file = File(_configPath);
    List<int> bytes;
    try {
      if (!await file.exists()) return null;
      bytes = await file.readAsBytes();
    } catch (e) {
      logError('load_config', 'read failed: $e');
      return null;
    }
    List<int>? clear;
    try {
      clear = await crypto.tryDecrypt(bytes);
    } catch (e) {
      logError('load_config', 'decrypt failed: $e');
      return null;
    }
    if (clear == null) {
      logError('load_config', 'decrypt failed: invalid ciphertext or key');
      return null;
    }
    try {
      final decoded = jsonDecode(utf8.decode(clear));
      if (decoded is! Map) {
        throw const FormatException('config root is not an object');
      }
      return AppConfig.fromJson(decoded.cast<String, dynamic>());
    } catch (e) {
      logError('load_config', 'json parse failed: $e');
      return null;
    }
  }

  Future<void> save(AppConfig config) async {
    if (config.language.isNotEmpty &&
        !supportedLanguages.contains(config.language)) {
      final m =
          "Unsupported language '${config.language}'. Supported: $supportedLanguages";
      logError('save_config', m);
      throw Exception(m);
    }
    try {
      await Directory(dir).create(recursive: true);
      _restrictDir(dir);
    } catch (e) {
      logError('save_config', 'Failed to create config dir: $e');
      rethrow;
    }
    final plain = utf8.encode(jsonEncode(config.toJson()));
    final encrypted = await crypto.encrypt(plain);
    try {
      await File(_configPath).writeAsBytes(encrypted, flush: true);
      _restrictFile(_configPath);
    } catch (e) {
      logError('save_config', 'Failed to write config: $e');
      rethrow;
    }
  }

  /// Append a line to `error.log` (synchronous so panic/global error hooks work).
  void logError(String context, String detail) {
    try {
      final d = Directory(dir);
      if (!d.existsSync()) d.createSync(recursive: true);
      final file = File(errorLogPath);
      if (file.existsSync() && file.lengthSync() >= logMaxBytes) {
        final backup = File('$dir${Platform.pathSeparator}error.log.1');
        try {
          if (backup.existsSync()) backup.deleteSync();
        } catch (_) {}
        try {
          file.renameSync(backup.path);
        } catch (_) {}
      }
      final secs = DateTime.now().millisecondsSinceEpoch ~/ 1000;
      file.writeAsStringSync(
        '[$secs] $context: $detail\n',
        mode: FileMode.append,
      );
    } catch (_) {}
  }

  /// Read the last [maxBytes] bytes of `error.log` (empty string when missing).
  String readErrorLogTail(int maxBytes) {
    final file = File(errorLogPath);
    if (!file.existsSync()) return '';
    try {
      final bytes = file.readAsBytesSync();
      final start = bytes.length > maxBytes ? bytes.length - maxBytes : 0;
      return utf8.decode(bytes.sublist(start), allowMalformed: true);
    } catch (e) {
      logError('read_error_log', '$e');
      return '';
    }
  }
}

/// Convenience factory used by tests and UI to build the default service stack.
ConfigService createConfigService({String? dir, String? machineSecret}) {
  final crypto = CryptoService(
    secretProvider: machineSecret == null ? null : () => machineSecret,
  );
  return ConfigService(dir: dir, crypto: crypto);
}

String defaultMachineSecret() =>
    '${Machine.systemUuid()}:${Machine.usernameForSecret()}';
