// Checks sync against the real Firebase project, with a throwaway account that
// is deleted at the end:  flutter test --dart-define-from-file=firebase.json tool/live_sync_test.dart
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ironlog/core/database/app_database.dart';
import 'package:ironlog/core/utilities/ids.dart';
import 'package:ironlog/models/goal.dart';
import 'package:ironlog/models/records.dart';
import 'package:ironlog/repositories/settings_repository.dart';
import 'package:ironlog/repositories/weight_repository.dart';
import 'package:ironlog/sync/cloud.dart';
import 'package:ironlog/sync/sync_engine.dart';
import 'package:ironlog/sync/sync_store.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
  test('two devices sync through Firebase', () async {
    final dir = await Directory.systemTemp.createTemp('ironlog');
    final watch = Stopwatch()..start();
    void log(String s) =>
        debugPrint('LIVE ${watch.elapsedMilliseconds} ms: $s');
    Future<(Database, SyncEngine)> device(String name) async {
      final db = await AppDatabase.open(
        databaseFactoryFfi,
        '${dir.path}/$name.db',
      );
      return (db.db, SyncEngine(SyncStore(db.db), Cloud()));
    }

    final (phoneDb, phone) = await device('phone');
    final (laptopDb, laptop) = await device('laptop');
    final email = 'ironlog-check-${Random().nextInt(1 << 32)}@example.com';
    final password = newId();
    await SettingsRepository(phoneDb).completeOnboarding(Goal.defaults());
    await phone.signIn(email, password, create: true);
    log('account created');
    try {
      await phone.run();
      log('first device sent its records');
      await laptop.signIn(email, password, create: false);
      log('second device received ${await laptop.run()} records');
      expect(await SettingsRepository(laptopDb).loadGoal(), isNotNull);

      final heard = (await laptop.changes()).first;
      await Future<void>.delayed(const Duration(seconds: 2));
      await WeightRepository(
        phoneDb,
      ).save(WeightEntry(id: 'w', day: Goal.defaults().startDate, kg: 60.7));
      await phone.run();
      final sent = watch.elapsedMilliseconds;
      await heard.timeout(const Duration(seconds: 15));
      log('second device heard within ${watch.elapsedMilliseconds - sent} ms');
      await laptop.run();
      expect((await WeightRepository(laptopDb).all()).single.kg, 60.7);
    } finally {
      await phone.deleteOnline(password);
      log('account and data deleted');
    }
    await expectLater(
      laptop.signIn(email, password, create: false),
      throwsA(isA<CloudException>()),
    );
    await dir.delete(recursive: true);
  }, timeout: const Timeout(Duration(seconds: 80)));
}
