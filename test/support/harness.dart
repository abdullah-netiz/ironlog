import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ironlog/app.dart';
import 'package:ironlog/core/database/app_database.dart';
import 'package:ironlog/core/utilities/day.dart';
import 'package:ironlog/core/utilities/files.dart';
import 'package:ironlog/features/settings/data_section.dart';
import 'package:ironlog/models/goal.dart';
import 'package:ironlog/models/records.dart';
import 'package:ironlog/providers/app_data.dart';
import 'package:ironlog/providers/notifications.dart';
import 'package:ironlog/providers/sync.dart';
import 'package:ironlog/sync/cloud.dart';
import 'package:ironlog/repositories/checklist_repository.dart';
import 'package:ironlog/repositories/daily_repository.dart';
import 'package:ironlog/repositories/settings_repository.dart';
import 'package:ironlog/repositories/weight_repository.dart';
import 'package:ironlog/repositories/workout_repository.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

final goal = Goal.defaults();
DateTime planDay(int offset) => addDays(goal.startDate, offset);

const phone = Size(400, 860);
const desktop = Size(1360, 860);

/// Stands in for the system file dialogs.
class FakeFiles extends FileService {
  String? savedName;
  String? savedText;
  String? toOpen;
  int safetyCopies = 0;

  @override
  Future<bool> save(String name, String text) async {
    savedName = name;
    savedText = text;
    return true;
  }

  @override
  Future<String?> open() async => toOpen;

  @override
  Future<File> saveSafetyCopy(String json) async {
    safetyCopies++;
    return File('unused');
  }
}

/// Records available reminders without touching the system.
class FakeNotifications extends NotificationService {
  bool allow = true;
  @override
  bool get available => true;
  @override
  String get explanation => 'Test notifications';
  @override
  Future<bool> requestPermission() async => allow;
  @override
  Future<bool> showTest() async => true;
}

class Harness {
  Harness(this.db);
  final AppDatabase db;
  final files = FakeFiles();
  final notifications = FakeNotifications();

  /// Set to let the app sync with a local stand-in for Firebase.
  Cloud? cloud;

  /// Databases "in memory" are shared; a second device needs its own [path].
  static Future<Harness> create(
    WidgetTester tester, {
    String path = inMemoryDatabasePath,
  }) async {
    await loadFonts(tester);
    sqfliteFfiInit();
    // Without the background isolate, queries finish under the test's clock.
    final db = await tester.runAsync(
      () => AppDatabase.open(databaseFactoryFfiNoIsolate, path),
    );
    addTearDown(() => tester.runAsync(db!.close));
    return Harness(db!);
  }

  Future<void> start(
    WidgetTester tester, {
    Size size = desktop,
    DateTime? now,
    Map<String, Object> prefs = const {},
    double textScale = 1,
  }) async {
    tester.view.physicalSize = size * 2;
    tester.view.devicePixelRatio = 2;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    SharedPreferences.setMockInitialValues(prefs);
    final store = (await tester.runAsync(SharedPreferences.getInstance))!;
    final clock = now ?? planDay(20).toLocalNoon();
    await tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        overrides: [
          databaseProvider.overrideWithValue(db),
          prefsProvider.overrideWithValue(store),
          clockProvider.overrideWithValue(() => clock),
          filesProvider.overrideWithValue(files),
          notificationsProvider.overrideWithValue(notifications),
          if (cloud != null) cloudProvider.overrideWithValue(cloud!),
        ],
        child: const IronlogApp(),
      ),
    );
    await settle(tester);
  }

  Future<void> stop(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    cloud?.close();
    await settle(tester);
  }

  Future<void> onboard(WidgetTester tester) =>
      tester.runAsync(() => SettingsRepository(db.db).completeOnboarding(goal));

  /// Three weeks of varied records. Test data only; the app ships with none.
  Future<void> seed(WidgetTester tester, {int days = 21}) =>
      tester.runAsync(() async {
        await SettingsRepository(db.db).completeOnboarding(goal);
        final weights = WeightRepository(db.db);
        final workouts = WorkoutRepository(db.db);
        final daily = DailyRepository(db.db);
        final checks = ChecklistRepository(db.db);
        const wobble = [0.0, .35, -.2, .15, .4, -.1, .2, -.3, .1];
        for (var i = 0; i < days; i++) {
          final day = planDay(i);
          if (i % 9 == 6) continue; // A missed day.
          if (i % 2 == 0 || i == days - 1) {
            await weights.save(
              WeightEntry(
                id: 'w$i',
                day: day,
                kg: double.parse(
                  (60 + i * .085 + wobble[i % 9]).toStringAsFixed(1),
                ),
              ),
            );
          }
          if ({1, 2, 4, 5}.contains(day.weekday)) {
            final c = WorkoutCategory.values[i % 3];
            await workouts.save(
              Workout(
                id: 'k$i',
                day: day,
                category: c,
                minutes: 45 + i % 4 * 5,
                exercises: [
                  Exercise(
                    id: 'a$i',
                    name: 'Bench press',
                    sets: 3,
                    reps: 8,
                    kg: 40 + (i ~/ 4) * 2.5,
                  ),
                  Exercise(
                    id: 'b$i',
                    name: 'Overhead press',
                    sets: 3,
                    reps: 10,
                    kg: 25,
                  ),
                ],
              ),
            );
          } else {
            await workouts.save(
              Workout(id: 'k$i', day: day, category: WorkoutCategory.rest),
            );
          }
          for (final (j, m) in Meal.values.indexed) {
            if (i % 5 == 3 && j == 3) continue;
            await daily.saveFood(
              FoodEntry(
                id: 'f$i$j',
                day: day,
                meal: m,
                name: [
                  'Oats with milk and banana',
                  'Chicken and rice',
                  'Lentil curry with bread',
                  'Peanut butter toast',
                ][j],
                calories: [720.0, 890.0, 840.0, 410.0][j],
                protein: [32.0, 48.0, 34.0, 15.0][j],
                carbs: 90,
                fat: 22,
              ),
            );
          }
          await daily.addWater(day, i % 4 == 1 ? 2250 : 3000);
          if (i % 3 == 0) {
            await daily.saveJournal(
              day,
              const Journal(notes: 'Felt strong today.', energy: 4),
            );
          }
          if (i % 7 == 3) await checks.setCheck(day, 'default-meals', true);
        }
      });
}

extension on DateTime {
  DateTime toLocalNoon() => DateTime(year, month, day, 12);
}

/// Lets database work and animations finish.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
    await tester.pump(const Duration(milliseconds: 150));
  }
}

bool _fontsLoaded = false;

/// Tests draw boxes instead of letters unless real fonts are loaded.
Future<void> loadFonts(WidgetTester tester) async {
  if (_fontsLoaded) return;
  await tester.runAsync(() async {
    await (FontLoader(
      'Archivo',
    )..addFont(rootBundle.load('assets/fonts/Archivo.ttf'))).load();
    await (FontLoader(
      'MaterialIcons',
    )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
  });
  _fontsLoaded = true;
}
