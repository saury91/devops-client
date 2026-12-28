import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/api_client.dart';
import '../core/app_controller.dart';
import '../core/i18n.dart';
import '../core/models.dart';
import 'theme.dart';
import 'widgets.dart';

/// Overlay sheet for managing developer read-only access tokens (CLI / MCP).
class DevTokensSheet extends StatefulWidget {
  final AppController controller;
  final VoidCallback onClose;
  const DevTokensSheet({
    super.key,
    required this.controller,
    required this.onClose,
  });

  @override
  State<DevTokensSheet> createState() => _DevTokensSheetState();
}

class _DevTokensSheetState extends State<DevTokensSheet> {
  static const _dayOptions = <int>[30, 90, 180, 365, 0];

  final _nameController = TextEditingController();
  final Set<String> _selectedScopes = <String>{};
  int _expiresInDays = 90;
  bool _loading = true;
  bool _creating = false;
  bool _scopesInitialized = false;
  int? _revokingId;
  int? _confirmRevokeId;
  bool _confirmReplace = false;
  List<OpenScope> _scopes = const [];
  List<OpenAccessToken> _tokens = const [];
  OpenAccessTokenCreated? _created;

  AppController get c => widget.controller;

  @override
  void initState() {
    super.initState();
    _nameController.text = _defaultName();
    unawaited(_load());
  }

  String _defaultName() {
    final platform = Platform.isMacOS
        ? 'macOS'
        : Platform.isWindows
        ? 'Windows'
        : Platform.isLinux
        ? 'Linux'
        : Platform.operatingSystem;
    final now = DateTime.now();
    String two(int v) => v.toString().padLeft(2, '0');
    final time =
        '${two(now.month)}-${two(now.day)} ${two(now.hour)}:${two(now.minute)}';
    return I18n.t('tokens.defaultName', {'platform': platform, 'time': time});
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final scopes = await c.api.getOpenTokenScopes(
        c.panelServerUrl,
        c.panelToken,
      );
      final tokens = await c.api.listOpenTokens(c.panelServerUrl, c.panelToken);
      if (!mounted) return;
      setState(() {
        _scopes = scopes;
        _tokens = tokens;
        _loading = false;
        if (!_scopesInitialized) {
          _scopesInitialized = true;
          _selectedScopes
            ..clear()
            ..addAll(scopes.map((s) => s.code));
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
      });
      final msg = e is ApiException ? e.message : I18n.t('tokens.loadFailed');
      c.toast(msg.isEmpty ? I18n.t('tokens.loadFailed') : msg, error: true);
    }
  }

  bool get _hasActiveSelfToken => _tokens.any(
    (t) => t.source != 'admin' && t.revokedAt == null && !t.expired,
  );

  Future<void> _create() async {
    if (_creating) return;
    final input = _nameController.text.trim();
    final name = input.isEmpty ? _defaultName() : input;
    if (_selectedScopes.isEmpty) {
      c.toast(I18n.t('tokens.scopeRequired'), error: true);
      return;
    }
    if (_hasActiveSelfToken && !_confirmReplace) {
      setState(() => _confirmReplace = true);
      return;
    }
    setState(() => _creating = true);
    try {
      final created = await c.api.createOpenToken(
        serverUrl: c.panelServerUrl,
        token: c.panelToken,
        name: name,
        scopes: _selectedScopes.toList(),
        expiresInDays: _expiresInDays,
      );
      if (!mounted) return;
      final tokens = await c.api.listOpenTokens(c.panelServerUrl, c.panelToken);
      if (!mounted) return;
      setState(() {
        _created = created;
        _tokens = tokens;
        _creating = false;
        _confirmReplace = false;
        _nameController.text = _defaultName();
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _creating = false);
      c.toast(
        e is ApiException ? e.message : I18n.t('tokens.loadFailed'),
        error: true,
      );
    }
  }

  Future<void> _copyCreated() async {
    final created = _created;
    if (created == null) return;
    await Clipboard.setData(ClipboardData(text: created.token));
    if (!mounted) return;
    c.toast(I18n.t('tokens.copied'));
  }

  Future<void> _revoke(int id) async {
    if (_revokingId != null) return;
    setState(() => _revokingId = id);
    try {
      await c.api.revokeOpenToken(
        serverUrl: c.panelServerUrl,
        token: c.panelToken,
        id: id,
      );
      final tokens = await c.api.listOpenTokens(c.panelServerUrl, c.panelToken);
      if (!mounted) return;
      setState(() {
        _tokens = tokens;
        _revokingId = null;
        _confirmRevokeId = null;
      });
      c.toast(I18n.t('tokens.revoked'));
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _revokingId = null;
        _confirmRevokeId = null;
      });
      c.toast(
        e is ApiException ? e.message : I18n.t('tokens.loadFailed'),
        error: true,
      );
    }
  }

  Widget _group({required List<Widget> children}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    );
  }

  Widget _createdBanner() {
    final created = _created;
    if (created == null) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppColors.accentTint,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.accentLine),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            I18n.t('tokens.createdTitle'),
            style: hudDisplay(
              size: 11,
              weight: FontWeight.w600,
              color: AppColors.text,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            I18n.t('tokens.createdHint'),
            style: hudDisplay(size: 10, color: AppColors.text2, height: 1.4),
          ),
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            decoration: BoxDecoration(
              color: AppColors.fill1,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: AppColors.hairline),
            ),
            child: SelectableText(
              created.token,
              style: hudMono(size: 10, color: AppColors.text, height: 1.4),
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: GhostButton(
                  label: I18n.t('tokens.copy'),
                  onPressed: _copyCreated,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: GhostButton(
                  label: I18n.t('tokens.dismiss'),
                  onPressed: () => setState(() => _created = null),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _scopeChips() {
    final allSelected =
        _scopes.isNotEmpty && _selectedScopes.length == _scopes.length;
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        _Chip(
          label: 'ALL',
          selected: allSelected,
          onTap: () {
            setState(() {
              if (allSelected) {
                _selectedScopes.clear();
              } else {
                _selectedScopes
                  ..clear()
                  ..addAll(_scopes.map((s) => s.code));
              }
            });
          },
        ),
        for (final scope in _scopes)
          _Chip(
            label: scope.label.isEmpty ? scope.code : scope.label,
            selected: _selectedScopes.contains(scope.code),
            onTap: () {
              setState(() {
                if (!_selectedScopes.add(scope.code)) {
                  _selectedScopes.remove(scope.code);
                }
              });
            },
          ),
      ],
    );
  }

  Widget _tokenItem(OpenAccessToken token) {
    final revoked = token.revokedAt != null;
    final expired = token.expired;
    final statusText = revoked
        ? I18n.t('tokens.revoked')
        : expired
        ? I18n.t('tokens.expired')
        : I18n.t('tokens.valid');
    final statusColor = revoked
        ? AppColors.text3
        : expired
        ? AppColors.warn
        : AppColors.success;
    final scopesText = token.scopes.isEmpty
        ? I18n.t('tokens.scopes')
        : token.scopes.join(', ');
    final confirm = _confirmRevokeId == token.id;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: AppColors.fill1,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  token.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: hudDisplay(
                    size: 12,
                    weight: FontWeight.w600,
                    color: AppColors.text,
                    height: 1.3,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Text(
                statusText,
                style: hudMono(size: 10, color: statusColor, height: 1.2),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '${token.tokenPrefix}****',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: hudMono(size: 10, color: AppColors.text2, height: 1.3),
          ),
          if (token.source == 'admin')
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                I18n.t('tokens.adminIssued'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: hudMono(size: 10, color: AppColors.accent, height: 1.3),
              ),
            ),
          const SizedBox(height: 2),
          Text(
            scopesText,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: hudMono(size: 10, color: AppColors.text2, height: 1.3),
          ),
          const SizedBox(height: 2),
          Text(
            '${I18n.t('tokens.expiresAt')}: ${token.expiresAt ?? I18n.t('tokens.never')}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: hudMono(size: 10, color: AppColors.text3, height: 1.3),
          ),
          if (token.lastUsedAt != null)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                '${I18n.t('tokens.lastUsed')}: ${token.lastUsedAt}'
                '${token.lastUsedIp == null ? '' : ' (${token.lastUsedIp})'}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: hudMono(size: 10, color: AppColors.text3, height: 1.3),
              ),
            ),
          if (!revoked)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Align(
                alignment: Alignment.centerRight,
                child: GhostButton(
                  label: confirm
                      ? I18n.t('tokens.revokeConfirm')
                      : I18n.t('tokens.revoke'),
                  height: 22,
                  fontSize: 10,
                  onPressed: _revokingId == token.id
                      ? null
                      : () {
                          if (confirm) {
                            unawaited(_revoke(token.id));
                          } else {
                            setState(() => _confirmRevokeId = token.id);
                          }
                        },
                ),
              ),
            ),
        ],
      ),
    );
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
              title: I18n.t('tokens.title'),
              onClose: widget.onClose,
            ),
            Text(
              I18n.t('tokens.hint'),
              style: hudDisplay(size: 10, color: AppColors.text2, height: 1.4),
            ),
            const SizedBox(height: 10),
            _createdBanner(),
            _group(
              children: [
                HudLabel(I18n.t('tokens.name'), marginBottom: 4),
                HudInput(
                  controller: _nameController,
                  height: 34,
                  fontSize: 12,
                  hintText: I18n.t('tokens.nameHint'),
                  enabled: !_creating,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _create(),
                ),
              ],
            ),
            _group(
              children: [
                HudLabel(I18n.t('tokens.expires'), marginBottom: 4),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final days in _dayOptions)
                      _Chip(
                        label: days == 0
                            ? I18n.t('tokens.never')
                            : I18n.t('tokens.days', {'n': '$days'}),
                        selected: _expiresInDays == days,
                        onTap: () => setState(() => _expiresInDays = days),
                      ),
                  ],
                ),
              ],
            ),
            _group(
              children: [
                HudLabel(I18n.t('tokens.scopes'), marginBottom: 4),
                if (_loading && _scopes.isEmpty)
                  Text('...', style: hudMono(size: 11, color: AppColors.text3))
                else
                  _scopeChips(),
              ],
            ),
            if (_confirmReplace && _hasActiveSelfToken)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(
                  I18n.t('tokens.replaceWarning'),
                  style: hudDisplay(
                    size: 10,
                    color: AppColors.warn,
                    height: 1.4,
                  ),
                ),
              ),
            ScanButton(
              label: _creating
                  ? I18n.t('tokens.creating')
                  : (_confirmReplace && _hasActiveSelfToken
                        ? I18n.t('tokens.replaceConfirm')
                        : I18n.t('tokens.create')),
              loading: _creating,
              onPressed: _creating ? null : _create,
              height: 36,
              fontSize: 11,
              marginTop: 2,
            ),
            const SizedBox(height: 8),
            const HudHr(margin: EdgeInsets.only(bottom: 10)),
            if (_loading && _tokens.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Center(
                  child: SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: AppColors.accent,
                    ),
                  ),
                ),
              )
            else if (_tokens.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Center(
                  child: Text(
                    I18n.t('tokens.empty'),
                    style: hudMono(size: 11, color: AppColors.text3),
                  ),
                ),
              )
            else
              for (final token in _tokens) _tokenItem(token),
          ],
        );
      },
    );
  }
}

class _Chip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  const _Chip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        curve: AppCurves.out,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        decoration: BoxDecoration(
          color: selected ? AppColors.accentTint : AppColors.fill1,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: selected ? AppColors.accentLine : AppColors.hairline,
          ),
        ),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: hudMono(
            size: 10,
            color: selected ? AppColors.accent : AppColors.text2,
            height: 1.2,
          ),
        ),
      ),
    );
  }
}
