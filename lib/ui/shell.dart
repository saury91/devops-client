import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'theme.dart';

// ---------------------------------------------------------------------------
// View enter animation (old .view.active { animation: view-enter 380ms })
// ---------------------------------------------------------------------------

class ViewEnter extends StatefulWidget {
  final Widget child;
  const ViewEnter({super.key, required this.child});

  @override
  State<ViewEnter> createState() => _ViewEnterState();
}

class _ViewEnterState extends State<ViewEnter>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 380),
    )..forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      child: widget.child,
      builder: (context, child) {
        final t = AppCurves.out.transform(_controller.value.clamp(0.0, 1.0));
        return Opacity(
          opacity: t.clamp(0.0, 1.0),
          child: Transform.translate(
            offset: Offset(0, 8 * (1 - t)),
            child: Transform.scale(scale: 0.985 + 0.015 * t, child: child),
          ),
        );
      },
    );
  }
}

// ---------------------------------------------------------------------------
// App shell: rounded clipped surface + ambient glow + toasts
// ---------------------------------------------------------------------------

class AppShell extends StatefulWidget {
  final Widget child;
  const AppShell({super.key, required this.child});

  @override
  State<AppShell> createState() => AppShellState();
}

class _ToastData {
  final int id;
  final String message;
  final bool error;
  _ToastData(this.id, this.message, this.error);
}

class AppShellState extends State<AppShell> {
  final List<_ToastData> _toasts = [];
  int _nextId = 1;

  void showToast(String message, {bool error = false}) {
    if (!mounted) return;
    setState(() {
      _toasts.add(_ToastData(_nextId++, message, error));
    });
  }

  void _removeToast(int id) {
    if (!mounted) return;
    setState(() => _toasts.removeWhere((t) => t.id == id));
  }

  @override
  Widget build(BuildContext context) {
    final isMac = Platform.isMacOS;
    final radius = isMac ? 0.0 : (Platform.isWindows ? 8.0 : 12.0);

    Widget content = ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: ColoredBox(
        color: AppColors.bg,
        child: Stack(
          fit: StackFit.expand,
          children: [
            const Positioned.fill(child: _AmbientGlow()),
            Positioned.fill(child: AppOverlayHost(child: widget.child)),
            Positioned.fill(
              child: IgnorePointer(
                child: Align(
                  alignment: Alignment.bottomCenter,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 18),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        for (final t in _toasts)
                          _ToastItem(
                            key: ValueKey(t.id),
                            message: t.message,
                            error: t.error,
                            onDone: () => _removeToast(t.id),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );

    if (!isMac) {
      content = DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(radius),
          border: Border.all(color: AppColors.hairline, width: 1),
        ),
        child: content,
      );
    }

    return Scaffold(backgroundColor: Colors.transparent, body: content);
  }
}

class _AmbientGlow extends StatefulWidget {
  const _AmbientGlow();

  @override
  State<_AmbientGlow> createState() => _AmbientGlowState();
}

class _AmbientGlowState extends State<_AmbientGlow>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 24000),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (_, _) => CustomPaint(
          painter: _AmbientPainter(AppCurves.std.transform(_controller.value)),
        ),
      ),
    );
  }
}

class _AmbientPainter extends CustomPainter {
  final double t;
  _AmbientPainter(this.t);

  @override
  void paint(Canvas canvas, Size size) {
    final dx = size.width * (-0.02 + 0.04 * t);
    final dy = size.height * (-0.01 + 0.025 * t);
    final scale = 1 + 0.08 * t;
    canvas.save();
    canvas.translate(size.width / 2 + dx, size.height / 2 + dy);
    canvas.scale(scale);
    canvas.translate(-size.width / 2, -size.height / 2);

    void blob(Offset center, Size radii, Color color) {
      canvas.save();
      canvas.clipRect(Offset.zero & size);
      final paint = Paint()
        ..shader = ui.Gradient.radial(
          center,
          radii.width,
          [color, color.withValues(alpha: 0)],
          [0.0, 0.68],
        );
      canvas.save();
      // Make the radial gradient elliptical by scaling around the center.
      canvas.translate(center.dx, center.dy);
      canvas.scale(1, radii.height / radii.width);
      canvas.translate(-center.dx, -center.dy);
      canvas.drawCircle(center, radii.width, paint);
      canvas.restore();
      canvas.restore();
    }

    blob(
      Offset(size.width * 0.22, size.height * 0.06),
      Size(size.width * 0.46, size.height * 0.40),
      const Color.fromRGBO(0, 229, 255, 0.11),
    );
    blob(
      Offset(size.width * 0.84, size.height * 0.94),
      Size(size.width * 0.52, size.height * 0.46),
      const Color.fromRGBO(88, 118, 255, 0.10),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_AmbientPainter old) => old.t != t;
}

// ---------------------------------------------------------------------------
// Toast
// ---------------------------------------------------------------------------

class _ToastItem extends StatefulWidget {
  final String message;
  final bool error;
  final VoidCallback onDone;
  const _ToastItem({
    super.key,
    required this.message,
    required this.error,
    required this.onDone,
  });

  @override
  State<_ToastItem> createState() => _ToastItemState();
}

class _ToastItemState extends State<_ToastItem>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 380),
    )..forward();
    _timer = Timer(const Duration(milliseconds: 3200), () async {
      if (!mounted) return;
      await _controller.reverse();
      if (mounted) widget.onDone();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final borderColor = widget.error
        ? const Color.fromRGBO(255, 107, 102, 0.45)
        : const Color.fromRGBO(0, 229, 255, 0.4);
    final textColor = widget.error
        ? const Color(0xFFFFD9D7)
        : const Color(0xFFCFF6FF);
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final t = _controller.value;
        final opacity = Curves.easeOutCubic.transform(
          (t / (240 / 380)).clamp(0.0, 1.0),
        );
        final springT = AppCurves.spring.transform(t);
        return Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Opacity(
            opacity: opacity,
            child: Transform.translate(
              offset: Offset(0, 12 * (1 - t)),
              child: Transform.scale(
                scale: 0.96 + 0.04 * springT,
                child: child,
              ),
            ),
          ),
        );
      },
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          boxShadow: const [
            BoxShadow(
              color: Color.fromRGBO(0, 0, 0, 0.8),
              blurRadius: 34,
              spreadRadius: -14,
              offset: Offset(0, 14),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: BackdropFilter(
            filter: ui.ImageFilter.blur(sigmaX: 14, sigmaY: 14),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
              decoration: BoxDecoration(
                color: const Color.fromRGBO(20, 32, 52, 0.84),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: borderColor),
              ),
              child: Text(
                widget.message,
                textAlign: TextAlign.center,
                style: hudDisplay(size: 12, color: textColor, height: 1.4),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Overlay host (settings / device info / change password / diagnostics)
// ---------------------------------------------------------------------------

typedef HudOverlayBuilder =
    Widget Function(BuildContext context, VoidCallback close);

class AppOverlayHost extends StatefulWidget {
  final Widget child;
  const AppOverlayHost({super.key, required this.child});

  static AppOverlayController of(BuildContext context) {
    final scope = context
        .dependOnInheritedWidgetOfExactType<_AppOverlayScope>();
    assert(scope != null, 'AppOverlayHost not found in widget tree');
    return scope!.controller;
  }

  @override
  State<AppOverlayHost> createState() => _AppOverlayHostState();
}

class _AppOverlayScope extends InheritedWidget {
  final AppOverlayController controller;
  const _AppOverlayScope({required this.controller, required super.child});

  @override
  bool updateShouldNotify(_AppOverlayScope old) => old.controller != controller;
}

class AppOverlayController {
  final _AppOverlayHostState _state;
  AppOverlayController._(this._state);

  void show(HudOverlayBuilder builder) => _state._show(builder);
  void closeTop() => _state._closeTop();
}

class _OverlayItem {
  final int id;
  final HudOverlayBuilder builder;
  bool closing = false;
  _OverlayItem(this.id, this.builder);
}

class _AppOverlayHostState extends State<AppOverlayHost> {
  final List<_OverlayItem> _items = [];
  late final AppOverlayController _controller = AppOverlayController._(this);
  int _nextId = 1;

  void _show(HudOverlayBuilder builder) {
    setState(() {
      _items.add(_OverlayItem(_nextId++, builder));
    });
  }

  void _closeItem(_OverlayItem item) {
    if (item.closing) return;
    setState(() => item.closing = true);
  }

  void _closeTop() {
    if (_items.isEmpty) return;
    _closeItem(_items.last);
  }

  void _removeItem(_OverlayItem item) {
    if (!mounted) return;
    setState(() => _items.remove(item));
  }

  @override
  Widget build(BuildContext context) {
    return _AppOverlayScope(
      controller: _controller,
      child: Stack(
        fit: StackFit.expand,
        children: [
          widget.child,
          for (final item in _items)
            Positioned.fill(
              child: _OverlayLayer(
                key: ValueKey(item.id),
                closing: item.closing,
                onCloseRequested: () => _closeItem(item),
                onDismissed: () => _removeItem(item),
                builder: (ctx) => item.builder(ctx, () => _closeItem(item)),
              ),
            ),
        ],
      ),
    );
  }
}

class _OverlayLayer extends StatefulWidget {
  final bool closing;
  final VoidCallback onCloseRequested;
  final VoidCallback onDismissed;
  final WidgetBuilder builder;
  const _OverlayLayer({
    super.key,
    required this.closing,
    required this.onCloseRequested,
    required this.onDismissed,
    required this.builder,
  });

  @override
  State<_OverlayLayer> createState() => _OverlayLayerState();
}

class _OverlayLayerState extends State<_OverlayLayer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 380),
    );
    _controller.addStatusListener((status) {
      if (status == AnimationStatus.dismissed) {
        widget.onDismissed();
      }
    });
    _controller.forward();
  }

  @override
  void didUpdateWidget(_OverlayLayer old) {
    super.didUpdateWidget(old);
    if (widget.closing && !old.closing && !_controller.isDismissed) {
      _controller.reverse();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Focus(
      autofocus: true,
      onKeyEvent: (node, event) {
        if (event is KeyDownEvent &&
            event.logicalKey == LogicalKeyboardKey.escape) {
          widget.onCloseRequested();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, child) {
          final t = _controller.value;
          final opacity = Curves.easeOutCubic.transform(
            (t / (240 / 380)).clamp(0.0, 1.0),
          );
          final springT = AppCurves.spring.transform(t);
          return Stack(
            fit: StackFit.expand,
            children: [
              if (opacity > 0)
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: widget.onCloseRequested,
                  child: BackdropFilter(
                    filter: ui.ImageFilter.blur(
                      sigmaX: 16 * opacity,
                      sigmaY: 16 * opacity,
                    ),
                    child: ColoredBox(
                      color: Color.fromRGBO(6, 10, 20, 0.5 * opacity),
                    ),
                  ),
                ),
              Center(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 46, 12, 12),
                  child: Opacity(
                    opacity: opacity,
                    child: Transform.translate(
                      offset: Offset(0, 10 * (1 - springT)),
                      child: Transform.scale(
                        scale: 0.94 + 0.06 * springT,
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () {},
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 320),
                            child: Container(
                              width: double.infinity,
                              padding: const EdgeInsets.fromLTRB(
                                18,
                                14,
                                18,
                                16,
                              ),
                              decoration: BoxDecoration(
                                gradient: const LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [
                                    Color.fromRGBO(30, 45, 70, 0.92),
                                    Color.fromRGBO(16, 26, 44, 0.95),
                                  ],
                                ),
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: const Color.fromRGBO(
                                    148,
                                    163,
                                    184,
                                    0.2,
                                  ),
                                ),
                                boxShadow: const [
                                  BoxShadow(
                                    color: Color.fromRGBO(0, 0, 0, 0.78),
                                    blurRadius: 64,
                                    spreadRadius: -18,
                                    offset: Offset(0, 28),
                                  ),
                                ],
                              ),
                              child: ScrollConfiguration(
                                behavior: ScrollConfiguration.of(context)
                                    .copyWith(
                                      scrollbars: false,
                                      dragDevices: {
                                        ui.PointerDeviceKind.touch,
                                        ui.PointerDeviceKind.mouse,
                                        ui.PointerDeviceKind.trackpad,
                                        ui.PointerDeviceKind.stylus,
                                      },
                                    ),
                                child: SingleChildScrollView(
                                  primary: false,
                                  child: child,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
        child: widget.builder(context),
      ),
    );
  }
}
