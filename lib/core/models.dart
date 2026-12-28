class AppConfig {
  String serverUrl;
  String token;
  String loginAt;
  String username;
  String password;
  String nickname;
  String language;

  AppConfig({
    this.serverUrl = '',
    this.token = '',
    this.loginAt = '',
    this.username = '',
    this.password = '',
    this.nickname = '',
    this.language = '',
  });

  static String _str(Object? v) => v == null ? '' : v.toString();

  factory AppConfig.fromJson(Map<String, dynamic> json) => AppConfig(
    serverUrl: _str(json['server_url']),
    token: _str(json['token']),
    loginAt: _str(json['login_at']),
    username: _str(json['username']),
    password: _str(json['password']),
    nickname: _str(json['nickname']),
    language: _str(json['language']),
  );

  /// Field names and order mirror the Rust `Config` struct so the same
  /// encrypted JSON stays readable by old and new clients alike.
  Map<String, dynamic> toJson() => {
    'server_url': serverUrl,
    'token': token,
    'login_at': loginAt,
    'username': username,
    'password': password,
    'nickname': nickname,
    'language': language,
  };

  AppConfig copy() => AppConfig(
    serverUrl: serverUrl,
    token: token,
    loginAt: loginAt,
    username: username,
    password: password,
    nickname: nickname,
    language: language,
  );
}

class LoginData {
  final String status;
  final String token;
  final String message;
  const LoginData({this.status = '', this.token = '', this.message = ''});
}

class LoginResponse {
  final int code;
  final String msg;
  final LoginData? data;
  const LoginResponse({required this.code, required this.msg, this.data});

  factory LoginResponse.fromJson(Map<String, dynamic> json) {
    final data = json['data'];
    LoginData? parsed;
    if (data is Map) {
      parsed = LoginData(
        status: (data['status'] ?? '').toString(),
        token: (data['token'] ?? '').toString(),
        message: (data['message'] ?? '').toString(),
      );
    }
    return LoginResponse(
      code: (json['code'] is num) ? (json['code'] as num).toInt() : 0,
      msg: (json['msg'] ?? '').toString(),
      data: parsed,
    );
  }
}

class UserInfo {
  final String id;
  final String username;
  final String nickname;
  final String avatar;
  const UserInfo({
    this.id = '',
    this.username = '',
    this.nickname = '',
    this.avatar = '',
  });
}

enum DeviceStatusKind { active, pending, revoked, notFound, error }

class DeviceStatus {
  final DeviceStatusKind kind;
  final String reason;
  const DeviceStatus(this.kind, [this.reason = '']);
}

class PingResult {
  final bool ok;
  final int status;
  final int latencyMs;
  const PingResult({
    required this.ok,
    required this.status,
    required this.latencyMs,
  });
}

class OpenScope {
  final String code;
  final String label;
  const OpenScope({this.code = '', this.label = ''});

  factory OpenScope.fromJson(Map<String, dynamic> json) => OpenScope(
    code: (json['code'] ?? '').toString(),
    label: (json['label'] ?? '').toString(),
  );
}

class OpenAccessToken {
  final int id;
  final String name;
  final String tokenPrefix;
  final List<String> scopes;
  final String source;
  final String? expiresAt;
  final String? revokedAt;
  final String? lastUsedAt;
  final String? lastUsedIp;
  final String? createdAt;
  final bool expired;
  const OpenAccessToken({
    this.id = 0,
    this.name = '',
    this.tokenPrefix = '',
    this.scopes = const [],
    this.source = 'self',
    this.expiresAt,
    this.revokedAt,
    this.lastUsedAt,
    this.lastUsedIp,
    this.createdAt,
    this.expired = false,
  });

  static String? _opt(Object? v) {
    if (v == null) return null;
    final s = v.toString();
    return s.isEmpty ? null : s;
  }

  factory OpenAccessToken.fromJson(Map<String, dynamic> json) {
    final rawScopes = json['scopes'];
    return OpenAccessToken(
      id: (json['id'] is num) ? (json['id'] as num).toInt() : 0,
      name: (json['name'] ?? '').toString(),
      tokenPrefix: (json['tokenPrefix'] ?? '').toString(),
      scopes: rawScopes is List
          ? rawScopes.map((e) => e.toString()).toList()
          : const [],
      source: (json['source'] ?? 'self').toString(),
      expiresAt: _opt(json['expiresAt']),
      revokedAt: _opt(json['revokedAt']),
      lastUsedAt: _opt(json['lastUsedAt']),
      lastUsedIp: _opt(json['lastUsedIp']),
      createdAt: _opt(json['createdAt']),
      expired: json['expired'] == true,
    );
  }
}

class OpenAccessTokenCreated {
  final int id;
  final String name;
  final String tokenPrefix;
  final String token;
  final List<String> scopes;
  final String? expiresAt;
  const OpenAccessTokenCreated({
    this.id = 0,
    this.name = '',
    this.tokenPrefix = '',
    this.token = '',
    this.scopes = const [],
    this.expiresAt,
  });

  factory OpenAccessTokenCreated.fromJson(Map<String, dynamic> json) {
    final rawScopes = json['scopes'];
    final exp = json['expiresAt'];
    return OpenAccessTokenCreated(
      id: (json['id'] is num) ? (json['id'] as num).toInt() : 0,
      name: (json['name'] ?? '').toString(),
      tokenPrefix: (json['tokenPrefix'] ?? '').toString(),
      token: (json['token'] ?? '').toString(),
      scopes: rawScopes is List
          ? rawScopes.map((e) => e.toString()).toList()
          : const [],
      expiresAt: exp?.toString(),
    );
  }
}
