import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/app_controller.dart';
import '../core/i18n.dart';
import 'theme.dart';
import 'widgets.dart';

class SplashView extends StatefulWidget {
  final AppController controller;
  const SplashView({super.key, required this.controller});

  @override
  State<SplashView> createState() => _SplashViewState();
}

class _SplashViewState extends State<SplashView> with TickerProviderStateMixin {
  late final AnimationController _grid;
  late final AnimationController _ring;
  late final AnimationController _scan;
  late final AnimationController _pop;
  late final AnimationController _content;
  late final AnimationController _breathe;
  late final AnimationController _dots;
  late final AnimationController _cursor;

  AppController get c => widget.controller;

  @override
  void initState() {
    super.initState();
    _grid = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 14000),
    )..repeat();
    _ring = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1900),
    )..repeat();
    _scan = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1900),
    )..repeat();
    _pop = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 620),
    )..forward();
    _content = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..forward();
    _breathe = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat();
    _dots = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat();
    _cursor = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1050),
    )..repeat();
  }

  @override
  void dispose() {
    for (final a in [
      _grid,
      _ring,
      _scan,
      _pop,
      _content,
      _breathe,
      _dots,
      _cursor,
    ]) {
      a.dispose();
    }
    super.dispose();
  }

  Widget _fadeUp({required double delayMs, required Widget child}) {
    return AnimatedBuilder(
      animation: _content,
      child: child,
      builder: (context, inner) {
        final elapsed = _content.value * 900.0;
        final t = ((elapsed - delayMs) / 550.0).clamp(0.0, 1.0);
        final curved = Curves.easeOutCubic.transform(t);
        return Opacity(
          opacity: curved,
          child: Transform.translate(
            offset: Offset(0, 10 * (1 - curved)),
            child: inner,
          ),
        );
      },
    );
  }

  Widget _ringStack() {
    Widget ring(int index, double size, double delayMs, CustomPainter painter) {
      return AnimatedBuilder(
        animation: _ring,
        child: SizedBox(
          width: size,
          height: size,
          child: CustomPaint(painter: painter),
        ),
        builder: (context, child) {
          final ms = _ring.value * 1900.0 - delayMs;
          double t;
          if (ms <= 0) {
            t = 0;
          } else {
            t = (ms % 1900.0) / 1900.0;
          }
          // ring-fade: 0% opacity 0 scale .95; 40% opacity 1; 100% opacity 0 scale 1.08
          double opacity;
          double scale;
          if (t < 0.4) {
            final k = Curves.easeOut.transform(t / 0.4);
            opacity = k;
            scale = 0.95 + 0.03 * t / 0.4;
          } else {
            final k = Curves.easeOut.transform((t - 0.4) / 0.6);
            opacity = 1 - k;
            scale = 0.98 + 0.10 * ((t - 0.4) / 0.6);
          }
          return Opacity(
            opacity: opacity.clamp(0.0, 1.0),
            child: Transform.scale(scale: scale, child: child),
          );
        },
      );
    }

    return SizedBox(
      width: 132,
      height: 132,
      child: Stack(
        alignment: Alignment.center,
        children: [
          ring(0, 98, 0, _RingPainter.ring1()),
          ring(1, 114, 400, _RingPainter.ring2()),
          ring(2, 132, 800, _RingPainter.ring3()),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: c,
      builder: (context, _) {
        final rawName = c.config.nickname.isNotEmpty
            ? c.config.nickname
            : (c.config.username.isNotEmpty ? c.config.username : '-');
        final name = rawName.isEmpty ? '-' : rawName;
        final error = c.autoLoginError;

        return Column(
          children: [
            const TermTitlebar(title: 'auto_terminal'),
            Expanded(
              child: ClipRect(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    // radial glow background
                    const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: RadialGradient(
                          center: Alignment(0, -0.24),
                          radius: 0.78,
                          colors: [
                            Color.fromRGBO(0, 229, 255, 0.07),
                            Colors.transparent,
                          ],
                        ),
                      ),
                    ),
                    // perspective grid horizon
                    _PerspectiveGrid(animation: _grid),
                    Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _ringStackWithAvatar(name),
                          const SizedBox(height: 16),
                          _fadeUp(
                            delayMs: 200,
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 288),
                              child: Text(
                                name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.center,
                                style: hudDisplay(
                                  size: 15,
                                  weight: FontWeight.w600,
                                  color: AppColors.text,
                                  letterSpacing: -0.15,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 16),
                          _fadeUp(
                            delayMs: 340,
                            child: AnimatedBuilder(
                              animation: Listenable.merge([
                                _breathe,
                                _dots,
                                _cursor,
                              ]),
                              builder: (context, _) {
                                final bp = _breathe.value;
                                final k = bp < 0.5
                                    ? AppCurves.std.transform(bp * 2)
                                    : AppCurves.std.transform((1 - bp) * 2);
                                final dotScale = 1 - 0.38 * k;
                                final dotOpacity = 1 - 0.55 * k;
                                final glow = 10 - 6 * k;
                                final dots =
                                    '.' * ((_dots.value * 4).floor() % 4);
                                final cursorOpacity = _cursor.value < 0.5
                                    ? 1.0
                                    : 0.0;
                                return Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Opacity(
                                      opacity: dotOpacity,
                                      child: Transform.scale(
                                        scale: dotScale,
                                        child: Container(
                                          width: 6,
                                          height: 6,
                                          decoration: BoxDecoration(
                                            color: AppColors.accent,
                                            shape: BoxShape.circle,
                                            boxShadow: [
                                              BoxShadow(
                                                color: AppColors.accent,
                                                blurRadius: glow,
                                                spreadRadius: 0,
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      I18n.t(
                                        'login.autoLoggingIn',
                                      ).toUpperCase(),
                                      style: hudMono(
                                        size: 11,
                                        color: AppColors.text3,
                                        letterSpacing: 1.1,
                                        height: 1.3,
                                      ),
                                    ),
                                    Text(
                                      dots,
                                      style: hudMono(
                                        size: 11,
                                        color: AppColors.text3,
                                        letterSpacing: 1.1,
                                        height: 1.3,
                                      ),
                                    ),
                                    Opacity(
                                      opacity: cursorOpacity,
                                      child: Text(
                                        '_',
                                        style: hudMono(
                                          size: 11,
                                          color: AppColors.accent,
                                          letterSpacing: 1.1,
                                          height: 1.3,
                                        ),
                                      ),
                                    ),
                                  ],
                                );
                              },
                            ),
                          ),
                          const SizedBox(height: 16),
                          ConstrainedBox(
                            constraints: const BoxConstraints(
                              maxWidth: 302,
                              minHeight: 15,
                            ),
                            child: AnimatedOpacity(
                              opacity: error != null ? 1 : 0,
                              duration: const Duration(milliseconds: 240),
                              curve: AppCurves.out,
                              child: Text(
                                error ?? '',
                                textAlign: TextAlign.center,
                                style: hudMono(
                                  size: 11,
                                  color: AppColors.danger,
                                  height: 1.5,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _ringStackWithAvatar(String name) {
    final initial = name.trim().isEmpty
        ? '?'
        : name.trim().characters.first.toUpperCase();
    return SizedBox(
      width: 132,
      height: 132,
      child: Stack(
        alignment: Alignment.center,
        children: [
          _ringStack(),
          AnimatedBuilder(
            animation: _pop,
            builder: (context, child) {
              final t = _pop.value;
              double scale;
              double opacity;
              if (t < 0.6) {
                final k = AppCurves.spring.transform(t / 0.6);
                scale = 0.6 + 0.46 * k;
                opacity = Curves.easeOut.transform(t / 0.6);
              } else {
                final k = AppCurves.spring.transform((t - 0.6) / 0.4);
                scale = 1.06 - 0.06 * k;
                opacity = 1;
              }
              return Opacity(
                opacity: opacity.clamp(0.0, 1.0),
                child: Transform.scale(scale: scale, child: child),
              );
            },
            child: Container(
              width: 84,
              height: 84,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color.fromRGBO(0, 0, 0, 0.28),
                border: Border.all(
                  color: const Color.fromRGBO(59, 244, 160, 0.45),
                ),
                boxShadow: const [
                  BoxShadow(
                    color: Color.fromRGBO(59, 244, 160, 0.2),
                    blurRadius: 32,
                    spreadRadius: 0,
                  ),
                ],
              ),
              child: ClipOval(
                child: HudAvatar(url: '', initial: initial, size: 82),
              ),
            ),
          ),
          // scan line
          AnimatedBuilder(
            animation: _scan,
            builder: (context, _) {
              final t = _scan.value;
              final y = -48 + 96 * t;
              double opacity;
              if (t < 0.2) {
                opacity = 0.85 * (t / 0.2);
              } else if (t < 0.8) {
                opacity = 0.85;
              } else {
                opacity = 0.85 * (1 - (t - 0.8) / 0.2);
              }
              return Transform.translate(
                offset: Offset(0, y),
                child: Opacity(
                  opacity: opacity.clamp(0.0, 1.0),
                  child: Container(
                    width: 88,
                    height: 2,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(2),
                      gradient: const LinearGradient(
                        colors: [
                          Colors.transparent,
                          Color.fromRGBO(0, 229, 255, 0.9),
                          Colors.transparent,
                        ],
                      ),
                      boxShadow: const [
                        BoxShadow(
                          color: Color.fromRGBO(0, 229, 255, 0.65),
                          blurRadius: 12,
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  final int kind;
  _RingPainter.ring1() : kind = 1;
  _RingPainter.ring2() : kind = 2;
  _RingPainter.ring3() : kind = 3;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.width / 2 - 0.5;
    final rect = Rect.fromCircle(center: center, radius: radius);
    if (kind == 1) {
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.fromRGBO(0, 229, 255, 0.5),
            Color.fromRGBO(0, 229, 255, 0.14),
            Color.fromRGBO(0, 229, 255, 0.0),
          ],
          stops: [0.1, 0.6, 1.0],
        ).createShader(rect);
      canvas.drawArc(rect, -math.pi * 0.8, math.pi * 0.72, false, paint);
    } else if (kind == 2) {
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..shader = const LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [
            Color.fromRGBO(59, 244, 160, 0.0),
            Color.fromRGBO(59, 244, 160, 0.1),
            Color.fromRGBO(59, 244, 160, 0.4),
          ],
        ).createShader(rect);
      canvas.drawArc(rect, math.pi * 0.25, math.pi, false, paint);
    } else {
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = const Color.fromRGBO(0, 229, 255, 0.16);
      final path = Path()
        ..addOval(Rect.fromCircle(center: center, radius: radius));
      final dash = 4.0;
      final gap = 4.0;
      for (final metric in path.computeMetrics()) {
        double d = 0;
        while (d < metric.length) {
          canvas.drawPath(metric.extractPath(d, d + dash), paint);
          d += dash + gap;
        }
      }
    }
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.kind != kind;
}

class _PerspectiveGrid extends StatelessWidget {
  final Animation<double> animation;
  const _PerspectiveGrid({required this.animation});

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final w = constraints.maxWidth;
          final h = constraints.maxHeight;
          return ShaderMask(
            blendMode: BlendMode.dstIn,
            shaderCallback: (bounds) => const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Colors.transparent,
                Colors.transparent,
                Colors.black,
                Colors.black,
                Colors.transparent,
              ],
              stops: [0.0, 0.34, 0.62, 0.92, 1.0],
            ).createShader(bounds),
            child: ClipRect(
              child: Stack(
                children: [
                  Positioned(
                    left: -w / 2,
                    top: -h / 2,
                    width: w * 2,
                    height: h * 2,
                    child: AnimatedBuilder(
                      animation: animation,
                      builder: (context, child) {
                        final ty = 26 * animation.value;
                        final m = Matrix4.identity()
                          ..setEntry(3, 2, 0.001923)
                          ..rotateX(math.pi / 3)
                          ..translateByDouble(0.0, ty, 0.0, 1.0);
                        return Transform(
                          alignment: Alignment.center,
                          transform: m,
                          child: child,
                        );
                      },
                      child: const CustomPaint(painter: _GridPainter()),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _GridPainter extends CustomPainter {
  const _GridPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color.fromRGBO(0, 229, 255, 0.05)
      ..strokeWidth = 1;
    const spacing = 26.0;
    for (double x = 0; x <= size.width; x += spacing) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
    for (double y = 0; y <= size.height; y += spacing) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(_GridPainter old) => false;
}
