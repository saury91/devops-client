import 'dart:convert';
import 'dart:ffi' show Abi;
import 'dart:io';

import 'package:crypto/crypto.dart' as crypto;
import 'package:http/http.dart' as http;

class UpdateInfo {
  final String version;
  final String notes;
  final String url;
  final String? sha256;
  const UpdateInfo({
    required this.version,
    required this.notes,
    required this.url,
    this.sha256,
  });
}

class UpdaterService {
  static const String latestUrl =
      'https://github.com/saury91/devops-client/releases/latest/download/latest.json';

  String platformKey() {
    if (Platform.isMacOS) {
      return Abi.current() == Abi.macosArm64
          ? 'darwin-aarch64'
          : 'darwin-x86_64';
    }
    if (Platform.isWindows) return 'windows-x86_64';
    if (Platform.isLinux) return 'linux-x86_64';
    return '';
  }

  static int _cmpSemver(String a, String b) {
    List<int> parse(String s) {
      final clean = s.trim().replaceFirst(RegExp(r'^v'), '').split('-').first;
      return clean.split('.').map((p) => int.tryParse(p) ?? 0).toList();
    }

    final pa = parse(a);
    final pb = parse(b);
    final len = pa.length > pb.length ? pa.length : pb.length;
    for (var i = 0; i < len; i++) {
      final x = i < pa.length ? pa[i] : 0;
      final y = i < pb.length ? pb[i] : 0;
      if (x != y) return x.compareTo(y);
    }
    return 0;
  }

  /// Returns null when already up to date; throws on failure.
  Future<UpdateInfo?> check(String currentVersion) async {
    final client = http.Client();
    try {
      final resp = await client
          .get(Uri.parse(latestUrl))
          .timeout(const Duration(seconds: 8));
      if (resp.statusCode != 200) {
        throw Exception('HTTP ${resp.statusCode}');
      }
      final decoded = jsonDecode(utf8.decode(resp.bodyBytes));
      if (decoded is! Map) throw const FormatException('invalid latest.json');
      final version = (decoded['version'] ?? '').toString();
      if (version.isEmpty) throw const FormatException('missing version');
      final platforms = decoded['platforms'];
      if (platforms is! Map) {
        throw Exception('no update available for this platform');
      }
      final entry = platforms[platformKey()];
      if (entry is! Map) {
        throw Exception('no update available for this platform');
      }
      final url = (entry['url'] ?? '').toString();
      if (url.isEmpty) throw Exception('update url is empty');
      if (_cmpSemver(version, currentVersion) <= 0) return null;
      return UpdateInfo(
        version: version,
        notes: (decoded['notes'] ?? '').toString(),
        url: url,
        sha256: entry['sha256']?.toString(),
      );
    } finally {
      client.close();
    }
  }

  /// Download the installer, verify SHA-256 when provided, then launch it.
  Future<void> downloadAndLaunch(
    UpdateInfo info, {
    void Function(int received, int total)? onProgress,
  }) async {
    final client = http.Client();
    final tmpDir = await Directory.systemTemp.createTemp(
      'devops-client-update',
    );
    final uri = Uri.parse(info.url);
    final filename = uri.pathSegments.isNotEmpty
        ? uri.pathSegments.last
        : 'update-installer';
    final file = File('${tmpDir.path}${Platform.pathSeparator}$filename');
    try {
      final request = http.Request('GET', uri);
      final response = await client
          .send(request)
          .timeout(const Duration(seconds: 20));
      if (response.statusCode != 200) {
        throw Exception('HTTP ${response.statusCode}');
      }
      final total = response.contentLength ?? 0;
      final sink = file.openWrite();
      final collector = _DigestCollector();
      final hash = crypto.sha256.startChunkedConversion(collector);
      var received = 0;
      try {
        await for (final chunk in response.stream.timeout(
          const Duration(seconds: 30),
        )) {
          sink.add(chunk);
          hash.add(chunk);
          received += chunk.length;
          onProgress?.call(received, total);
        }
      } finally {
        await sink.flush();
        await sink.close();
        hash.close();
      }
      if (info.sha256 != null && info.sha256!.isNotEmpty) {
        final actual = collector.value?.toString().toLowerCase() ?? '';
        if (actual != info.sha256!.toLowerCase()) {
          throw Exception('checksum mismatch');
        }
      }
      await _launchInstaller(file.path);
    } finally {
      client.close();
    }
  }

  Future<void> _launchInstaller(String path) async {
    if (Platform.isMacOS) {
      final r = await Process.run('open', [path]);
      if (r.exitCode != 0) throw Exception('open failed');
    } else if (Platform.isWindows) {
      if (path.toLowerCase().endsWith('.msi')) {
        await Process.start('msiexec', ['/i', path]);
      } else {
        await Process.start(path, [], mode: ProcessStartMode.detached);
      }
    } else {
      await Process.start('xdg-open', [path], mode: ProcessStartMode.detached);
    }
  }
}

class _DigestCollector implements Sink<crypto.Digest> {
  crypto.Digest? value;

  @override
  void add(crypto.Digest data) {
    value = data;
  }

  @override
  void close() {}
}
