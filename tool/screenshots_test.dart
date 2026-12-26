// Renders the main screens to PNG for design review:
//   SHOTS=/tmp/shots flutter test tool/screenshots_test.dart
// The records in them are made up.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:ironlog/features/shell/app_shell.dart';
import 'package:ironlog/sync/cloud.dart';

import '../test/support/harness.dart';

final out = Platform.environment['SHOTS'] ?? 'build/screenshots';

Future<void> shot(WidgetTester tester, String name) async {
  // Tests draw shadows as solid black unless told otherwise.
  debugDisableShadows = false;
  tester.binding.rootElement!.visitChildren(_repaint);
  await tester.pump();
  final layer = tester.binding.renderViews.first.debugLayer! as OffsetLayer;
  await tester.runAsync(() async {
    final size = tester.view.physicalSize;
    final image = await layer.toImage(Offset.zero & size);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    final file = File('$out/$name.png')..createSync(recursive: true);
    file.writeAsBytesSync(bytes!.buffer.asUint8List());
    image.dispose();
  });
  debugDisableShadows = true;
}

void _repaint(Element e) {
  e.renderObject?.markNeedsPaint();
  e.visitChildren(_repaint);
}

void main() {
  const pages = {
    'dashboard': '/', 'calendar': '/calendar', 'log': '/log', //
    'weight': '/weight', 'workouts': '/workouts', 'nutrition': '/nutrition',
    'analytics': '/analytics', 'settings': '/settings',
  };
  for (final (device, size) in [('desktop', desktop), ('phone', phone)]) {
    testWidgets('$device pages', (tester) async {
      await loadFonts(tester);
      final h = await Harness.create(tester);
      h.cloud = Cloud(apiKey: 'shown', database: 'shown');
      await h.seed(tester);
      await h.start(tester, size: size);
      for (final MapEntry(key: name, value: path) in pages.entries) {
        GoRouter.of(tester.element(find.byType(AppShell))).go(path);
        await settle(tester);
        await shot(tester, '$device-$name');
      }
      await tester.tap(find.text('Set up sync'));
      await settle(tester);
      await shot(tester, '$device-sync');
      await h.stop(tester);
    });

    testWidgets('$device first run', (tester) async {
      await loadFonts(tester);
      final h = await Harness.create(tester);
      await h.start(tester, size: size, now: DateTime(2026, 12, 26, 12));
      await shot(tester, '$device-onboarding');
      await h.onboard(tester);
      await h.stop(tester);
      await h.start(
        tester,
        size: size,
        now: DateTime(2026, 12, 26, 12),
        prefs: {'theme': 'light'},
      );
      await shot(tester, '$device-empty-light');
      await h.stop(tester);
    });
  }
}
