import 'package:sqflite_common/sqlite_api.dart';

import '../core/database/app_database.dart';
import '../core/utilities/day.dart';
import '../models/records.dart';

class WorkoutRepository {
  WorkoutRepository(this._db);
  final Database _db;

  /// Saves the workout and exactly the exercises it lists.
  Future<void> save(Workout workout) => _db.transaction((txn) async {
    await txn.delete(
      'exercises',
      where: 'workout_id = ?',
      whereArgs: [workout.id],
    );
    await txn.insert(
      'workouts',
      workout.toRow(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    for (final (i, e) in workout.exercises.indexed) {
      await txn.insert('exercises', e.toRow(workout.id, i));
    }
    await touchDay(txn, workout.day);
  });

  Future<void> delete(String id) =>
      _db.delete('workouts', where: 'id = ?', whereArgs: [id]);

  /// Latest earlier record of [name], ignoring case. [excludeWorkout] keeps the
  /// workout being edited from being offered as its own history.
  Future<PreviousPerformance?> previous(
    String name, {
    required DateTime before,
    String? excludeWorkout,
  }) async {
    final rows = await _db.rawQuery(
      'SELECT e.*, w.date AS workout_date FROM exercises e '
      'JOIN workouts w ON w.id = e.workout_id '
      'WHERE e.name = ? COLLATE NOCASE AND w.date <= ? AND w.id != ? '
      'ORDER BY w.date DESC, COALESCE(e.kg, 0) DESC LIMIT 1',
      [name.trim(), dayKey(before), excludeWorkout ?? ''],
    );
    if (rows.isEmpty) return null;
    return PreviousPerformance(
      parseDay(rows.first['workout_date']! as String),
      Exercise.fromRow(rows.first),
    );
  }
}
