import 'package:sqflite_common/sqlite_api.dart';

import '../core/database/app_database.dart';
import '../core/utilities/day.dart';
import '../models/records.dart';

/// Thrown when a save would replace another day's reading. The UI turns this
/// into a question instead of overwriting.
class WeightConflict implements Exception {
  const WeightConflict(this.existing);
  final WeightEntry existing;
}

class WeightRepository {
  WeightRepository(this._db);
  final Database _db;

  /// Oldest first.
  Future<List<WeightEntry>> all() async => (await _db.query(
    'weight_entries',
    orderBy: 'date',
  )).map(WeightEntry.fromRow).toList();

  Future<void> save(WeightEntry entry, {bool replaceExisting = false}) =>
      _db.transaction((txn) async {
        final clash = await txn.query(
          'weight_entries',
          where: 'date = ? AND id != ?',
          whereArgs: [dayKey(entry.day), entry.id],
        );
        if (clash.isNotEmpty) {
          if (!replaceExisting) {
            throw WeightConflict(WeightEntry.fromRow(clash.first));
          }
          await txn.delete(
            'weight_entries',
            where: 'id = ?',
            whereArgs: [clash.first['id']],
          );
        }
        await txn.insert(
          'weight_entries',
          entry.toRow(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
        await touchDay(txn, entry.day);
      });

  Future<void> delete(String id) =>
      _db.delete('weight_entries', where: 'id = ?', whereArgs: [id]);
}
