import 'goal.dart';
import 'records.dart';

enum DayStatus {
  notStarted('Not started'),
  partial('Partially completed'),
  completed('Completed'),
  missed('Missed');

  const DayStatus(this.label);
  final String label;
}

/// One checklist line resolved for a particular day.
class ChecklistState {
  const ChecklistState({
    required this.item,
    required this.done,
    required this.derived,
    this.excused = false,
  });

  final ChecklistItem item;
  final bool done;

  /// True when the tick comes from the day's records, not a manual tap.
  final bool derived;

  /// A logged rest day excuses the workout item.
  final bool excused;

  bool get required => !item.optional && !excused;
}

/// Everything recorded for one calendar day.
class DayLog {
  const DayLog({
    required this.day,
    required this.goal,
    this.items = const [],
    this.checks = const {},
    this.weight,
    this.workouts = const [],
    this.food = const [],
    this.waterMl = 0,
    this.journal = const Journal(),
  });

  final DateTime day;
  final Goal goal;

  /// All checklist items, including ones that do not apply on this day.
  final List<ChecklistItem> items;

  /// Manual ticks by item id. These win over the derived state.
  final Map<String, bool> checks;
  final WeightEntry? weight;
  final List<Workout> workouts;
  final List<FoodEntry> food;
  final int waterMl;
  final Journal journal;

  double get calories => food.fold(0, (s, f) => s + f.calories);
  double get protein => food.fold(0, (s, f) => s + f.protein);
  double get carbs => food.fold(0, (s, f) => s + f.carbs);
  double get fat => food.fold(0, (s, f) => s + f.fat);

  bool get trained => workouts.any((w) => !w.isRest);
  bool get isRestDay => workouts.isNotEmpty && !trained;

  bool derivedDone(ChecklistKind kind) => switch (kind) {
    ChecklistKind.workout => trained,
    ChecklistKind.calories => calories >= goal.calorieTarget,
    ChecklistKind.protein => protein >= goal.proteinTarget,
    ChecklistKind.meals => {
      Meal.breakfast,
      Meal.lunch,
      Meal.dinner,
    }.every((m) => food.any((f) => f.meal == m)),
    ChecklistKind.water => waterMl >= goal.waterTargetMl,
    ChecklistKind.weight => weight != null,
    ChecklistKind.notes => journal.hasText,
    ChecklistKind.custom => false,
  };

  List<ChecklistState> get checklist => [
    for (final item in items)
      if (item.appliesOn(day))
        ChecklistState(
          item: item,
          done: checks[item.id] ?? derivedDone(item.kind),
          derived: !checks.containsKey(item.id) && derivedDone(item.kind),
          excused: item.kind == ChecklistKind.workout && isRestDay,
        ),
  ];

  /// Share of required items done, 0 to 1. Optional items never lower it.
  double get completion {
    final required = checklist.where((c) => c.required).toList();
    if (required.isEmpty) return hasActivity ? 1 : 0;
    return required.where((c) => c.done).length / required.length;
  }

  bool get hasActivity =>
      weight != null ||
      workouts.isNotEmpty ||
      food.isNotEmpty ||
      waterMl > 0 ||
      !journal.isEmpty ||
      checks.values.any((v) => v);

  DayStatus statusOn(DateTime today) {
    if (day.isAfter(today)) return DayStatus.notStarted;
    if (hasActivity) {
      return completion >= 1 ? DayStatus.completed : DayStatus.partial;
    }
    return day.isBefore(today) ? DayStatus.missed : DayStatus.notStarted;
  }
}
