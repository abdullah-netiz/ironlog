import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ironlog/core/database/app_database.dart';
import 'package:ironlog/core/database/migrations.dart';
import 'package:ironlog/core/utilities/csv_export.dart';
import 'package:ironlog/core/utilities/day.dart';
import 'package:ironlog/models/goal.dart';
import 'package:ironlog/models/records.dart';
import 'package:ironlog/repositories/backup_repository.dart';
import 'package:ironlog/repositories/checklist_repository.dart';
import 'package:ironlog/repositories/daily_repository.dart';
import 'package:ironlog/repositories/settings_repository.dart';
import 'package:ironlog/repositories/weight_repository.dart';
import 'package:ironlog/repositories/workout_repository.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

final goal = Goal.defaults();
DateTime d(int offset) => addDays(goal.startDate, offset);

class Store {
  Store(this.database)
    : settings = SettingsRepository(database.db),
      weights = WeightRepository(database.db),
      checklist = ChecklistRepository(database.db),
      workouts = WorkoutRepository(database.db),
      daily = DailyRepository(database.db),
      backup = BackupRepository(database.db);
  final AppDatabase database;
  final SettingsRepository settings;
  final WeightRepository weights;
  final ChecklistRepository checklist;
  final WorkoutRepository workouts;
  final DailyRepository daily;
  final BackupRepository backup;

  Future<void> fill() async {
    await settings.completeOnboarding(goal);
    await weights.save(
      WeightEntry(id: 'w1', day: d(0), kg: 60.2, note: 'Fasted, "dry"'),
    );
    await workouts.save(
      Workout(
        id: 'k1',
        day: d(0),
        category: WorkoutCategory.push,
        minutes: 50,
        exercises: const [
          Exercise(id: 'e1', name: 'Bench press', sets: 3, reps: 8, kg: 40),
          Exercise(id: 'e2', name: 'Dips', sets: 3, reps: 10),
        ],
      ),
    );
    await daily.saveFood(
      FoodEntry(
        id: 'f1',
        day: d(0),
        meal: Meal.breakfast,
        name: 'Oats',
        calories: 600,
        protein: 30,
        carbs: 80,
        fat: 15,
      ),
    );
    await daily.addWater(d(0), 750);
    await daily.saveJournal(
      d(0),
      const Journal(notes: 'Zażółć 💪\nline two', energy: 4),
    );
    await daily.saveJournal(d(1), const Journal(notes: 'Second day'));
    await checklist.setCheck(d(0), 'default-meals', true);
  }
}

void main() {
  late Directory dir;
  late String path;
  final opened = <AppDatabase>[];

  Future<Store> open([String? file, int? version]) async {
    final db = await AppDatabase.open(
      databaseFactoryFfi,
      file ?? path,
      version: version,
    );
    opened.add(db);
    return Store(db);
  }

  setUpAll(sqfliteFfiInit);
  setUp(() {
    dir = Directory.systemTemp.createTempSync('ironlog_test');
    path = '${dir.path}/ironlog.db';
  });
  tearDown(() async {
    for (final db in opened) {
      if (db.db.isOpen) await db.close();
    }
    opened.clear();
    dir.deleteSync(recursive: true);
  });

  test('everything survives closing and reopening the database', () async {
    var s = await open();
    await s.fill();
    await s.database.close();

    s = await open();
    final stored = (await s.settings.loadGoal())!;
    expect(stored.targetKg, 70);
    expect(stored.startDate, makeDay(2026, 12, 27));
    final logs = await s.daily.loadAll(stored, await s.checklist.all());
    final day = logs[d(0)]!;
    expect(day.weight!.kg, 60.2);
    expect(day.workouts.single.exercises.map((e) => e.name), [
      'Bench press',
      'Dips',
    ]);
    expect(day.protein, 30);
    expect(day.waterMl, 750);
    expect(day.journal.notes, 'Zażółć 💪\nline two');
    expect(day.checks, {'default-meals': true});
    expect(logs[d(1)]!.journal.notes, 'Second day');
  });

  test('each day keeps its own journal', () async {
    final s = await open();
    await s.fill();
    await s.daily.saveJournal(d(1), const Journal(notes: 'Changed'));
    final logs = await s.daily.loadAll(goal, const []);
    expect(logs[d(0)]!.journal.notes, startsWith('Zażółć'));
    expect(logs[d(1)]!.journal.notes, 'Changed');
  });

  group('migrations', () {
    test('version 1 data survives the upgrade', () async {
      var s = await open(null, 1);
      await s.fill();
      await s.database.close();
      s = await open();
      expect(await s.database.db.getVersion(), schemaVersion);
      expect((await s.weights.all()).single.kg, 60.2);
      final indexes = await s.database.db.rawQuery(
        "SELECT name FROM sqlite_master WHERE type = 'index' AND name LIKE 'idx_%'",
      );
      expect(indexes, hasLength(4));
    });

    test('a newer database is refused and left untouched', () async {
      final s = await open();
      await s.fill();
      await s.database.db.setVersion(schemaVersion + 1);
      await s.database.close();
      await expectLater(open(), throwsStateError);
      final raw = await databaseFactoryFfi.openDatabase(path);
      expect(await raw.query('weight_entries'), hasLength(1));
      await raw.close();
    });
  });

  group('weights', () {
    test('a second reading on a day never overwrites silently', () async {
      final s = await open();
      await s.weights.save(WeightEntry(id: 'a', day: d(0), kg: 60));
      final b = WeightEntry(id: 'b', day: d(0), kg: 61);
      await expectLater(s.weights.save(b), throwsA(isA<WeightConflict>()));
      expect((await s.weights.all()).single.kg, 60);
      await s.weights.save(b, replaceExisting: true);
      expect((await s.weights.all()).single.kg, 61);
    });

    test('edit and delete', () async {
      final s = await open();
      await s.weights.save(WeightEntry(id: 'a', day: d(0), kg: 60));
      await s.weights.save(WeightEntry(id: 'a', day: d(1), kg: 60.5));
      final all = await s.weights.all();
      expect((all.single.day, all.single.kg), (d(1), 60.5));
      await s.weights.delete('a');
      expect(await s.weights.all(), isEmpty);
    });
  });

  group('workouts', () {
    test(
      'previous performance ignores case and the workout being edited',
      () async {
        final s = await open();
        await s.fill();
        await s.workouts.save(
          Workout(
            id: 'k2',
            day: d(3),
            category: WorkoutCategory.push,
            exercises: const [
              Exercise(
                id: 'e3',
                name: 'bench press',
                sets: 3,
                reps: 8,
                kg: 42.5,
              ),
            ],
          ),
        );
        final p = await s.workouts.previous(
          'BENCH PRESS',
          before: d(3),
          excludeWorkout: 'k2',
        );
        expect((p!.day, p.exercise.kg), (d(0), 40));
        expect(
          (await s.workouts.previous('Bench press', before: d(9)))!.exercise.kg,
          42.5,
        );
        expect(await s.workouts.previous('Squat', before: d(9)), isNull);
      },
    );

    test('deleting a workout deletes its exercises', () async {
      final s = await open();
      await s.fill();
      await s.workouts.delete('k1');
      expect(await s.database.db.query('exercises'), isEmpty);
    });
  });

  test('editing a checklist item keeps its ticks', () async {
    final s = await open();
    await s.fill();
    final item = (await s.checklist.all()).firstWhere(
      (i) => i.id == 'default-meals',
    );
    await s.checklist.save(item.copyWith(title: 'Ate all meals'));
    expect(await s.database.db.query('checklist_checks'), hasLength(1));
  });

  test('water never goes below zero', () async {
    final s = await open();
    await s.daily.addWater(d(0), 250);
    await s.daily.addWater(d(0), -500);
    expect((await s.daily.loadAll(goal, const []))[d(0)]!.waterMl, 0);
  });

  group('backup', () {
    Future<Map<String, Object?>> tablesOf(Store s) async =>
        (jsonDecode(await s.backup.exportJson())
                as Map<String, Object?>)['tables']!
            as Map<String, Object?>;

    test('a full round trip restores identical data', () async {
      final a = await open();
      await a.fill();
      final json = await a.backup.exportJson();
      final b = await open('${dir.path}/other.db');
      await b.backup.restore(BackupData.parse(json), RestoreMode.replace);
      expect(await tablesOf(b), await tablesOf(a));
    });

    test('merge keeps what is on the device and adds the rest', () async {
      final a = await open();
      await a.fill();
      final backup = BackupData.parse(await a.backup.exportJson());

      final b = await open('${dir.path}/other.db');
      await b.settings.completeOnboarding(goal.copyWith(targetKg: 72));
      await b.weights.save(WeightEntry(id: 'mine', day: d(0), kg: 63));
      final result = await b.backup.restore(backup, RestoreMode.merge);
      expect(result.added, greaterThan(0));
      expect(result.kept, greaterThan(0));
      expect((await b.weights.all()).single.kg, 63);
      expect((await b.settings.loadGoal())!.targetKg, 72);
      expect(
        (await b.daily.loadAll(goal, const []))[d(1)]!.journal.notes,
        'Second day',
      );
      final again = await b.backup.restore(backup, RestoreMode.merge);
      expect(again.added, 0);
    });

    test('a failed restore changes nothing', () async {
      final a = await open();
      await a.fill();
      final before = await tablesOf(a);
      final good = BackupData.parse(await a.backup.exportJson());
      final bad = BackupData(null, {
        ...good.tables,
        'journal_entries': [
          ...good.tables['journal_entries']!,
          good.tables['journal_entries']!.first,
        ],
      });
      await expectLater(
        a.backup.restore(bad, RestoreMode.replace),
        throwsA(anything),
      );
      expect(await tablesOf(a), before);
    });

    test('damaged and foreign files are rejected', () async {
      final a = await open();
      await a.fill();
      final json = await a.backup.exportJson();
      void rejects(void Function(Map<String, dynamic>) damage) {
        final m = jsonDecode(json) as Map<String, dynamic>;
        damage(m);
        expect(
          () => BackupData.parse(jsonEncode(m)),
          throwsA(isA<BackupException>()),
        );
      }

      expect(
        () => BackupData.parse('not json'),
        throwsA(isA<BackupException>()),
      );
      expect(() => BackupData.parse('[]'), throwsA(isA<BackupException>()));
      expect(
        () => BackupData.parse(json.substring(0, json.length ~/ 2)),
        throwsA(isA<BackupException>()),
      );
      rejects((m) => m['format'] = 'other');
      rejects((m) => m['schemaVersion'] = schemaVersion + 1);
      rejects((m) => m['tables'].remove('workouts'));
      rejects((m) => m['tables']['weight_entries'][0]['kg'] = 'heavy');
      rejects((m) => m['tables']['weight_entries'][0]['kg'] = -4);
      rejects((m) => m['tables']['weight_entries'][0]['date'] = '2026-02-31');
      rejects((m) => m['tables']['weight_entries'][0].remove('date'));
      rejects(
        (m) =>
            m['tables']['weight_entries'].add(m['tables']['weight_entries'][0]),
      );
      rejects((m) => m['tables']['workouts'] = []);
      rejects((m) => m['tables']['user_settings'] = []);
      rejects((m) => m['tables']['journal_entries'][0]['energy'] = 9);
    });

    test('erase removes the plan as well', () async {
      final a = await open();
      await a.fill();
      expect(await a.backup.recordCount(), greaterThan(0));
      await a.backup.eraseEverything();
      expect(await a.backup.recordCount(), 0);
      expect(await a.settings.loadGoal(), isNull);
    });
  });

  test('CSV quotes text and defuses formulas', () async {
    final s = await open();
    await s.fill();
    final csv = weightsCsv(goal, [
      ...await s.weights.all(),
      WeightEntry(id: 'x', day: d(1), kg: 60.4, note: '=1+1'),
    ]);
    final lines = csv.trim().split('\r\n');
    expect(lines.first, 'date,weight_kg,average_7_day_kg,expected_kg,note');
    expect(lines[1], '2026-12-27,60.2,,60.00,"Fasted, ""dry"""');
    expect(lines[2], endsWith(",'=1+1"));

    final logs = await s.daily.loadAll(goal, await s.checklist.all());
    final daily = dailyCsv(goal, logs.values, d(1));
    expect(daily, contains('2026-12-27,1,Partially completed'));
    expect(daily, contains('"Zażółć 💪\nline two"'));
  });
}
