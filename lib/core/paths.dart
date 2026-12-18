import 'dart:io';

class AppPaths {
  /// Directory holding device.key / config.json / error.log.
  ///
  /// Kept identical to the previous Rust client (`~/.devops-client`) so
  /// existing installations upgrade in place. `DEVOPS_CLIENT_DIR` can
  /// override it for tests or portable setups.
  static String dir() {
    final override = Platform.environment['DEVOPS_CLIENT_DIR'];
    if (override != null && override.isNotEmpty) return override;
    final home =
        Platform.environment['HOME'] ??
        Platform.environment['USERPROFILE'] ??
        Directory.current.path;
    return '$home${Platform.pathSeparator}.devops-client';
  }

  static String file(String name) => '${dir()}${Platform.pathSeparator}$name';
}
