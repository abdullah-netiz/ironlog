import 'package:sqflite_common/sqlite_api.dart';

import '../core/database/app_database.dart';
import '../core/utilities/day.dart';
import '../models/records.dart';

class ChecklistRepository {
  ChecklistRepository(this._db);
  final Database _db;

  /// Includes archived items: past days still need them.
  Future<List<ChecklistItem>> all() async => (await _db.query(
    'checklist_items',
    orderBy: 'sort_order, title',
  )).map(ChecklistItem.fromRow).toList();

  /// Updates in place when the item exists. REPLACE would delete the row first
  /// and take its ticks with it.
  Future<void> save(ChecklistItem item) => _db.transaction((txn) async {
    final row = item.toRow();
    final updated = await txn.update(
      'checklist_items',
      {
        for (final c in const [
          'title', 'optional', 'weekdays', 'archived_on', 'sort_order', //
        ])
          c: row[c],
      },
      where: 'id = ?',
      whereArgs: [item.id],
    );
    if (updated == 0) await txn.insert('checklist_items', row);
  });

  Future<void> reorder(List<String> ids) => _db.transaction((txn) async {
    for (final (i, id) in ids.indexed) {
      await txn.update(
        'checklist_items',
        {'sort_order': i},
        where: 'id = ?',
        whereArgs: [id],
      );
    }
  });

  /// [done] null removes the manual tick, returning the item to automatic.
  Future<void> setCheck(DateTime day, String itemId, bool? done) =>
      _db.transaction((txn) async {
        final key = dayKey(day);
        if (done == null) {
          await txn.delete(
            'checklist_checks',
            where: 'date = ? AND item_id = ?',
            whereArgs: [key, itemId],
          );
        } else {
          await txn.insert('checklist_checks', {
            'date': key,
            'item_id': itemId,
            'done': done ? 1 : 0,
          }, conflictAlgorithm: ConflictAlgorithm.replace);
        }
        await touchDay(txn, day);
      });
}
