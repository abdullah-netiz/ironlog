import 'package:flutter_test/flutter_test.dart';
import 'package:ironlog/core/utilities/day.dart';
import 'package:ironlog/core/utilities/progress.dart';
import 'package:ironlog/models/day_log.dart';
import 'package:ironlog/models/goal.dart';
import 'package:ironlog/models/records.dart';

final goal = Goal.defaults();
final start = goal.startDate;
DateTime d(int offset) => addDays(start, offset);
WeightEntry w(int offset, double kg) =>
    WeightEntry(id: 'w$offset', day: d(offset), kg: kg);

const task = ChecklistItem(id: 't', title: 'Task', kind: ChecklistKind.custom);
const workoutItem = ChecklistItem(
  id: 'wo',
  title: 'Workout',
  kind: ChecklistKind.workout,
);

DayLog done(int offset) => DayLog(
  day: d(offset),
  goal: goal,
  items: const [task],
  checks: const {'t': true},
);

void main() {
  group('days', () {
    test('counts calendar days across daylight saving and leap years', () {
      expect(daysBetween(makeDay(2027, 3, 1), makeDay(2027, 4, 1)), 31);
      expect(daysBetween(makeDay(2028, 2, 28), makeDay(2028, 3, 1)), 2);
      expect(addDays(makeDay(2026, 12, 31), 1), makeDay(2027, 1, 1));
      expect(
        daysBetween(DateTime(2027, 3, 28, 23), DateTime(2027, 3, 29, 1)),
        1,
      );
    });

    test('rejects dates that do not exist', () {
      expect(tryParseDay('2026-12-27'), makeDay(2026, 12, 27));
      expect(tryParseDay('2027-02-30'), isNull);
      expect(tryParseDay('27-12-2026'), isNull);
      expect(tryParseDay(null), isNull);
    });

    test('the plan runs from 27 Dec 2026 to 26 Mar 2027', () {
      expect(goal.dayNumber(start), 1);
      expect(goal.lastDay, makeDay(2027, 3, 26));
      expect(goal.dayNumber(goal.lastDay), 90);
      expect(goal.contains(d(-1)), isFalse);
      expect(goal.contains(d(90)), isFalse);
    });
  });

  group('weight progress', () {
    test('matches the example in the brief', () {
      expect(weightProgressPercent(goal, 62), closeTo(20, 1e-9));
    });

    test('clamps only for drawing', () {
      expect(weightProgressPercent(goal, 58), closeTo(-20, 1e-9));
      expect(clampedFraction(weightProgressPercent(goal, 58)), 0);
      expect(weightProgressPercent(goal, 72), closeTo(120, 1e-9));
      expect(clampedFraction(weightProgressPercent(goal, 72)), 1);
    });

    test('survives a zero span', () {
      expect(weightProgressPercent(goal.copyWith(targetKg: 60), 61), 0);
    });
  });

  group('expected weight', () {
    test('follows the line and stays flat outside the plan', () {
      expect(expectedWeight(goal, start), 60);
      expect(expectedWeight(goal, d(45)), closeTo(65, 1e-9));
      expect(expectedWeight(goal, d(90)), closeTo(70, 1e-9));
      expect(expectedWeight(goal, d(-5)), 60);
      expect(expectedWeight(goal, d(200)), 70);
    });

    test('elapsed and remaining days always add up', () {
      for (final offset in [-3, 0, 1, 45, 89, 90, 120]) {
        expect(
          elapsedDays(goal, d(offset)) + remainingDays(goal, d(offset)),
          90,
        );
      }
      expect(elapsedDays(goal, start), 0);
    });
  });

  group('moving average', () {
    test('needs three readings within seven days', () {
      expect(movingAverage([w(0, 60), w(1, 61)]), isEmpty);
      final points = movingAverage([w(0, 60), w(2, 61), w(6, 62)]);
      expect(points, hasLength(1));
      expect(points.single.day, d(6));
      expect(points.single.kg, closeTo(61, 1e-9));
    });

    test('drops readings older than the window, whatever the input order', () {
      final points = movingAverage([w(8, 64), w(0, 50), w(7, 63), w(6, 62)]);
      expect(points.last.kg, closeTo(63, 1e-9));
    });
  });

  group('pace', () {
    test('gives no verdict from one or two readings', () {
      expect(assessPace(goal, [], d(3)).status, PaceStatus.needsData);
      final one = assessPace(goal, [w(3, 50)], d(3));
      expect(one.status, PaceStatus.needsData);
      expect(one.readingsNeeded, 2);
    });

    test('gives no verdict from old readings', () {
      final old = [w(0, 60), w(1, 60), w(2, 60)];
      expect(assessPace(goal, old, d(12)).status, PaceStatus.onTrack);
      expect(assessPace(goal, old, d(13)).status, PaceStatus.needsData);
    });

    test('one odd reading does not change an on-track verdict', () {
      final readings = [
        for (final i in [14, 15, 16, 17, 18, 19])
          w(i, expectedWeight(goal, d(i))),
        w(20, expectedWeight(goal, d(20)) - 2),
      ];
      expect(assessPace(goal, readings, d(20)).status, PaceStatus.onTrack);
    });

    test('being exactly on the line has no built-in lag', () {
      final readings = [
        for (final i in [30, 32, 34, 36]) w(i, expectedWeight(goal, d(i))),
      ];
      expect(assessPace(goal, readings, d(36)).differenceKg, closeTo(0, 1e-9));
    });

    test('band edges use the tolerance', () {
      expect(classifyDifference(0.51, 0.5), PaceStatus.ahead);
      expect(classifyDifference(0.5, 0.5), PaceStatus.onTrack);
      expect(classifyDifference(-0.5, 0.5), PaceStatus.onTrack);
      expect(classifyDifference(-0.51, 0.5), PaceStatus.slightlyBehind);
      expect(classifyDifference(-1.0, 0.5), PaceStatus.slightlyBehind);
      expect(classifyDifference(-1.01, 0.5), PaceStatus.behind);
      expect(classifyDifference(-1.0, 1), PaceStatus.onTrack);
    });
  });

  group('rates', () {
    test('weekly change compares two weekly averages', () {
      final e = [w(0, 60), w(3, 60.4), w(7, 60.8), w(10, 61.2)];
      expect(weeklyChange(e, d(13)), closeTo(0.8, 1e-9));
      expect(weeklyChange(e.take(3).toList(), d(13)), isNull);
    });

    test('average weekly gain waits for the first full week', () {
      expect(averageWeeklyGain(goal, [w(3, 61)]), isNull);
      expect(averageWeeklyGain(goal, [w(14, 61.5)]), closeTo(0.75, 1e-9));
    });
  });

  group('checklist', () {
    test('optional items never lower completion', () {
      final log = DayLog(
        day: d(0),
        goal: goal,
        items: const [
          task,
          ChecklistItem(
            id: 'o',
            title: 'Extra',
            kind: ChecklistKind.custom,
            optional: true,
          ),
        ],
        checks: const {'t': true},
      );
      expect(log.completion, 1);
      expect(log.statusOn(d(0)), DayStatus.completed);
    });

    test('weight only counts on scheduled weekdays', () {
      const item = ChecklistItem(
        id: 'kg',
        title: 'Weigh',
        kind: ChecklistKind.weight,
        weekdays: {1},
      );
      // 27 Dec 2026 is a Sunday.
      expect(
        DayLog(day: d(0), goal: goal, items: const [item]).checklist,
        isEmpty,
      );
      expect(
        DayLog(day: d(1), goal: goal, items: const [item]).checklist,
        hasLength(1),
      );
    });

    test('a removed item stays on days before its removal', () {
      final item = ChecklistItem(
        id: 'x',
        title: 'Old',
        kind: ChecklistKind.custom,
        archivedOn: d(5),
      );
      expect(item.appliesOn(d(4)), isTrue);
      expect(item.appliesOn(d(5)), isFalse);
    });

    test('ticks follow the records, and a manual tick wins', () {
      final food = [
        FoodEntry(
          id: 'f',
          day: d(0),
          meal: Meal.lunch,
          name: 'Rice',
          calories: goal.calorieTarget.toDouble(),
        ),
      ];
      const item = ChecklistItem(
        id: 'c',
        title: 'Calories',
        kind: ChecklistKind.calories,
      );
      final auto = DayLog(
        day: d(0),
        goal: goal,
        items: const [item],
        food: food,
      );
      expect(auto.checklist.single.done, isTrue);
      expect(auto.checklist.single.derived, isTrue);
      final manual = DayLog(
        day: d(0),
        goal: goal,
        items: const [item],
        food: food,
        checks: const {'c': false},
      );
      expect(manual.checklist.single.done, isFalse);
    });

    test('statuses', () {
      const items = [task, workoutItem];
      DayLog log(int o, [Map<String, bool> checks = const {}]) =>
          DayLog(day: d(o), goal: goal, items: items, checks: checks);
      expect(log(0).statusOn(d(0)), DayStatus.notStarted);
      expect(log(0).statusOn(d(1)), DayStatus.missed);
      expect(log(2).statusOn(d(1)), DayStatus.notStarted);
      expect(log(0, {'t': true}).statusOn(d(1)), DayStatus.partial);
      expect(
        log(0, {'t': true, 'wo': true}).statusOn(d(1)),
        DayStatus.completed,
      );
    });

    test('a rest day excuses the workout', () {
      final rest = DayLog(
        day: d(0),
        goal: goal,
        items: const [task, workoutItem], //
        checks: const {'t': true},
        workouts: [Workout(id: 'r', day: d(0), category: WorkoutCategory.rest)],
      );
      expect(rest.completion, 1);
      expect(workoutCompletion([rest], d(1)), isNull);
    });
  });

  group('streaks', () {
    test('an unfinished today does not break the run', () {
      final s = streaks([done(0), done(1), done(2)], d(3));
      expect((s.current, s.best), (3, 3));
    });

    test('a gap ends the current run but keeps the best', () {
      final s = streaks([done(0), done(1), done(2), done(4)], d(4));
      expect((s.current, s.best), (1, 3));
      expect(streaks([done(0)], d(5)).current, 0);
    });
  });

  test('workout completion leaves today out until it is done', () {
    DayLog log(int o, bool trained) => DayLog(
      day: d(o),
      goal: goal,
      items: const [workoutItem],
      workouts: [
        if (trained)
          Workout(id: '$o', day: d(o), category: WorkoutCategory.push),
      ],
    );
    expect(
      workoutCompletion([log(0, true), log(1, false), log(2, false)], d(2)),
      0.5,
    );
  });

  group('weekly reports', () {
    test('covers started weeks only, with no invented numbers', () {
      expect(weeklyReports(goal, [], {}, d(-1)), isEmpty);
      final r = weeklyReports(goal, [], {}, d(7));
      expect(r, hasLength(2));
      expect(r.first.averageKg, isNull);
      expect(r.first.gainKg, isNull);
      expect(r.first.completion, 0);
    });

    test('compares averages week to week', () {
      final r = weeklyReports(
        goal,
        [w(0, 60), w(2, 60.4), w(8, 61)],
        {d(0): done(0)},
        d(9),
      );
      expect(r[0].averageKg, closeTo(60.2, 1e-9));
      expect(r[0].gainKg, closeTo(0.2, 1e-9));
      expect(r[1].gainKg, closeTo(0.8, 1e-9));
      expect(r[0].expectedKg, closeTo(60 + 10 / 90, 1e-9));
      expect(r[0].completion, closeTo(1 / 7, 1e-9));
    });

    test('the last week of a 90-day plan has six days', () {
      final r = weeklyReports(goal, [], {}, d(89));
      expect(r, hasLength(13));
      expect(r.last.lastDay, goal.lastDay);
    });
  });
}
