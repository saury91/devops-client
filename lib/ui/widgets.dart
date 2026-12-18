import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:window_manager/window_manager.dart';

import '../core/i18n.dart';
import 'theme.dart';

// ---------------------------------------------------------------------------
// Icons (hand-drawn to match the old inline SVG strokes)
// ---------------------------------------------------------------------------

enum HudGlyph { user, lock, eyeOff, eyeOn, logout }

class HudIcon extends StatelessWidget {
  final HudGlyph glyph;
  final double size;
  final Color color;
  final double strokeWidth;
  const HudIcon({
    super.key,
    required this.glyph,
    this.size = 14,
    this.color = AppColors.text3,
    this.strokeWidth = 2,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: _HudIconPainter(glyph, color, strokeWidth)),
    );
  }
}

class _HudIconPainter extends CustomPainter {
  final HudGlyph glyph;
  final Color color;
  final double strokeWidth;
  _HudIconPainter(this.glyph, this.color, this.strokeWidth);

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / 24.0;
    canvas.save();
    canvas.scale(scale, scale);
    // The svg viewBox stroke width (1.5 or 2) is scaled along with the canvas.
    final userStroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final fill = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    switch (glyph) {
      case HudGlyph.user:
        canvas.drawCircle(const Offset(12, 7), 4, userStroke);
        final body = Path()
          ..moveTo(20, 21)
          ..lineTo(20, 19)
          ..cubicTo(20, 16.79, 18.21, 15, 16, 15)
          ..lineTo(8, 15)
          ..cubicTo(5.79, 15, 4, 16.79, 4, 19)
          ..lineTo(4, 21);
        canvas.drawPath(body, userStroke);
      case HudGlyph.lock:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(3, 11, 18, 11),
            const Radius.circular(2),
          ),
          userStroke,
        );
        final shackle = Path()
          ..moveTo(7, 11)
          ..lineTo(7, 7)
          ..cubicTo(7, 4.24, 9.24, 2, 12, 2)
          ..cubicTo(14.76, 2, 17, 4.24, 17, 7)
          ..lineTo(17, 11);
        canvas.drawPath(shackle, userStroke);
        canvas.drawCircle(const Offset(12, 16), 1, fill);
      case HudGlyph.eyeOn:
        final eye = Path()
          ..moveTo(1, 12)
          ..cubicTo(3.5, 7.5, 7.2, 4, 12, 4)
          ..cubicTo(16.8, 4, 20.5, 7.5, 23, 12)
          ..cubicTo(20.5, 16.5, 16.8, 20, 12, 20)
          ..cubicTo(7.2, 20, 3.5, 16.5, 1, 12)
          ..close();
        canvas.drawPath(eye, userStroke);
        canvas.drawCircle(const Offset(12, 12), 3, userStroke);
      case HudGlyph.eyeOff:
        final eye = Path()
          ..moveTo(17.94, 17.94)
          ..cubicTo(16.2, 19.35, 14.2, 20, 12, 20)
          ..cubicTo(7.2, 20, 3.5, 16.5, 1, 12)
          ..cubicTo(2.4, 9.8, 4.1, 7.8, 6.06, 6.06);
        canvas.drawPath(eye, userStroke);
        final eye2 = Path()
          ..moveTo(9.9, 4.24)
          ..cubicTo(10.6, 4.08, 11.3, 4, 12, 4)
          ..cubicTo(16.8, 4, 20.5, 7.5, 23, 12)
          ..cubicTo(22, 13.9, 20.8, 15.6, 19.4, 16.9);
        canvas.drawPath(eye2, userStroke);
        canvas.drawLine(const Offset(1, 1), const Offset(23, 23), userStroke);
      case HudGlyph.logout:
        final door = Path()
          ..moveTo(9, 21)
          ..lineTo(6, 21)
          ..cubicTo(4.5, 21, 3, 20, 3, 18)
          ..lineTo(3, 6)
          ..cubicTo(3, 4, 4.5, 3, 6, 3)
          ..lineTo(9, 3);
        canvas.drawPath(door, userStroke);
        final arrow = Path()
          ..moveTo(16, 17)
          ..lineTo(21, 12)
          ..lineTo(16, 7);
        canvas.drawPath(arrow, userStroke);
        canvas.drawLine(const Offset(21, 12), const Offset(9, 12), userStroke);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_HudIconPainter old) =>
      old.glyph != glyph ||
      old.color != color ||
      old.strokeWidth != strokeWidth;
}

// ---------------------------------------------------------------------------
// Titlebar
// ---------------------------------------------------------------------------

class TermTitlebar extends StatelessWidget {
  final String title;
  final Widget? trailing;
  final VoidCallback? onHide;
  final VoidCallback? onMinimize;

  const TermTitlebar({
    super.key,
    required this.title,
    this.trailing,
    this.onHide,
    this.onMinimize,
  });

  @override
  Widget build(BuildContext context) {
    final isMac = defaultTargetPlatform == TargetPlatform.macOS;
    final titleChild = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          title.toUpperCase(),
          style: hudMono(size: 11, letterSpacing: 0.88, color: AppColors.text3),
        ),
        if (kDebugMode) const _DevBadge(),
      ],
    );

    final Widget row;
    if (isMac) {
      row = Padding(
        padding: const EdgeInsets.only(left: 76, right: 12),
        child: Row(children: [titleChild, const Spacer(), ?trailing]),
      );
    } else {
      row = Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Row(
          children: [
            Expanded(
              child: Align(
                alignment: Alignment.centerLeft,
                child: _TrafficLights(
                  onHide: onHide ?? () => windowManager.hide(),
                  onMinimize: onMinimize ?? () => windowManager.minimize(),
                ),
              ),
            ),
            titleChild,
            Expanded(
              child: Align(
                alignment: Alignment.centerRight,
                child: trailing ?? const SizedBox.shrink(),
              ),
            ),
          ],
        ),
      );
    }

    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onPanStart: (_) {
        windowManager.startDragging();
      },
      child: Container(
        height: 38,
        decoration: const BoxDecoration(
          color: Color.fromRGBO(255, 255, 255, 0.022),
          border: Border(bottom: BorderSide(color: AppColors.hairlineSoft)),
        ),
        child: row,
      ),
    );
  }
}

class _DevBadge extends StatelessWidget {
  const _DevBadge();

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(left: 6),
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
      decoration: BoxDecoration(
        color: const Color.fromRGBO(255, 194, 75, 0.14),
        border: Border.all(color: const Color.fromRGBO(255, 194, 75, 0.5)),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        'DEV',
        style: hudMono(
          size: 10,
          color: AppColors.warn,
          letterSpacing: 0.8,
          height: 1.4,
        ),
      ),
    );
  }
}

class _TrafficLights extends StatefulWidget {
  final VoidCallback onHide;
  final VoidCallback onMinimize;
  const _TrafficLights({required this.onHide, required this.onMinimize});

  @override
  State<_TrafficLights> createState() => _TrafficLightsState();
}

class _TrafficLightsState extends State<_TrafficLights> {
  bool _groupHover = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => _groupHover = true),
      onExit: (_) => setState(() => _groupHover = false),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _Dot(
            color: const Color(0xFFFF5F57),
            symbol: '×',
            tooltip: I18n.t('window.hide'),
            showSymbol: _groupHover,
            onTap: widget.onHide,
          ),
          const SizedBox(width: 8),
          _Dot(
            color: const Color(0xFFFEBC2E),
            symbol: '−',
            tooltip: I18n.t('window.minimize'),
            showSymbol: _groupHover,
            onTap: widget.onMinimize,
          ),
        ],
      ),
    );
  }
}

class _Dot extends StatefulWidget {
  final Color color;
  final String symbol;
  final String tooltip;
  final bool showSymbol;
  final VoidCallback onTap;
  const _Dot({
    required this.color,
    required this.symbol,
    required this.tooltip,
    required this.showSymbol,
    required this.onTap,
  });

  @override
  State<_Dot> createState() => _DotState();
}

class _DotState extends State<_Dot> {
  bool _hover = false;
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: widget.tooltip,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        onTapDown: (_) => setState(() => _down = true),
        onTapUp: (_) => setState(() => _down = false),
        onTapCancel: () => setState(() => _down = false),
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => setState(() => _hover = true),
          onExit: (_) => setState(() => _hover = false),
          child: AnimatedScale(
            scale: _down ? 0.9 : (_hover ? 1.08 : 1.0),
            duration: const Duration(milliseconds: 170),
            curve: AppCurves.spring,
            child: Container(
              width: 12,
              height: 12,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: widget.color,
                shape: BoxShape.circle,
                border: Border.all(
                  color: const Color.fromRGBO(0, 0, 0, 0.14),
                  width: 0.5,
                ),
              ),
              child: AnimatedDefaultTextStyle(
                duration: const Duration(milliseconds: 170),
                curve: AppCurves.out,
                style: hudDisplay(
                  size: 8,
                  weight: FontWeight.w600,
                  height: 1,
                  color: widget.showSymbol
                      ? const Color.fromRGBO(0, 0, 0, 0.55)
                      : Colors.transparent,
                ),
                child: Text(widget.symbol),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class GearButton extends StatefulWidget {
  final VoidCallback onPressed;
  const GearButton({super.key, required this.onPressed});

  @override
  State<GearButton> createState() => _GearButtonState();
}

class _GearButtonState extends State<GearButton> {
  bool _hover = false;
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: I18n.t('settings.title'),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) {
          setState(() {
            _hover = false;
            _down = false;
          });
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onPressed,
          onTapDown: (_) => setState(() => _down = true),
          onTapUp: (_) => setState(() => _down = false),
          onTapCancel: () => setState(() => _down = false),
          child: AnimatedScale(
            scale: _down ? 0.9 : 1.0,
            duration: const Duration(milliseconds: 170),
            curve: AppCurves.spring,
            child: AnimatedRotation(
              turns: _hover ? 60 / 360 : 0,
              duration: const Duration(milliseconds: 380),
              curve: AppCurves.spring,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 170),
                width: 28,
                height: 28,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: _hover ? AppColors.fill1 : Colors.transparent,
                  border: Border.all(
                    color: _hover ? AppColors.hairline : Colors.transparent,
                  ),
                ),
                child: AnimatedDefaultTextStyle(
                  duration: const Duration(milliseconds: 170),
                  style: hudDisplay(
                    size: 14,
                    height: 1.0,
                    color: _hover ? AppColors.accent : AppColors.text3,
                  ),
                  child: const Text('⚙'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Buttons
// ---------------------------------------------------------------------------

List<double> _saturationMatrix(double s) {
  const lr = 0.213, lg = 0.715, lb = 0.072;
  final sr = (1 - s) * lr;
  final sg = (1 - s) * lg;
  final sb = (1 - s) * lb;
  return [
    sr + s,
    sg,
    sb,
    0,
    0,
    sr,
    sg + s,
    sb,
    0,
    0,
    sr,
    sg,
    sb + s,
    0,
    0,
    0,
    0,
    0,
    1,
    0,
  ];
}

class ScanButton extends StatefulWidget {
  final String label;
  final VoidCallback? onPressed;
  final bool loading;
  final bool done;
  final String? doneLabel;
  final double height;
  final double fontSize;
  final double marginTop;
  final double radius;

  const ScanButton({
    super.key,
    required this.label,
    this.onPressed,
    this.loading = false,
    this.done = false,
    this.doneLabel,
    this.height = 42,
    this.fontSize = 12,
    this.marginTop = 8,
    this.radius = 10,
  });

  @override
  State<ScanButton> createState() => _ScanButtonState();
}

class _ScanButtonState extends State<ScanButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _shimmer;
  bool _hover = false;
  bool _down = false;

  bool get _disabled => widget.onPressed == null || widget.loading;

  @override
  void initState() {
    super.initState();
    _shimmer = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 560),
    );
    if (widget.loading) {
      _shimmer.duration = const Duration(milliseconds: 1400);
      _shimmer.repeat();
    }
  }

  @override
  void didUpdateWidget(ScanButton old) {
    super.didUpdateWidget(old);
    if (widget.loading != old.loading) {
      if (widget.loading) {
        _shimmer.duration = const Duration(milliseconds: 1400);
        _shimmer.repeat();
      } else {
        _shimmer.duration = const Duration(milliseconds: 560);
        _shimmer.stop();
        _shimmer.value = 0;
      }
    }
  }

  @override
  void dispose() {
    _shimmer.dispose();
    super.dispose();
  }

  void _onEnter(bool v) {
    if (_hover == v) return;
    setState(() => _hover = v);
    if (v && !_disabled && !widget.loading) {
      _shimmer.duration = const Duration(milliseconds: 560);
      _shimmer.forward(from: 0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final gradColors = widget.done
        ? const [Color(0xFF7CF7C0), Color(0xFF2FD98C)]
        : const [AppColors.accentStrong, AppColors.accentDeep];
    final shadows = widget.done
        ? const [
            BoxShadow(
              color: Color.fromRGBO(59, 244, 160, 0.65),
              blurRadius: 22,
              spreadRadius: -10,
              offset: Offset(0, 8),
            ),
          ]
        : _disabled
        ? const <BoxShadow>[]
        : _hover
        ? const [
            BoxShadow(
              color: Color.fromRGBO(0, 0, 0, 0.32),
              blurRadius: 2,
              offset: Offset(0, 1),
            ),
            BoxShadow(
              color: Color.fromRGBO(0, 229, 255, 0.8),
              blurRadius: 32,
              spreadRadius: -10,
              offset: Offset(0, 14),
            ),
          ]
        : const [
            BoxShadow(
              color: Color.fromRGBO(0, 0, 0, 0.32),
              blurRadius: 2,
              offset: Offset(0, 1),
            ),
            BoxShadow(
              color: Color.fromRGBO(0, 229, 255, 0.62),
              blurRadius: 22,
              spreadRadius: -10,
              offset: Offset(0, 8),
            ),
          ];

    Widget content = AnimatedSlide(
      offset: _hover && !_disabled ? const Offset(0, -1 / 42) : Offset.zero,
      duration: const Duration(milliseconds: 170),
      curve: AppCurves.spring,
      child: AnimatedScale(
        scale: _down && !_disabled ? 0.985 : 1.0,
        duration: const Duration(milliseconds: 170),
        curve: AppCurves.spring,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 240),
          curve: AppCurves.out,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(widget.radius),
            boxShadow: shadows,
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(widget.radius),
            child: SizedBox(
              height: widget.height,
              width: double.infinity,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 240),
                    curve: AppCurves.out,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: gradColors,
                      ),
                    ),
                  ),
                  // Inset top highlight / bottom shade.
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    height: 1,
                    child: ColoredBox(
                      color: const Color.fromRGBO(255, 255, 255, 0.38),
                    ),
                  ),
                  Positioned(
                    bottom: 0,
                    left: 0,
                    right: 0,
                    height: 1,
                    child: ColoredBox(
                      color: const Color.fromRGBO(0, 0, 0, 0.14),
                    ),
                  ),
                  // Shimmer.
                  AnimatedBuilder(
                    animation: _shimmer,
                    builder: (context, _) {
                      final v = _shimmer.value;
                      final op = v <= 0
                          ? 0.0
                          : (v < 0.18
                                ? v / 0.18
                                : math.max(0.0, 1 - (v - 0.18) / 0.82));
                      final tx = (-1.7 + 5.0 * v) * 0.45;
                      return IgnorePointer(
                        child: FractionallySizedBox(
                          widthFactor: 0.45,
                          heightFactor: 1,
                          alignment: Alignment.centerLeft,
                          child: FractionalTranslation(
                            translation: Offset(tx, 0),
                            child: Transform(
                              alignment: Alignment.center,
                              transform: Matrix4.skewX(-0.3249),
                              child: Opacity(
                                opacity: op,
                                child: const DecoratedBox(
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      begin: Alignment(-1, -0.15),
                                      end: Alignment(1, 0.15),
                                      colors: [
                                        Colors.transparent,
                                        Color.fromRGBO(255, 255, 255, 0.5),
                                        Colors.transparent,
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                  Center(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (widget.loading) ...[
                            SizedBox(
                              width: widget.fontSize * 0.85,
                              height: widget.fontSize * 0.85,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: AppColors.accentInk,
                                backgroundColor: const Color.fromRGBO(
                                  4,
                                  22,
                                  29,
                                  0.25,
                                ),
                              ),
                            ),
                            SizedBox(width: widget.fontSize * 0.6),
                          ],
                          Flexible(
                            child: Text(
                              (widget.done
                                      ? (widget.doneLabel ?? widget.label)
                                      : widget.label)
                                  .toUpperCase(),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: hudMono(
                                size: widget.fontSize,
                                weight: FontWeight.w600,
                                color: AppColors.accentInk,
                                letterSpacing: widget.fontSize * 0.1,
                                height: 1.0,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    if (_disabled) {
      content = Opacity(
        opacity: 0.45,
        child: ColorFiltered(
          colorFilter: ColorFilter.matrix(_saturationMatrix(0.45)),
          child: content,
        ),
      );
    }

    return Padding(
      padding: EdgeInsets.only(top: widget.marginTop),
      child: MouseRegion(
        cursor: _disabled ? SystemMouseCursors.basic : SystemMouseCursors.click,
        onEnter: (_) => _onEnter(true),
        onExit: (_) {
          _onEnter(false);
          if (_down) setState(() => _down = false);
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _disabled ? null : widget.onPressed,
          onTapDown: (_) => setState(() => _down = true),
          onTapUp: (_) => setState(() => _down = false),
          onTapCancel: () => setState(() => _down = false),
          child: content,
        ),
      ),
    );
  }
}

class GhostButton extends StatefulWidget {
  final String label;
  final VoidCallback? onPressed;
  final double height;
  final double fontSize;

  const GhostButton({
    super.key,
    required this.label,
    this.onPressed,
    this.height = 26,
    this.fontSize = 11,
  });

  @override
  State<GhostButton> createState() => _GhostButtonState();
}

class _GhostButtonState extends State<GhostButton> {
  bool _hover = false;
  bool _down = false;

  bool get _disabled => widget.onPressed == null;

  @override
  Widget build(BuildContext context) {
    final enabled = !_disabled;
    final active = _hover && enabled;
    return MouseRegion(
      cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() {
        _hover = false;
        _down = false;
      }),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onPressed,
        onTapDown: enabled ? (_) => setState(() => _down = true) : null,
        onTapUp: enabled ? (_) => setState(() => _down = false) : null,
        onTapCancel: enabled ? () => setState(() => _down = false) : null,
        child: Opacity(
          opacity: enabled ? 1 : 0.4,
          child: AnimatedScale(
            scale: _down && enabled ? 0.95 : 1.0,
            duration: const Duration(milliseconds: 170),
            curve: AppCurves.spring,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 170),
              curve: AppCurves.out,
              height: widget.height,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: active ? AppColors.accentTint : AppColors.fill1,
                border: Border.all(
                  color: active ? AppColors.accentLine : AppColors.hairline,
                ),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                widget.label,
                maxLines: 1,
                style: hudMono(
                  size: widget.fontSize,
                  color: active ? AppColors.accent : AppColors.text2,
                  letterSpacing: widget.fontSize * 0.06,
                  height: 1.0,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Inputs and labels
// ---------------------------------------------------------------------------

class HudLabel extends StatelessWidget {
  final String text;
  final HudGlyph? icon;
  final Color? color;
  final double marginBottom;
  const HudLabel(
    this.text, {
    super.key,
    this.icon,
    this.color,
    this.marginBottom = 7,
  });

  @override
  Widget build(BuildContext context) {
    final c = color ?? AppColors.text3;
    return Padding(
      padding: EdgeInsets.only(bottom: marginBottom),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Opacity(
              opacity: 0.75,
              child: HudIcon(
                glyph: icon!,
                size: 12,
                color: c,
                strokeWidth: 1.5,
              ),
            ),
            const SizedBox(width: 6),
          ],
          Text(
            text.toUpperCase(),
            style: hudMono(size: 11, color: c, letterSpacing: 1.1, height: 1.3),
          ),
        ],
      ),
    );
  }
}

class HudInput extends StatefulWidget {
  final TextEditingController controller;
  final FocusNode? focusNode;
  final double height;
  final double fontSize;
  final double rightPadding;
  final String? hintText;
  final bool obscureText;
  final bool enabled;
  final bool autofocus;
  final TextInputAction? textInputAction;
  final TextInputType? keyboardType;
  final void Function(String)? onSubmitted;
  final VoidCallback? onTap;

  const HudInput({
    super.key,
    required this.controller,
    this.focusNode,
    this.height = 40,
    this.fontSize = 13,
    this.rightPadding = 12,
    this.hintText,
    this.obscureText = false,
    this.enabled = true,
    this.autofocus = false,
    this.textInputAction,
    this.keyboardType,
    this.onSubmitted,
    this.onTap,
  });

  @override
  State<HudInput> createState() => _HudInputState();
}

class _HudInputState extends State<HudInput> {
  FocusNode? _ownNode;
  bool _focused = false;
  bool _hover = false;

  FocusNode get _node => widget.focusNode ?? _ownNode!;

  @override
  void initState() {
    super.initState();
    if (widget.focusNode == null) {
      _ownNode = FocusNode();
    }
    _node.addListener(_onFocus);
    _focused = _node.hasFocus;
  }

  @override
  void didUpdateWidget(HudInput old) {
    super.didUpdateWidget(old);
    if (old.focusNode != widget.focusNode) {
      old.focusNode?.removeListener(_onFocus);
      _ownNode?.removeListener(_onFocus);
      if (widget.focusNode == null && _ownNode == null) {
        _ownNode = FocusNode();
      }
      _node.addListener(_onFocus);
      _focused = _node.hasFocus;
    }
  }

  void _onFocus() {
    if (!mounted) return;
    setState(() => _focused = _node.hasFocus);
  }

  @override
  void dispose() {
    _node.removeListener(_onFocus);
    _ownNode?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final active = _focused || _hover;
    return MouseRegion(
      cursor: SystemMouseCursors.text,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: AppCurves.out,
        height: widget.height,
        decoration: BoxDecoration(
          color: active ? AppColors.fill2 : AppColors.fill1,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: _focused
                ? const Color.fromRGBO(0, 229, 255, 0.5)
                : AppColors.hairline,
          ),
          boxShadow: _focused
              ? const [
                  BoxShadow(
                    color: Color.fromRGBO(0, 229, 255, 0.13),
                    blurRadius: 0,
                    spreadRadius: 3.5,
                  ),
                  BoxShadow(
                    color: Color.fromRGBO(0, 229, 255, 0.5),
                    blurRadius: 26,
                    spreadRadius: -8,
                  ),
                ]
              : null,
        ),
        child: Align(
          alignment: Alignment.centerLeft,
          child: TextField(
            controller: widget.controller,
            focusNode: _node,
            enabled: widget.enabled,
            obscureText: widget.obscureText,
            autocorrect: false,
            enableSuggestions: false,
            autofocus: widget.autofocus,
            maxLines: 1,
            textInputAction: widget.textInputAction,
            keyboardType: widget.keyboardType,
            onSubmitted: widget.onSubmitted,
            onTap: widget.onTap,
            cursorColor: AppColors.accent,
            style: hudMono(
              size: widget.fontSize,
              color: AppColors.text,
              height: 1.3,
            ),
            decoration: InputDecoration(
              isCollapsed: true,
              border: InputBorder.none,
              contentPadding: EdgeInsets.only(
                left: 12,
                right: widget.rightPadding,
              ),
              hintText: widget.hintText,
              hintStyle: hudMono(
                size: widget.fontSize,
                color: AppColors.text3,
                height: 1.3,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Overlay shared pieces
// ---------------------------------------------------------------------------

class CloseCircleButton extends StatefulWidget {
  final VoidCallback onPressed;
  const CloseCircleButton({super.key, required this.onPressed});

  @override
  State<CloseCircleButton> createState() => _CloseCircleButtonState();
}

class _CloseCircleButtonState extends State<CloseCircleButton> {
  bool _hover = false;
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() {
        _hover = false;
        _down = false;
      }),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onPressed,
        onTapDown: (_) => setState(() => _down = true),
        onTapUp: (_) => setState(() => _down = false),
        onTapCancel: () => setState(() => _down = false),
        child: AnimatedScale(
          scale: _down ? 0.92 : 1.0,
          duration: const Duration(milliseconds: 170),
          curve: AppCurves.spring,
          child: AnimatedRotation(
            turns: _hover ? 0.25 : 0,
            duration: const Duration(milliseconds: 240),
            curve: AppCurves.spring,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 170),
              curve: AppCurves.out,
              width: 26,
              height: 26,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: _hover
                    ? const Color.fromRGBO(255, 107, 102, 0.12)
                    : AppColors.fill1,
                border: Border.all(
                  color: _hover
                      ? const Color.fromRGBO(255, 107, 102, 0.35)
                      : Colors.transparent,
                ),
              ),
              child: Text(
                '×',
                style: hudDisplay(
                  size: 16,
                  height: 1.0,
                  color: _hover ? AppColors.danger : AppColors.text2,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class HudHr extends StatelessWidget {
  final EdgeInsetsGeometry margin;
  const HudHr({super.key, this.margin = const EdgeInsets.only(bottom: 12)});

  @override
  Widget build(BuildContext context) {
    return Container(height: 1, margin: margin, color: AppColors.hairlineSoft);
  }
}

class OverlayHeader extends StatelessWidget {
  final String title;
  final VoidCallback onClose;
  const OverlayHeader({super.key, required this.title, required this.onClose});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                title.toUpperCase(),
                style: hudMono(
                  size: 12,
                  weight: FontWeight.w600,
                  color: AppColors.text,
                  letterSpacing: 1.2,
                  height: 1.2,
                ),
              ),
            ),
            const SizedBox(width: 8),
            CloseCircleButton(onPressed: onClose),
          ],
        ),
        const HudHr(margin: EdgeInsets.only(top: 4, bottom: 10)),
      ],
    );
  }
}

/// Key/value row used by the device-info and diagnostics overlays.
class DiRow extends StatefulWidget {
  final String label;
  final String value;
  final Widget? trailing;
  const DiRow({
    super.key,
    required this.label,
    required this.value,
    this.trailing,
  });

  @override
  State<DiRow> createState() => _DiRowState();
}

class _DiRowState extends State<DiRow> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 170),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
        decoration: BoxDecoration(
          color: _hover ? AppColors.fill1 : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
          border: const Border(
            bottom: BorderSide(color: AppColors.hairlineSoft),
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.label,
              style: hudMono(size: 11, color: AppColors.text3, height: 1.4),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: SelectableText(
                widget.value,
                textAlign: TextAlign.right,
                style: hudMono(size: 11, color: AppColors.text2, height: 1.4),
              ),
            ),
            if (widget.trailing != null) widget.trailing!,
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Avatar
// ---------------------------------------------------------------------------

class HudAvatar extends StatelessWidget {
  final String url;
  final String initial;
  final double size;

  const HudAvatar({
    super.key,
    required this.url,
    required this.initial,
    required this.size,
  });

  @override
  Widget build(BuildContext context) {
    final safeInitial = initial.trim().isEmpty
        ? '?'
        : initial.trim().characters.first.toUpperCase();
    Widget fallback = SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: _DefaultAvatarPainter(safeInitial)),
    );
    if (url.isNotEmpty) {
      return ClipOval(
        child: Image.network(
          url,
          width: size,
          height: size,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => fallback,
        ),
      );
    }
    return ClipOval(child: fallback);
  }
}

class _DefaultAvatarPainter extends CustomPainter {
  final String initial;
  _DefaultAvatarPainter(this.initial);

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 120.0;
    canvas.drawRect(Offset.zero & size, Paint()..color = AppColors.bg);
    final circle = Offset(60 * s, 60 * s);
    canvas.drawCircle(
      circle,
      56 * s,
      Paint()..color = const Color.fromRGBO(59, 244, 160, 0.08),
    );
    canvas.drawCircle(
      circle,
      56 * s,
      Paint()
        ..color = const Color.fromRGBO(59, 244, 160, 0.35)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2 * s,
    );
    final tp = TextPainter(
      text: TextSpan(
        text: initial,
        style: TextStyle(
          fontFamily: AppFonts.display,
          fontFamilyFallback: AppFonts.displayFallback,
          fontSize: 52 * s,
          fontWeight: FontWeight.w600,
          color: AppColors.success,
          height: 1.0,
        ),
      ),
      textDirection: TextDirection.ltr,
      textAlign: TextAlign.center,
    )..layout();
    tp.paint(
      canvas,
      Offset(circle.dx - tp.width / 2, circle.dy - tp.height / 2),
    );
  }

  @override
  bool shouldRepaint(_DefaultAvatarPainter old) => old.initial != initial;
}
