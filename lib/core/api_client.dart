import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import 'models.dart';

class ApiException implements Exception {
  final String message;
  final bool network;
  final int? statusCode;
  const ApiException(this.message, {this.network = false, this.statusCode});

  @override
  String toString() => message;
}

class ApiClient {
  static const Duration defaultTimeout = Duration(seconds: 10);

  http.Client _client() => http.Client();

  String _base(String serverUrl) =>
      serverUrl.trim().replaceAll(RegExp(r'/+$'), '');

  Map<String, dynamic> _parseObject(http.Response resp, String tag) {
    try {
      final decoded = jsonDecode(utf8.decode(resp.bodyBytes));
      if (decoded is Map) return decoded.cast<String, dynamic>();
      throw const FormatException('response is not a JSON object');
    } catch (e) {
      throw ApiException('$tag: parse response failed: $e');
    }
  }

  Future<http.Response> _send(
    Future<http.Response> Function(http.Client) fn,
    String tag,
  ) async {
    final client = _client();
    try {
      return await fn(client).timeout(defaultTimeout);
    } on TimeoutException {
      throw ApiException('$tag: connect failed: timeout', network: true);
    } on SocketException catch (e) {
      throw ApiException('$tag: connect failed: ${e.message}', network: true);
    } on http.ClientException catch (e) {
      throw ApiException('$tag: connect failed: ${e.message}', network: true);
    } on HandshakeException catch (e) {
      throw ApiException('$tag: connect failed: ${e.message}', network: true);
    } catch (e) {
      throw ApiException('$tag: connect failed: $e', network: true);
    } finally {
      client.close();
    }
  }

  Future<LoginResponse> loginDevice({
    required String serverUrl,
    required String username,
    required String password,
    required String fingerprint,
    required String deviceName,
    required String os,
    required String osVersion,
    required String clientVersion,
    required String deviceInfo,
  }) async {
    final url = '${_base(serverUrl)}/api/auth/login-device';
    final resp = await _send(
      (c) => c.post(
        Uri.parse(url),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'username': username,
          'password': password,
          'fingerprint': fingerprint,
          'deviceName': deviceName,
          'os': os,
          'osVersion': osVersion,
          'clientVersion': clientVersion,
          'deviceInfo': deviceInfo,
        }),
      ),
      'login',
    );
    try {
      return LoginResponse.fromJson(_parseObject(resp, 'login'));
    } catch (e) {
      throw ApiException('login: parse response failed: $e');
    }
  }

  Future<UserInfo> getUserInfo(String serverUrl, String token) async {
    final url = '${_base(serverUrl)}/api/auth/get-user-info';
    final resp = await _send(
      (c) => c.get(Uri.parse(url), headers: {'X-Session-Id': token}),
      'get_user_info',
    );
    final json = _parseObject(resp, 'get_user_info');
    final code = (json['code'] is num) ? (json['code'] as num).toInt() : 0;
    final msg = (json['msg'] ?? '').toString();
    if (code != 200) throw ApiException(msg.isEmpty ? 'Server error' : msg);
    final data = json['data'];
    if (data is! Map) throw const ApiException('Server returned an error');
    return UserInfo(
      id: (data['id'] ?? '').toString(),
      username: (data['username'] ?? '').toString(),
      nickname: (data['nickname'] ?? '').toString(),
      avatar: (data['avatar'] ?? '').toString(),
    );
  }

  Future<void> changePassword({
    required String serverUrl,
    required String token,
    required String oldPassword,
    required String newPassword,
  }) async {
    final url = '${_base(serverUrl)}/api/auth/change-password';
    final resp = await _send(
      (c) => c.post(
        Uri.parse(url),
        headers: {'Content-Type': 'application/json', 'X-Session-Id': token},
        body: jsonEncode({
          'oldPassword': oldPassword,
          'newPassword': newPassword,
        }),
      ),
      'change_password',
    );
    final json = _parseObject(resp, 'change_password');
    final code = (json['code'] is num) ? (json['code'] as num).toInt() : 0;
    if (code != 200) {
      final msg = (json['msg'] ?? '').toString();
      throw ApiException(msg.isEmpty ? 'Failed to change password' : msg);
    }
  }

  Future<LoginResponse> autoLogin(String serverUrl, String fingerprint) async {
    final url = '${_base(serverUrl)}/api/auth/auto-login';
    final resp = await _send(
      (c) => c.post(
        Uri.parse(url),
        headers: {'Content-Type': 'application/x-www-form-urlencoded'},
        body: {'fingerprint': fingerprint},
      ),
      'auto_login',
    );
    try {
      return LoginResponse.fromJson(_parseObject(resp, 'auto_login'));
    } catch (e) {
      throw ApiException('auto_login: parse response failed: $e');
    }
  }

  Future<String> createExchangeToken(String serverUrl, String token) async {
    final url = '${_base(serverUrl)}/api/auth/create-exchange-token';
    final resp = await _send(
      (c) => c.post(Uri.parse(url), headers: {'X-Session-Id': token}),
      'create_exchange_token',
    );
    final json = _parseObject(resp, 'create_exchange_token');
    final code = (json['code'] is num) ? (json['code'] as num).toInt() : 0;
    if (code != 200) {
      throw ApiException(
        (json['msg'] ?? '').toString().isEmpty
            ? 'Server returned an error'
            : (json['msg'] ?? '').toString(),
      );
    }
    final data = json['data'];
    final tokenVal = (data is Map)
        ? (data['exchangeToken'] ?? '').toString()
        : '';
    if (tokenVal.isEmpty) throw const ApiException('exchange token is empty');
    return tokenVal;
  }

  Future<DeviceStatus> checkDeviceStatus({
    required String serverUrl,
    required String fingerprint,
    required String token,
  }) async {
    final url = '${_base(serverUrl)}/api/auth/device-status';
    http.Response resp;
    try {
      resp = await _send(
        (c) => c.post(
          Uri.parse(url),
          headers: {'Content-Type': 'application/json', 'X-Session-Id': token},
          body: jsonEncode({'fingerprint': fingerprint}),
        ),
        'device_status',
      );
    } catch (_) {
      return const DeviceStatus(DeviceStatusKind.error, 'Failed to connect');
    }
    if (resp.statusCode == 401) {
      return const DeviceStatus(DeviceStatusKind.error, 'SESSION_INVALID');
    }
    if (resp.statusCode == 403) {
      return const DeviceStatus(DeviceStatusKind.error, 'FINGERPRINT_MISMATCH');
    }
    Map<String, dynamic> json;
    try {
      json = _parseObject(resp, 'device_status');
    } catch (_) {
      return const DeviceStatus(
        DeviceStatusKind.error,
        'Failed to parse response',
      );
    }
    final code = (json['code'] is num) ? (json['code'] as num).toInt() : 0;
    if (code != 200) {
      final reason = switch (code) {
        401 => 'SESSION_INVALID',
        403 => 'FINGERPRINT_MISMATCH',
        _ =>
          (json['msg'] ?? '').toString().isEmpty
              ? 'Unknown error'
              : (json['msg'] ?? '').toString(),
      };
      return DeviceStatus(DeviceStatusKind.error, reason);
    }
    final data = json['data'];
    final status = (data is Map) ? data['status']?.toString() : null;
    switch (status) {
      case 'active':
        return const DeviceStatus(DeviceStatusKind.active);
      case 'pending':
        return const DeviceStatus(DeviceStatusKind.pending);
      case 'revoked':
        return const DeviceStatus(DeviceStatusKind.revoked);
      case 'not_found':
        return const DeviceStatus(DeviceStatusKind.notFound);
      case null:
        return const DeviceStatus(DeviceStatusKind.notFound);
      default:
        return DeviceStatus(DeviceStatusKind.error, 'Unknown status: $status');
    }
  }

  /// Unwrap a standard Result payload (code/msg/data) and return its data.
  dynamic _unwrapResult(Map<String, dynamic> json, String tag) {
    final code = (json['code'] is num) ? (json['code'] as num).toInt() : 0;
    if (code != 200) {
      final msg = (json['msg'] ?? '').toString();
      throw ApiException(msg.isEmpty ? '$tag: server returned an error' : msg);
    }
    return json['data'];
  }

  /// List developer read-only access tokens owned by the current user.
  Future<List<OpenAccessToken>> listOpenTokens(
    String serverUrl,
    String token,
  ) async {
    final url = '${_base(serverUrl)}/api/open-tokens';
    final resp = await _send(
      (c) => c.get(Uri.parse(url), headers: {'X-Session-Id': token}),
      'list_open_tokens',
    );
    final json = _parseObject(resp, 'list_open_tokens');
    final data = _unwrapResult(json, 'list_open_tokens');
    if (data is! List) return const [];
    return data
        .whereType<Map>()
        .map((e) => OpenAccessToken.fromJson(e.cast<String, dynamic>()))
        .toList();
  }

  /// List available read-only scopes for token creation.
  Future<List<OpenScope>> getOpenTokenScopes(
    String serverUrl,
    String token,
  ) async {
    final url = '${_base(serverUrl)}/api/open-tokens/scopes';
    final resp = await _send(
      (c) => c.get(Uri.parse(url), headers: {'X-Session-Id': token}),
      'open_token_scopes',
    );
    final json = _parseObject(resp, 'open_token_scopes');
    final data = _unwrapResult(json, 'open_token_scopes');
    if (data is! List) return const [];
    return data
        .whereType<Map>()
        .map((e) => OpenScope.fromJson(e.cast<String, dynamic>()))
        .toList();
  }

  /// Create a new read-only access token. The plaintext token is returned once.
  Future<OpenAccessTokenCreated> createOpenToken({
    required String serverUrl,
    required String token,
    required String name,
    required List<String> scopes,
    int? expiresInDays,
  }) async {
    final url = '${_base(serverUrl)}/api/open-tokens';
    final body = <String, dynamic>{'name': name, 'scopes': scopes};
    if (expiresInDays != null) body['expiresInDays'] = expiresInDays;
    final resp = await _send(
      (c) => c.post(
        Uri.parse(url),
        headers: {
          'Content-Type': 'application/json',
          'X-Session-Id': token,
        },
        body: jsonEncode(body),
      ),
      'create_open_token',
    );
    final json = _parseObject(resp, 'create_open_token');
    final data = _unwrapResult(json, 'create_open_token');
    if (data is! Map) throw const ApiException('Server returned an error');
    return OpenAccessTokenCreated.fromJson(data.cast<String, dynamic>());
  }

  /// Revoke an access token owned by the current user.
  Future<void> revokeOpenToken({
    required String serverUrl,
    required String token,
    required int id,
  }) async {
    final url = '${_base(serverUrl)}/api/open-tokens/$id';
    final resp = await _send(
      (c) => c.delete(Uri.parse(url), headers: {'X-Session-Id': token}),
      'revoke_open_token',
    );
    final json = _parseObject(resp, 'revoke_open_token');
    _unwrapResult(json, 'revoke_open_token');
  }

  /// Best-effort offline notification, never throws.
  Future<void> deviceOffline(
    String serverUrl,
    String token, {
    Duration timeout = const Duration(seconds: 5),
  }) async {
    if (serverUrl.trim().isEmpty || token.isEmpty) return;
    final url = '${_base(serverUrl)}/api/auth/device-offline';
    final client = _client();
    try {
      await client
          .post(Uri.parse(url), headers: {'X-Session-Id': token})
          .timeout(timeout);
    } catch (_) {
      // Caller already finished local teardown; server presence TTL is the fallback.
    } finally {
      client.close();
    }
  }

  Future<PingResult> ping(
    String serverUrl, {
    Duration timeout = const Duration(seconds: 5),
  }) async {
    final url = '${_base(serverUrl)}/api/auth/ping';
    final started = DateTime.now();
    final client = _client();
    try {
      final resp = await client.get(Uri.parse(url)).timeout(timeout);
      final latency = DateTime.now().difference(started).inMilliseconds;
      // Must be JSON — an HTML portal/reverse-proxy page on the same address
      // should not be reported as a healthy DevOps server.
      final decoded = jsonDecode(utf8.decode(resp.bodyBytes));
      if (decoded == null) throw const FormatException('empty body');
      return PingResult(
        ok: resp.statusCode == 200,
        status: resp.statusCode,
        latencyMs: latency,
      );
    } on TimeoutException {
      throw const ApiException('connect failed: timeout', network: true);
    } on SocketException catch (e) {
      throw ApiException('connect failed: ${e.message}', network: true);
    } catch (e) {
      if (e is ApiException) rethrow;
      throw ApiException('unexpected response body: $e');
    } finally {
      client.close();
    }
  }
}
