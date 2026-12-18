import 'dart:convert';
import 'dart:io';

/// Machine / OS identity helpers.
///
/// The exact shell probes are kept in sync with the previous Rust client
/// because `config.json` and `device.key` keys are derived from
/// `system_uuid:username`, and the device fingerprint includes `hostname`.
class Machine {
  static String? _uuid;
  static Map<String, dynamic>? _hardware;
  static const _clientVersion = '0.2.0';

  static Future<String> _sh(
    String command, {
    Duration timeout = const Duration(seconds: 6),
  }) async {
    try {
      final r = await Process.run(
        'sh',
        ['-c', command],
        stdoutEncoding: utf8,
        stderrEncoding: utf8,
      ).timeout(timeout);
      if (r.exitCode == 0) return (r.stdout as String).trim();
    } catch (_) {}
    return '';
  }

  static String systemUuid() {
    final cached = _uuid;
    if (cached != null) return cached;
    final id = (_syncUuid() ?? 'unknown').trim();
    _uuid = id.isEmpty ? 'unknown' : id;
    return _uuid!;
  }

  static String? _syncUuid() {
    if (Platform.isMacOS) {
      try {
        final r = Process.runSync('sh', [
          '-c',
          'system_profiler SPHardwareDataType 2>/dev/null | awk \'/Hardware UUID/{print \$NF}\'',
        ]).stdout.toString().trim();
        if (r.isNotEmpty) return r;
      } catch (_) {}
    } else if (Platform.isWindows) {
      try {
        final r = Process.runSync('reg', [
          'query',
          r'HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Cryptography',
          '/v',
          'MachineGuid',
        ]);
        final out = r.stdout.toString();
        for (final line in const LineSplitter().convert(out)) {
          if (line.contains('REG_SZ')) {
            final guid = line.split('REG_SZ').last.trim();
            if (guid.isNotEmpty) return guid;
          }
        }
      } catch (_) {}
      try {
        final r = Process.runSync('wmic', ['csproduct', 'get', 'uuid']);
        final lines = const LineSplitter().convert(r.stdout.toString());
        if (lines.length > 1 && lines[1].trim().isNotEmpty) {
          return lines[1].trim();
        }
      } catch (_) {}
    } else if (Platform.isLinux) {
      try {
        final f = File('/etc/machine-id');
        if (f.existsSync()) {
          final id = f.readAsStringSync().trim();
          if (id.length >= 32) return id;
        }
      } catch (_) {}
      try {
        final r = Process.runSync('sh', [
          '-c',
          'cat /sys/class/dmi/id/product_uuid 2>/dev/null || dmidecode -s system-uuid 2>/dev/null',
        ]);
        final s = r.stdout.toString().trim();
        if (s.isNotEmpty) return s;
      } catch (_) {}
    }
    return null;
  }

  static String hostname() {
    try {
      final h = Platform.localHostname.trim();
      if (h.isNotEmpty) return h;
    } catch (_) {}
    return Platform.environment['HOSTNAME'] ?? '';
  }

  /// Username input used by the config encryption key derivation (matches Rust).
  static String usernameForSecret() {
    final env = Platform.environment;
    return env['USER'] ?? env['USERNAME'] ?? env['LOGNAME'] ?? 'devops-user';
  }

  static String username() =>
      Platform.environment['USER'] ??
      Platform.environment['USERNAME'] ??
      Platform.environment['LOGNAME'] ??
      '';

  static String osName() {
    if (Platform.isMacOS) return 'macOS';
    if (Platform.isWindows) return 'Windows';
    if (Platform.isLinux) return 'Linux';
    return Platform.operatingSystem;
  }

  static String osVersionSync() {
    if (Platform.isMacOS) {
      try {
        final r = Process.runSync('sw_vers', ['-productVersion']);
        final s = r.stdout.toString().trim();
        if (s.isNotEmpty) return s;
      } catch (_) {}
    } else if (Platform.isWindows) {
      try {
        final r = Process.runSync('wmic', ['os', 'get', 'Version']);
        final lines = const LineSplitter().convert(r.stdout.toString());
        if (lines.length > 1 && lines[1].trim().isNotEmpty) {
          return lines[1].trim();
        }
      } catch (_) {}
      try {
        final r = Process.runSync('cmd', ['/c', 'ver']);
        final s = r.stdout.toString().trim();
        final m = RegExp(r'\[Version ([\d.]+)\]').firstMatch(s);
        if (m != null) return m.group(1)!;
      } catch (_) {}
    } else if (Platform.isLinux) {
      try {
        for (final line in File('/etc/os-release').readAsLinesSync()) {
          if (line.startsWith('PRETTY_NAME=')) {
            return line
                .substring('PRETTY_NAME='.length)
                .trim()
                .replaceAll('"', '');
          }
        }
      } catch (_) {}
    }
    return Platform.operatingSystem;
  }

  static String clientVersion() => _clientVersion;

  /// Collect hardware info (same keys as the old Rust implementation).
  static Future<Map<String, dynamic>> hardwareInfo() async {
    final cached = _hardware;
    if (cached != null) return cached;
    final info = <String, dynamic>{
      'hostname': hostname(),
      'os': osName(),
      'osVersion': osVersionSync(),
      'clientVersion': _clientVersion,
    };

    if (Platform.isMacOS) {
      final results = await Future.wait([
        _sh(
          "system_profiler SPHardwareDataType 2>/dev/null | awk '/Serial Number/{print \$NF}'",
        ),
        _sh('sysctl -n hw.model'),
        _sh('sysctl -n machdep.cpu.brand_string'),
        _sh('sysctl -n hw.memsize'),
        _sh("df -h / | tail -1 | awk '{print \$2\", \"\$4\" free\"}'"),
        _sh(
          "system_profiler SPDisplaysDataType 2>/dev/null | awk '/Chipset Model/{s=\$0} /VRAM/{print s\", \"\$0; s=\"\"}'",
        ),
      ]);
      if (results[0].isNotEmpty) info['serial'] = results[0];
      if (results[1].isNotEmpty) info['model'] = results[1];
      if (results[2].isNotEmpty) info['cpu'] = results[2];
      final bytes = int.tryParse(results[3]) ?? 0;
      if (bytes > 0) info['memory'] = '${bytes ~/ (1024 * 1024 * 1024)} GB';
      if (results[4].isNotEmpty) info['disk'] = results[4];
      if (results[5].isNotEmpty) info['gpu'] = results[5];
    } else if (Platform.isWindows) {
      String second(String cmd, List<String> args) {
        try {
          final r = Process.runSync(cmd, args, runInShell: false);
          final lines = const LineSplitter().convert(r.stdout.toString());
          if (lines.length > 1) return lines[1].trim();
        } catch (_) {}
        return '';
      }

      final serial = second('wmic', ['bios', 'get', 'serialnumber']);
      if (serial.isNotEmpty) info['serial'] = serial;
      final model = second('wmic', ['computersystem', 'get', 'model']);
      if (model.isNotEmpty) info['model'] = model;
      final cpu = second('wmic', ['cpu', 'get', 'name']);
      if (cpu.isNotEmpty) info['cpu'] = cpu;
      final mem = second('wmic', [
        'computersystem',
        'get',
        'TotalPhysicalMemory',
      ]);
      final memBytes = int.tryParse(mem) ?? 0;
      if (memBytes > 0) {
        info['memory'] = '${memBytes ~/ (1024 * 1024 * 1024)} GB';
      }
      final disk = second('wmic', [
        'logicaldisk',
        "where",
        "DeviceID='C:'",
        'get',
        'Size,FreeSpace',
      ]);
      final parts = disk.split(RegExp(r'\s+'));
      if (parts.length >= 2) {
        final free = int.tryParse(parts[0]) ?? 0;
        final total = int.tryParse(parts[1]) ?? 0;
        if (total > 0) {
          info['disk'] =
              '${total ~/ (1024 * 1024 * 1024)} GB, ${free ~/ (1024 * 1024 * 1024)} GB free';
        }
      }
      final gpu = second('wmic', [
        'path',
        'win32_videocontroller',
        'get',
        'name',
      ]);
      if (gpu.isNotEmpty) info['gpu'] = gpu;
    } else if (Platform.isLinux) {
      final results = await Future.wait([
        _sh(
          "cat /sys/class/dmi/id/product_serial 2>/dev/null || dmidecode -s system-serial-number 2>/dev/null",
        ),
        _sh(
          "cat /sys/class/dmi/id/product_name 2>/dev/null || dmidecode -s system-product-name 2>/dev/null",
        ),
        _sh("cat /proc/cpuinfo | grep 'model name' | head -1 | cut -d: -f2"),
        _sh("free -h | grep Mem | awk '{print \$2}'"),
        _sh("df -h / | tail -1 | awk '{print \$2\", \"\$4\" free\"}'"),
        _sh(
          "lspci 2>/dev/null | grep -iE 'vga|3d|display' | head -1 | cut -d: -f3-",
        ),
      ]);
      if (results[0].isNotEmpty) info['serial'] = results[0];
      if (results[1].isNotEmpty) info['model'] = results[1];
      info['cpu'] = results[2].trim();
      if (results[3].isNotEmpty) info['memory'] = results[3];
      if (results[4].isNotEmpty) info['disk'] = results[4];
      if (results[5].isNotEmpty) info['gpu'] = results[5];
    }
    _hardware = info;
    return info;
  }

  static Future<String> hardwareInfoJson() async =>
      jsonEncode(await hardwareInfo());

  /// Best-effort system language detection; defaults to Chinese like before.
  static String detectLang() {
    final env = Platform.environment;
    String? raw;
    for (final k in [
      'LANG',
      'LC_ALL',
      'LC_MESSAGES',
      'AppleLocale',
      'LANGUAGE',
    ]) {
      final v = env[k];
      if (v != null && v.isNotEmpty) {
        raw = v;
        break;
      }
    }
    if (Platform.isWindows) {
      try {
        final r = Process.runSync('powershell', [
          '-NoProfile',
          '-Command',
          '(Get-Culture).Name',
        ]);
        final s = r.stdout.toString().trim();
        if (s.isNotEmpty) raw ??= s;
      } catch (_) {}
    }
    raw ??= Platform.localeName;
    final lower = raw.toLowerCase();
    if (lower.startsWith('zh') ||
        lower.contains('zh_cn') ||
        lower.contains('zh-hans')) {
      return 'zh';
    }
    if (lower.startsWith('en') ||
        lower.contains('en_us') ||
        lower.contains('en-gb')) {
      return 'en';
    }
    return 'zh';
  }
}
