import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:ironlog/features/shell/app_shell.dart';
import 'package:ironlog/sync/cloud.dart';
import 'package:ironlog/repositories/settings_repository.dart';
import 'package:material_ui/material_ui.dart';

import 'support/harness.dart';

Finder field(String label) => find.widgetWithText(TextFormField, label);

Future<void> tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f.first);
  await tester.pump();
  await tester.tap(f.first);
  await settle(tester);
}

void go(WidgetTester tester, String path) =>
    GoRouter.of(tester.element(find.byType(AppShell))).go(path);

void main() {
  Future<T> db<T>(WidgetTester tester, Future<T> Function() f) async =>
      (await tester.runAsync(f)) as T;

  testWidgets('first run: set the plan, then land on the dashboard', (
    tester,
  ) async {
    final h = await Harness.create(tester);
    await h.start(tester, now: DateTime(2026, 12, 26, 9));
    expect(find.text('Start this plan'), findsOneWidget);

    await tester.enterText(field('Target weight'), '58');
    await tap(tester, find.text('Start this plan'));
    expect(find.textContaining('must be above'), findsOneWidget);

    await tester.enterText(field('Target weight'), '72,5');
    await tap(tester, find.text('Start this plan'));
    expect(find.text('Dashboard'), findsWidgets);
    expect(find.textContaining('Your plan starts tomorrow'), findsOneWidget);
    final saved = await db(tester, SettingsRepository(h.db.db).loadGoal);
    expect(saved!.targetKg, 72.5);
    await h.stop(tester);
  });

  for (final (name, size) in [('desktop', desktop), ('phone', phone)]) {
    testWidgets('$name: every section opens from the navigation', (
      tester,
    ) async {
      final h = await Harness.create(tester);
      await h.seed(tester);
      await h.start(tester, size: size);
      final titles = name == 'desktop'
          ? {
              'Calendar': 'January 2027',
              'Weight history': 'Weigh-ins',
              'Workouts': 'Total workouts',
              'Nutrition': 'Daily totals',
              'Analytics': 'Weekly report',
              'Settings': 'Edit plan',
              'Log today': 'Checklist',
              'Dashboard': 'Current weight',
            }
          : {
              'Calendar': 'January 2027',
              'Log': 'Checklist',
              'Weight': 'Weigh-ins',
              'Workouts': null,
              'Analytics': 'Performance',
              'Settings': 'Edit plan',
              'Home': 'Current weight',
            };
      for (final MapEntry(key: label, value: expected) in titles.entries) {
        if (label == 'Workouts' && name == 'phone') {
          await tap(tester, find.byTooltip('Back to log'));
          await tap(tester, find.text('Workouts'));
          expect(find.text('Total workouts'), findsOneWidget);
          continue;
        }
        await tap(tester, find.text(label));
        expect(find.text(expected!), findsWidgets, reason: label);
      }
      await h.stop(tester);
    });

    testWidgets('$name: survives large text', (tester) async {
      final h = await Harness.create(tester);
      await h.seed(tester);
      await h.start(tester, size: size, textScale: 1.6);
      for (final s in Section.values) {
        go(tester, s.path);
        await settle(tester);
        expect(tester.takeException(), isNull, reason: s.path);
      }
      await h.stop(tester);
    });
  }

  testWidgets('a narrow phone shows every page without overflow', (
    tester,
  ) async {
    final h = await Harness.create(tester);
    await h.seed(tester);
    await h.start(tester, size: const Size(320, 640));
    for (final s in Section.values) {
      go(tester, s.path);
      await settle(tester);
      expect(tester.takeException(), isNull, reason: s.path);
    }
    await h.stop(tester);
  });

  testWidgets('keyboard shortcuts switch sections', (tester) async {
    final h = await Harness.create(tester);
    await h.seed(tester);
    await h.start(tester);
    Future<void> ctrl(LogicalKeyboardKey k) async {
      await tester.sendKeyDownEvent(LogicalKeyboardKey.control);
      await tester.sendKeyEvent(k);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.control);
      await settle(tester);
    }

    await ctrl(LogicalKeyboardKey.digit6);
    expect(find.text('Weekly report'), findsOneWidget);
    await ctrl(LogicalKeyboardKey.keyL);
    expect(find.text('Save weight'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await settle(tester);
    expect(find.text('Save weight'), findsNothing);
    await h.stop(tester);
  });

  testWidgets('a build without Firebase details does not offer sync', (
    tester,
  ) async {
    final h = await Harness.create(tester);
    h.cloud = Cloud(apiKey: '', database: '');
    await h.start(tester, now: DateTime(2026, 12, 26, 9));
    expect(find.text('Get records from my other device'), findsNothing);
    await h.onboard(tester);
    await h.stop(tester);
    await h.start(tester);
    go(tester, '/settings');
    await settle(tester);
    expect(find.text('Not included in this build'), findsOneWidget);
    expect(find.text('Set up sync'), findsNothing);
    await h.stop(tester);
  });
}
