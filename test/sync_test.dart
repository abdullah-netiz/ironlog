import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ironlog/core/database/app_database.dart';
import 'package:ironlog/core/database/migrations.dart';
import 'package:ironlog/core/utilities/day.dart';
import 'package:ironlog/models/goal.dart';
import 'package:ironlog/models/records.dart';
import 'package:ironlog/repositories/backup_repository.dart';
import 'package:ironlog/repositories/checklist_repository.dart';
import 'package:ironlog/repositories/daily_repository.dart';
import 'package:ironlog/repositories/settings_repository.dart';
import 'package:ironlog/repositories/weight_repository.dart';
import 'package:ironlog/repositories/workout_repository.dart';
import 'package:ironlog/sync/cloud.dart';
import 'package:ironlog/sync/sync_engine.dart';
import 'package:ironlog/sync/sync_store.dart';
import 'package:ironlog/sync/vault.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'support/fake_firebase.dart';

const email = 'me@example.com', password = 'a long password';
final goal = Goal.defaults();
DateTime day(int i) => addDays(goal.startDate, i);

class Device {
  Device(this.database, FakeFirebase server)
    : engine = SyncEngine(SyncStore(database.db), server.cloud());
  final AppDatabase database;
  final SyncEngine engine;

  Database get db => database.db;
  late final weights = WeightRepository(db);
  late final daily = DailyRepository(db);
  late final workouts = WorkoutRepository(db);
  late final checklist = ChecklistRepository(db);
  late final settings = SettingsRepository(db);
  late final backup = BackupRepository(db);

  static Future<Device> create(FakeFirebase server) async {
    final dir = await Directory.systemTemp.createTemp('ironlog');
    final d = Device(
      await AppDatabase.open(databaseFactoryFfi, '${dir.path}/ironlog.db'),
      server,
    );
    addTearDown(() async {
      await d.database.close();
      await dir.delete(recursive: true);
    });
    return d;
  }

  Future<void> weigh(int i, double kg) async {
    final old = (await weights.all()).where((w) => w.day == day(i)).firstOrNull;
    await weights.save(
      WeightEntry(
        id: old?.id ?? 'w$i-${identityHashCode(this)}',
        day: day(i),
        kg: kg,
      ),
    );
  }

  Future<List<double>> kilos() async => [
    for (final w in await weights.all()) w.kg,
  ];

  /// Everything but ids and times that are private to a device.
  Future<String> contents() async {
    final t = (jsonDecode(await backup.exportJson()) as Map)['tables'] as Map;
    for (final w in t['weight_entries'] as List) {
      (w as Map).remove('id');
    }
    t['daily_records'] = [
      for (final d in t['daily_records'] as List)
        if ((d as Map)['water_ml'] != 0) [d['date'], d['water_ml']],
    ];
    for (final rows in t.values.cast<List>()) {
      rows.sort((a, b) => jsonEncode(a).compareTo(jsonEncode(b)));
    }
    return jsonEncode(t);
  }
}

/// Edits are ordered by the clock, so give them different milliseconds.
Future<void> tick() => Future<void>.delayed(const Duration(milliseconds: 5));

void main() {
  sqfliteFfiInit();
  late FakeFirebase server;
  late Device phone, laptop;

  setUp(() async {
    server = await FakeFirebase.start();
    addTearDown(server.stop);
    phone = await Device.create(server);
    laptop = await Device.create(server);
  });

  Future<void> linkBoth() async {
    await phone.settings.completeOnboarding(goal);
    await phone.engine.signIn(email, password, create: true);
    await phone.engine.run();
    await laptop.engine.signIn(email, password, create: false);
    await laptop.engine.run();
  }

  test('a new device receives every kind of record', () async {
    await phone.settings.completeOnboarding(goal.copyWith(targetKg: 74));
    await phone.weigh(0, 60.4);
    await phone.daily.addWater(day(0), 750);
    await phone.daily.saveFood(
      FoodEntry(
        id: 'f1',
        day: day(0),
        meal: Meal.lunch,
        name: 'Rice',
        calories: 700, //
      ),
    );
    await phone.daily.saveJournal(
      day(1),
      const Journal(notes: 'Felt strong 💪', energy: 4),
    );
    await phone.workouts.save(
      Workout(
        id: 'k1',
        day: day(1),
        category: WorkoutCategory.push,
        minutes: 50,
        exercises: const [
          Exercise(id: 'e1', name: 'Bench', sets: 3, reps: 8, kg: 50),
          Exercise(id: 'e2', name: 'Dips', sets: 3, reps: 10),
        ],
      ),
    );
    await phone.checklist.setCheck(day(0), 'default-water', true);
    await phone.engine.signIn(email, password, create: true);
    await phone.engine.run();

    await laptop.engine.signIn(' ME@example.com ', password, create: false);
    expect(await laptop.engine.run(), greaterThan(10));
    expect(await laptop.contents(), await phone.contents());
    expect((await laptop.settings.loadGoal())!.targetKg, 74);
    expect(await laptop.engine.pending(), 0);

    // Nothing left to do on either side.
    server.requests.clear();
    expect(await phone.engine.run(), 0);
    expect(await laptop.engine.run(), 0);
    expect(server.requests.where((r) => r.startsWith('PATCH')), isEmpty);
  });

  test('edits and deletions travel both ways', () async {
    await linkBoth();
    await phone.weigh(0, 60);
    await phone.weigh(1, 60.5);
    await phone.engine.run();
    await laptop.engine.run();
    expect(await laptop.kilos(), [60, 60.5]);

    await laptop.weigh(1, 60.9);
    await laptop.weights.delete((await laptop.weights.all()).first.id);
    await laptop.engine.run();
    await phone.engine.run();
    expect(await phone.kilos(), [60.9]);
    // And the deleted one does not come back.
    await phone.engine.run();
    await laptop.engine.run();
    expect(await laptop.kilos(), [60.9]);
  });

  test(
    'offline edits to one record: the newest wins, whoever syncs last',
    () async {
      await linkBoth();
      await phone.weigh(0, 61);
      await tick();
      await laptop.weigh(0, 62);
      await laptop.engine.run();
      await phone.engine.run();
      await laptop.engine.run();
      expect(await phone.kilos(), [62]);
      expect(await laptop.kilos(), [62]);

      await laptop.weigh(0, 63);
      await tick();
      await phone.weigh(0, 64);
      await laptop.engine.run();
      await phone.engine.run();
      await laptop.engine.run();
      expect(await phone.kilos(), [64]);
      expect(await laptop.kilos(), [64]);
    },
  );

  test('offline edits to different records are all kept', () async {
    await linkBoth();
    await phone.weigh(0, 60);
    await phone.daily.addWater(day(0), 500);
    await laptop.weigh(1, 61);
    await laptop.daily.saveJournal(day(0), const Journal(notes: 'From laptop'));
    for (final d in [phone, laptop, phone]) {
      await d.engine.run();
    }
    expect(await phone.kilos(), [60, 61]);
    // Writing the journal must not have reset the water of that day.
    final log = (await phone.daily.loadAll(goal, const []))[day(0)]!;
    expect((log.waterMl, log.journal.notes), (500, 'From laptop'));
    expect(await laptop.contents(), await phone.contents());
  });

  test('moving a weigh-in to another date moves it everywhere', () async {
    await linkBoth();
    await phone.weigh(0, 60);
    await phone.engine.run();
    await laptop.engine.run();
    final w = (await phone.weights.all()).single;
    await phone.weights.save(WeightEntry(id: w.id, day: day(3), kg: w.kg));
    await phone.engine.run();
    await laptop.engine.run();
    expect((await laptop.weights.all()).single.day, day(3));
  });

  test('a deleted workout stays deleted, with its exercises', () async {
    await linkBoth();
    Workout workout(List<Exercise> e) => Workout(
      id: 'k',
      day: day(0),
      category: WorkoutCategory.legs,
      exercises: e, //
    );
    await phone.workouts.save(
      workout(const [
        Exercise(id: 'a', name: 'Squat', sets: 5, reps: 5, kg: 60),
        Exercise(id: 'b', name: 'Curl', sets: 3, reps: 12),
      ]),
    );
    await phone.engine.run();
    await laptop.engine.run();
    await laptop.workouts.save(
      workout(const [
        Exercise(id: 'a', name: 'Squat', sets: 5, reps: 5, kg: 65),
      ]),
    );
    await laptop.engine.run();
    await phone.engine.run();
    expect((await phone.db.query('exercises')).single['kg'], 65);
    await phone.workouts.delete('k');
    await phone.engine.run();
    await laptop.engine.run();
    expect(await laptop.db.query('workouts'), isEmpty);
    expect(await laptop.db.query('exercises'), isEmpty);
  });

  test(
    'joining with records on both sides keeps both, and the online plan',
    () async {
      await phone.settings.completeOnboarding(goal.copyWith(targetKg: 75));
      await phone.weigh(0, 60);
      await phone.engine.signIn(email, password, create: true);
      await phone.engine.run();
      await tick();
      // Set up later with the defaults, so by time alone this plan would win.
      await laptop.settings.completeOnboarding(goal);
      await laptop.weigh(5, 63);
      await laptop.engine.signIn(email, password, create: false);
      await laptop.engine.run();
      await phone.engine.run();
      expect((await laptop.settings.loadGoal())!.targetKg, 75);
      expect((await phone.settings.loadGoal())!.targetKg, 75);
      expect(await phone.kilos(), [60, 63]);
      expect(await laptop.contents(), await phone.contents());
    },
  );

  test('erasing one device leaves the others and the online copy', () async {
    await linkBoth();
    await phone.weigh(0, 60);
    await phone.engine.run();
    await laptop.engine.run();
    await laptop.engine.signOut();
    await laptop.backup.eraseEverything();
    await phone.engine.run();
    expect(await phone.kilos(), [60]);
    await laptop.engine.signIn(email, password, create: false);
    await laptop.engine.run();
    expect(await laptop.kilos(), [60]);
    expect(await laptop.contents(), await phone.contents());
  });

  test('replacing from a backup replaces everywhere', () async {
    await linkBoth();
    await phone.weigh(0, 60);
    final saved = BackupData.parse(await phone.backup.exportJson());
    await phone.weigh(1, 66);
    await phone.engine.run();
    await laptop.engine.run();
    expect(await laptop.kilos(), [60, 66]);
    await phone.backup.restore(saved, RestoreMode.replace);
    await phone.engine.run();
    await laptop.engine.run();
    expect(await laptop.kilos(), [60]);
    expect(await laptop.contents(), await phone.contents());
  });

  test('a change made while sending is sent next time', () async {
    await linkBoth();
    await phone.weigh(0, 60);
    final store = SyncStore(phone.db);
    final sending = await store.outgoing();
    await phone.weigh(0, 61);
    await store.markSent(sending);
    expect(await store.pending(), 1);
  });

  test('works without the index rule', () async {
    server.hasIndex = false;
    await linkBoth();
    await phone.weigh(0, 60);
    await phone.engine.run();
    await laptop.engine.run();
    expect(await laptop.kilos(), [60]);
  });

  test('the server never sees the password or the records', () async {
    await phone.settings.completeOnboarding(goal);
    await phone.daily.saveJournal(
      day(0),
      const Journal(notes: 'Private words'),
    );
    await phone.engine.signIn(email, password, create: true);
    await phone.engine.run();
    expect(server.passwords[email], isNot(contains(password)));
    final stored = server.everythingStored;
    for (final secret in ['Private', 'journal', '2026-12-27', 'start_kg']) {
      expect(stored, isNot(contains(secret)));
    }
    // An altered record is refused, and nothing on the device changes.
    await laptop.engine.signIn(email, password, create: false);
    final rows = server.records.values.single;
    final first = rows.keys.first;
    rows[first] = {...rows[first]! as Map, 't': 99999999999999};
    await expectLater(laptop.engine.run(), throwsA(isA<VaultException>()));
    expect(await laptop.settings.loadGoal(), isNull);
  });

  test('sign-in problems are explained', () async {
    await phone.engine.signIn(email, password, create: true);
    Matcher says(String s) => throwsA(
      isA<CloudException>().having((e) => e.message, '', contains(s)),
    );
    await expectLater(
      laptop.engine.signIn(email, password, create: true),
      says('already an account'),
    );
    await expectLater(
      laptop.engine.signIn(email, 'wrong password', create: false),
      says('do not match'),
    );
    expect(laptop.engine.linked, isFalse);
  });

  test('offline: the change waits, and nothing is lost', () async {
    await linkBoth();
    await phone.weigh(0, 60);
    await server.stop();
    await expectLater(
      phone.engine.run(),
      throwsA(
        isA<CloudException>().having(
          (e) => e.problem,
          '',
          CloudProblem.offline, //
        ),
      ),
    );
    expect(await phone.engine.pending(), 1);
    expect(await phone.kilos(), [60]);
  });

  test('stays signed in after a restart, until the account is gone', () async {
    await linkBoth();
    await phone.weigh(0, 60);
    final again = SyncEngine(SyncStore(phone.db), server.cloud());
    await again.load();
    expect((again.linked, again.email), (true, email));
    expect(again.lastSync, isNotNull);
    await again.run();
    await laptop.engine.run();
    expect(await laptop.kilos(), [60]);

    await laptop.engine.deleteOnline(password);
    expect(server.records, isEmpty);
    expect(server.passwords, isEmpty);
    expect(await laptop.kilos(), [60]);
    server.rejectTokens = true;
    final later = SyncEngine(SyncStore(phone.db), server.cloud());
    await later.load();
    await expectLater(
      later.run(),
      throwsA(
        isA<CloudException>().having(
          (e) => e.problem,
          '',
          CloudProblem.signedOut, //
        ),
      ),
    );
  });

  test('other devices hear about a change, the sender does not', () async {
    await linkBoth();
    var phoneHeard = 0, laptopHeard = 0;
    final a = (await phone.engine.changes()).listen((_) => phoneHeard++);
    final b = (await laptop.engine.changes()).listen((_) => laptopHeard++);
    await Future<void>.delayed(const Duration(milliseconds: 300));
    await phone.weigh(0, 60);
    await phone.engine.run();
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect((phoneHeard, laptopHeard), (0, 1));
    await a.cancel();
    await b.cancel();
  });

  test('records from before sync existed are offered when joining', () async {
    final dir = await Directory.systemTemp.createTemp('ironlog');
    addTearDown(() => dir.delete(recursive: true));
    final path = '${dir.path}/old.db';
    final old = await AppDatabase.open(databaseFactoryFfi, path, version: 2);
    await old.db.insert('weight_entries', {
      'id': 'a', 'date': '2026-12-27', 'kg': 60.2, //
    });
    await old.db.insert('daily_records', {
      'date': '2026-12-27', 'water_ml': 500, //
      'created_at': '2026-12-27T08:00:00.000Z',
      'updated_at': '2026-12-27T08:00:00.123456Z',
    });
    await old.close();
    final db = await AppDatabase.open(databaseFactoryFfi, path);
    addTearDown(db.close);
    final log = await db.db.query('sync_log', orderBy: 'kind');
    expect([for (final r in log) r['kind']], ['water', 'weight']);
    expect(
      (log.first['changed_at']! as int) -
          DateTime.utc(2026, 12, 27, 8).millisecondsSinceEpoch,
      closeTo(123, 1),
    );
  });

  test('no SQL that Android 10 and older cannot run', () {
    final modern = RegExp(
      r'ON CONFLICT\s*\(|\bRETURNING\b|\bOVER\s*\(|unixepoch|->>|\biif\(',
      caseSensitive: false,
    );
    for (final f in Directory('lib').listSync(recursive: true)) {
      if (f is! File || !f.path.endsWith('.dart')) continue;
      final code = f.readAsLinesSync().where(
        (l) => !l.trimLeft().startsWith('//'),
      );
      expect(code.where(modern.hasMatch), isEmpty, reason: f.path);
    }
    expect(migrations.values.expand((m) => m).where(modern.hasMatch), isEmpty);
  });
}
