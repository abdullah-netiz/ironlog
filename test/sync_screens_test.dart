import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:ironlog/features/shell/app_shell.dart';
import 'package:ironlog/models/records.dart';
import 'package:ironlog/repositories/settings_repository.dart';
import 'package:ironlog/repositories/weight_repository.dart';
import 'package:ironlog/sync/sync_engine.dart';
import 'package:ironlog/sync/sync_store.dart';
import 'package:material_ui/material_ui.dart';

import 'support/fake_firebase.dart';
import 'support/harness.dart';

const email = 'me@example.com', password = 'a long password';

Finder field(String label) => find.widgetWithText(TextFormField, label);

Future<void> tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f.first);
  await tester.pump();
  await tester.tap(f.first);
  await settle(tester);
}

/// Real network and encryption take real time.
Future<void> until(WidgetTester tester, bool Function() done) async {
  for (var i = 0; i < 200 && !done(); i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 40)),
    );
    await tester.pump(const Duration(milliseconds: 100));
  }
  expect(done(), isTrue);
}

bool seen(String text) => find.textContaining(text).evaluate().isNotEmpty;

void main() {
  Future<(Harness, FakeFirebase)> create(WidgetTester tester) async {
    final h = await Harness.create(tester);
    HttpOverrides.global = null;
    final server = (await tester.runAsync(FakeFirebase.start))!;
    addTearDown(() => tester.runAsync(server.stop));
    h.cloud = server.cloud();
    return (h, server);
  }

  void openSettings(WidgetTester tester) =>
      GoRouter.of(tester.element(find.byType(AppShell))).go('/settings');

  testWidgets('set up sync, then a change is sent by itself', (tester) async {
    final (h, server) = await create(tester);
    await h.seed(tester);
    await h.start(tester);
    openSettings(tester);
    await settle(tester);
    await tap(tester, find.text('Set up sync'));

    await tester.enterText(field('Email'), 'not an email');
    await tester.enterText(field('Password'), 'short');
    await tap(tester, find.text('Create account and sync'));
    expect(seen('Enter an email address'), isTrue);
    expect(seen('Use at least 10 characters'), isTrue);

    await tester.enterText(field('Email'), email);
    await tester.enterText(field('Password'), password);
    await tester.enterText(field('Password again'), password);
    await tap(tester, find.text('Create account and sync'));
    await until(tester, () => seen('Synced ') && !seen('Connecting'));
    await settle(tester);
    expect(find.text(email), findsOneWidget);
    expect(h.files.safetyCopies, 1);
    final stored = server.records.values.single.length;
    expect(stored, greaterThan(50));

    await tester.runAsync(
      () => WeightRepository(
        h.db.db,
      ).save(WeightEntry(id: 'new', day: planDay(-1), kg: 59.9)),
    );
    await tap(tester, find.text('Sync now'));
    await until(
      tester,
      () => server.records.values.single.length == stored + 1,
    );

    await tap(tester, find.text('Stop syncing'));
    await tap(tester, find.widgetWithText(FilledButton, 'Stop syncing'));
    await until(tester, () => seen('Set up sync'));
    expect(server.records, isNotEmpty);
    await h.stop(tester);
  });

  testWidgets('a new device gets everything from the first screen', (
    tester,
  ) async {
    final (h, server) = await create(tester);
    // The other device, already synced.
    final dir = Directory.systemTemp.createTempSync('ironlog');
    addTearDown(() => dir.deleteSync(recursive: true));
    final other = await Harness.create(tester, path: '${dir.path}/other.db');
    await tester.runAsync(() async {
      await SettingsRepository(
        other.db.db,
      ).completeOnboarding(goal.copyWith(targetKg: 73));
      final engine = SyncEngine(SyncStore(other.db.db), server.cloud());
      await engine.signIn(email, password, create: true);
      await engine.run();
    });

    await h.start(tester, size: phone);
    await tap(tester, find.text('Get records from my other device'));
    await tap(tester, find.text('I already have an account'));
    await tester.enterText(field('Email'), email);
    await tester.enterText(field('Password'), 'wrong password');
    await tap(tester, find.text('Sign in and sync'));
    await until(tester, () => seen('do not match'));
    await tester.enterText(field('Password'), password);
    await tap(tester, find.text('Sign in and sync'));
    await until(tester, () => seen('Current weight'));
    expect(find.text('Start this plan'), findsNothing);
    expect(tester.takeException(), isNull);
    openSettings(tester);
    await settle(tester);
    expect(find.text('60 to 73 kg'), findsOneWidget);
    await h.stop(tester);
  });

  testWidgets('erasing a synced device keeps the online copy', (tester) async {
    final (h, server) = await create(tester);
    await h.seed(tester);
    await tester.runAsync(() async {
      final engine = SyncEngine(SyncStore(h.db.db), server.cloud());
      await engine.signIn(email, password, create: true);
      await engine.run();
    });
    final before = server.everythingStored;
    await h.start(tester);
    await until(tester, () => !seen('Syncing'));
    openSettings(tester);
    await settle(tester);
    await tap(tester, find.text('Erase all records'));
    expect(seen('online copy keep their records'), isTrue);
    await tap(tester, find.text('Erase everything'));
    await until(tester, () => seen('Start this plan'));
    expect(seen('Get records from my other device'), isTrue);
    expect(server.everythingStored, before);
    await h.stop(tester);
  });

  testWidgets('being signed out is shown on the dashboard', (tester) async {
    final (h, server) = await create(tester);
    await h.seed(tester);
    await tester.runAsync(() async {
      final engine = SyncEngine(SyncStore(h.db.db), server.cloud());
      await engine.signIn(email, password, create: true);
    });
    server.rejectTokens = true;
    await h.start(tester, size: phone);
    await until(tester, () => seen('This device was signed out'));
    expect(tester.takeException(), isNull);
    await tap(tester, find.text('Open settings'));
    await tap(tester, find.text('Sign in again'));
    expect(
      tester.widget<TextFormField>(field('Email')).controller!.text,
      email,
    );
    await h.stop(tester);
  });
}
