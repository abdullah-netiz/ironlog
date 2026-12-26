/// Schema history. To change the schema, append a new version here; never edit
/// a version that has shipped, because existing installs have already run it.
final Map<int, List<String>> migrations = {
  1: [
    '''
    CREATE TABLE user_settings (
      key TEXT PRIMARY KEY NOT NULL,
      value TEXT NOT NULL
    )''',
    '''
    CREATE TABLE daily_records (
      date TEXT PRIMARY KEY NOT NULL,
      water_ml INTEGER NOT NULL DEFAULT 0 CHECK (water_ml >= 0),
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL
    )''',
    '''
    CREATE TABLE weight_entries (
      id TEXT PRIMARY KEY NOT NULL,
      date TEXT NOT NULL UNIQUE,
      kg REAL NOT NULL CHECK (kg > 0),
      note TEXT NOT NULL DEFAULT ''
    )''',
    '''
    CREATE TABLE checklist_items (
      id TEXT PRIMARY KEY NOT NULL,
      title TEXT NOT NULL,
      kind TEXT NOT NULL,
      optional INTEGER NOT NULL DEFAULT 0,
      weekdays TEXT NOT NULL DEFAULT '1234567',
      active_from TEXT,
      archived_on TEXT,
      sort_order INTEGER NOT NULL DEFAULT 0
    )''',
    '''
    CREATE TABLE checklist_checks (
      date TEXT NOT NULL,
      item_id TEXT NOT NULL REFERENCES checklist_items(id) ON DELETE CASCADE,
      done INTEGER NOT NULL,
      PRIMARY KEY (date, item_id)
    )''',
    '''
    CREATE TABLE workouts (
      id TEXT PRIMARY KEY NOT NULL,
      date TEXT NOT NULL,
      category TEXT NOT NULL,
      custom_name TEXT NOT NULL DEFAULT '',
      minutes INTEGER,
      note TEXT NOT NULL DEFAULT ''
    )''',
    '''
    CREATE TABLE exercises (
      id TEXT PRIMARY KEY NOT NULL,
      workout_id TEXT NOT NULL REFERENCES workouts(id) ON DELETE CASCADE,
      name TEXT NOT NULL,
      sets INTEGER,
      reps INTEGER,
      kg REAL,
      note TEXT NOT NULL DEFAULT '',
      sort_order INTEGER NOT NULL DEFAULT 0
    )''',
    '''
    CREATE TABLE nutrition_entries (
      id TEXT PRIMARY KEY NOT NULL,
      date TEXT NOT NULL,
      meal TEXT NOT NULL,
      name TEXT NOT NULL,
      calories REAL NOT NULL DEFAULT 0,
      protein REAL NOT NULL DEFAULT 0,
      carbs REAL NOT NULL DEFAULT 0,
      fat REAL NOT NULL DEFAULT 0
    )''',
    '''
    CREATE TABLE journal_entries (
      date TEXT PRIMARY KEY NOT NULL,
      meals TEXT NOT NULL DEFAULT '',
      workout TEXT NOT NULL DEFAULT '',
      strength TEXT NOT NULL DEFAULT '',
      problems TEXT NOT NULL DEFAULT '',
      observations TEXT NOT NULL DEFAULT '',
      notes TEXT NOT NULL DEFAULT '',
      energy INTEGER,
      appetite INTEGER
    )''',
  ],
  2: [
    'CREATE INDEX idx_workouts_date ON workouts(date)',
    'CREATE INDEX idx_nutrition_date ON nutrition_entries(date)',
    'CREATE INDEX idx_exercises_workout ON exercises(workout_id)',
    'CREATE INDEX idx_exercises_name ON exercises(name COLLATE NOCASE)',
  ],
  3: [
    // What sync has to send: one line per record, with the time it last changed.
    // Triggers keep it, so no way of writing a record can be forgotten. A line
    // whose record no longer exists stands for a deletion.
    '''
    CREATE TABLE sync_log (
      kind TEXT NOT NULL,
      key TEXT NOT NULL,
      changed_at INTEGER NOT NULL,
      dirty INTEGER NOT NULL DEFAULT 1,
      PRIMARY KEY (kind, key)
    )''',
    'CREATE TABLE sync_state (key TEXT PRIMARY KEY NOT NULL, value TEXT NOT NULL)',
    "INSERT INTO sync_log SELECT 'plan', 'plan', 1, 1 "
        'WHERE EXISTS (SELECT 1 FROM user_settings)',
    "INSERT INTO sync_log SELECT 'item', id, 1, 1 FROM checklist_items",
    for (final (kind, table, key) in const [
      ('water', 'daily_records', 'r.date'),
      ('weight', 'weight_entries', 'r.date'),
      ('check', 'checklist_checks', "r.date || '|' || r.item_id"),
      ('workout', 'workouts', 'r.id'),
      ('food', 'nutrition_entries', 'r.id'),
      ('journal', 'journal_entries', 'r.date'),
    ])
      "INSERT INTO sync_log SELECT '$kind', $key, COALESCE((SELECT "
          'CAST((julianday(d.updated_at) - 2440587.5) * 86400000 AS INTEGER) '
          'FROM daily_records d WHERE d.date = r.date), 1), 1 FROM $table r'
          "${kind == 'water' ? ' WHERE r.water_ml > 0' : ''}",
    ..._track('user_settings', 'plan', (_) => "'plan'"),
    ..._track('checklist_items', 'item', (r) => '$r.id'),
    ..._track('weight_entries', 'weight', (r) => '$r.date'),
    ..._track(
      'checklist_checks',
      'check',
      (r) => "$r.date || '|' || $r.item_id",
    ),
    ..._track('workouts', 'workout', (r) => '$r.id'),
    ..._track('exercises', 'workout', (r) => '$r.workout_id'),
    ..._track('nutrition_entries', 'food', (r) => '$r.id'),
    ..._track('journal_entries', 'journal', (r) => '$r.date'),
    // The day row is also touched by every other record of that day, which must
    // not make its water total look newer than it is.
    _trigger('daily_records', 'INSERT', 'water', [
      'NEW.date',
    ], 'NEW.water_ml > 0'),
    _trigger('daily_records', 'UPDATE', 'water', [
      'NEW.date',
    ], 'NEW.water_ml != OLD.water_ml'),
    _trigger('daily_records', 'DELETE', 'water', [
      'OLD.date',
    ], 'OLD.water_ml > 0'),
  ],
};

List<String> _track(String table, String kind, String Function(String) key) => [
  _trigger(table, 'INSERT', kind, [key('NEW')]),
  // Both, because an edit can move a record to another date.
  _trigger(table, 'UPDATE', kind, {key('OLD'), key('NEW')}.toList()),
  _trigger(table, 'DELETE', kind, [key('OLD')]),
];

/// Two plain statements instead of an upsert: old Android versions lack upserts,
/// and an outer INSERT OR IGNORE would override a conflict clause in here.
/// A change always gets a later time than the version it was based on, even when
/// that came from a device whose clock runs ahead.
String _trigger(
  String table,
  String event,
  String kind,
  List<String> keys, [
  String? when,
]) {
  const now = "CAST((julianday('now') - 2440587.5) * 86400000 AS INTEGER)";
  final body = [
    for (final k in keys) ...[
      'UPDATE sync_log SET changed_at = MAX($now, changed_at + 1), dirty = 1 '
          "WHERE kind = '$kind' AND key = $k;",
      "INSERT INTO sync_log (kind, key, changed_at, dirty) SELECT '$kind', $k, "
          '$now, 1 WHERE NOT EXISTS '
          "(SELECT 1 FROM sync_log WHERE kind = '$kind' AND key = $k);",
    ],
  ].join(' ');
  return 'CREATE TRIGGER sync_${table}_${event.toLowerCase()} '
      'AFTER $event ON $table ${when == null ? '' : 'WHEN $when '}'
      'BEGIN $body END';
}

final int schemaVersion = migrations.keys.reduce((a, b) => a > b ? a : b);
