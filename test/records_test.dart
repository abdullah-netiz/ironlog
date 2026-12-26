import 'dart:async';
import 'dart:ui' show AppExitResponse;
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:ironlog/core/utilities/day.dart';
import 'package:ironlog/features/shell/app_shell.dart';
import 'package:ironlog/models/records.dart';
import 'package:ironlog/models/reminder.dart';
import 'package:ironlog/repositories/backup_repository.dart';
import 'package:ironlog/repositories/checklist_repository.dart';
import 'package:ironlog/repositories/daily_repository.dart';
import 'package:ironlog/repositories/weight_repository.dart';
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

  testWidgets('weigh-in: save, refuse a silent overwrite, edit, delete', (
    tester,
  ) async {
    final h = await Harness.create(tester);
    await h.onboard(tester);
    await h.start(tester);
    final repo = WeightRepository(h.db.db);
    go(tester, '/weight');
    await settle(tester);

    await tap(tester, find.text('Log first weigh-in'));
    await tester.enterText(field('Weight'), '9');
    await tap(tester, find.text('Save weight'));
    expect(find.text('Enter 25 to 350'), findsOneWidget);
    await tester.enterText(field('Weight'), '62');
    await tap(tester, find.text('Save weight'));
    expect((await db(tester, repo.all)).single.kg, 62);

    // The example from the brief: 62 kg is 2 kg gained, 8 left, 20 percent.
    go(tester, '/');
    await settle(tester);
    expect(find.text('20%'), findsOneWidget);
    expect(find.textContaining('Not enough weigh-ins'), findsOneWidget);

    // A second entry for the same date, via a different record.
    go(tester, '/weight');
    await settle(tester);
    await tester.runAsync(
      () => repo.save(WeightEntry(id: 'other', day: planDay(19), kg: 61)),
    );
    await tap(tester, find.byTooltip('Edit weigh-in'));
    await tester.enterText(field('Weight'), '62.4');
    await tap(tester, find.text('Save weight'));
    expect((await db(tester, repo.all)).last.kg, 62.4);

    await tap(tester, find.byTooltip('Delete weigh-in'));
    expect(find.text('Delete this weigh-in?'), findsOneWidget);
    await tap(tester, find.text('Cancel'));
    expect(await db(tester, repo.all), hasLength(2));
    await tap(tester, find.byTooltip('Delete weigh-in'));
    await tap(tester, find.widgetWithText(FilledButton, 'Delete weigh-in'));
    expect((await db(tester, repo.all)).single.id, 'other');
    await h.stop(tester);
  });

  testWidgets('calendar: phone opens a day page, desktop opens the side pane', (
    tester,
  ) async {
    final h = await Harness.create(tester);
    await h.seed(tester);
    await h.start(tester, size: phone);
    go(tester, '/calendar');
    await settle(tester);
    await tap(tester, find.bySemanticsLabel(RegExp('^Day 10,')));
    expect(find.text('Tuesday 5 January'), findsOneWidget);
    expect(find.text('Day 10 of 90'), findsOneWidget);
    await tap(tester, find.byTooltip('Next day'));
    expect(find.text('Day 11 of 90'), findsOneWidget);
    await tap(tester, find.byTooltip('Back to calendar'));
    expect(find.text('January 2027'), findsOneWidget);
    await h.stop(tester);

    await h.start(tester);
    go(tester, '/calendar');
    await settle(tester);
    await tap(tester, find.bySemanticsLabel(RegExp('^Day 9,')));
    expect(find.text('January 2027'), findsOneWidget);
    expect(find.text('Day 9 of 90'), findsOneWidget);
    await h.stop(tester);
  });

  testWidgets('a future day only accepts journal notes', (tester) async {
    final h = await Harness.create(tester);
    await h.seed(tester);
    await h.start(tester);
    go(tester, '/calendar/day/${dayKey(planDay(40))}');
    await settle(tester);
    expect(find.textContaining('has not arrived yet'), findsOneWidget);
    expect(find.text('Add food'), findsNothing);
    expect(find.text('Log weight'), findsNothing);
    await h.stop(tester);
  });

  testWidgets('a bad date in the address falls back to the calendar', (
    tester,
  ) async {
    final h = await Harness.create(tester);
    await h.seed(tester);
    await h.start(tester);
    go(tester, '/calendar/day/2027-02-31');
    await settle(tester);
    expect(find.text('Calendar'), findsWidgets);
    expect(tester.takeException(), isNull);
    await h.stop(tester);
  });

  testWidgets('checklist ticks are saved, and undo returns to automatic', (
    tester,
  ) async {
    final h = await Harness.create(tester);
    await h.onboard(tester);
    await h.start(tester);
    go(tester, '/log');
    await settle(tester);
    await tap(tester, find.text('Drank enough water'));
    Future<List<Map<String, Object?>>> rows() =>
        db(tester, () => h.db.db.query('checklist_checks'));
    expect((await rows()).single['done'], 1);
    expect(find.textContaining('1 of '), findsWidgets);
    await tap(tester, find.text('Drank enough water'));
    expect(await rows(), isEmpty);
    await h.stop(tester);
  });

  testWidgets('journal saves by itself and each day stays separate', (
    tester,
  ) async {
    final h = await Harness.create(tester);
    await h.onboard(tester);
    await h.start(tester);
    go(tester, '/log');
    await settle(tester);
    final notes = find.widgetWithText(TextField, 'Notes');
    await tester.ensureVisible(notes);
    await tester.enterText(notes, 'Day twenty-one');
    await tester.pump();
    expect(find.text('Saving'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 700));
    await settle(tester);
    expect(find.text('Saved'), findsOneWidget);

    // Leaving before the delay has passed must not lose the text.
    await tester.enterText(notes, 'Day twenty-one, edited');
    await tester.drag(notes, const Offset(0, 3000));
    await tester.pump();
    await tap(tester, find.byTooltip('Previous day'));
    await tester.enterText(
      find.widgetWithText(TextField, 'Notes'),
      'Day twenty',
    );
    // Closing the window straight after typing.
    AppExitResponse? answer;
    unawaited(tester.binding.handleRequestAppExit().then((r) => answer = r));
    await settle(tester);
    expect(answer, AppExitResponse.exit);
    final logs = await db(
      tester,
      () => DailyRepository(h.db.db).loadAll(goal, const []),
    );
    expect(logs[planDay(20)]!.journal.notes, 'Day twenty-one, edited');
    expect(logs[planDay(19)]!.journal.notes, 'Day twenty');

    // Switching to another app on Android, which may then end this one.
    await tester.enterText(
      find.widgetWithText(TextField, 'Notes'),
      'Day twenty, switched away',
    );
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await settle(tester);
    final after = await db(
      tester,
      () => DailyRepository(h.db.db).loadAll(goal, const []),
    );
    expect(after[planDay(19)]!.journal.notes, 'Day twenty, switched away');
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await h.stop(tester);
  });

  testWidgets('workout: previous numbers appear, and it is saved', (
    tester,
  ) async {
    final h = await Harness.create(tester);
    await h.seed(tester);
    await h.start(tester);
    go(tester, '/workouts');
    await settle(tester);
    await tap(tester, find.text('New workout'));
    await tester.enterText(field('Exercise 1'), 'bench press');
    await settle(tester);
    expect(find.textContaining('Last time, 15 Jan: 3 × 8 at'), findsOneWidget);
    await tester.enterText(field('Sets'), '4');
    await tester.enterText(field('Reps'), '6');
    await tester.enterText(
      find.descendant(of: find.byType(Dialog), matching: field('Weight')),
      '52,5',
    );
    await tap(tester, find.text('Save workout'));
    final rows = await db(
      tester,
      () => h.db.db.query('exercises', where: 'kg = 52.5'),
    );
    expect((rows.single['sets'], rows.single['reps']), (4, 6));
    await h.stop(tester);
  });

  testWidgets('closing an edited workout asks first', (tester) async {
    final h = await Harness.create(tester);
    await h.onboard(tester);
    await h.start(tester);
    go(tester, '/workouts');
    await settle(tester);
    await tap(tester, find.text('Log first workout'));
    await tester.enterText(field('Exercise 1'), 'Squat');
    await tap(tester, find.byTooltip('Close'));
    expect(find.text('Discard this workout?'), findsOneWidget);
    await tap(tester, find.text('Cancel'));
    expect(find.text('Save workout'), findsOneWidget);
    await tap(tester, find.byTooltip('Close'));
    await tap(tester, find.text('Discard'));
    expect(find.text('Save workout'), findsNothing);
    await h.stop(tester);
  });

  testWidgets('food: add, count towards targets, delete, undo', (tester) async {
    final h = await Harness.create(tester);
    await h.onboard(tester);
    await h.start(tester);
    go(tester, '/nutrition');
    await settle(tester);
    await tap(tester, find.byTooltip('Add to lunch'));
    await tester.enterText(field('Food'), 'Rice bowl');
    await tester.enterText(field('Calories'), '1400');
    await tester.enterText(field('Protein'), '60');
    await tap(tester, find.text('Save food'));
    expect(find.text('1,400 of 2,800 kcal'), findsOneWidget);
    expect(find.text('60 of 120 g'), findsOneWidget);
    await tap(tester, find.text('+500 ml'));
    expect(find.text('0.5 of 3 L'), findsOneWidget);
    await tap(tester, find.byTooltip('Delete Rice bowl'));
    expect(find.text('0 of 2,800 kcal'), findsOneWidget);
    await tap(tester, find.text('Undo'));
    expect(find.text('1,400 of 2,800 kcal'), findsOneWidget);
    await h.stop(tester);
  });

  testWidgets('settings: edit the plan, add and remove a task', (tester) async {
    final h = await Harness.create(tester);
    await h.seed(tester);
    await h.start(tester);
    go(tester, '/settings');
    await settle(tester);
    await tap(tester, find.text('Edit plan'));
    await tester.enterText(field('Target weight'), '75');
    await tap(tester, find.text('Save plan'));
    expect(find.text('60 to 75 kg'), findsOneWidget);
    expect(await db(tester, WeightRepository(h.db.db).all), isNotEmpty);

    await tap(tester, find.text('Add task'));
    await tester.enterText(field('Task'), 'Slept 8 hours');
    await tap(tester, find.text('Save task'));
    expect(find.text('Slept 8 hours'), findsOneWidget);
    await tap(tester, find.byTooltip('Remove Slept 8 hours'));
    await tap(tester, find.widgetWithText(FilledButton, 'Remove'));
    expect(find.text('Slept 8 hours'), findsNothing);
    final items = await db(tester, ChecklistRepository(h.db.db).all);
    expect(items.last.archivedOn, planDay(20));
    await h.stop(tester);
  });

  testWidgets('a blocked notification permission leaves the reminder off', (
    tester,
  ) async {
    final h = await Harness.create(tester);
    await h.seed(tester);
    h.notifications.allow = false;
    await h.start(tester);
    go(tester, '/settings');
    await settle(tester);
    await tap(tester, find.byType(Switch));
    expect(find.textContaining('Notifications are blocked'), findsOneWidget);
    expect(tester.widget<Switch>(find.byType(Switch).first).value, isFalse);
    h.notifications.allow = true;
    await tap(tester, find.byType(Switch));
    expect(tester.widget<Switch>(find.byType(Switch).first).value, isTrue);
    await h.stop(tester);
  });

  testWidgets('backup and restore through the screens', (tester) async {
    final h = await Harness.create(tester);
    await h.seed(tester);
    await h.start(tester);
    go(tester, '/settings');
    await settle(tester);
    await tap(tester, find.text('Save backup'));
    expect(h.files.savedName, 'ironlog-backup-2027-01-16.json');
    final backup = h.files.savedText!;
    expect(find.text('Last backup 16 Jan 2027'), findsOneWidget);

    await tap(tester, find.text('Export daily records (CSV)'));
    expect(h.files.savedName, 'ironlog-days-2027-01-16.csv');
    expect(
      const LineSplitter().convert(h.files.savedText!).length,
      greaterThan(15),
    );

    h.files.toOpen = '{"format": "something else"}';
    await tap(tester, find.text('Restore backup'));
    expect(find.text('This file is not an IRONLOG backup.'), findsOneWidget);

    await tap(tester, find.text('Erase all records'));
    await tap(tester, find.text('Erase everything'));
    expect(find.text('Start this plan'), findsOneWidget);
    expect(await db(tester, BackupRepository(h.db.db).recordCount), 0);

    h.files.toOpen = backup;
    await tap(tester, find.text('Restore from a backup instead'));
    await tap(tester, find.widgetWithText(FilledButton, 'Restore'));
    expect(find.text('Start this plan'), findsNothing);
    expect(find.text('Current weight'), findsOneWidget);
    expect(await db(tester, WeightRepository(h.db.db).all), isNotEmpty);

    // With records present, replacing keeps a safety copy first.
    go(tester, '/settings');
    await settle(tester);
    await tap(tester, find.text('Restore backup'));
    await tap(tester, find.text('Replace all'));
    expect(h.files.safetyCopies, 1);
    await h.stop(tester);
  });

  test('reminder settings survive storage, and bad values reset', () {
    final r = Reminder.initial(
      ReminderKind.workout,
    ).copyWith(enabled: true, hour: 6, minute: 5, weekdays: {2, 7});
    final back = Reminder.decode(ReminderKind.workout, r.encode());
    expect((back.enabled, back.hour, back.minute), (true, 6, 5));
    expect(back.weekdays, {2, 7});
    expect(Reminder.decode(ReminderKind.lunch, '1|99:00|1').enabled, isFalse);
    expect(Reminder.decode(ReminderKind.lunch, null).hour, 13);
  });

  test('a reminder is due once, on its day', () {
    final r = Reminder.initial(
      ReminderKind.lunch,
    ).copyWith(enabled: true, weekdays: {1});
    DateTime at(int h, int m, [int day = 28]) => DateTime(2026, 12, day, h, m);
    expect(remindersDue([r], at(12, 59), at(13, 0)), hasLength(1));
    expect(remindersDue([r], at(13, 0), at(13, 1)), isEmpty);
    expect(remindersDue([r], at(12, 59, 29), at(13, 0, 29)), isEmpty);
    expect(
      remindersDue([r.copyWith(enabled: false)], at(12, 59), at(13, 0)),
      isEmpty,
    );
  });
}
