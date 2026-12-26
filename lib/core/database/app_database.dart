import 'package:sqflite_common/sqlite_api.dart';

import '../utilities/day.dart';
import 'migrations.dart';

/// Owns the SQLite connection and runs migrations.
class AppDatabase {
  AppDatabase._(this.db);

  final Database db;

  static const fileName = 'ironlog.db';

  static Future<AppDatabase> open(
    DatabaseFactory factory,
    String path, {
    int? version,
  }) async {
    final db = await factory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: version ?? schemaVersion,
        onConfigure: (db) async {
          await db.execute('PRAGMA foreign_keys = ON');
          // Without this, a row removed by INSERT OR REPLACE skips its delete
          // trigger, and sync would never hear that it is gone.
          await db.execute('PRAGMA recursive_triggers = ON');
        },
        onCreate: (db, v) => _migrate(db, 0, v),
        onUpgrade: _migrate,
        // Opening a newer database with an older app must fail loudly; sqflite's
        // alternative is to delete the user's data.
        onDowngrade: (_, from, to) => throw StateError(
          'This data was saved by a newer version of IRONLOG '
          '(format $from, this app reads $to). Update the app to open it.',
        ),
      ),
    );
    return AppDatabase._(db);
  }

  static Future<void> _migrate(Database db, int from, int to) async {
    for (var v = from + 1; v <= to; v++) {
      for (final statement in migrations[v]!) {
        await db.execute(statement);
      }
    }
  }

  Future<void> close() => db.close();
}

/// Makes sure [day] has its own row, and stamps it as changed.
Future<void> touchDay(DatabaseExecutor db, DateTime day) async {
  final now = DateTime.now().toUtc().toIso8601String();
  // Not "ON CONFLICT DO UPDATE": Android 10 and older ship an SQLite without it.
  await db.rawInsert(
    'INSERT OR IGNORE INTO daily_records (date, created_at, updated_at) '
    'VALUES (?, ?, ?)',
    [dayKey(day), now, now],
  );
  await db.update(
    'daily_records',
    {'updated_at': now},
    where: 'date = ?',
    whereArgs: [dayKey(day)],
  );
}
