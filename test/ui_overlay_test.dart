import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:devops_client/core/app_controller.dart';
import 'package:devops_client/core/models.dart';
import 'package:devops_client/ui/dialogs.dart';
import 'package:devops_client/ui/shell.dart';
import 'package:devops_client/ui/theme.dart';

Widget _harness(
  AppController controller,
  HudOverlayBuilder Function() overlay,
) {
  return MaterialApp(
    theme: buildAppTheme(),
    home: AppShell(
      child: Builder(
        builder: (ctx) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            AppOverlayHost.of(ctx).show(overlay());
          });
          return const SizedBox.expand();
        },
      ),
    ),
  );
}

void main() {
  for (final size in const [Size(360, 600), Size(360, 408)]) {
    testWidgets(
      'settings overlay fits ${size.width.toInt()}x${size.height.toInt()}',
      (tester) async {
        await tester.binding.setSurfaceSize(size);
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final c = AppController()
          ..lang = 'zh'
          ..config = AppConfig(
            serverUrl: 'https://example.test',
            username: 'demo',
            password: 'demo-password',
            nickname: 'Demo User',
            language: 'zh',
          );
        await tester.pumpWidget(
          _harness(
            c,
            () =>
                (ctx, close) => SettingsSheet(controller: c, onClose: close),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));

        expect(tester.takeException(), isNull);
        expect(find.text('设置'), findsWidgets);
        expect(find.text('保存'), findsOneWidget);
      },
    );
  }

  testWidgets('change password overlay fits 360x600', (tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 600));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final c = AppController();
    await tester.pumpWidget(
      _harness(
        c,
        () =>
            (ctx, close) => ChangePasswordSheet(controller: c, onClose: close),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(tester.takeException(), isNull);
    expect(find.text('确认修改'), findsOneWidget);
  });
}
