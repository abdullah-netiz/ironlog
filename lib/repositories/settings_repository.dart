import 'package:sqflite_common/sqlite_api.dart';

import '../models/goal.dart';
import '../models/records.dart';

class SettingsRepository {
  SettingsRepository(this._db);
  final Database _db;

  Future<Goal?> loadGoal() async {
    final rows = await _db.query('user_settings');
    return Goal.fromSettings({
      for (final r in rows) r['key']! as String: r['value']! as String,
    });
  }

  Future<void> saveGoal(Goal goal) => _db.transaction((txn) async {
    for (final e in goal.toSettings().entries) {
      await txn.insert('user_settings', {
        'key': e.key,
        'value': e.value,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    }
  });

  /// Stores the plan and the starting checklist together, so an interrupted
  /// setup never leaves one without the other.
  Future<void> completeOnboarding(Goal goal) => _db.transaction((txn) async {
    for (final e in goal.toSettings().entries) {
      await txn.insert('user_settings', {
        'key': e.key,
        'value': e.value,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    }
    for (final item in defaultChecklist) {
      await txn.insert(
        'checklist_items',
        item.toRow(),
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );
    }
  });
}

/// Fixed ids let two devices merge backups without duplicating these.
const defaultChecklist = [
  ChecklistItem(
    id: 'default-workout',
    title: 'Completed workout',
    kind: ChecklistKind.workout,
    sortOrder: 0,
  ),
  ChecklistItem(
    id: 'default-calories',
    title: 'Hit calorie target',
    kind: ChecklistKind.calories,
    sortOrder: 1,
  ),
  ChecklistItem(
    id: 'default-protein',
    title: 'Hit protein target',
    kind: ChecklistKind.protein,
    sortOrder: 2,
  ),
  ChecklistItem(
    id: 'default-meals',
    title: 'Completed planned meals',
    kind: ChecklistKind.meals,
    sortOrder: 3,
  ),
  ChecklistItem(
    id: 'default-water',
    title: 'Drank enough water',
    kind: ChecklistKind.water,
    sortOrder: 4,
  ),
  ChecklistItem(
    id: 'default-weight',
    title: 'Recorded weight',
    kind: ChecklistKind.weight,
    weekdays: {1, 3, 5},
    sortOrder: 5,
  ),
  ChecklistItem(
    id: 'default-notes',
    title: 'Wrote daily notes',
    kind: ChecklistKind.notes,
    optional: true,
    sortOrder: 6,
  ),
];
