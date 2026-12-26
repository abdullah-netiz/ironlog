import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/constants/defaults.dart';
import '../core/utilities/day.dart';
import '../models/reminder.dart';
import 'app_data.dart';

/// Settings that belong to this device rather than to the user's records.
class Preferences {
  const Preferences({
    required this.themeMode,
    required this.reminders,
    required this.backupEveryDays,
    this.lastBackup,
    this.snoozedUntil,
  });

  final ThemeMode themeMode;
  final List<Reminder> reminders;

  /// 0 turns the backup reminder off.
  final int backupEveryDays;
  final DateTime? lastBackup;
  final DateTime? snoozedUntil;
}

class PreferencesNotifier extends Notifier<Preferences> {
  @override
  Preferences build() {
    final p = ref.watch(prefsProvider);
    return Preferences(
      themeMode: ThemeMode.values.firstWhere(
        (m) => m.name == p.getString('theme'),
        orElse: () => ThemeMode.dark,
      ),
      reminders: [
        for (final k in ReminderKind.values)
          Reminder.decode(k, p.getString('reminder_${k.name}')),
      ],
      backupEveryDays:
          p.getInt('backup_every_days') ?? Defaults.backupReminderDays,
      lastBackup: tryParseDay(p.getString('last_backup')),
      snoozedUntil: tryParseDay(p.getString('backup_snoozed_until')),
    );
  }

  Future<void> setTheme(ThemeMode mode) async {
    await ref.read(prefsProvider).setString('theme', mode.name);
    ref.invalidateSelf();
  }

  Future<void> setReminder(Reminder r) async {
    await ref
        .read(prefsProvider)
        .setString('reminder_${r.kind.name}', r.encode());
    ref.invalidateSelf();
  }

  Future<void> setBackupEvery(int days) async {
    await ref.read(prefsProvider).setInt('backup_every_days', days);
    ref.invalidateSelf();
  }

  Future<void> markBackedUp() async {
    await ref
        .read(prefsProvider)
        .setString('last_backup', dayKey(ref.read(todayProvider)));
    ref.invalidateSelf();
  }

  Future<void> snoozeBackup() async {
    await ref
        .read(prefsProvider)
        .setString(
          'backup_snoozed_until',
          dayKey(addDays(ref.read(todayProvider), 3)),
        );
    ref.invalidateSelf();
  }
}

final preferencesProvider = NotifierProvider<PreferencesNotifier, Preferences>(
  PreferencesNotifier.new,
);

/// True once records have gone unprotected for the chosen number of days.
final backupDueProvider = Provider<bool>((ref) {
  final p = ref.watch(preferencesProvider);
  final today = ref.watch(todayProvider);
  if (p.backupEveryDays == 0) return false;
  if (p.snoozedUntil != null && today.isBefore(p.snoozedUntil!)) return false;
  final days = ref
      .watch(dataProvider)
      .logs
      .values
      .where((l) => l.hasActivity)
      .map((l) => l.day)
      .toList();
  if (days.isEmpty) return false;
  final since = p.lastBackup ?? days.reduce((a, b) => a.isBefore(b) ? a : b);
  return daysBetween(since, today) >= p.backupEveryDays;
});
