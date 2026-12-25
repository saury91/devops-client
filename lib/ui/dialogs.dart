import 'dart:async';

import 'package:flutter/material.dart';

import '../core/app_controller.dart';
import '../core/i18n.dart';
import 'dev_tokens_view.dart';
import 'shell.dart';
import 'theme.dart';
import 'widgets.dart';

// ---------------------------------------------------------------------------
// Shared bits
// ---------------------------------------------------------------------------

class _OverlayGroup extends StatelessWidget {
  final List<Widget> children;
  const _OverlayGroup({required this.children});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    );
  }
}

Color _statusColor(String kind) {
  switch (kind) {
    case 'success':
      return AppColors.success;
    case 'error':
      return AppColors.danger;
    case 'testing':
      return AppColors.accent;
    default:
      return AppColors.text3;
  }
}

class _ChevronPainter extends CustomPainter {
  final Color color;
  const _ChevronPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;
    final path = Path()
      ..moveTo(size.width * 0.1, size.height * 0.3)
      ..lineTo(size.width * 0.5, size.height * 0.7)
      ..lineTo(size.width * 0.9, size.height * 0.3)
      ..close();
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(_ChevronPainter old) => old.color != color;
}

class _LangSelect extends StatefulWidget {
  final String value;
  final ValueChanged<String> onChanged;
  const _LangSelect({required this.value, required this.onChanged});

  @override
  State<_LangSelect> createState() => _LangSelectState();
}

class _LangSelectState extends State<_LangSelect> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<String>(
      initialValue: widget.value,
      position: PopupMenuPosition.under,
      color: const Color(0xFF0F1B2E),
      surfaceTintColor: Colors.transparent,
      elevation: 18,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(minWidth: 140),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: const BorderSide(color: AppColors.hairline),
      ),
      onSelected: widget.onChanged,
      itemBuilder: (context) => [
        for (final opt in const [
          ('zh', 'settings.langZh'),
          ('en', 'settings.langEn'),
        ])
          PopupMenuItem<String>(
            value: opt.$1,
            height: 34,
            padding: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  I18n.t(opt.$2),
                  style: hudMono(
                    size: 12,
                    color: opt.$1 == widget.value
                        ? AppColors.accent
                        : AppColors.text,
                    height: 1.3,
                  ),
                ),
              ),
            ),
          ),
      ],
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: AppCurves.out,
          height: 34,
          padding: const EdgeInsets.only(left: 12, right: 30),
          decoration: BoxDecoration(
            color: _hover ? AppColors.fill2 : AppColors.fill1,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: AppColors.hairline),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  I18n.t(
                    widget.value == 'en'
                        ? 'settings.langEn'
                        : 'settings.langZh',
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: hudMono(size: 12, color: AppColors.text, height: 1.3),
                ),
              ),
              SizedBox(
                width: 10,
                height: 10,
                child: CustomPaint(
                  painter: const _ChevronPainter(AppColors.text3),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Settings overlay
// ---------------------------------------------------------------------------

class SettingsSheet extends StatefulWidget {
  final AppController controller;
  final VoidCallback onClose;
  const SettingsSheet({
    super.key,
    required this.controller,
    required this.onClose,
  });

  @override
  State<SettingsSheet> createState() => _SettingsSheetState();
}

class _SettingsSheetState extends State<SettingsSheet> {
  late final TextEditingController _urlController;
  late String _lang;
  String _testStatus = '';
  String _testKind = '';
  bool _testing = false;
  bool _saving = false;

  AppController get c => widget.controller;

  @override
  void initState() {
    super.initState();
    _urlController = TextEditingController(text: c.config.serverUrl);
    _lang = c.lang;
  }

  @override
  void dispose() {
    _urlController.dispose();
    super.dispose();
  }

  Future<void> _testConnection() async {
    if (_testing) return;
    setState(() {
      _testing = true;
      _testStatus = I18n.t('settings.testing');
      _testKind = 'testing';
    });
    final result = await c.testConnection(_urlController.text);
    if (!mounted) return;
    setState(() {
      _testing = false;
      _testStatus = result.message;
      _testKind = result.ok ? 'success' : 'error';
    });
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _testStatus = '';
      _testKind = '';
    });
    final err = await c.saveSettings(_urlController.text, _lang);
    if (!mounted) return;
    if (err != null) {
      setState(() {
        _saving = false;
        _testStatus = err;
        _testKind = 'error';
      });
      return;
    }
    widget.onClose();
  }

  void _openChangePassword() {
    AppOverlayHost.of(
      context,
    ).show((ctx, close) => ChangePasswordSheet(controller: c, onClose: close));
  }

  void _openDevTokens() {
    AppOverlayHost.of(
      context,
    ).show((ctx, close) => DevTokensSheet(controller: c, onClose: close));
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: c,
      builder: (context, _) {
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            OverlayHeader(
              title: I18n.t('settings.title'),
              onClose: widget.onClose,
            ),
            _OverlayGroup(
              children: [
                HudLabel(I18n.t('settings.serverUrl'), marginBottom: 4),
                Row(
                  children: [
                    Expanded(
                      child: HudInput(
                        controller: _urlController,
                        height: 34,
                        fontSize: 12,
                        hintText: 'https://',
                        enabled: !_saving,
                        textInputAction: TextInputAction.done,
                        onSubmitted: (_) => _save(),
                      ),
                    ),
                    const SizedBox(width: 8),
                    GhostButton(
                      label: I18n.t('settings.testConn'),
                      onPressed: _testing ? null : _testConnection,
                    ),
                  ],
                ),
                if (_testStatus.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      _testStatus,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: hudMono(
                        size: 11,
                        color: _statusColor(_testKind),
                        height: 1.4,
                      ),
                    ),
                  ),
              ],
            ),
            _OverlayGroup(
              children: [
                HudLabel(I18n.t('settings.language'), marginBottom: 4),
                _LangSelect(
                  value: _lang,
                  onChanged: (v) => setState(() => _lang = v),
                ),
              ],
            ),
            _OverlayGroup(
              children: [
                HudLabel(I18n.t('settings.update'), marginBottom: 4),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${I18n.t('settings.currentVersion')}: ${c.appVersion}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: hudDisplay(
                          size: 11,
                          color: AppColors.text2,
                          height: 1.4,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    GhostButton(
                      label: I18n.t('settings.checkUpdate'),
                      onPressed: c.checkingUpdate || c.installingUpdate
                          ? null
                          : () => c.checkUpdate(manual: true),
                    ),
                    if (c.availableUpdate != null) ...[
                      const SizedBox(width: 8),
                      GhostButton(
                        label: I18n.t('settings.installUpdate'),
                        onPressed: c.installingUpdate ? null : c.installUpdate,
                      ),
                    ],
                  ],
                ),
                if (c.updateStatus.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      c.updateStatus,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: hudMono(
                        size: 11,
                        color: _statusColor(c.updateStatusKind),
                        height: 1.4,
                      ),
                    ),
                  ),
              ],
            ),
            _OverlayGroup(
              children: [
                HudLabel(I18n.t('settings.deviceKey'), marginBottom: 4),
                Row(
                  children: [
                    Expanded(
                      child: GhostButton(
                        label: I18n.t('settings.exportKey'),
                        onPressed: c.exportDeviceKey,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: GhostButton(
                        label: I18n.t('settings.importKey'),
                        onPressed: c.importDeviceKey,
                      ),
                    ),
                  ],
                ),
              ],
            ),
            _OverlayGroup(
              children: [
                HudLabel(I18n.t('settings.account'), marginBottom: 4),
                Align(
                  alignment: Alignment.centerLeft,
                  child: GhostButton(
                    label: I18n.t('panel.changePw'),
                    onPressed: c.screen == Screen.panel && !_saving
                        ? _openChangePassword
                        : null,
                  ),
                ),
                const SizedBox(height: 6),
                Align(
                  alignment: Alignment.centerLeft,
                  child: GhostButton(
                    label: I18n.t('tokens.open'),
                    onPressed: c.screen == Screen.panel && !_saving
                        ? _openDevTokens
                        : null,
                  ),
                ),
              ],
            ),
            ScanButton(
              label: I18n.t('settings.save'),
              loading: _saving,
              onPressed: _saving ? null : _save,
              height: 36,
              fontSize: 11,
              marginTop: 6,
            ),
          ],
        );
      },
    );
  }
}

// ---------------------------------------------------------------------------
// Change password overlay
// ---------------------------------------------------------------------------

class ChangePasswordSheet extends StatefulWidget {
  final AppController controller;
  final VoidCallback onClose;
  const ChangePasswordSheet({
    super.key,
    required this.controller,
    required this.onClose,
  });

  @override
  State<ChangePasswordSheet> createState() => _ChangePasswordSheetState();
}

class _ChangePasswordSheetState extends State<ChangePasswordSheet> {
  final _old = TextEditingController();
  final _new = TextEditingController();
  final _confirm = TextEditingController();
  final FocusNode _oldFocus = FocusNode();
  String _error = '';
  bool _busy = false;

  AppController get c => widget.controller;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _oldFocus.requestFocus();
    });
  }

  @override
  void dispose() {
    _old.dispose();
    _new.dispose();
    _confirm.dispose();
    _oldFocus.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = '';
    });
    final err = await c.changePassword(
      oldPassword: _old.text,
      newPassword: _new.text,
      confirmPassword: _confirm.text,
    );
    if (!mounted) return;
    if (err != null) {
      setState(() {
        _busy = false;
        _error = err;
      });
      return;
    }
    widget.onClose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OverlayHeader(title: I18n.t('panel.changePw'), onClose: widget.onClose),
        _OverlayGroup(
          children: [
            HudLabel(I18n.t('panel.oldPw'), marginBottom: 4),
            HudInput(
              controller: _old,
              focusNode: _oldFocus,
              height: 34,
              fontSize: 12,
              obscureText: true,
              textInputAction: TextInputAction.next,
              onSubmitted: (_) => _submit(),
            ),
          ],
        ),
        _OverlayGroup(
          children: [
            HudLabel(I18n.t('panel.newPw'), marginBottom: 4),
            HudInput(
              controller: _new,
              height: 34,
              fontSize: 12,
              obscureText: true,
              textInputAction: TextInputAction.next,
              onSubmitted: (_) => _submit(),
            ),
          ],
        ),
        _OverlayGroup(
          children: [
            HudLabel(I18n.t('panel.confirmPw'), marginBottom: 4),
            HudInput(
              controller: _confirm,
              height: 34,
              fontSize: 12,
              obscureText: true,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _submit(),
            ),
          ],
        ),
        ConstrainedBox(
          constraints: const BoxConstraints(
            minHeight: 16,
            minWidth: double.infinity,
          ),
          child: Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              _error,
              textAlign: TextAlign.center,
              style: hudDisplay(size: 12, color: AppColors.danger, height: 1.4),
            ),
          ),
        ),
        ScanButton(
          label: I18n.t('panel.changePwSubmit'),
          loading: _busy,
          onPressed: _busy ? null : _submit,
          height: 36,
          fontSize: 11,
          marginTop: 6,
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Device info overlay
// ---------------------------------------------------------------------------

class DeviceInfoSheet extends StatelessWidget {
  final AppController controller;
  final VoidCallback onClose;
  const DeviceInfoSheet({
    super.key,
    required this.controller,
    required this.onClose,
  });

  static const _fields = [
    ('hostname', 'panel.deviceHostname'),
    ('os', 'panel.deviceOs'),
    ('osVersion', 'panel.deviceOsVersion'),
    ('serial', 'panel.deviceSerial'),
    ('model', 'panel.deviceModel'),
    ('cpu', 'panel.deviceCpu'),
    ('gpu', 'panel.deviceGpu'),
    ('memory', 'panel.deviceMemory'),
    ('disk', 'panel.deviceDisk'),
  ];

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final info = controller.deviceInfo ?? const <String, dynamic>{};
        final rows = <Widget>[];
        for (final f in _fields) {
          final val = info[f.$1]?.toString() ?? '';
          if (val.isEmpty) continue;
          if (rows.isNotEmpty) rows.add(const SizedBox(height: 2));
          rows.add(DiRow(label: I18n.t(f.$2), value: val));
        }
        final Widget content;
        if (rows.isEmpty) {
          content = Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Opacity(
              opacity: 0.5,
              child: Text(
                I18n.t('panel.noDeviceInfo'),
                style: hudMono(size: 11, color: AppColors.text2, height: 1.4),
              ),
            ),
          );
        } else {
          content = ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 300),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: rows,
              ),
            ),
          );
        }
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            OverlayHeader(title: I18n.t('panel.deviceInfo'), onClose: onClose),
            content,
          ],
        );
      },
    );
  }
}

// ---------------------------------------------------------------------------
// Diagnostics overlay
// ---------------------------------------------------------------------------

class DiagnosticsSheet extends StatefulWidget {
  final AppController controller;
  final VoidCallback onClose;
  const DiagnosticsSheet({
    super.key,
    required this.controller,
    required this.onClose,
  });

  @override
  State<DiagnosticsSheet> createState() => _DiagnosticsSheetState();
}

class _DiagnosticsSheetState extends State<DiagnosticsSheet> {
  Timer? _timer;
  String _latency = '-';

  AppController get c => widget.controller;

  @override
  void initState() {
    super.initState();
    _latency = c.latency;
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
    unawaited(_ping());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _ping() async {
    if (c.panelServerUrl.isEmpty) return;
    try {
      final r = await c.testConnection(c.panelServerUrl);
      if (!mounted || !r.ok) return;
      final m = RegExp(r'\((\d+)ms\)').firstMatch(r.message);
      if (m != null) setState(() => _latency = '${m.group(1)}ms');
    } catch (_) {
      // Keep the last known latency on failure.
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: c,
      builder: (context, _) {
        final rows = <Widget>[
          DiRow(label: I18n.t('panel.diagLatency'), value: _latency),
          const SizedBox(height: 2),
          DiRow(
            label: I18n.t('panel.diagLastHb'),
            value: c.lastHeartbeat == null
                ? '-'
                : AppController.formatTime(c.lastHeartbeat!),
          ),
          const SizedBox(height: 2),
          DiRow(
            label: I18n.t('panel.diagLastEvent'),
            value: c.lastEvent.isEmpty ? '-' : c.lastEvent,
          ),
          const SizedBox(height: 2),
          DiRow(
            label: I18n.t('panel.diagFingerprint'),
            value: c.fingerprint.isEmpty ? '-' : c.fingerprint,
            trailing: Padding(
              padding: const EdgeInsets.only(left: 6),
              child: GhostButton(
                label: I18n.t('panel.copy'),
                height: 22,
                fontSize: 10,
                onPressed: c.copyFingerprint,
              ),
            ),
          ),
        ];
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            OverlayHeader(
              title: I18n.t('panel.diagnostics'),
              onClose: widget.onClose,
            ),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 300),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: rows,
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
