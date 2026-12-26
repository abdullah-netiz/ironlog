// Drives the real app: real window, real plugins, real database file.
//
// Run it twice with the same XDG_DATA_HOME. The first run sets up a plan and
// records a day; the second starts a new process and expects to find it all.
//
//   export XDG_DATA_HOME=$(mktemp -d)
//   flutter test integration_test -d linux
//   flutter test integration_test -d linux
//
// Without XDG_DATA_HOME it would use your own records, so it refuses to start.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:ironlog/main.dart' as app;
import 'package:material_ui/material_ui.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('records survive a restart', (tester) async {
    final home = Platform.environment['XDG_DATA_HOME'] ?? '';
    expect(home, startsWith('/tmp/'), reason: 'Set XDG_DATA_HOME first');

    Future<void> settle() async {
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    Future<void> tap(Finder f) async {
      await tester.ensureVisible(f.first);
      await tester.pump();
      await tester.tap(f.first);
      await settle();
    }

    await app.main();
    await settle();
    final firstRun = find.text('Start this plan').evaluate().isNotEmpty;
    debugPrint(firstRun ? 'RUN: first' : 'RUN: restarted');

    if (firstRun) {
      await tap(find.text('Start this plan'));
      await tap(find.text('Log weight'));
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Weight'),
        '61.3',
      );
      await tap(find.text('Save weight'));
      await tap(find.text('Log today'));
      await tester.enterText(
        find.widgetWithText(TextField, 'Notes'),
        'Written before the restart',
      );
      await settle();
      expect(find.text('Saved'), findsOneWidget);
    } else {
      expect(find.textContaining('61.3', findRichText: true), findsWidgets);
      await tap(find.text('Log today'));
      expect(find.text('Written before the restart'), findsOneWidget);
    }
    expect(File('$home/app.ironlog/ironlog.db').existsSync(), isTrue);
  });
}
