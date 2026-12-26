import 'dart:convert';

import 'package:sqflite_common/sqlite_api.dart';

import '../core/constants/defaults.dart';
import '../core/database/migrations.dart';
import '../core/utilities/day.dart';
import '../core/utilities/explained.dart';
import '../models/records.dart';

/// A backup problem, worded for the person reading it.
class BackupException implements Explained {
  const BackupException(this.message);
  @override
  final String message;
  @override
  String toString() => message;
}

typedef _Check = bool Function(Object? value);

class _Column {
  const _Column(this.check, {this.fallback = _required});
  final _Check check;

  /// Used when an older backup lacks the column.
  final Object? fallback;
  static const _required = Object();
  bool get isRequired => identical(fallback, _required);
}

bool _text(Object? v) => v is String;
bool _id(Object? v) => v is String && v.isNotEmpty && v.length <= 64;
bool _date(Object? v) => v is String && tryParseDay(v) != null;
bool _dateOrNull(Object? v) => v == null || _date(v);
bool _flag(Object? v) => v == 0 || v == 1;
bool _int(Object? v) => v is int;
bool _countOrNull(Object? v) => v == null || (v is int && v >= 0);
bool _amount(Object? v) => v is num && v.isFinite && v >= 0;
bool _amountOrNull(Object? v) => v == null || _amount(v);
bool _rating(Object? v) => v == null || (v is int && v >= 1 && v <= 5);
bool _bodyWeight(Object? v) =>
    v is num && v >= Limits.minKg && v <= Limits.maxKg;
bool _weekdays(Object? v) => v is String && RegExp(r'^[1-7]{1,7}$').hasMatch(v);
bool _meal(Object? v) => Meal.values.any((m) => m.name == v);
bool _category(Object? v) => WorkoutCategory.values.any((c) => c.name == v);
bool _kind(Object? v) => ChecklistKind.values.any((k) => k.name == v);

/// Tables in parent-before-child order, with a check for every column.
const Map<String, Map<String, _Column>> _tables = {
  'user_settings': {'key': _Column(_id), 'value': _Column(_text)},
  'daily_records': {
    'date': _Column(_date),
    'water_ml': _Column(_countOrNull, fallback: 0),
    'created_at': _Column(_text),
    'updated_at': _Column(_text),
  },
  'weight_entries': {
    'id': _Column(_id),
    'date': _Column(_date),
    'kg': _Column(_bodyWeight),
    'note': _Column(_text, fallback: ''),
  },
  'checklist_items': {
    'id': _Column(_id),
    'title': _Column(_text),
    'kind': _Column(_kind),
    'optional': _Column(_flag, fallback: 0),
    'weekdays': _Column(_weekdays, fallback: '1234567'),
    'active_from': _Column(_dateOrNull, fallback: null),
    'archived_on': _Column(_dateOrNull, fallback: null),
    'sort_order': _Column(_int, fallback: 0),
  },
  'checklist_checks': {
    'date': _Column(_date),
    'item_id': _Column(_id),
    'done': _Column(_flag),
  },
  'workouts': {
    'id': _Column(_id),
    'date': _Column(_date),
    'category': _Column(_category),
    'custom_name': _Column(_text, fallback: ''),
    'minutes': _Column(_countOrNull, fallback: null),
    'note': _Column(_text, fallback: ''),
  },
  'exercises': {
    'id': _Column(_id),
    'workout_id': _Column(_id),
    'name': _Column(_text),
    'sets': _Column(_countOrNull, fallback: null),
    'reps': _Column(_countOrNull, fallback: null),
    'kg': _Column(_amountOrNull, fallback: null),
    'note': _Column(_text, fallback: ''),
    'sort_order': _Column(_int, fallback: 0),
  },
  'nutrition_entries': {
    'id': _Column(_id),
    'date': _Column(_date),
    'meal': _Column(_meal),
    'name': _Column(_text),
    'calories': _Column(_amount, fallback: 0),
    'protein': _Column(_amount, fallback: 0),
    'carbs': _Column(_amount, fallback: 0),
    'fat': _Column(_amount, fallback: 0),
  },
  'journal_entries': {
    'date': _Column(_date),
    'meals': _Column(_text, fallback: ''),
    'workout': _Column(_text, fallback: ''),
    'strength': _Column(_text, fallback: ''),
    'problems': _Column(_text, fallback: ''),
    'observations': _Column(_text, fallback: ''),
    'notes': _Column(_text, fallback: ''),
    'energy': _Column(_rating, fallback: null),
    'appetite': _Column(_rating, fallback: null),
  },
};

/// The columns of [table] that make up a record.
List<String> recordColumns(String table) => _tables[table]!.keys.toList();

/// [row] with every column checked, for records that arrive from outside.
Map<String, Object?> checkedRow(String table, Object? row) =>
    BackupData._readRow(table, _tables[table]!, 0, row);

/// A backup file that has passed validation.
class BackupData {
  const BackupData(this.exportedAt, this.tables);
  final DateTime? exportedAt;
  final Map<String, List<Map<String, Object?>>> tables;

  int count(String table) => tables[table]!.length;

  static const _format = 'ironlog-backup';

  static BackupData parse(String source) {
    final Object? root;
    try {
      root = jsonDecode(source);
    } on FormatException {
      throw const BackupException(
        'This file is not a readable JSON file. It may be damaged or incomplete.',
      );
    }
    if (root is! Map<String, Object?> || root['format'] != _format) {
      throw const BackupException('This file is not an IRONLOG backup.');
    }
    final version = root['schemaVersion'];
    if (version is! int || version < 1) {
      throw const BackupException(
        'This backup does not say which version made it.',
      );
    }
    if (version > schemaVersion) {
      throw const BackupException(
        'This backup was made by a newer version of IRONLOG. Update the app, then import it.',
      );
    }
    final raw = root['tables'];
    if (raw is! Map<String, Object?>) {
      throw const BackupException('This backup contains no records.');
    }

    final tables = <String, List<Map<String, Object?>>>{};
    for (final MapEntry(key: table, value: columns) in _tables.entries) {
      final rows = raw[table];
      if (rows is! List) {
        throw BackupException(
          'This backup is incomplete: "$table" is missing.',
        );
      }
      tables[table] = [
        for (final (i, row) in rows.indexed) _readRow(table, columns, i, row),
      ];
    }
    _checkLinks(tables);
    final exported = root['exportedAt'];
    return BackupData(
      exported is String ? DateTime.tryParse(exported) : null,
      tables,
    );
  }

  static Map<String, Object?> _readRow(
    String table,
    Map<String, _Column> columns,
    int index,
    Object? row,
  ) {
    final where = '"$table", record ${index + 1}';
    if (row is! Map<String, Object?>) {
      throw BackupException('This backup is damaged at $where.');
    }
    return {
      for (final MapEntry(key: name, value: column) in columns.entries)
        name: () {
          if (!row.containsKey(name)) {
            if (column.isRequired) {
              throw BackupException(
                'This backup is damaged at $where: "$name" is missing.',
              );
            }
            return column.fallback;
          }
          final value = row[name];
          if (!column.check(value)) {
            throw BackupException(
              'This backup is damaged at $where: "$name" is not valid.',
            );
          }
          return value;
        }(),
    };
  }

  static void _checkLinks(Map<String, List<Map<String, Object?>>> t) {
    void unique(String table, List<String> key) {
      final seen = <String>{};
      for (final r in t[table]!) {
        if (!seen.add(key.map((k) => r[k]).join('|'))) {
          throw BackupException(
            'This backup is damaged: "$table" has a duplicate record.',
          );
        }
      }
    }

    void linked(String table, String column, String parent) {
      final ids = {for (final r in t[parent]!) r['id']};
      if (t[table]!.any((r) => !ids.contains(r[column]))) {
        throw BackupException(
          'This backup is damaged: "$table" refers to records that are missing.',
        );
      }
    }

    unique('user_settings', ['key']);
    unique('daily_records', ['date']);
    unique('weight_entries', ['id']);
    unique('weight_entries', ['date']);
    unique('checklist_items', ['id']);
    unique('checklist_checks', ['date', 'item_id']);
    unique('workouts', ['id']);
    unique('exercises', ['id']);
    unique('nutrition_entries', ['id']);
    unique('journal_entries', ['date']);
    linked('checklist_checks', 'item_id', 'checklist_items');
    linked('exercises', 'workout_id', 'workouts');

    final keys = {for (final r in t['user_settings']!) r['key']};
    if (!keys.contains('start_kg') || !keys.contains('target_kg')) {
      throw const BackupException('This backup has no plan in it.');
    }
  }
}

enum RestoreMode {
  /// Adds records this device does not have; existing ones stay as they are.
  merge,

  /// Deletes everything on this device first.
  replace,
}

class RestoreResult {
  const RestoreResult({required this.added, required this.kept});
  final int added;

  /// Records in the file that were skipped because this device has its own.
  final int kept;
}

class BackupRepository {
  BackupRepository(this._db);
  final Database _db;

  Future<String> exportJson() async {
    final tables = await _db.transaction(
      (txn) async => {
        for (final t in _tables.keys)
          t: await txn.query(t, columns: _tables[t]!.keys.toList()),
      },
    );
    return const JsonEncoder.withIndent('  ').convert({
      'format': BackupData._format,
      'schemaVersion': schemaVersion,
      'appVersion': AppInfo.version,
      'exportedAt': DateTime.now().toUtc().toIso8601String(),
      'tables': tables,
    });
  }

  Future<int> recordCount() async {
    var total = 0;
    for (final t in _tables.keys) {
      if (t == 'user_settings' || t == 'checklist_items') continue;
      total += await _count(_db, t);
    }
    return total;
  }

  static Future<int> _count(DatabaseExecutor db, String table) async =>
      (await db.rawQuery('SELECT COUNT(*) AS n FROM $table')).first['n']!
          as int;

  /// All or nothing: any failure rolls the whole restore back.
  Future<RestoreResult> restore(BackupData data, RestoreMode mode) =>
      _db.transaction((txn) async {
        if (mode == RestoreMode.replace) {
          await _deleteAll(txn);
        }
        var added = 0, total = 0;
        for (final t in _tables.keys) {
          final before = await _count(txn, t);
          for (final row in data.tables[t]!) {
            await txn.insert(
              t,
              row,
              conflictAlgorithm: mode == RestoreMode.merge
                  ? ConflictAlgorithm.ignore
                  : ConflictAlgorithm.abort,
            );
          }
          added += await _count(txn, t) - before;
          total += data.count(t);
        }
        return RestoreResult(added: added, kept: total - added);
      });

  /// Also forgets sync, so the erased records are not deleted everywhere else.
  Future<void> eraseEverything() => _db.transaction((txn) async {
    await _deleteAll(txn);
    await txn.delete('sync_log');
    await txn.delete('sync_state');
  });

  static Future<void> _deleteAll(DatabaseExecutor db) async {
    for (final t in _tables.keys.toList().reversed) {
      await db.delete(t);
    }
  }
}
