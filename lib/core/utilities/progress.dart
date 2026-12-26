/// Pure progress calculations. No database or UI code, so every rule here is
/// covered directly by unit tests.
library;

import '../../models/day_log.dart';
import '../../models/goal.dart';
import '../../models/records.dart';
import 'day.dart';

/// Readings needed inside a 7-day window before an average is trusted.
const minReadingsForAverage = 3;
const averageWindowDays = 7;

/// Once the newest reading is older than this, a verdict would be out of date.
const staleAfterDays = 10;

/// (current - start) / (target - start) * 100. Not clamped.
double weightProgressPercent(Goal goal, double currentKg) {
  final span = goal.targetKg - goal.startKg;
  if (span == 0) return 0;
  return (currentKg - goal.startKg) / span * 100;
}

/// 0 to 1, for drawing bars.
double clampedFraction(double percent) => (percent / 100).clamp(0.0, 1.0);

/// Full days that have passed since the start, limited to the plan length.
int elapsedDays(Goal goal, DateTime day) =>
    daysBetween(goal.startDate, day).clamp(0, goal.totalDays);

int remainingDays(Goal goal, DateTime day) =>
    goal.totalDays - elapsedDays(goal, day);

/// start + (target - start) * (elapsed / total). Flat outside the plan.
double expectedWeight(Goal goal, DateTime day) =>
    goal.startKg +
    (goal.targetKg - goal.startKg) * elapsedDays(goal, day) / goal.totalDays;

double? _mean(Iterable<double> values) =>
    values.isEmpty ? null : values.reduce((a, b) => a + b) / values.length;

List<WeightEntry> sortedByDay(Iterable<WeightEntry> entries) =>
    [...entries]..sort((a, b) => a.day.compareTo(b.day));

/// Readings in the 7 days ending on [end], inclusive.
List<WeightEntry> readingsInWindow(List<WeightEntry> entries, DateTime end) {
  final first = addDays(end, -(averageWindowDays - 1));
  return entries
      .where((e) => !e.day.isBefore(first) && !e.day.isAfter(end))
      .toList();
}

class AveragePoint {
  const AveragePoint(this.day, this.kg);
  final DateTime day;
  final double kg;
}

/// Trailing 7-day average at each reading that has enough readings behind it.
List<AveragePoint> movingAverage(List<WeightEntry> entries) {
  final sorted = sortedByDay(entries);
  return [
    for (final e in sorted)
      if (readingsInWindow(sorted, e.day) case final w
          when w.length >= minReadingsForAverage)
        AveragePoint(e.day, _mean(w.map((x) => x.kg))!),
  ];
}

enum PaceStatus {
  needsData('Not enough weigh-ins yet'),
  ahead('Ahead of schedule'),
  onTrack('On track'),
  slightlyBehind('Slightly behind'),
  behind('Behind schedule');

  const PaceStatus(this.label);
  final String label;
}

class Pace {
  const Pace(this.status, {this.differenceKg, this.readingsNeeded = 0});
  final PaceStatus status;

  /// Average actual minus expected; positive is ahead.
  final double? differenceKg;
  final int readingsNeeded;
}

/// Compares recent readings with the expected line.
///
/// Uses the mean gap over the last 7 days and at least three readings, because
/// daily weight moves by a kilogram or more from water and food alone. Each
/// reading is compared with the expected weight for its own date, so a rising
/// target does not make a lagging average look behind.
Pace assessPace(Goal goal, List<WeightEntry> entries, DateTime today) {
  final sorted = sortedByDay(
    entries.where((e) => !e.day.isBefore(goal.startDate)),
  );
  if (sorted.isEmpty) {
    return const Pace(
      PaceStatus.needsData,
      readingsNeeded: minReadingsForAverage,
    );
  }
  final latest = sorted.last.day;
  if (daysBetween(latest, today) > staleAfterDays) {
    return const Pace(
      PaceStatus.needsData,
      readingsNeeded: minReadingsForAverage,
    );
  }
  final window = readingsInWindow(sorted, latest);
  if (window.length < minReadingsForAverage) {
    return Pace(
      PaceStatus.needsData,
      readingsNeeded: minReadingsForAverage - window.length,
    );
  }
  final diff = _mean(window.map((e) => e.kg - expectedWeight(goal, e.day)))!;
  return Pace(classifyDifference(diff, goal.toleranceKg), differenceKg: diff);
}

PaceStatus classifyDifference(double diff, double tolerance) {
  // Rounding to grams keeps 0.5 from landing on the wrong side of a 0.5 limit.
  final d = (diff * 1000).round();
  final t = (tolerance * 1000).round();
  if (d > t) return PaceStatus.ahead;
  if (d >= -t) return PaceStatus.onTrack;
  if (d >= -2 * t) return PaceStatus.slightlyBehind;
  return PaceStatus.behind;
}

/// Average of the latest 7 days minus the average of the 7 days before.
/// Null until both weeks have at least two readings.
double? weeklyChange(List<WeightEntry> entries, DateTime today) {
  final now = readingsInWindow(entries, today);
  final before = readingsInWindow(entries, addDays(today, -averageWindowDays));
  if (now.length < 2 || before.length < 2) return null;
  return _mean(now.map((e) => e.kg))! - _mean(before.map((e) => e.kg))!;
}

/// Gain per week since the start. Null in the first week, when a single day's
/// fluctuation would be multiplied into a meaningless rate.
double? averageWeeklyGain(Goal goal, List<WeightEntry> entries) {
  final sorted = sortedByDay(entries);
  if (sorted.isEmpty) return null;
  final days = daysBetween(goal.startDate, sorted.last.day);
  if (days < 7) return null;
  final recent = _mean(
    readingsInWindow(sorted, sorted.last.day).map((e) => e.kg),
  )!;
  return (recent - goal.startKg) / (days / 7);
}

class Streaks {
  const Streaks(this.current, this.best);
  final int current;
  final int best;
}

/// Runs of fully completed days. Today only counts once it is complete, but an
/// unfinished today does not break the run.
Streaks streaks(Iterable<DayLog> logs, DateTime today) {
  final done = {
    for (final l in logs)
      if (l.statusOn(today) == DayStatus.completed) l.day,
  };
  var best = 0;
  for (final day in done) {
    if (done.contains(addDays(day, -1))) continue;
    var n = 1;
    while (done.contains(addDays(day, n))) {
      n++;
    }
    if (n > best) best = n;
  }
  var cursor = done.contains(today) ? today : addDays(today, -1);
  var current = 0;
  while (done.contains(cursor)) {
    current++;
    cursor = addDays(cursor, -1);
  }
  return Streaks(current, best);
}

/// Trained days as a share of the days a workout was due, 0 to 1. Rest days
/// are excused, and today is left out until its workout is logged.
double? workoutCompletion(Iterable<DayLog> logs, DateTime today) {
  var due = 0, done = 0;
  for (final log in logs) {
    if (log.day.isAfter(today)) continue;
    for (final c in log.checklist) {
      if (c.item.kind != ChecklistKind.workout || !c.required) continue;
      if (log.day == today && !c.done) continue;
      due++;
      if (c.done) done++;
    }
  }
  return due == 0 ? null : done / due;
}

class WeekReport {
  const WeekReport({
    required this.number,
    required this.firstDay,
    required this.lastDay,
    required this.averageKg,
    required this.gainKg,
    required this.expectedKg,
    required this.differenceKg,
    required this.completion,
    required this.workouts,
    required this.readings,
  });

  final int number;
  final DateTime firstDay;
  final DateTime lastDay;
  final double? averageKg;

  /// Change from the previous week's average; week 1 compares with the start.
  final double? gainKg;

  /// Expected weight averaged over the same dates as the readings, or at the
  /// middle of the week when there are none.
  final double expectedKg;
  final double? differenceKg;
  final double completion;
  final int workouts;
  final int readings;
}

/// One report per plan week that has begun, oldest first.
List<WeekReport> weeklyReports(
  Goal goal,
  List<WeightEntry> entries,
  Map<DateTime, DayLog> logs,
  DateTime today,
) {
  final reports = <WeekReport>[];
  double? previous = goal.startKg;
  for (var offset = 0; offset < goal.totalDays; offset += 7) {
    final first = addDays(goal.startDate, offset);
    if (first.isAfter(today)) break;
    final length = (goal.totalDays - offset).clamp(1, 7);
    final last = addDays(first, length - 1);
    final readings = entries
        .where((e) => !e.day.isBefore(first) && !e.day.isAfter(last))
        .toList();
    final average = _mean(readings.map((e) => e.kg));
    final expected =
        _mean(readings.map((e) => expectedWeight(goal, e.day))) ??
        expectedWeight(goal, addDays(first, length ~/ 2));
    final past = [
      for (var i = 0; i < length; i++)
        if (!addDays(first, i).isAfter(today)) addDays(first, i),
    ];
    reports.add(
      WeekReport(
        number: offset ~/ 7 + 1,
        firstDay: first,
        lastDay: last,
        averageKg: average,
        gainKg: average == null || previous == null ? null : average - previous,
        expectedKg: expected,
        differenceKg: average == null ? null : average - expected,
        completion: _mean(past.map((d) => logs[d]?.completion ?? 0.0))!,
        workouts: past
            .expand((d) => logs[d]?.workouts ?? const <Workout>[])
            .where((w) => !w.isRest)
            .length,
        readings: readings.length,
      ),
    );
    previous = average;
  }
  return reports;
}
