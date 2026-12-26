import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/database/app_database.dart';
import '../core/utilities/day.dart';
import '../core/utilities/progress.dart';
import '../models/day_log.dart';
import '../models/goal.dart';
import '../models/records.dart';
import '../repositories/backup_repository.dart';
import '../repositories/checklist_repository.dart';
import '../repositories/daily_repository.dart';
import '../repositories/settings_repository.dart';
import '../repositories/weight_repository.dart';
import '../repositories/workout_repository.dart';

/// Both are created in main() and supplied as overrides.
final databaseProvider = Provider<AppDatabase>(
  (ref) => throw UnimplementedError('Set in main()'),
);
final prefsProvider = Provider<SharedPreferences>(
  (ref) => throw UnimplementedError('Set in main()'),
);

final settingsRepoProvider = Provider(
  (ref) => SettingsRepository(ref.watch(databaseProvider).db),
);
final weightRepoProvider = Provider(
  (ref) => WeightRepository(ref.watch(databaseProvider).db),
);
final checklistRepoProvider = Provider(
  (ref) => ChecklistRepository(ref.watch(databaseProvider).db),
);
final workoutRepoProvider = Provider(
  (ref) => WorkoutRepository(ref.watch(databaseProvider).db),
);
final dailyRepoProvider = Provider(
  (ref) => DailyRepository(ref.watch(databaseProvider).db),
);
final backupRepoProvider = Provider(
  (ref) => BackupRepository(ref.watch(databaseProvider).db),
);

/// Reads the clock. Overridden in tests.
final clockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

/// Today's date. Rolls over at midnight and when the app returns to the front,
/// because timers do not fire while a phone sleeps.
class TodayNotifier extends Notifier<DateTime> {
  @override
  DateTime build() {
    final clock = ref.watch(clockProvider);
    Timer? timer;
    void schedule() {
      final now = clock();
      final midnight = DateTime(now.year, now.month, now.day + 1);
      timer = Timer(midnight.difference(now) + const Duration(seconds: 1), () {
        state = dayOf(clock());
        schedule();
      });
    }

    final lifecycle = AppLifecycleListener(
      onResume: () => state = dayOf(clock()),
    );
    schedule();
    ref.onDispose(() {
      timer?.cancel();
      lifecycle.dispose();
    });
    return dayOf(clock());
  }
}

final todayProvider = NotifierProvider<TodayNotifier, DateTime>(
  TodayNotifier.new,
);

/// Bumped after every write; everything read from SQLite reloads from it.
class Revision extends Notifier<int> {
  @override
  int build() => 0;
  void bump() => state++;
}

final revisionProvider = NotifierProvider<Revision, int>(Revision.new);

/// A consistent snapshot of everything stored.
class AppData {
  AppData({
    required this.goal,
    required this.items,
    required this.weights,
    required this.logs,
  });

  final Goal goal;
  final List<ChecklistItem> items;

  /// Oldest first.
  final List<WeightEntry> weights;
  final Map<DateTime, DayLog> logs;

  List<ChecklistItem> get activeItems =>
      items.where((i) => i.archivedOn == null).toList();

  DayLog log(DateTime day) =>
      logs[day] ?? DayLog(day: day, goal: goal, items: items);

  WeightEntry? get latestWeight => weights.isEmpty ? null : weights.last;
  double get currentKg => latestWeight?.kg ?? goal.startKg;

  /// Every plan day up to [today], including ones with no record.
  Iterable<DayLog> planLogsUntil(DateTime today) sync* {
    for (var i = 0; i < goal.totalDays; i++) {
      final day = addDays(goal.startDate, i);
      if (day.isAfter(today)) return;
      yield log(day);
    }
  }

  /// Newest first.
  late final List<Workout> workouts =
      (logs.values.toList()..sort((a, b) => b.day.compareTo(a.day)))
          .expand((l) => l.workouts.reversed)
          .toList();

  late final List<AveragePoint> average = movingAverage(weights);
}

/// Null means there is no plan yet, so onboarding should be shown.
final appDataProvider = FutureProvider<AppData?>((ref) async {
  ref.watch(revisionProvider);
  final goal = await ref.watch(settingsRepoProvider).loadGoal();
  if (goal == null) return null;
  final items = await ref.watch(checklistRepoProvider).all();
  final weights = await ref.watch(weightRepoProvider).all();
  final logs = await ref.watch(dailyRepoProvider).loadAll(goal, items);
  return AppData(goal: goal, items: items, weights: weights, logs: logs);
});

/// For screens behind the root gate, where a plan is known to exist.
final dataProvider = NotifierProvider<LoadedData, AppData>(LoadedData.new);

class LoadedData extends Notifier<AppData> {
  /// Erasing everything removes the plan a moment before the gate takes these
  /// screens away, so they keep the last data for that final frame.
  @override
  AppData build() =>
      ref.watch(appDataProvider).value ??
      stateOrNull ??
      (throw StateError('No plan loaded'));
}

/// Every write in the app goes through here, so nothing can change the
/// database without the screens hearing about it.
class AppActions {
  AppActions(this._ref);
  final Ref _ref;

  Future<T> _write<T>(Future<T> Function() change) async {
    final result = await change();
    _ref.read(revisionProvider.notifier).bump();
    return result;
  }

  SettingsRepository get _settings => _ref.read(settingsRepoProvider);
  WeightRepository get _weights => _ref.read(weightRepoProvider);
  ChecklistRepository get _checklist => _ref.read(checklistRepoProvider);
  WorkoutRepository get _workouts => _ref.read(workoutRepoProvider);
  DailyRepository get _daily => _ref.read(dailyRepoProvider);
  BackupRepository get _backup => _ref.read(backupRepoProvider);

  Future<void> completeOnboarding(Goal g) =>
      _write(() => _settings.completeOnboarding(g));
  Future<void> saveGoal(Goal g) => _write(() => _settings.saveGoal(g));

  Future<void> saveWeight(WeightEntry e, {bool replaceExisting = false}) =>
      _write(() => _weights.save(e, replaceExisting: replaceExisting));
  Future<void> deleteWeight(String id) => _write(() => _weights.delete(id));

  Future<void> saveItem(ChecklistItem i) => _write(() => _checklist.save(i));
  Future<void> reorderItems(List<String> ids) =>
      _write(() => _checklist.reorder(ids));

  /// Flips a tick. When that matches what the records already say, the manual
  /// tick is dropped so the item keeps following the records.
  Future<void> toggle(DayLog log, ChecklistState c) => _write(() {
    final next = !c.done;
    final derived = log.derivedDone(c.item.kind);
    return _checklist.setCheck(
      log.day,
      c.item.id,
      next == derived ? null : next,
    );
  });

  Future<void> saveWorkout(Workout w) => _write(() => _workouts.save(w));
  Future<void> deleteWorkout(String id) => _write(() => _workouts.delete(id));

  Future<void> saveFood(FoodEntry f) => _write(() => _daily.saveFood(f));
  Future<void> deleteFood(String id) => _write(() => _daily.deleteFood(id));
  Future<void> addWater(DateTime day, int ml) =>
      _write(() => _daily.addWater(day, ml));
  Future<void> saveJournal(DateTime day, Journal j) =>
      _write(() => _daily.saveJournal(day, j));

  Future<RestoreResult> restore(BackupData data, RestoreMode mode) =>
      _write(() => _backup.restore(data, mode));
  Future<void> eraseEverything() => _write(_backup.eraseEverything);
}

final actionsProvider = Provider(AppActions.new);
