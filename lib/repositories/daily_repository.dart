import 'package:sqflite_common/sqlite_api.dart';

import '../core/database/app_database.dart';
import '../core/utilities/day.dart';
import '../models/day_log.dart';
import '../models/goal.dart';
import '../models/records.dart';

/// Food, water and journal records, plus assembly of complete day logs.
class DailyRepository {
  DailyRepository(this._db);
  final Database _db;

  Future<void> saveFood(FoodEntry entry) => _db.transaction((txn) async {
    await txn.insert(
      'nutrition_entries',
      entry.toRow(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    await touchDay(txn, entry.day);
  });

  Future<void> deleteFood(String id) =>
      _db.delete('nutrition_entries', where: 'id = ?', whereArgs: [id]);

  /// Adds [deltaMl] in SQL so that quick repeated taps cannot lose an update.
  Future<void> addWater(DateTime day, int deltaMl) =>
      _db.transaction((txn) async {
        await touchDay(txn, day);
        await txn.rawUpdate(
          'UPDATE daily_records SET water_ml = MAX(0, water_ml + ?) '
          'WHERE date = ?',
          [deltaMl, dayKey(day)],
        );
      });

  Future<void> saveJournal(DateTime day, Journal journal) =>
      _db.transaction((txn) async {
        await txn.insert(
          'journal_entries',
          journal.toRow(day),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
        await touchDay(txn, day);
      });

  /// Every day that has a record, keyed by day.
  Future<Map<DateTime, DayLog>> loadAll(
    Goal goal,
    List<ChecklistItem> items,
  ) async {
    // One transaction gives a consistent view across the tables.
    final t = await _db.transaction(
      (txn) async => (
        days: await txn.query('daily_records'),
        weights: await txn.query('weight_entries'),
        checks: await txn.query('checklist_checks'),
        workouts: await txn.query('workouts', orderBy: 'date, rowid'),
        exercises: await txn.query('exercises', orderBy: 'sort_order'),
        food: await txn.query('nutrition_entries', orderBy: 'date, rowid'),
        journals: await txn.query('journal_entries'),
      ),
    );

    final exercises = <String, List<Exercise>>{};
    for (final r in t.exercises) {
      (exercises[r['workout_id']! as String] ??= []).add(Exercise.fromRow(r));
    }
    final water = {
      for (final r in t.days) r['date']! as String: r['water_ml']! as int,
    };
    final weights = {
      for (final r in t.weights) r['date']! as String: WeightEntry.fromRow(r),
    };
    final journals = {
      for (final r in t.journals) r['date']! as String: Journal.fromRow(r),
    };
    final checks = <String, Map<String, bool>>{};
    for (final r in t.checks) {
      (checks[r['date']! as String] ??= {})[r['item_id']! as String] =
          r['done'] == 1;
    }
    final workouts = <String, List<Workout>>{};
    for (final r in t.workouts) {
      (workouts[r['date']! as String] ??= []).add(
        Workout.fromRow(r, exercises[r['id']] ?? const []),
      );
    }
    final food = <String, List<FoodEntry>>{};
    for (final r in t.food) {
      (food[r['date']! as String] ??= []).add(FoodEntry.fromRow(r));
    }

    final keys = {
      ...water.keys,
      ...weights.keys,
      ...journals.keys,
      ...checks.keys,
      ...workouts.keys,
      ...food.keys,
    };
    return {
      for (final k in keys)
        parseDay(k): DayLog(
          day: parseDay(k),
          goal: goal,
          items: items,
          checks: checks[k] ?? const {},
          weight: weights[k],
          workouts: workouts[k] ?? const [],
          food: food[k] ?? const [],
          waterMl: water[k] ?? 0,
          journal: journals[k] ?? const Journal(),
        ),
    };
  }
}
