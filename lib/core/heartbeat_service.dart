import 'dart:async';

import 'api_client.dart';
import 'config_service.dart';
import 'models.dart';

class HeartbeatCallbacks {
  final void Function() onOk;
  final void Function() onFail;
  final void Function(String token) onSessionRenewed;
  final void Function() onConnectionLost;
  final void Function() onDeviceRevoked;
  final void Function() onIdentityMismatch;

  const HeartbeatCallbacks({
    required this.onOk,
    required this.onFail,
    required this.onSessionRenewed,
    required this.onConnectionLost,
    required this.onDeviceRevoked,
    required this.onIdentityMismatch,
  });
}

/// 30-second heartbeat loop with the same semantics as the old Rust worker.
class HeartbeatService {
  static const Duration interval = Duration(seconds: 30);
  static const Duration retryDelay = Duration(seconds: 5);

  final ApiClient api;
  final ConfigService config;

  Timer? _timer;
  int _generation = 0;
  bool _running = false;
  int _failures = 0;

  HeartbeatService({required this.api, required this.config});

  bool get isRunning => _running;

  void start({
    required String serverUrl,
    required String fingerprint,
    required HeartbeatCallbacks callbacks,
  }) {
    if (_running) return;
    _running = true;
    _failures = 0;
    final gen = ++_generation;
    _schedule(gen, serverUrl, fingerprint, callbacks, interval);
  }

  void stop() {
    _running = false;
    _generation++;
    _timer?.cancel();
    _timer = null;
  }

  void _schedule(
    int gen,
    String serverUrl,
    String fingerprint,
    HeartbeatCallbacks callbacks,
    Duration delay,
  ) {
    if (!_running || gen != _generation) return;
    _timer?.cancel();
    _timer = Timer(delay, () => _tick(gen, serverUrl, fingerprint, callbacks));
  }

  Future<void> _tick(
    int gen,
    String serverUrl,
    String fingerprint,
    HeartbeatCallbacks callbacks,
  ) async {
    if (!_running || gen != _generation) return;

    final cfg = await config.load();
    final token = cfg?.token ?? '';
    if (token.isEmpty) {
      callbacks.onConnectionLost();
      stop();
      return;
    }
    if (!_running || gen != _generation) return;

    final status = await api.checkDeviceStatus(
      serverUrl: serverUrl,
      fingerprint: fingerprint,
      token: token,
    );
    if (!_running || gen != _generation) return;

    switch (status.kind) {
      case DeviceStatusKind.revoked:
        callbacks.onDeviceRevoked();
        stop();
        return;
      case DeviceStatusKind.active:
      case DeviceStatusKind.pending:
        _failures = 0;
        callbacks.onOk();
        _schedule(gen, serverUrl, fingerprint, callbacks, interval);
        return;
      case DeviceStatusKind.error:
        if (status.reason == 'SESSION_INVALID') {
          await _renewSession(gen, serverUrl, fingerprint, callbacks);
          return;
        }
        if (status.reason == 'FINGERPRINT_MISMATCH') {
          config.logError(
            'heartbeat',
            'fingerprint does not match this session; heartbeat stopped, identity mismatch reported',
          );
          callbacks.onIdentityMismatch();
          stop();
          return;
        }
        _handleFailure(gen, serverUrl, fingerprint, callbacks);
        return;
      case DeviceStatusKind.notFound:
        _handleFailure(gen, serverUrl, fingerprint, callbacks);
        return;
    }
  }

  Future<void> _renewSession(
    int gen,
    String serverUrl,
    String fingerprint,
    HeartbeatCallbacks callbacks,
  ) async {
    try {
      final resp = await api.autoLogin(serverUrl, fingerprint);
      if (resp.code != 200) {
        throw ApiException(resp.msg.isEmpty ? 'auto-login failed' : resp.msg);
      }
      final token = resp.data?.token ?? '';
      if (token.isEmpty) {
        throw const ApiException('auto-login returned an empty token');
      }
      if (!_running || gen != _generation) return;
      final cfg = await config.load();
      if (cfg == null) throw const ApiException('config is missing');
      cfg.token = token;
      await config.save(cfg);
      config.logError(
        'heartbeat',
        'session expired; re-established silently by fingerprint',
      );
      callbacks.onSessionRenewed(token);
      _failures = 0;
      callbacks.onOk();
      _schedule(gen, serverUrl, fingerprint, callbacks, interval);
    } catch (e) {
      config.logError(
        'heartbeat',
        'session expired and silent re-login failed: $e',
      );
      callbacks.onConnectionLost();
      stop();
    }
  }

  void _handleFailure(
    int gen,
    String serverUrl,
    String fingerprint,
    HeartbeatCallbacks callbacks,
  ) {
    _failures++;
    callbacks.onFail();
    if (_failures >= 3) {
      callbacks.onConnectionLost();
      stop();
      return;
    }
    _schedule(gen, serverUrl, fingerprint, callbacks, retryDelay);
  }
}
