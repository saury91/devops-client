import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:tray_manager/tray_manager.dart';
import 'package:window_manager/window_manager.dart';

import 'core/app_controller.dart';
import 'core/i18n.dart';
import 'ui/login_view.dart';
import 'ui/panel_view.dart';
import 'ui/shell.dart';
import 'ui/splash_view.dart';
import 'ui/theme.dart';

const double _windowWidth = 360;
const double _splashHeight = 320;
const double _loginHeight = 408;
const double _panelHeight = 600;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final controller = AppController();

  await windowManager.ensureInitialized();
  await windowManager.waitUntilReadyToShow(
    WindowOptions(
      size: const Size(_windowWidth, _splashHeight),
      minimumSize: const Size(_windowWidth, _splashHeight),
      center: true,
      backgroundColor: AppColors.bg,
      title: 'DevOps Client',
      titleBarStyle: TitleBarStyle.hidden,
      windowButtonVisibility: true,
    ),
  );
  await windowManager.setResizable(false);
  await windowManager.setPreventClose(true);

  runApp(DevOpsApp(controller: controller));
}

class DevOpsApp extends StatefulWidget {
  final AppController controller;
  const DevOpsApp({super.key, required this.controller});

  @override
  State<DevOpsApp> createState() => _DevOpsAppState();
}

class _DevOpsAppState extends State<DevOpsApp>
    with WindowListener, TrayListener {
  static const MethodChannel _appChannel = MethodChannel('devops/app');

  final GlobalKey<AppShellState> _shellKey = GlobalKey<AppShellState>();
  Screen? _lastScreen;
  String? _trayLang;
  bool _shown = false;
  bool _quitting = false;
  Timer? _revealFallback;

  AppController get c => widget.controller;

  @override
  void initState() {
    super.initState();
    windowManager.addListener(this);
    trayManager.addListener(this);
    c.addListener(_onControllerChanged);
    c.onToast = _handleToast;
    _appChannel.setMethodCallHandler((call) async {
      switch (call.method) {
        case 'quitRequested':
          unawaited(_quit());
        case 'reopenRequested':
          unawaited(_showMainWindow());
      }
      return null;
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_setupTray());
      unawaited(
        c.init().catchError((Object e) {
          c.configService.logError('startup', 'init failed: $e');
        }),
      );
      _revealFallback = Timer(const Duration(seconds: 3), () {
        if (!_shown && mounted) unawaited(_reveal());
      });
    });
  }

  @override
  void dispose() {
    _revealFallback?.cancel();
    _appChannel.setMethodCallHandler(null);
    c.removeListener(_onControllerChanged);
    windowManager.removeListener(this);
    trayManager.removeListener(this);
    super.dispose();
  }

  void _handleToast(String message, {bool error = false}) {
    _shellKey.currentState?.showToast(message, error: error);
  }

  void _onControllerChanged() {
    final screen = c.screen;
    if (screen != _lastScreen) {
      _lastScreen = screen;
      unawaited(_applyScreen(screen));
    }
    if (c.lang != _trayLang) {
      _trayLang = c.lang;
      unawaited(_setupTray());
    }
  }

  Future<void> _applyScreen(Screen screen) async {
    final contentHeight = switch (screen) {
      Screen.boot || Screen.autoLogin => _splashHeight,
      Screen.login => _loginHeight,
      Screen.panel => _panelHeight,
    };
    try {
      await windowManager.setSize(Size(_windowWidth, contentHeight));
    } catch (e) {
      c.configService.logError('window', 'setSize failed: $e');
    }
    await _reveal();
  }

  Future<void> _reveal() async {
    if (_shown) return;
    _shown = true;
    _revealFallback?.cancel();
    try {
      await windowManager.center();
      await windowManager.show();
      await windowManager.focus();
    } catch (e) {
      c.configService.logError('window', 'show failed: $e');
    }
  }

  Future<void> _showMainWindow() async {
    try {
      await windowManager.show();
      await windowManager.focus();
    } catch (e) {
      c.configService.logError('window', 'show failed: $e');
    }
  }

  Future<void> _setupTray() async {
    final lang = c.lang;
    _trayLang = lang;
    try {
      await trayManager.setIcon(
        Platform.isMacOS ? 'assets/tray-template.png' : 'assets/app-icon.png',
        isTemplate: Platform.isMacOS,
      );
      final devSuffix = kDebugMode ? ' [DEV]' : '';
      final tooltip = '${I18n.t('tray.tooltip')}$devSuffix';
      await trayManager.setToolTip(tooltip);
      await trayManager.setContextMenu(
        Menu(
          items: [
            MenuItem(key: 'open', label: I18n.t('tray.open')),
            MenuItem.separator(),
            MenuItem(key: 'quit', label: I18n.t('tray.quit')),
          ],
        ),
      );
      // Old client: document.title = (dev ? '[DEV] ' : '') + t('login.title')
      final titleSuffix = kDebugMode ? '[DEV] ' : '';
      await windowManager.setTitle('$titleSuffix${I18n.t('login.title')}');
    } catch (e) {
      c.configService.logError('tray', 'setup failed: $e');
    }
  }

  Future<void> _quit() async {
    if (_quitting) return;
    _quitting = true;
    try {
      await c.shutdown();
    } catch (e) {
      c.configService.logError('quit', 'shutdown failed: $e');
    }
    try {
      await trayManager.destroy();
    } catch (_) {}
    try {
      await windowManager.setPreventClose(false);
      await windowManager.destroy();
    } catch (_) {}
    exit(0);
  }

  // --- WindowListener ---

  @override
  void onWindowClose() {
    if (_quitting) return;
    unawaited(windowManager.hide());
  }

  // --- TrayListener ---

  @override
  void onTrayIconMouseDown() {
    unawaited(_showMainWindow());
  }

  @override
  void onTrayMenuItemClick(MenuItem menuItem) {
    switch (menuItem.key) {
      case 'open':
        unawaited(_showMainWindow());
      case 'quit':
        unawaited(_quit());
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'DevOps Client',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(),
      home: AppShell(
        key: _shellKey,
        child: ListenableBuilder(
          listenable: c,
          builder: (context, _) {
            final Widget view;
            final String viewKey;
            switch (c.screen) {
              case Screen.boot:
              case Screen.autoLogin:
                view = SplashView(controller: c);
                viewKey = 'splash';
              case Screen.login:
                view = LoginView(controller: c);
                viewKey = 'login';
              case Screen.panel:
                view = PanelView(controller: c);
                viewKey = 'panel';
            }
            return KeyedSubtree(
              key: ValueKey(viewKey),
              child: ViewEnter(child: view),
            );
          },
        ),
      ),
    );
  }
}
