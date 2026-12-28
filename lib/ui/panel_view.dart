import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../core/app_controller.dart';
import '../core/i18n.dart';
import '../core/machine.dart';
import 'dialogs.dart';
import 'shell.dart';
import 'theme.dart';
import 'widgets.dart';

class WaveShock {
  double r;
  double alpha;
  double speed;
  final double width;
  WaveShock({
    required this.r,
    required this.alpha,
    required this.speed,
    this.width = 1.5,
  });
}

/// Breathing halo + heartbeat shockwaves — port of src/js/views/wave.js.
class WaveModel extends ChangeNotifier {
  static const double breathMs = 4200;
  double amplitude = 1.0;
  double targetAmp = 0.6;
  double _amplitude = 1.0;
  final List<WaveShock> shocks = [];
  int elapsedMs = 0;
  Color tone = AppColors.accent;
  Timer? _resetTimer;

  @override
  void dispose() {
    _resetTimer?.cancel();
    super.dispose();
  }

  double get breath {
    final phase = (elapsedMs % breathMs.toInt()) / breathMs;
    return 0.5 - 0.5 * math.cos(phase * math.pi * 2);
  }

  double get currentAmp => _amplitude;

  void tick(int ms) {
    elapsedMs = ms;
    final d = targetAmp - _amplitude;
    _amplitude += d * 0.04;
    for (var i = shocks.length - 1; i >= 0; i--) {
      final sw = shocks[i];
      sw.r += sw.speed;
      sw.speed *= 0.985;
      sw.alpha *= 0.955;
      if (sw.alpha < 0.01) {
        shocks.removeAt(i);
      }
    }
    notifyListeners();
  }

  void heartbeatOk() {
    tone = AppColors.accent;
    targetAmp = 1.8;
    if (shocks.length > 3) shocks.removeAt(0);
    shocks.add(WaveShock(r: 77, alpha: 0.32, speed: 2.2, width: 1.5));
    _resetTimer?.cancel();
    _resetTimer = Timer(const Duration(milliseconds: 1500), () {
      targetAmp = 0.6;
    });
  }

  void heartbeatFail() {
    tone = AppColors.warn;
    targetAmp = 0.25;
  }
}

class _WavePainter extends CustomPainter {
  final WaveModel model;
  _WavePainter(this.model) : super(repaint: model);

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;
    const ballR = 75.0;
    final breath = model.breath;
    final glowR = ballR + 22 + breath * 14;
    final gAlpha = (0.035 + breath * 0.075) * model.currentAmp;
    final tone = model.tone;
    const r0 = ballR - 6;
    final peakStop = (r0 + 0.42 * (glowR - r0)) / glowR;
    final shader = ui.Gradient.radial(
      Offset(cx, cy),
      glowR,
      [
        tone.withValues(alpha: 0),
        tone.withValues(alpha: 0),
        tone.withValues(alpha: (gAlpha * 0.55).clamp(0.0, 1.0)),
        tone.withValues(alpha: 0),
      ],
      [0.0, (r0 / glowR).clamp(0.0, 0.99), peakStop.clamp(0.0, 1.0), 1.0],
    );
    canvas.drawCircle(Offset(cx, cy), glowR, Paint()..shader = shader);

    for (final sw in model.shocks) {
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = sw.width
        ..color = tone.withValues(alpha: sw.alpha.clamp(0.0, 1.0));
      canvas.drawCircle(Offset(cx, cy), sw.r, paint);
    }
  }

  @override
  bool shouldRepaint(_WavePainter old) => false;
}

class _PressRingPainter extends CustomPainter {
  final double progress;
  final Color color;
  _PressRingPainter(this.progress, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0) return;
    final center = size.center(Offset.zero);
    final radius = 46 / 100 * size.width;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2 / 100 * size.width
      ..strokeCap = StrokeCap.round
      ..color = color;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -math.pi / 2,
      2 * math.pi * progress.clamp(0.0, 1.0),
      false,
      paint,
    );
  }

  @override
  bool shouldRepaint(_PressRingPainter old) =>
      old.progress != progress || old.color != color;
}

class PanelView extends StatefulWidget {
  final AppController controller;
  const PanelView({super.key, required this.controller});

  @override
  State<PanelView> createState() => _PanelViewState();
}

class _PanelViewState extends State<PanelView> with TickerProviderStateMixin {
  AppController get c => widget.controller;

  int _tab = 0;

  late final WaveModel _wave;
  late final Ticker _waveTicker;
  final Stopwatch _waveStopwatch = Stopwatch();

  late final AnimationController _ballBreathe;
  late final AnimationController _liquid1;
  late final AnimationController _liquid2;
  late final AnimationController _foam;
  late final AnimationController _hbPulse;
  late final AnimationController _press;
  late final AnimationController _dotBreathe;

  Timer? _uptimeTimer;
  Timer? _avatarTimer;
  final ScrollController _logScroll = ScrollController();

  DateTime? _lastHeartbeat;
  int _avatarClicks = 0;

  bool _ballHover = false;
  bool _ballDown = false;
  bool _pressing = false;
  bool _armed = false;
  bool _pressDownInside = false;
  bool _cursorClick = false;

  @override
  void initState() {
    super.initState();
    _wave = WaveModel();
    _wave.tone = c.heartbeatOk ? AppColors.accent : AppColors.warn;
    _lastHeartbeat = c.lastHeartbeat;
    _waveStopwatch.start();
    _waveTicker = createTicker((_) {
      _wave.tick(_waveStopwatch.elapsedMilliseconds);
    })..start();

    AnimationController loop(int ms) => AnimationController(
      vsync: this,
      duration: Duration(milliseconds: ms),
    )..repeat(reverse: true);
    _ballBreathe = loop(2100);
    _liquid1 = loop(2100);
    _liquid2 = loop(2700);
    _foam = loop(1700);

    _hbPulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    );
    _press =
        AnimationController(
          vsync: this,
          duration: const Duration(milliseconds: 1500),
        )..addStatusListener((status) {
          if (status == AnimationStatus.completed && mounted && _pressing) {
            setState(() => _armed = true);
          }
        });
    _dotBreathe = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
    )..repeat();

    _uptimeTimer = Timer.periodic(const Duration(milliseconds: 50), (_) {
      if (mounted) setState(() {});
    });
    c.addListener(_onController);
  }

  @override
  void dispose() {
    c.removeListener(_onController);
    _uptimeTimer?.cancel();
    _avatarTimer?.cancel();
    _waveTicker.stop();
    _waveTicker.dispose();
    _wave.dispose();
    _ballBreathe.dispose();
    _liquid1.dispose();
    _liquid2.dispose();
    _foam.dispose();
    _hbPulse.dispose();
    _press.dispose();
    _dotBreathe.dispose();
    _logScroll.dispose();
    super.dispose();
  }

  void _onController() {
    if (!mounted) return;
    final hb = c.lastHeartbeat;
    if (hb != _lastHeartbeat) {
      _lastHeartbeat = hb;
      if (c.heartbeatOk) {
        _wave.heartbeatOk();
        _hbPulse.forward(from: 0);
      } else {
        _wave.heartbeatFail();
      }
    }
    setState(() {});
  }

  // -------------------------------------------------------------------------
  // Header / tabs
  // -------------------------------------------------------------------------

  String _platformLabel() {
    if (Platform.isMacOS) {
      return 'MacIntel (macOS ${Machine.osVersionSync()})';
    }
    if (Platform.isWindows) {
      final v = Machine.osVersionSync();
      final os = v.startsWith('10.0') ? 'Windows 10/11' : 'Windows $v';
      return 'Win32 ($os)';
    }
    if (Platform.isLinux) {
      return 'Linux x86_64 (Linux)';
    }
    return Platform.operatingSystem;
  }

  String _initial() {
    final n = c.panelNickname.isNotEmpty ? c.panelNickname : c.panelUsername;
    if (n.trim().isEmpty) return '?';
    return n.trim().characters.first.toUpperCase();
  }

  void _onAvatarClick() {
    _avatarClicks++;
    if (_avatarClicks == 1) {
      _avatarTimer?.cancel();
      _avatarTimer = Timer(const Duration(milliseconds: 800), () {
        _avatarClicks = 0;
      });
    } else if (_avatarClicks >= 3) {
      _avatarTimer?.cancel();
      _avatarClicks = 0;
      c.copyFingerprint();
    }
  }

  Widget _buildInfobar() {
    final info = c.panelNickname.isNotEmpty
        ? c.panelNickname
        : (c.panelUsername.isNotEmpty ? c.panelUsername : '-');
    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 12),
      child: Row(
        children: [
          Expanded(
            child: Row(
              children: [
                _buildAvatar(),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _NickText(text: info, onTap: _showChangePassword),
                      const SizedBox(height: 2),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Flexible(
                            child: Text.rich(
                              TextSpan(
                                children: [
                                  TextSpan(
                                    text: '${I18n.t('panel.platform')}: ',
                                    style: const TextStyle(
                                      color: AppColors.text3,
                                    ),
                                  ),
                                  TextSpan(text: _platformLabel()),
                                ],
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: hudDisplay(
                                size: 11,
                                color: AppColors.text2,
                                height: 1.35,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          _LinkText(
                            text: I18n.t('panel.viewDevice'),
                            onTap: _showDeviceInfo,
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      _InfoLine(
                        label: I18n.t('panel.version'),
                        value: c.appVersion,
                      ),
                      const SizedBox(height: 2),
                      _InfoLine(
                        label: I18n.t('panel.loginTime'),
                        value: c.panelLoginAt.isEmpty ? '-' : c.panelLoginAt,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          _QuitButton(onTap: () => c.logout()),
        ],
      ),
    );
  }

  Widget _buildAvatar() {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _ballHover == _ballHover),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _onAvatarClick,
        child: _AvatarOrb(
          url: c.panelAvatar,
          initial: _initial(),
          onHoverChanged: (v) {},
        ),
      ),
    );
  }

  Widget _buildTabs() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final inner = constraints.maxWidth - 2 - 6 - 3;
        final tabW = inner / 2;
        return Container(
          height: 36,
          margin: const EdgeInsets.only(bottom: 12),
          decoration: BoxDecoration(
            color: const Color.fromRGBO(0, 0, 0, 0.24),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: AppColors.hairlineSoft),
          ),
          child: Stack(
            clipBehavior: Clip.hardEdge,
            children: [
              AnimatedPositioned(
                duration: const Duration(milliseconds: 240),
                curve: AppCurves.spring,
                left: 3 + _tab * (tabW + 3),
                top: 3,
                width: tabW,
                height: 28,
                child: Container(
                  decoration: BoxDecoration(
                    color: AppColors.fill2,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: AppColors.hairline),
                    boxShadow: const [
                      BoxShadow(
                        color: Color.fromRGBO(0, 0, 0, 0.4),
                        blurRadius: 3,
                        offset: Offset(0, 1),
                      ),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(3),
                child: Row(
                  children: [
                    Expanded(
                      child: _TabButton(
                        label: I18n.t('panel.tabWave'),
                        active: _tab == 0,
                        onTap: () => setState(() => _tab = 0),
                      ),
                    ),
                    const SizedBox(width: 3),
                    Expanded(
                      child: _TabButton(
                        label: I18n.t('panel.tabLog'),
                        active: _tab == 1,
                        onTap: () => setState(() => _tab = 1),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  // -------------------------------------------------------------------------
  // Wave tab
  // -------------------------------------------------------------------------

  bool _inHit(Offset p, Offset center) {
    final dx = p.dx - center.dx;
    final dy = p.dy - center.dy;
    return dx * dx + dy * dy <= 105 * 105;
  }

  void _pressStart() {
    _pressDownInside = true;
    _armed = false;
    _press.forward(from: 0);
    setState(() => _pressing = true);
  }

  void _pressStop() {
    _press.stop();
    _press.value = 0;
    _pressing = false;
    _armed = false;
  }

  void _pressEnd(Offset p, Offset center) {
    if (!_pressDownInside) {
      if (_inHit(p, center)) c.openDashboard();
      return;
    }
    final wasArmed = _armed;
    final inside = _inHit(p, center);
    setState(() {
      _pressDownInside = false;
      _pressStop();
    });
    if (wasArmed && inside) {
      unawaited(c.copyDashboardUrl());
    }
    if (inside) {
      unawaited(c.openDashboard());
    }
  }

  void _pressCancel() {
    if (!_pressing && !_pressDownInside) return;
    setState(() {
      _pressDownInside = false;
      _pressStop();
    });
  }

  String _uptime() {
    final elapsed = DateTime.now().difference(c.panelStartedAt).inMilliseconds;
    final ms = elapsed % 1000;
    final sec = (elapsed ~/ 1000) % 60;
    final min = (elapsed ~/ 60000) % 60;
    final hr = elapsed ~/ 3600000;
    String p2(int v) => v.toString().padLeft(2, '0');
    return '${p2(hr)}:${p2(min)}:${p2(sec)}.${ms.toString().padLeft(3, '0')}';
  }

  Widget _buildWaveTab() {
    final ok = c.heartbeatOk;
    final baseTone = ok ? AppColors.accent : AppColors.warn;
    final opening = c.openingDashboard;
    final uptime = _uptime();
    final dot = uptime.lastIndexOf('.');
    final mainStr = uptime.substring(0, dot);
    final msStr = uptime.substring(dot);
    final hr = int.tryParse(mainStr.substring(0, 2)) ?? 0;
    final mainSize = hr >= 100 ? 14.0 : (hr >= 10 ? 17.0 : 20.0);
    final msSize = hr >= 100 ? 9.0 : (hr >= 10 ? 10.0 : 11.0);

    // Ball visual styling.
    Color borderColor;
    List<BoxShadow> shadows;
    if (!ok) {
      borderColor = const Color.fromRGBO(255, 194, 75, 0.5);
      shadows = const [
        BoxShadow(
          color: Color.fromRGBO(255, 194, 75, 0.4),
          blurRadius: 44,
          spreadRadius: -6,
        ),
      ];
    } else if (_armed) {
      borderColor = baseTone.withValues(alpha: 0.85);
      shadows = [
        BoxShadow(
          color: baseTone.withValues(alpha: 0.55),
          blurRadius: 56,
          spreadRadius: -2,
        ),
      ];
    } else if (_ballHover) {
      borderColor = baseTone.withValues(alpha: 0.5);
      shadows = [
        BoxShadow(
          color: baseTone.withValues(alpha: 0.45),
          blurRadius: 56,
          spreadRadius: -4,
        ),
      ];
    } else {
      borderColor = baseTone.withValues(alpha: 0.28);
      shadows = [
        BoxShadow(
          color: baseTone.withValues(alpha: 0.3),
          blurRadius: 34,
          spreadRadius: -6,
        ),
      ];
    }
    final label = opening
        ? I18n.t('panel.opening')
        : I18n.t('panel.openDashboard');

    Widget ball = SizedBox(
      width: 150,
      height: 150,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [
          // Breathing halo (::before, inset -4, breathing 4.2s)
          Positioned(
            left: -4,
            top: -4,
            width: 158,
            height: 158,
            child: IgnorePointer(
              child: AnimatedBuilder(
                animation: _ballBreathe,
                builder: (context, _) {
                  final v = Curves.easeInOut.transform(_ballBreathe.value);
                  return Opacity(
                    opacity: 0.35 + 0.65 * v,
                    child: Transform.scale(
                      scale: 0.985 + 0.05 * v,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: RadialGradient(
                            colors: [
                              Colors.transparent,
                              baseTone.withValues(alpha: 0.16),
                              baseTone.withValues(alpha: 0.05),
                              Colors.transparent,
                            ],
                            stops: const [0.91, 0.96, 0.99, 1.0],
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
          // Ball body
          MouseRegion(
            cursor: opening
                ? SystemMouseCursors.progress
                : SystemMouseCursors.click,
            onEnter: (_) => setState(() => _ballHover = true),
            onExit: (_) => setState(() {
              _ballHover = false;
              _ballDown = false;
            }),
            child: AnimatedSlide(
              offset: _ballDown
                  ? Offset.zero
                  : Offset(0, (_ballHover && !opening) ? -2 / 150 : 0),
              duration: const Duration(milliseconds: 240),
              curve: AppCurves.spring,
              child: AnimatedScale(
                scale: _ballDown
                    ? 0.965
                    : ((_ballHover && !opening) ? 1.035 : 1.0),
                duration: const Duration(milliseconds: 240),
                curve: AppCurves.spring,
                child: Opacity(
                  opacity: opening ? 0.88 : 1.0,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 240),
                    curve: AppCurves.out,
                    width: 150,
                    height: 150,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: borderColor),
                      boxShadow: shadows,
                    ),
                    child: ClipOval(
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          const DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: RadialGradient(
                                colors: [
                                  Color.fromRGBO(15, 27, 46, 0.96),
                                  Color.fromRGBO(8, 14, 26, 0.99),
                                ],
                              ),
                            ),
                          ),
                          const DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: RadialGradient(
                                center: Alignment(0, -0.6),
                                radius: 0.85,
                                colors: [
                                  Color.fromRGBO(255, 255, 255, 0.075),
                                  Colors.transparent,
                                ],
                                stops: [0.0, 0.72],
                              ),
                            ),
                          ),
                          DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.bottomCenter,
                                end: Alignment.topCenter,
                                colors: [
                                  baseTone.withValues(alpha: 0.28),
                                  Colors.transparent,
                                ],
                                stops: const [0.0, 0.42],
                              ),
                            ),
                          ),
                          // Liquid waves
                          AnimatedBuilder(
                            animation: _liquid1,
                            builder: (context, _) {
                              final v = Curves.easeInOut.transform(
                                _liquid1.value,
                              );
                              final tx = (-0.22 + 0.44 * v) * 330;
                              final rot = (-10 + 20 * v) * math.pi / 180;
                              return Positioned(
                                left: -90,
                                bottom: -15,
                                width: 330,
                                height: 48,
                                child: Transform.translate(
                                  offset: Offset(tx, 0),
                                  child: Transform.rotate(
                                    angle: rot,
                                    origin: const Offset(165, 48),
                                    child: DecoratedBox(
                                      decoration: BoxDecoration(
                                        color: baseTone.withValues(alpha: 0.34),
                                        borderRadius: const BorderRadius.all(
                                          Radius.elliptical(148.5, 21.6),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                          AnimatedBuilder(
                            animation: _liquid2,
                            builder: (context, _) {
                              final v = Curves.easeInOut.transform(
                                _liquid2.value,
                              );
                              final tx = (0.18 - 0.36 * v) * 330;
                              final rot = (8 - 16 * v) * math.pi / 180;
                              return Positioned(
                                left: -90,
                                bottom: -15,
                                width: 330,
                                height: 48,
                                child: Transform.translate(
                                  offset: Offset(tx, 0),
                                  child: Transform.rotate(
                                    angle: rot,
                                    origin: const Offset(165, 48),
                                    child: DecoratedBox(
                                      decoration: BoxDecoration(
                                        color: baseTone.withValues(alpha: 0.19),
                                        borderRadius: const BorderRadius.all(
                                          Radius.elliptical(158.4, 23.04),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                          // Foam bubbles
                          AnimatedBuilder(
                            animation: _foam,
                            builder: (context, _) {
                              return Stack(
                                fit: StackFit.expand,
                                children: [
                                  for (final b in _bubbles)
                                    _buildBubble(b, baseTone),
                                ],
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          // Uptime + label overlay (above ball body, clipped visually by ball size)
          IgnorePointer(
            child: SizedBox(
              width: 150,
              height: 150,
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        AnimatedDefaultTextStyle(
                          duration: const Duration(milliseconds: 240),
                          curve: AppCurves.out,
                          style: hudMono(
                            size: mainSize,
                            weight: FontWeight.w600,
                            color: ok ? AppColors.accent : AppColors.warn,
                            letterSpacing: mainSize * 0.02,
                            height: 1.15,
                          ),
                          child: Text(mainStr),
                        ),
                        AnimatedDefaultTextStyle(
                          duration: const Duration(milliseconds: 240),
                          curve: AppCurves.out,
                          style: hudMono(
                            size: msSize,
                            color: AppColors.warn,
                            height: 1.15,
                          ),
                          child: Text(msStr),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      label.toUpperCase(),
                      style: hudMono(
                        size: 10,
                        color: AppColors.text2,
                        letterSpacing: 1.2,
                        height: 1.2,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          // Heartbeat pulse ring (::after, inset -2)
          Positioned(
            left: -2,
            top: -2,
            width: 154,
            height: 154,
            child: IgnorePointer(
              child: AnimatedBuilder(
                animation: _hbPulse,
                builder: (context, _) {
                  if (_hbPulse.value <= 0 || _hbPulse.value >= 1) {
                    return const SizedBox.shrink();
                  }
                  final t = Curves.easeOut.transform(_hbPulse.value);
                  return Opacity(
                    opacity: (0.75 * (1 - t)).clamp(0.0, 1.0),
                    child: Transform.scale(
                      scale: 1 + 0.42 * t,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: baseTone.withValues(alpha: 0.55),
                            width: 2,
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
          // Long-press progress ring (inset -10)
          Positioned(
            left: -10,
            top: -10,
            width: 170,
            height: 170,
            child: IgnorePointer(
              child: AnimatedBuilder(
                animation: _press,
                builder: (context, _) {
                  return IgnorePointer(
                    child: AnimatedOpacity(
                      opacity: _pressing ? 1 : 0,
                      duration: const Duration(milliseconds: 170),
                      curve: AppCurves.out,
                      child: CustomPaint(
                        painter: _PressRingPainter(_press.value, baseTone),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final center = Offset(
          constraints.maxWidth / 2,
          constraints.maxHeight / 2,
        );
        return MouseRegion(
          cursor: _cursorClick
              ? SystemMouseCursors.click
              : SystemMouseCursors.basic,
          onHover: (e) {
            final want = _inHit(e.localPosition, center);
            if (want != _cursorClick) {
              setState(() => _cursorClick = want);
            }
          },
          child: Listener(
            behavior: HitTestBehavior.translucent,
            onPointerDown: (e) {
              if (_inHit(e.localPosition, center)) {
                setState(() => _ballDown = true);
                _pressStart();
              }
            },
            onPointerUp: (e) {
              if (_ballDown) setState(() => _ballDown = false);
              _pressEnd(e.localPosition, center);
            },
            onPointerCancel: (_) {
              if (_ballDown) setState(() => _ballDown = false);
              _pressCancel();
            },
            child: Stack(
              fit: StackFit.expand,
              children: [
                Positioned.fill(
                  child: CustomPaint(painter: _WavePainter(_wave)),
                ),
                Center(child: ball),
              ],
            ),
          ),
        );
      },
    );
  }

  static const _bubbles = [
    (left: 0.22, bottom: 0.22, size: 5.0, delay: 0.0),
    (left: 0.36, bottom: 0.16, size: 4.0, delay: 0.3),
    (left: 0.52, bottom: 0.20, size: 6.0, delay: 0.6),
    (left: 0.68, bottom: 0.15, size: 4.0, delay: 0.9),
    (left: 0.80, bottom: 0.24, size: 5.0, delay: 1.2),
  ];

  Widget _buildBubble(
    ({double left, double bottom, double size, double delay}) b,
    Color tone,
  ) {
    final raw = _foam.value + b.delay / 1.7;
    var q = raw % 2.0;
    var v = q <= 1 ? q : 2 - q;
    v = Curves.easeInOut.transform(v.clamp(0.0, 1.0));
    return Positioned(
      left: 150 * b.left,
      bottom: 150 * b.bottom,
      child: Opacity(
        opacity: 0.42 + 0.43 * v,
        child: Transform.translate(
          offset: Offset(10 * v, -8 * v),
          child: Transform.scale(
            scale: 1 + 0.25 * v,
            child: Container(
              width: b.size,
              height: b.size,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color.fromRGBO(255, 255, 255, 0.5),
                boxShadow: [
                  BoxShadow(color: tone.withValues(alpha: 0.5), blurRadius: 7),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  // -------------------------------------------------------------------------
  // Log tab
  // -------------------------------------------------------------------------

  Widget _buildLogTab() {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(
            children: [
              AnimatedBuilder(
                animation: _dotBreathe,
                builder: (context, _) {
                  final p = _dotBreathe.value;
                  final k = p < 0.5
                      ? AppCurves.std.transform(p * 2)
                      : AppCurves.std.transform((1 - p) * 2);
                  return Opacity(
                    opacity: 1 - 0.55 * k,
                    child: Transform.scale(
                      scale: 1 - 0.38 * k,
                      child: Container(
                        width: 5,
                        height: 5,
                        decoration: BoxDecoration(
                          color: AppColors.accent,
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: AppColors.accent,
                              blurRadius: 8 - 4 * k,
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(width: 6),
              Text(
                I18n.t('panel.logTitle').toUpperCase(),
                style: hudMono(
                  size: 11,
                  color: AppColors.text3,
                  letterSpacing: 1.1,
                  height: 1.3,
                ),
              ),
              const Spacer(),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  GhostButton(
                    label: I18n.t('panel.diagnostics'),
                    height: 24,
                    onPressed: _showDiagnostics,
                  ),
                  const SizedBox(width: 6),
                  GhostButton(
                    label: I18n.t('panel.exportLog'),
                    height: 24,
                    onPressed: c.exportLogs,
                  ),
                  const SizedBox(width: 6),
                  GhostButton(
                    label: I18n.t('panel.clearLog'),
                    height: 24,
                    onPressed: c.clearLogs,
                  ),
                ],
              ),
            ],
          ),
        ),
        Expanded(
          child: c.logs.isEmpty
              ? const SizedBox.shrink()
              : ScrollbarTheme(
                  data: ScrollbarThemeData(
                    thumbColor: WidgetStateProperty.all(
                      const Color.fromRGBO(148, 163, 184, 0.22),
                    ),
                    thickness: WidgetStateProperty.all(6),
                    radius: const Radius.circular(3),
                  ),
                  child: Scrollbar(
                    controller: _logScroll,
                    thumbVisibility: true,
                    child: ListView.builder(
                      controller: _logScroll,
                      padding: const EdgeInsets.only(top: 4, right: 2),
                      itemCount: c.logs.length,
                      itemBuilder: (context, index) {
                        final e = c.logs[index];
                        final ok = e.status == 'ok' || e.status == 'started';
                        return _LogRow(
                          key: ValueKey(e),
                          time: AppController.formatTime(e.time),
                          type: e.type,
                          ok: ok,
                          animateIn: index == 0,
                        );
                      },
                    ),
                  ),
                ),
        ),
      ],
    );
  }

  // -------------------------------------------------------------------------
  // Actions
  // -------------------------------------------------------------------------

  void _showSettings() {
    AppOverlayHost.of(
      context,
    ).show((ctx, close) => SettingsSheet(controller: c, onClose: close));
  }

  void _showDeviceInfo() {
    AppOverlayHost.of(
      context,
    ).show((ctx, close) => DeviceInfoSheet(controller: c, onClose: close));
  }

  void _showChangePassword() {
    AppOverlayHost.of(
      context,
    ).show((ctx, close) => ChangePasswordSheet(controller: c, onClose: close));
  }

  void _showDiagnostics() {
    AppOverlayHost.of(
      context,
    ).show((ctx, close) => DiagnosticsSheet(controller: c, onClose: close));
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        TermTitlebar(
          title: 'agent_terminal',
          trailing: GearButton(onPressed: _showSettings),
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            child: Column(
              children: [
                _buildInfobar(),
                const HudHr(),
                _buildTabs(),
                Expanded(
                  child: _tab == 0
                      ? _buildWaveTab()
                      : KeyedSubtree(
                          key: const ValueKey('log'),
                          child: _buildLogTab(),
                        ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Small panel widgets
// ---------------------------------------------------------------------------

class _InfoLine extends StatelessWidget {
  final String label;
  final String value;
  const _InfoLine({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: '$label: ',
            style: const TextStyle(color: AppColors.text3),
          ),
          TextSpan(text: value),
        ],
      ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: hudDisplay(size: 11, color: AppColors.text2, height: 1.35),
    );
  }
}

class _LinkText extends StatefulWidget {
  final String text;
  final VoidCallback onTap;
  const _LinkText({required this.text, required this.onTap});

  @override
  State<_LinkText> createState() => _LinkTextState();
}

class _LinkTextState extends State<_LinkText> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.accent;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedOpacity(
          opacity: _hover ? 1.0 : 0.78,
          duration: const Duration(milliseconds: 170),
          child: Text(
            widget.text,
            style: hudDisplay(
              size: 11,
              color: c,
              height: 1.35,
              decoration: TextDecoration.underline,
              decorationColor: c,
              decorationThickness: 1,
            ),
          ),
        ),
      ),
    );
  }
}

class _NickText extends StatefulWidget {
  final String text;
  final VoidCallback onTap;
  const _NickText({required this.text, required this.onTap});

  @override
  State<_NickText> createState() => _NickTextState();
}

class _NickTextState extends State<_NickText> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Text(
          widget.text,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: hudDisplay(
            size: 15,
            weight: FontWeight.w600,
            color: AppColors.accent,
            letterSpacing: -0.15,
            height: 1.35,
            decoration: _hover ? TextDecoration.underline : TextDecoration.none,
            decorationColor: AppColors.accent,
            decorationThickness: 1,
          ),
        ),
      ),
    );
  }
}

class _QuitButton extends StatefulWidget {
  final VoidCallback onTap;
  const _QuitButton({required this.onTap});

  @override
  State<_QuitButton> createState() => _QuitButtonState();
}

class _QuitButtonState extends State<_QuitButton> {
  bool _hover = false;
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: I18n.t('panel.quit'),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() {
          _hover = false;
          _down = false;
        }),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          onTapDown: (_) => setState(() => _down = true),
          onTapUp: (_) => setState(() => _down = false),
          onTapCancel: () => setState(() => _down = false),
          child: AnimatedScale(
            scale: _down ? 0.94 : 1.0,
            duration: const Duration(milliseconds: 170),
            curve: AppCurves.spring,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 170),
              curve: AppCurves.out,
              width: 30,
              height: 30,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: _hover
                    ? const Color.fromRGBO(255, 107, 102, 0.1)
                    : AppColors.fill1,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(
                  color: _hover
                      ? const Color.fromRGBO(255, 107, 102, 0.45)
                      : AppColors.hairline,
                ),
              ),
              child: HudIcon(
                glyph: HudGlyph.logout,
                size: 14,
                color: _hover ? AppColors.danger : AppColors.text2,
                strokeWidth: 2,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _AvatarOrb extends StatefulWidget {
  final String url;
  final String initial;
  final ValueChanged<bool> onHoverChanged;
  const _AvatarOrb({
    required this.url,
    required this.initial,
    required this.onHoverChanged,
  });

  @override
  State<_AvatarOrb> createState() => _AvatarOrbState();
}

class _AvatarOrbState extends State<_AvatarOrb> {
  bool _hover = false;
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) {
        setState(() => _hover = true);
        widget.onHoverChanged(true);
      },
      onExit: (_) {
        setState(() {
          _hover = false;
          _down = false;
        });
        widget.onHoverChanged(false);
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => setState(() => _down = true),
        onTapUp: (_) => setState(() => _down = false),
        onTapCancel: () => setState(() => _down = false),
        child: AnimatedScale(
          scale: _down ? 0.97 : (_hover ? 1.045 : 1.0),
          duration: const Duration(milliseconds: 240),
          curve: AppCurves.spring,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 240),
            curve: AppCurves.out,
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: const Color.fromRGBO(0, 0, 0, 0.25),
              border: Border.all(
                color: const Color.fromRGBO(59, 244, 160, 0.3),
              ),
              boxShadow: _hover
                  ? const [
                      BoxShadow(
                        color: Color.fromRGBO(59, 244, 160, 0.1),
                        blurRadius: 0,
                        spreadRadius: 3,
                      ),
                      BoxShadow(
                        color: Color.fromRGBO(59, 244, 160, 0.6),
                        blurRadius: 28,
                        spreadRadius: -4,
                      ),
                    ]
                  : const [
                      BoxShadow(
                        color: Color.fromRGBO(59, 244, 160, 0.06),
                        blurRadius: 0,
                        spreadRadius: 3,
                      ),
                      BoxShadow(
                        color: Color.fromRGBO(59, 244, 160, 0.45),
                        blurRadius: 22,
                        spreadRadius: -6,
                      ),
                    ],
            ),
            child: ClipOval(
              child: HudAvatar(
                url: widget.url,
                initial: widget.initial,
                size: 54,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TabButton extends StatefulWidget {
  final String label;
  final bool active;
  final VoidCallback onTap;
  const _TabButton({
    required this.label,
    required this.active,
    required this.onTap,
  });

  @override
  State<_TabButton> createState() => _TabButtonState();
}

class _TabButtonState extends State<_TabButton> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final color = widget.active
        ? AppColors.accent
        : (_hover ? AppColors.text2 : AppColors.text3);
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: SizedBox(
          height: 28,
          child: Center(
            child: AnimatedDefaultTextStyle(
              duration: const Duration(milliseconds: 170),
              curve: AppCurves.out,
              style: hudMono(
                size: 11,
                weight: FontWeight.w500,
                color: color,
                letterSpacing: 0.88,
                height: 1.0,
              ),
              child: Text(widget.label.toUpperCase()),
            ),
          ),
        ),
      ),
    );
  }
}

class _LogRow extends StatefulWidget {
  final String time;
  final String type;
  final bool ok;
  final bool animateIn;
  const _LogRow({
    super.key,
    required this.time,
    required this.type,
    required this.ok,
    required this.animateIn,
  });

  @override
  State<_LogRow> createState() => _LogRowState();
}

class _LogRowState extends State<_LogRow> with SingleTickerProviderStateMixin {
  bool _hover = false;
  AnimationController? _enter;

  @override
  void initState() {
    super.initState();
    if (widget.animateIn) {
      _enter = AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 240),
      )..forward();
    }
  }

  @override
  void dispose() {
    _enter?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    Widget row = MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 170),
        curve: AppCurves.out,
        margin: const EdgeInsets.only(bottom: 1),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        decoration: BoxDecoration(
          color: _hover ? AppColors.fill1 : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Row(
          children: [
            SizedBox(
              width: 62,
              child: Text(
                widget.time,
                maxLines: 1,
                overflow: TextOverflow.clip,
                softWrap: false,
                style: hudMono(size: 11, color: AppColors.text3, height: 1.4)
                    .copyWith(
                      fontFeatures: const [ui.FontFeature.tabularFigures()],
                    ),
              ),
            ),
            const SizedBox(width: 8),
            SizedBox(
              width: 34,
              child: Text(
                widget.type,
                maxLines: 1,
                overflow: TextOverflow.clip,
                softWrap: false,
                style: hudMono(size: 11, color: AppColors.text2, height: 1.4),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              widget.ok ? '✓' : '✗',
              style: hudMono(
                size: 11,
                color: widget.ok ? AppColors.success : AppColors.danger,
                height: 1.4,
              ),
            ),
          ],
        ),
      ),
    );
    final enter = _enter;
    if (enter != null) {
      row = AnimatedBuilder(
        animation: enter,
        child: row,
        builder: (context, child) {
          final t = AppCurves.out.transform(enter.value);
          return Opacity(
            opacity: t,
            child: Transform.translate(
              offset: Offset(0, -6 * (1 - t)),
              child: child,
            ),
          );
        },
      );
    }
    return row;
  }
}
