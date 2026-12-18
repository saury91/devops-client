import 'package:flutter/material.dart';

import '../core/app_controller.dart';
import '../core/i18n.dart';
import 'dialogs.dart';
import 'shell.dart';
import 'theme.dart';
import 'widgets.dart';

class LoginView extends StatefulWidget {
  final AppController controller;
  const LoginView({super.key, required this.controller});

  @override
  State<LoginView> createState() => _LoginViewState();
}

class _LoginViewState extends State<LoginView> with TickerProviderStateMixin {
  late final TextEditingController _userController;
  late final TextEditingController _passController;
  final FocusNode _userFocus = FocusNode();
  final FocusNode _passFocus = FocusNode();

  late final AnimationController _enter;
  late final AnimationController _shake;
  bool _obscure = true;
  String? _lastError;

  AppController get c => widget.controller;

  static const _delays = [20, 50, 80, 110, 140, 170];

  @override
  void initState() {
    super.initState();
    _userController = TextEditingController(text: c.loginUsername);
    _passController = TextEditingController(text: c.loginPassword);
    _enter = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 580),
    )..forward();
    _shake = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 360),
    );
    _userFocus.addListener(_onFocusChanged);
    _passFocus.addListener(_onFocusChanged);
    c.addListener(_onControllerChanged);
    _lastError = c.loginError;
    if (c.loginError != null) {
      _shake.forward(from: 0);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (c.loginUsername.isNotEmpty) {
        _passFocus.requestFocus();
      }
    });
  }

  @override
  void dispose() {
    c.removeListener(_onControllerChanged);
    _userFocus.removeListener(_onFocusChanged);
    _passFocus.removeListener(_onFocusChanged);
    _userFocus.dispose();
    _passFocus.dispose();
    _userController.dispose();
    _passController.dispose();
    _enter.dispose();
    _shake.dispose();
    super.dispose();
  }

  void _onFocusChanged() {
    if (mounted) setState(() {});
  }

  void _onControllerChanged() {
    if (!mounted) return;
    final err = c.loginError;
    if (err != _lastError) {
      _lastError = err;
      if (err != null) {
        _shake.forward(from: 0);
      }
    }
    setState(() {});
  }

  Future<void> _submit() async {
    if (c.loginBusy) return;
    await c.login(_userController.text, _passController.text);
  }

  void _openSettings() {
    AppOverlayHost.of(
      context,
    ).show((ctx, close) => SettingsSheet(controller: c, onClose: close));
  }

  Widget _rise(int index, Widget child) {
    final delay = _delays[index];
    return AnimatedBuilder(
      animation: _enter,
      child: child,
      builder: (context, inner) {
        final elapsed = _enter.value * 580.0;
        final t = ((elapsed - delay) / 380.0).clamp(0.0, 1.0);
        final curved = AppCurves.out.transform(t);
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

  @override
  Widget build(BuildContext context) {
    final userFocused = _userFocus.hasFocus;
    final passFocused = _passFocus.hasFocus;

    final children = <Widget>[
      // 0: prompt
      Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Row(
          children: [
            Text(
              r'$',
              style: hudMono(
                size: 11,
                color: const Color.fromRGBO(0, 229, 255, 0.7),
                height: 1.3,
              ),
            ),
            const SizedBox(width: 6),
            Text(
              'login --init',
              style: hudMono(size: 11, color: AppColors.text3, height: 1.3),
            ),
          ],
        ),
      ),
      // 1: heading
      Padding(
        padding: const EdgeInsets.only(bottom: 3),
        child: Text(
          I18n.t('login.title'),
          style: hudDisplay(
            size: 21,
            weight: FontWeight.w600,
            color: AppColors.text,
            letterSpacing: -0.42,
            height: 1.2,
          ),
        ),
      ),
      // 2: subtitle
      Padding(
        padding: const EdgeInsets.only(bottom: 20),
        child: Text(
          I18n.t('login.subtitle'),
          style: hudDisplay(size: 12, color: AppColors.text3, height: 1.45),
        ),
      ),
      // 3: username
      Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            HudLabel(
              I18n.t('login.username'),
              icon: HudGlyph.user,
              color: userFocused ? AppColors.accent : AppColors.text3,
            ),
            HudInput(
              controller: _userController,
              focusNode: _userFocus,
              height: 40,
              fontSize: 13,
              enabled: !c.loginBusy,
              textInputAction: TextInputAction.next,
              onSubmitted: (_) => _submit(),
            ),
          ],
        ),
      ),
      // 4: password
      Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            HudLabel(
              I18n.t('login.password'),
              icon: HudGlyph.lock,
              color: passFocused ? AppColors.accent : AppColors.text3,
            ),
            Stack(
              children: [
                HudInput(
                  controller: _passController,
                  focusNode: _passFocus,
                  height: 40,
                  fontSize: 13,
                  rightPadding: 38,
                  obscureText: _obscure,
                  enabled: !c.loginBusy,
                  onSubmitted: (_) => _submit(),
                ),
                Positioned(
                  right: 6,
                  top: 0,
                  bottom: 0,
                  child: Center(
                    child: _EyeButton(
                      obscured: _obscure,
                      onPressed: () => setState(() => _obscure = !_obscure),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
      // 5: submit
      ScanButton(
        label: c.loginBusy ? I18n.t('login.signingIn') : I18n.t('login.signIn'),
        loading: c.loginBusy,
        onPressed: c.loginBusy ? null : _submit,
        marginTop: 8,
        height: 42,
        fontSize: 12,
      ),
    ];

    return Column(
      children: [
        TermTitlebar(
          title: 'auth_terminal',
          trailing: GearButton(onPressed: _openSettings),
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 20, 24, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < children.length; i++) _rise(i, children[i]),
                // msg
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: AnimatedBuilder(
                    animation: _shake,
                    builder: (context, child) {
                      final t = _shake.value;
                      double dx = 0;
                      if (t > 0 && t < 1) {
                        if (t < 0.18) {
                          dx = -3 * (t / 0.18);
                        } else if (t < 0.36) {
                          dx = -3 + 6 * ((t - 0.18) / 0.18);
                        } else if (t < 0.54) {
                          dx = 3 - 5 * ((t - 0.36) / 0.18);
                        } else if (t < 0.72) {
                          dx = -2 + 4 * ((t - 0.54) / 0.18);
                        } else {
                          dx = 2 - 2 * ((t - 0.72) / 0.28);
                        }
                      }
                      return Transform.translate(
                        offset: Offset(dx, 0),
                        child: child,
                      );
                    },
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 17),
                      child: SizedBox(
                        width: double.infinity,
                        child: Text(
                          c.loginError ?? '',
                          textAlign: TextAlign.center,
                          style: hudDisplay(
                            size: 12,
                            color: AppColors.danger,
                            height: 1.4,
                          ),
                        ),
                      ),
                    ),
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

class _EyeButton extends StatefulWidget {
  final bool obscured;
  final VoidCallback onPressed;
  const _EyeButton({required this.obscured, required this.onPressed});

  @override
  State<_EyeButton> createState() => _EyeButtonState();
}

class _EyeButtonState extends State<_EyeButton> {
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
          scale: _down ? 0.9 : 1.0,
          duration: const Duration(milliseconds: 170),
          curve: AppCurves.spring,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 170),
            width: 28,
            height: 28,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: _hover ? AppColors.fill2 : Colors.transparent,
              borderRadius: BorderRadius.circular(6),
            ),
            child: HudIcon(
              glyph: widget.obscured ? HudGlyph.eyeOff : HudGlyph.eyeOn,
              size: 14,
              color: _hover ? AppColors.accent : AppColors.text3,
              strokeWidth: 2,
            ),
          ),
        ),
      ),
    );
  }
}
