import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import 'api_client.dart';
import 'config_service.dart';
import 'heartbeat_service.dart';
import 'i18n.dart';
import 'identity_service.dart';
import 'machine.dart';
import 'models.dart';
import 'updater_service.dart';

enum Screen { boot, autoLogin, login, panel }

class LogEntry {
  final DateTime time;
  final String type;
  final String status;
  const LogEntry(this.time, this.type, this.status);
}

class TestResult {
  final bool ok;
  final String message;
  const TestResult(this.ok, this.message);
}

class AppController extends ChangeNotifier {
  static const int presetTtlMs = 180000;

  final ConfigService configService;
  late final IdentityService identityService;
  final ApiClient api;
  final UpdaterService updater;
  late final HeartbeatService heartbeat;

  void Function(String message, {bool error}) onToast = (_, {error = false}) {};

  String appVersion = Machine.clientVersion();
  String lang = 'zh';
  Screen screen = Screen.boot;

  AppConfig config = AppConfig();
  String fingerprint = '';

  // Login view state
  String loginUsername = '';
  String loginPassword = '';
  String? loginError;
  bool loginBusy = false;
  int formEpoch = 0;

  /// Error shown on the splash screen while the 3s auto-login splash is held.
  String? autoLoginError;

  // Panel state
  String panelServerUrl = '';
  String panelToken = '';
  String panelUsername = '';
  String panelNickname = '';
  String panelLoginAt = '';
  String panelAvatar = '';
  DateTime panelStartedAt = DateTime.now();
  bool panelOpenedAuto = false;
  String latency = '-';
  String lastEvent = '-';
  DateTime? lastHeartbeat;
  bool heartbeatOk = true;
  bool openingDashboard = false;
  Map<String, dynamic>? deviceInfo;
  final List<LogEntry> logs = [];

  String? _presetUrl;
  int _presetAt = 0;

  // Update state
  UpdateInfo? availableUpdate;
  String updateStatus = '';
  String updateStatusKind = '';
  bool checkingUpdate = false;
  bool installingUpdate = false;

  Future<void> _logoutChain = Future.value();

  AppController({
    ConfigService? configService,
    IdentityService? identityService,
    ApiClient? api,
    UpdaterService? updater,
  }) : configService = configService ?? ConfigService(),
       api = api ?? ApiClient(),
       updater = updater ?? UpdaterService() {
    this.identityService =
        identityService ?? IdentityService(configService: this.configService);
    heartbeat = HeartbeatService(api: this.api, config: this.configService);
  }

  void _notify() {
    // notifyListeners is safe to call after dispose only if guarded; controller lives for app lifetime.
    notifyListeners();
  }

  void toast(String message, {bool error = false}) =>
      onToast(message, error: error);

  String t(String key, [Map<String, String>? vars]) => I18n.t(key, vars);

  Future<void> init() async {
    try {
      final info = await PackageInfo.fromPlatform();
      if (info.version.isNotEmpty) appVersion = info.version;
    } catch (_) {}

    config = await configService.load() ?? AppConfig();
    final cfgLang = config.language;
    lang = (cfgLang == 'en' || cfgLang == 'zh')
        ? cfgLang
        : Machine.detectLang();
    I18n.lang = lang;

    try {
      final id = await identityService.getOrCreate();
      fingerprint = id.fingerprint;
    } catch (e) {
      configService.logError('startup', 'fingerprint init failed: $e');
    }

    // Warm hardware info in the background so login/device-info never stalls on system_profiler.
    unawaited(
      Machine.hardwareInfo()
          .then((v) {
            deviceInfo ??= v;
          })
          .catchError((_) {}),
    );

    if (config.serverUrl.isNotEmpty && config.token.isNotEmpty) {
      screen = Screen.autoLogin;
      _notify();
      await _runAutoLogin();
    } else {
      loginUsername = config.username;
      loginPassword = config.password;
      screen = Screen.login;
      _notify();
    }

    unawaited(checkUpdate(manual: false));
  }

  Future<void> _runAutoLogin() async {
    final start = DateTime.now();
    autoLoginError = null;
    String? error;
    var newToken = '';
    try {
      final resp = await api.autoLogin(config.serverUrl, fingerprint);
      if (resp.code != 200) {
        throw ApiException(
          resp.msg.isEmpty ? t('login.autoLoginFailed') : resp.msg,
        );
      }
      newToken = resp.data?.token ?? '';
      if (newToken.isEmpty) {
        throw Exception(t('login.autoLoginFailed'));
      }
      _startHeartbeat(config.serverUrl, fingerprint);
      config.token = newToken;
      config.loginAt = formatLoginTime(DateTime.now());
      await configService.save(config);
    } catch (e) {
      error = _errorDetail(e);
    }

    if (error != null) {
      autoLoginError = '${t('login.autoLoginFailed')}: $error';
      _notify();
    }

    // Keep the auto-login splash visible for at least 3 seconds (old client).
    final elapsed = DateTime.now().difference(start).inMilliseconds;
    final remaining = 3000 - elapsed;
    if (remaining > 0) {
      await Future<void>.delayed(Duration(milliseconds: remaining));
    }

    if (error != null) {
      await logout(notice: '${t('login.autoLoginFailed')}: $error');
      return;
    }
    _enterPanel(
      serverUrl: config.serverUrl,
      token: newToken,
      auto: true,
      username: config.username,
      nickname: config.nickname.isNotEmpty ? config.nickname : config.username,
      loginAt: config.loginAt,
    );
  }

  String _errorDetail(Object e) {
    if (e is ApiException) return e.message;
    return e.toString();
  }

  Future<void> login(String rawUser, String rawPass) async {
    if (loginBusy) return;
    final user = rawUser.trim();
    final pass = rawPass;
    if (user.isEmpty || pass.isEmpty) {
      loginError = t('login.fillAll');
      _notify();
      return;
    }
    var url = config.serverUrl.trim();
    if (url.isEmpty) {
      loginError = t('error.noServerUrl');
      _notify();
      return;
    }
    url = url.replaceAll(RegExp(r'/+$'), '');
    final err = validateServerUrl(url);
    if (err != null) {
      loginError = t('error.invalidUrl');
      _notify();
      return;
    }

    loginBusy = true;
    loginError = null;
    _notify();
    try {
      if (fingerprint.isEmpty) {
        final id = await identityService.getOrCreate();
        fingerprint = id.fingerprint;
      }
      final info = deviceInfo ?? await Machine.hardwareInfo();
      deviceInfo = info;
      final resp = await api.loginDevice(
        serverUrl: url,
        username: user,
        password: pass,
        fingerprint: fingerprint,
        deviceName: Machine.hostname(),
        os: Machine.osName(),
        osVersion: Machine.osVersionSync(),
        clientVersion: appVersion,
        deviceInfo: jsonEncode(info),
      );
      if (resp.code != 200) {
        throw ApiException(classifyAuthError(resp.code, resp.msg));
      }
      final data = resp.data;
      if (data == null) {
        throw ApiException(t('error.serverError'));
      }
      if (data.status == 'pending') {
        loginError = data.message.isNotEmpty
            ? data.message
            : t('login.pending');
        return;
      }
      if (data.status != 'ok' || data.token.isEmpty) {
        throw ApiException(
          data.message.isNotEmpty
              ? data.message
              : (data.token.isNotEmpty ? data.token : t('login.failed')),
        );
      }
      final token = data.token;
      var nickname = user;
      var avatar = '';
      try {
        final userInfo = await api.getUserInfo(url, token);
        if (userInfo.nickname.isNotEmpty) nickname = userInfo.nickname;
        avatar = userInfo.avatar;
      } catch (_) {
        // Non-fatal: fall back to the username when profile lookup fails.
      }
      _startHeartbeat(url, fingerprint);
      final loginAt = formatLoginTime(DateTime.now());
      final next = config.copy()
        ..serverUrl = url
        ..token = token
        ..loginAt = loginAt
        ..username = user
        ..password = pass
        ..nickname = nickname;
      await configService.save(next);
      config = next;
      _enterPanel(
        serverUrl: url,
        token: token,
        auto: false,
        username: user,
        nickname: nickname,
        loginAt: loginAt,
        avatar: avatar,
      );
    } catch (e) {
      if (e is ApiException) {
        loginError = e.network
            ? '${t('login.connFailed')}: ${e.message}'
            : e.message;
      } else {
        loginError = '${t('login.connFailed')}: ${e.toString()}';
      }
    } finally {
      loginBusy = false;
      _notify();
    }
  }

  String classifyAuthError(int code, String msg) {
    final lower = msg.toLowerCase();
    if (code == 401 ||
        lower.contains('password') ||
        lower.contains('credential') ||
        msg.contains('密码') ||
        msg.contains('用户名')) {
      return t('error.badCredentials');
    }
    if (code == 423 || lower.contains('locked') || msg.contains('锁定')) {
      return t('error.accountLocked');
    }
    if (msg.isNotEmpty) return msg;
    return t('login.failed');
  }

  String? validateServerUrl(String url) {
    if (url.isEmpty) return 'Server URL is empty';
    final uri = Uri.tryParse(url);
    if (uri == null) return 'Invalid server URL';
    if (uri.scheme != 'http' && uri.scheme != 'https') {
      return 'Server URL must use http:// or https://';
    }
    if (uri.host.isEmpty) return 'Server URL must include a host';
    return null;
  }

  void _startHeartbeat(String serverUrl, String fp) {
    heartbeat.start(
      serverUrl: serverUrl,
      fingerprint: fp,
      callbacks: HeartbeatCallbacks(
        onOk: _onHeartbeatOk,
        onFail: _onHeartbeatFail,
        onSessionRenewed: _onSessionRenewed,
        onConnectionLost: _onConnectionLost,
        onDeviceRevoked: _onDeviceRevoked,
        onIdentityMismatch: _onIdentityMismatch,
      ),
    );
  }

  void _onHeartbeatOk() {
    heartbeatOk = true;
    lastHeartbeat = DateTime.now();
    lastEvent = 'HB ok';
    _addLogEntry('HB', 'ok');
    _notify();
  }

  void _onHeartbeatFail() {
    heartbeatOk = false;
    lastHeartbeat = DateTime.now();
    lastEvent = 'HB fail';
    _addLogEntry('HB', 'fail');
    _notify();
  }

  void _onSessionRenewed(String token) {
    panelToken = token;
    _presetUrl = null;
    _presetAt = 0;
    lastEvent = 'AGENT ok';
    _addLogEntry('AGENT', 'ok');
    _notify();
    unawaited(prefetchDashboardUrl());
  }

  void _onConnectionLost() {
    toast(t('error.connectionLost'), error: true);
    unawaited(logout());
  }

  void _onDeviceRevoked() {
    toast(t('error.revoked'), error: true);
    unawaited(logout());
  }

  void _onIdentityMismatch() {
    toast(t('error.identityMismatch'), error: true);
    unawaited(logout());
  }

  void _enterPanel({
    required String serverUrl,
    required String token,
    required bool auto,
    required String username,
    required String nickname,
    required String loginAt,
    String avatar = '',
  }) {
    panelServerUrl = serverUrl;
    panelToken = token;
    panelUsername = username;
    panelNickname = nickname;
    panelLoginAt = loginAt;
    panelAvatar = avatar;
    panelOpenedAuto = auto;
    panelStartedAt = DateTime.now();
    latency = '-';
    lastEvent = 'AGENT started';
    lastHeartbeat = DateTime.now();
    heartbeatOk = true;
    openingDashboard = false;
    autoLoginError = null;
    logs.clear();
    _addLogEntry('AGENT', 'started');
    _presetUrl = null;
    _presetAt = 0;
    screen = Screen.panel;
    _notify();

    unawaited(fetchDeviceInfo());
    unawaited(refreshUserInfo());
    unawaited(prefetchDashboardUrl());
  }

  Future<void> fetchDeviceInfo() async {
    try {
      final info = await Machine.hardwareInfo();
      deviceInfo = info;
      _notify();
    } catch (e) {
      configService.logError('device_info', '$e');
    }
  }

  Future<void> refreshUserInfo() async {
    if (panelServerUrl.isEmpty || panelToken.isEmpty) return;
    final started = DateTime.now();
    try {
      final info = await api.getUserInfo(panelServerUrl, panelToken);
      latency = '${DateTime.now().difference(started).inMilliseconds}ms';
      if (info.nickname.isNotEmpty) panelNickname = info.nickname;
      if (info.username.isNotEmpty) panelUsername = info.username;
      panelAvatar = info.avatar;
      lastEvent = 'USER ok';
      _addLogEntry('USER', 'ok');
      _notify();
    } catch (_) {
      latency = '-';
      lastEvent = 'USER fail';
      _addLogEntry('USER', 'fail');
      _notify();
    }
  }

  void _addLogEntry(String type, String status) {
    logs.insert(0, LogEntry(DateTime.now(), type, status));
    if (logs.length > 1000) logs.removeLast();
  }

  void clearLogs() {
    logs.clear();
    _notify();
  }

  Future<void> logout({String? notice, bool dropPassword = false}) {
    final next = _logoutChain.then(
      (_) => _doLogout(notice: notice, dropPassword: dropPassword),
    );
    _logoutChain = next.then((_) {}, onError: (_) {});
    return next;
  }

  Future<void> _doLogout({String? notice, bool dropPassword = false}) async {
    heartbeat.stop();
    final cfg = await configService.load() ?? config.copy();
    var savedUsername = cfg.username;
    var savedPassword = cfg.password;
    if (cfg.serverUrl.isNotEmpty && cfg.token.isNotEmpty) {
      await api.deviceOffline(cfg.serverUrl, cfg.token);
    }
    if (dropPassword) {
      cfg.password = '';
      savedPassword = '';
    }
    cfg.token = '';
    try {
      await configService.save(cfg);
    } catch (e) {
      configService.logError('logout', 'saveConfig failed: $e');
    }
    config = cfg;
    panelToken = '';
    panelServerUrl = '';
    panelNickname = '';
    latency = '-';
    openingDashboard = false;
    _presetUrl = null;
    _presetAt = 0;
    logs.clear();
    loginUsername = savedUsername;
    loginPassword = savedPassword;
    loginError = notice;
    loginBusy = false;
    autoLoginError = null;
    formEpoch++;
    screen = Screen.login;
    _notify();
  }

  // --- Dashboard ---

  String buildDashboardUrl(String serverUrl, String exchangeToken) {
    final base = Uri.parse(serverUrl.trim().replaceAll(RegExp(r'/+$'), ''));
    return base
        .replace(
          path: '/api/auth/exchange-token',
          queryParameters: {'exchangeToken': exchangeToken},
        )
        .toString();
  }

  Future<String> _createExchangeUrl() async {
    if (panelToken.isEmpty) return panelServerUrl;
    final exchange = await api.createExchangeToken(panelServerUrl, panelToken);
    return buildDashboardUrl(panelServerUrl, exchange);
  }

  Future<void> prefetchDashboardUrl() async {
    _presetUrl = null;
    _presetAt = 0;
    if (panelToken.isEmpty || panelServerUrl.isEmpty) return;
    try {
      final url = await _createExchangeUrl();
      if (url.isNotEmpty && panelToken.isNotEmpty) {
        _presetUrl = url;
        _presetAt = DateTime.now().millisecondsSinceEpoch;
      }
    } catch (_) {
      // Click falls back to live creation.
    }
  }

  String? _takePresetUrl() {
    final url = _presetUrl;
    if (url == null) return null;
    final age = DateTime.now().millisecondsSinceEpoch - _presetAt;
    _presetUrl = null;
    _presetAt = 0;
    if (age > presetTtlMs) return null;
    return url;
  }

  Future<void> _openExternalUrl(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null || (uri.scheme != 'http' && uri.scheme != 'https')) {
      throw const ApiException('Only http/https URLs are allowed');
    }
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok) throw ApiException('Failed to open browser');
  }

  Future<void> openDashboard() async {
    if (openingDashboard) return;
    openingDashboard = true;
    _notify();
    try {
      if (panelToken.isEmpty) {
        await _openExternalUrl(panelServerUrl);
        return;
      }
      final preset = _takePresetUrl();
      if (preset != null) {
        try {
          await _openExternalUrl(preset);
          return;
        } catch (_) {
          // fall through to live creation
        }
      }
      final url = await _createExchangeUrl();
      await _openExternalUrl(url);
    } catch (e) {
      final msg = _errorDetail(e);
      if (RegExp(r'parse response|会话已失效|会话|session|401|/login').hasMatch(msg)) {
        toast(t('panel.sessionAbnormal'), error: true);
      } else {
        toast(msg.isEmpty ? t('panel.openFailed') : msg, error: true);
      }
    } finally {
      openingDashboard = false;
      _notify();
      unawaited(prefetchDashboardUrl());
    }
  }

  Future<void> copyDashboardUrl() async {
    if (panelToken.isEmpty) return;
    try {
      final url = await _createExchangeUrl();
      await Clipboard.setData(ClipboardData(text: url));
      toast(t('panel.linkCopied'));
    } catch (e) {
      toast(
        _errorDetail(e).isEmpty ? t('panel.openFailed') : _errorDetail(e),
        error: true,
      );
    }
  }

  Future<void> copyFingerprint() async {
    if (fingerprint.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: fingerprint));
    toast(t('panel.fingerprintCopied'));
  }

  // --- Password ---

  Future<String?> changePassword({
    required String oldPassword,
    required String newPassword,
    required String confirmPassword,
  }) async {
    if (oldPassword.isEmpty || newPassword.isEmpty) return t('login.fillAll');
    if (newPassword.length < 10) return t('panel.pwTooShort');
    if (newPassword != confirmPassword) return t('panel.pwMismatch');
    if (panelServerUrl.isEmpty) return t('panel.noServer');
    try {
      await api.changePassword(
        serverUrl: panelServerUrl,
        token: panelToken,
        oldPassword: oldPassword,
        newPassword: newPassword,
      );
      toast(t('panel.pwChanged'));
      Future<void>.delayed(const Duration(milliseconds: 800), () {
        unawaited(logout(dropPassword: true));
      });
      return null;
    } catch (e) {
      return e is ApiException ? e.message : t('panel.pwChangeFail');
    }
  }

  // --- Settings ---

  String normalizeServerUrl(String raw) {
    var url = raw.trim();
    if (url.isEmpty) return url;
    if (!RegExp(r'^https?://', caseSensitive: false).hasMatch(url)) {
      url = 'http://$url';
    }
    return url;
  }

  String comparableUrl(String url) =>
      url.replaceAll(RegExp(r'/+$'), '').toLowerCase();

  void setLanguage(String newLang) {
    if (newLang != 'zh' && newLang != 'en') return;
    lang = newLang;
    I18n.lang = newLang;
    _notify();
  }

  Future<String?> saveSettings(String rawUrl, String newLang) async {
    var url = normalizeServerUrl(rawUrl);
    url = url.replaceAll(RegExp(r'/+$'), '');
    if (url.isNotEmpty) {
      final err = validateServerUrl(url);
      if (err != null) return t('error.invalidUrl');
    }
    if (newLang != 'zh' && newLang != 'en') return t('error.serverError');
    if (newLang != lang) setLanguage(newLang);

    final cfg = await configService.load() ?? config.copy();
    final previousUrl = cfg.serverUrl;
    final addressChanged =
        previousUrl.isNotEmpty &&
        cfg.token.isNotEmpty &&
        comparableUrl(url) != comparableUrl(previousUrl);

    if (addressChanged) {
      await logout(notice: t('settings.serverChanged'));
      final cleared = await configService.load() ?? config.copy();
      cleared.serverUrl = url;
      cleared.language = newLang;
      await configService.save(cleared);
      config = cleared;
      _notify();
      return null;
    }
    cfg.serverUrl = url;
    cfg.language = newLang;
    try {
      await configService.save(cfg);
    } catch (e) {
      return t('error.serverError');
    }
    config = cfg;
    _notify();
    return null;
  }

  Future<TestResult> testConnection(String rawUrl) async {
    final url = normalizeServerUrl(rawUrl).replaceAll(RegExp(r'/+$'), '');
    if (url.isEmpty) return TestResult(false, t('error.noServerUrl'));
    if (validateServerUrl(url) != null) {
      return TestResult(false, t('error.invalidUrl'));
    }
    try {
      final r = await api.ping(url);
      if (r.ok) {
        return TestResult(true, '${t('settings.connOk')} (${r.latencyMs}ms)');
      }
      return TestResult(false, '${t('settings.connFail')} (HTTP ${r.status})');
    } catch (e) {
      final msg = e is ApiException ? e.message : e.toString();
      return TestResult(false, '${t('settings.connFail')}: $msg');
    }
  }

  // --- Logs ---

  Future<void> exportLogs() async {
    try {
      final buf = StringBuffer();
      for (final e in logs) {
        buf.writeln('${formatTime(e.time)} [${e.type}] ${e.status}');
      }
      final backend = configService.readErrorLogTail(65536);
      if (backend.isNotEmpty) {
        if (buf.isNotEmpty) buf.writeln();
        buf
          ..writeln('===== backend error.log (tail) =====')
          ..write(backend);
      }
      final date = DateTime.now().toIso8601String().substring(0, 10);
      final location = await getSaveLocation(
        suggestedName: 'agent-log-$date.log',
        acceptedTypeGroups: const [
          XTypeGroup(label: 'Log Files', extensions: ['log']),
        ],
      );
      if (location == null) return;
      await File(location.path).writeAsString(buf.toString());
      toast(t('panel.logExported'));
    } catch (e) {
      configService.logError('export_log', '$e');
      toast(t('panel.logExportFailed'), error: true);
    }
  }

  // --- Device key backup / restore ---

  Future<void> exportDeviceKey() async {
    try {
      final b64 = await identityService.exportKeyBase64();
      final location = await getSaveLocation(
        suggestedName: 'device-key-backup.txt',
        acceptedTypeGroups: const [
          XTypeGroup(label: 'Text', extensions: ['txt', 'key']),
        ],
      );
      if (location == null) return;
      await File(location.path).writeAsString(b64);
      toast(t('settings.keyExported'));
    } catch (e) {
      configService.logError('export_device_key', '$e');
      toast(t('settings.keyExportFailed'), error: true);
    }
  }

  Future<void> importDeviceKey() async {
    try {
      final file = await openFile(
        acceptedTypeGroups: const [
          XTypeGroup(label: 'Text', extensions: ['txt', 'key']),
        ],
      );
      if (file == null) return;
      final b64 = await file.readAsString();
      final id = await identityService.importKeyBase64(b64);
      fingerprint = id.fingerprint;
      toast(t('settings.keyImported'));
      await logout(notice: t('settings.keyImported'));
    } catch (e) {
      configService.logError('import_device_key', '$e');
      toast(t('settings.keyImportFailed'), error: true);
    }
  }

  // --- Update ---

  String humanSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  Future<void> checkUpdate({required bool manual}) async {
    if (checkingUpdate || installingUpdate) return;
    checkingUpdate = true;
    if (manual) {
      updateStatus = t('update.checking');
      updateStatusKind = 'testing';
      _notify();
    }
    try {
      final info = await updater.check(appVersion);
      if (info == null) {
        availableUpdate = null;
        if (manual) {
          updateStatus = t('update.upToDate');
          updateStatusKind = 'success';
        }
      } else {
        availableUpdate = info;
        final label = t('update.found', {'version': info.version});
        updateStatus = label;
        updateStatusKind = 'success';
        if (!manual) toast(label);
      }
    } catch (e) {
      if (manual) {
        updateStatus = '${t('update.checkFailed')}: $e';
        updateStatusKind = 'error';
      }
    } finally {
      checkingUpdate = false;
      _notify();
    }
  }

  Future<void> installUpdate() async {
    if (installingUpdate) return;
    if (availableUpdate == null) {
      await checkUpdate(manual: true);
      if (availableUpdate == null) return;
    }
    final info = availableUpdate!;
    installingUpdate = true;
    updateStatus = t('update.downloading');
    updateStatusKind = 'testing';
    _notify();
    try {
      await updater.downloadAndLaunch(
        info,
        onProgress: (received, total) {
          updateStatus = total > 0
              ? t('update.downloaded', {'size': humanSize(received)})
              : t('update.downloading');
          _notify();
        },
      );
      updateStatus = t('update.installing');
      updateStatusKind = 'testing';
    } catch (e) {
      configService.logError('update', '$e');
      updateStatus = '${t('update.installFailed')}: $e';
      updateStatusKind = 'error';
      toast(t('update.installFailed'), error: true);
    } finally {
      installingUpdate = false;
      _notify();
    }
  }

  // --- Lifecycle ---

  /// Notify the server this device is offline before the process exits.
  Future<void> shutdown({Duration timeout = const Duration(seconds: 2)}) async {
    heartbeat.stop();
    final cfg = await configService.load() ?? config;
    if (cfg.serverUrl.isNotEmpty && cfg.token.isNotEmpty) {
      await api.deviceOffline(cfg.serverUrl, cfg.token, timeout: timeout);
    }
  }

  static String formatLoginTime(DateTime d) {
    String p(int v) => v.toString().padLeft(2, '0');
    return '${d.year}-${p(d.month)}-${p(d.day)} ${p(d.hour)}:${p(d.minute)}:${p(d.second)}';
  }

  static String formatTime(DateTime d) {
    String p(int v, [int width = 2]) => v.toString().padLeft(width, '0');
    return '${p(d.hour)}:${p(d.minute)}:${p(d.second)}.${p(d.millisecond, 3)}';
  }
}
