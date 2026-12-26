import 'dart:convert';

import 'package:sqflite_common/sqlite_api.dart';

import '../core/utilities/ids.dart';
import '../repositories/backup_repository.dart';

/// Every kind of record that syncs. A record follows the ones it depends on.
enum SyncKind { plan, item, check, water, weight, workout, food, journal }

/// One record's content and when it last changed. Null content is a deletion.
class SyncDoc {
  const SyncDoc(this.kind, this.key, this.changedAt, this.content);
  final SyncKind kind;
  final String key;
  final int changedAt;
  final Map<String, Object?>? content;
}

/// The database side of sync: what to send, and how to take in what arrives.
class SyncStore {
  SyncStore(this._db);
  final Database _db;

  Future<String?> read(String key) async {
    final rows = await _db.query(
      'sync_state',
      where: 'key = ?',
      whereArgs: [key],
    );
    return rows.isEmpty ? null : rows.first['value']! as String;
  }

  Future<void> write(String key, String value) => _put(_db, key, value);

  static Future<void> _put(DatabaseExecutor db, String key, String value) =>
      db.insert('sync_state', {
        'key': key,
        'value': value,
      }, conflictAlgorithm: ConflictAlgorithm.replace);

  /// Prepares for an account this device has not synced with: offer it everything.
  Future<void> link(Map<String, String> state) => _db.transaction((txn) async {
    await txn.delete('sync_state');
    for (final MapEntry(:key, :value) in state.entries) {
      await _put(txn, key, value);
    }
    await txn.update('sync_log', {'dirty': 1});
  });

  Future<void> unlink() => _db.delete('sync_state');

  Future<int> pending() async =>
      (await _db.rawQuery(
            'SELECT COUNT(*) AS n FROM sync_log WHERE dirty = 1',
          )).first['n']!
          as int;

  /// Changes not sent yet, in an order other devices can apply.
  Future<List<SyncDoc>> outgoing() => _db.transaction((txn) async {
    final rows = await txn.query('sync_log', where: 'dirty = 1');
    final docs = [
      for (final r in rows)
        if (SyncKind.values.asNameMap()[r['kind']] case final kind?)
          SyncDoc(
            kind,
            r['key']! as String,
            r['changed_at']! as int,
            await _load(txn, kind, r['key']! as String),
          ),
    ];
    return docs..sort((a, b) => a.kind.index - b.kind.index);
  });

  /// Leaves a record waiting if it changed again while it was being sent.
  Future<void> markSent(List<SyncDoc> docs) => _db.transaction((txn) async {
    for (final d in docs) {
      await txn.update(
        'sync_log',
        {'dirty': 0},
        where: 'kind = ? AND key = ? AND changed_at = ?',
        whereArgs: [d.kind.name, d.key, d.changedAt],
      );
    }
  });

  /// Takes in records from other devices and moves the bookmark, all or nothing.
  /// The newest version of a record wins. Returns how many changed here.
  ///
  /// When [joining] an account, its plan and checklist win over the ones this
  /// device set up moments ago.
  Future<int> apply(
    List<SyncDoc> incoming, {
    required int cursor,
    required bool joining,
  }) => _db.transaction((txn) async {
    var changed = 0;
    final docs = [...incoming]..sort((a, b) => a.kind.index - b.kind.index);
    for (final d in docs) {
      final remote = d.content == null ? null : _checked(d.kind, d.content!);
      if (remote == null && d.kind == SyncKind.plan) continue;
      final log = await txn.query(
        'sync_log',
        where: 'kind = ? AND key = ?',
        whereArgs: [d.kind.name, d.key],
      );
      final localTime = log.isEmpty ? 0 : log.first['changed_at']! as int;
      final local = await _load(txn, d.kind, d.key);
      final same = jsonEncode(local) == jsonEncode(remote);
      final settled =
          joining && (d.kind == SyncKind.plan || d.kind == SyncKind.item);
      final takeRemote =
          settled ||
          d.changedAt > localTime ||
          // Same moment on both: any rule works if every device uses the same.
          (d.changedAt == localTime &&
              jsonEncode(remote).compareTo(jsonEncode(local)) >= 0);
      if (!takeRemote) {
        // An older version overwrote ours online, so ours has to go again.
        await txn.update(
          'sync_log',
          {'dirty': 1},
          where: 'kind = ? AND key = ?',
          whereArgs: [d.kind.name, d.key],
        );
        continue;
      }
      if (!same) {
        if (!await _store(txn, d.kind, d.key, remote)) continue;
        changed++;
      }
      // Replaces the line that storing the record has just written.
      await txn.insert('sync_log', {
        'kind': d.kind.name,
        'key': d.key,
        'changed_at': d.changedAt,
        'dirty': 0,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    }
    await _put(txn, 'cursor', '$cursor');
    return changed;
  });

  static const _tables = {
    SyncKind.item: ('checklist_items', 'id'),
    SyncKind.weight: ('weight_entries', 'date'),
    SyncKind.workout: ('workouts', 'id'),
    SyncKind.food: ('nutrition_entries', 'id'),
    SyncKind.journal: ('journal_entries', 'date'),
  };

  static Future<Map<String, Object?>?> _load(
    DatabaseExecutor db,
    SyncKind kind,
    String key,
  ) async {
    switch (kind) {
      case SyncKind.plan:
        final rows = await db.query('user_settings', orderBy: 'key');
        if (rows.isEmpty) return null;
        return {for (final r in rows) r['key']! as String: r['value']};
      case SyncKind.water:
        final rows = await db.query(
          'daily_records',
          where: 'date = ? AND water_ml > 0',
          whereArgs: [key],
        );
        return rows.isEmpty ? null : {'water_ml': rows.first['water_ml']};
      case SyncKind.check:
        final (date, item) = _checkKey(key);
        final rows = await db.query(
          'checklist_checks',
          where: 'date = ? AND item_id = ?',
          whereArgs: [date, item],
        );
        return rows.isEmpty ? null : {'done': rows.first['done']};
      case _:
        final (table, column) = _tables[kind]!;
        final rows = await db.query(
          table,
          columns: _columns(kind, table),
          where: '$column = ?',
          whereArgs: [key],
        );
        if (rows.isEmpty) return null;
        return {
          ...rows.first,
          if (kind == SyncKind.workout)
            'exercises': await db.query(
              'exercises',
              columns: recordColumns('exercises'),
              where: 'workout_id = ?',
              whereArgs: [key],
              orderBy: 'sort_order, id',
            ),
        };
    }
  }

  /// A day has one weigh-in, so its date identifies it. Its id stays local, or
  /// two devices that weighed in on one day would hold two records for it.
  static List<String> _columns(SyncKind kind, String table) => [
    for (final c in recordColumns(table))
      if (!(kind == SyncKind.weight && c == 'id')) c,
  ];

  static (String, String) _checkKey(String key) {
    final cut = key.indexOf('|');
    return (key.substring(0, cut), key.substring(cut + 1));
  }

  /// Applies the same checks as a backup file, and the same column order as
  /// [_load], so that equal records compare as equal.
  static Map<String, Object?> _checked(SyncKind kind, Map<String, Object?> c) {
    Map<String, Object?> only(Map<String, Object?> row, List<String> columns) =>
        {for (final k in columns) k: row[k]};
    switch (kind) {
      case SyncKind.plan:
        if (!c.containsKey('start_kg') || !c.containsKey('target_kg')) {
          throw const BackupException('The synced plan is incomplete.');
        }
        return {
          for (final k in c.keys.toList()..sort())
            k: checkedRow('user_settings', {'key': k, 'value': c[k]})['value'],
        };
      case SyncKind.water:
        return only(
          checkedRow('daily_records', {
            'date': '2027-01-01', 'created_at': '', 'updated_at': '', ...c, //
          }),
          ['water_ml'],
        );
      case SyncKind.check:
        return only(
          checkedRow('checklist_checks', {
            'date': '2027-01-01', 'item_id': 'x', ...c, //
          }),
          ['done'],
        );
      case _:
        final (table, _) = _tables[kind]!;
        return {
          ...only(
            checkedRow(table, {if (kind == SyncKind.weight) 'id': 'x', ...c}),
            _columns(kind, table),
          ),
          if (kind == SyncKind.workout)
            'exercises': [
              for (final e in c['exercises'] as List? ?? const [])
                checkedRow('exercises', e),
            ],
        };
    }
  }

  /// False when the record cannot be stored: a tick for a task that is gone.
  static Future<bool> _store(
    Transaction db,
    SyncKind kind,
    String key,
    Map<String, Object?>? c,
  ) async {
    switch (kind) {
      case SyncKind.plan:
        await db.delete('user_settings');
        for (final MapEntry(key: k, value: v) in c!.entries) {
          await db.insert('user_settings', {'key': k, 'value': v});
        }
      case SyncKind.water:
        final now = DateTime.now().toUtc().toIso8601String();
        await db.insert('daily_records', {
          'date': key,
          'created_at': now,
          'updated_at': now,
        }, conflictAlgorithm: ConflictAlgorithm.ignore);
        await db.update(
          'daily_records',
          {'water_ml': c?['water_ml'] ?? 0},
          where: 'date = ?',
          whereArgs: [key],
        );
      case SyncKind.check:
        final (date, item) = _checkKey(key);
        await db.delete(
          'checklist_checks',
          where: 'date = ? AND item_id = ?',
          whereArgs: [date, item],
        );
        if (c == null) return true;
        final known = await db.query(
          'checklist_items',
          where: 'id = ?',
          whereArgs: [item],
        );
        if (known.isEmpty) return false;
        await db.insert('checklist_checks', {
          'date': date,
          'item_id': item,
          ...c,
        });
      case _:
        final (table, column) = _tables[kind]!;
        if (c == null) {
          await db.delete(table, where: '$column = ?', whereArgs: [key]);
          return true;
        }
        final row = {...c}..remove('exercises');
        final updated = await db.update(
          table,
          row,
          where: '$column = ?',
          whereArgs: [key],
        );
        if (updated == 0) {
          await db.insert(table, {
            if (kind == SyncKind.weight) 'id': newId(),
            ...row,
          });
        }
        if (kind == SyncKind.workout) {
          await db.delete(
            'exercises',
            where: 'workout_id = ?',
            whereArgs: [key],
          );
          for (final e in c['exercises']! as List<Map<String, Object?>>) {
            await db.insert('exercises', e);
          }
        }
    }
    return true;
  }
}
