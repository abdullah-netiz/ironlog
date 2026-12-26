import '../core/utilities/day.dart';

class WeightEntry {
  const WeightEntry({
    required this.id,
    required this.day,
    required this.kg,
    this.note = '',
  });

  final String id;
  final DateTime day;
  final double kg;
  final String note;

  Map<String, Object?> toRow() => {
    'id': id,
    'date': dayKey(day),
    'kg': kg,
    'note': note,
  };

  factory WeightEntry.fromRow(Map<String, Object?> r) => WeightEntry(
    id: r['id']! as String,
    day: parseDay(r['date']! as String),
    kg: (r['kg']! as num).toDouble(),
    note: r['note'] as String? ?? '',
  );
}

/// What a checklist item measures. Everything except [custom] can tick itself
/// from the day's records.
enum ChecklistKind {
  workout,
  calories,
  protein,
  meals,
  water,
  weight,
  notes,
  custom;

  static ChecklistKind parse(String? v) =>
      values.firstWhere((k) => k.name == v, orElse: () => custom);
}

class ChecklistItem {
  const ChecklistItem({
    required this.id,
    required this.title,
    required this.kind,
    this.optional = false,
    this.weekdays = allWeekdays,
    this.activeFrom,
    this.archivedOn,
    this.sortOrder = 0,
  });

  static const allWeekdays = {1, 2, 3, 4, 5, 6, 7};

  final String id;
  final String title;
  final ChecklistKind kind;
  final bool optional;

  /// ISO weekdays (Monday = 1) on which this item applies.
  final Set<int> weekdays;

  /// Items only count from the day they were added until the day they were
  /// removed, so editing the list never rewrites past days.
  final DateTime? activeFrom;
  final DateTime? archivedOn;
  final int sortOrder;

  bool appliesOn(DateTime day) {
    if (!weekdays.contains(day.weekday)) return false;
    if (activeFrom != null && day.isBefore(activeFrom!)) return false;
    if (archivedOn != null && !day.isBefore(archivedOn!)) return false;
    return true;
  }

  ChecklistItem copyWith({
    String? title,
    bool? optional,
    Set<int>? weekdays,
    DateTime? archivedOn,
    int? sortOrder,
  }) => ChecklistItem(
    id: id,
    title: title ?? this.title,
    kind: kind,
    optional: optional ?? this.optional,
    weekdays: weekdays ?? this.weekdays,
    activeFrom: activeFrom,
    archivedOn: archivedOn ?? this.archivedOn,
    sortOrder: sortOrder ?? this.sortOrder,
  );

  Map<String, Object?> toRow() => {
    'id': id,
    'title': title,
    'kind': kind.name,
    'optional': optional ? 1 : 0,
    'weekdays': (weekdays.toList()..sort()).join(),
    'active_from': activeFrom == null ? null : dayKey(activeFrom!),
    'archived_on': archivedOn == null ? null : dayKey(archivedOn!),
    'sort_order': sortOrder,
  };

  factory ChecklistItem.fromRow(Map<String, Object?> r) => ChecklistItem(
    id: r['id']! as String,
    title: r['title']! as String,
    kind: ChecklistKind.parse(r['kind'] as String?),
    optional: r['optional'] == 1,
    weekdays: (r['weekdays']! as String).split('').map(int.parse).toSet(),
    activeFrom: tryParseDay(r['active_from'] as String?),
    archivedOn: tryParseDay(r['archived_on'] as String?),
    sortOrder: r['sort_order']! as int,
  );
}

enum WorkoutCategory {
  push('Push'),
  pull('Pull'),
  legs('Legs'),
  upper('Upper body'),
  lower('Lower body'),
  full('Full body'),
  cardio('Cardio'),
  rest('Rest'),
  custom('Custom');

  const WorkoutCategory(this.label);
  final String label;

  static WorkoutCategory parse(String? v) =>
      values.firstWhere((c) => c.name == v, orElse: () => custom);
}

class Exercise {
  const Exercise({
    required this.id,
    required this.name,
    this.sets,
    this.reps,
    this.kg,
    this.note = '',
  });

  final String id;
  final String name;
  final int? sets;
  final int? reps;
  final double? kg;
  final String note;

  Map<String, Object?> toRow(String workoutId, int order) => {
    'id': id,
    'workout_id': workoutId,
    'name': name,
    'sets': sets,
    'reps': reps,
    'kg': kg,
    'note': note,
    'sort_order': order,
  };

  factory Exercise.fromRow(Map<String, Object?> r) => Exercise(
    id: r['id']! as String,
    name: r['name']! as String,
    sets: r['sets'] as int?,
    reps: r['reps'] as int?,
    kg: (r['kg'] as num?)?.toDouble(),
    note: r['note'] as String? ?? '',
  );
}

class Workout {
  const Workout({
    required this.id,
    required this.day,
    required this.category,
    this.customName = '',
    this.minutes,
    this.note = '',
    this.exercises = const [],
  });

  final String id;
  final DateTime day;
  final WorkoutCategory category;
  final String customName;
  final int? minutes;
  final String note;
  final List<Exercise> exercises;

  bool get isRest => category == WorkoutCategory.rest;

  String get title =>
      category == WorkoutCategory.custom && customName.isNotEmpty
      ? customName
      : category.label;

  Map<String, Object?> toRow() => {
    'id': id,
    'date': dayKey(day),
    'category': category.name,
    'custom_name': customName,
    'minutes': minutes,
    'note': note,
  };

  factory Workout.fromRow(Map<String, Object?> r, List<Exercise> exercises) =>
      Workout(
        id: r['id']! as String,
        day: parseDay(r['date']! as String),
        category: WorkoutCategory.parse(r['category'] as String?),
        customName: r['custom_name'] as String? ?? '',
        minutes: r['minutes'] as int?,
        note: r['note'] as String? ?? '',
        exercises: exercises,
      );
}

/// The most recent earlier performance of an exercise.
class PreviousPerformance {
  const PreviousPerformance(this.day, this.exercise);
  final DateTime day;
  final Exercise exercise;
}

enum Meal {
  breakfast('Breakfast'),
  lunch('Lunch'),
  dinner('Dinner'),
  snacks('Snacks');

  const Meal(this.label);
  final String label;

  static Meal parse(String? v) =>
      values.firstWhere((m) => m.name == v, orElse: () => snacks);
}

class FoodEntry {
  const FoodEntry({
    required this.id,
    required this.day,
    required this.meal,
    required this.name,
    this.calories = 0,
    this.protein = 0,
    this.carbs = 0,
    this.fat = 0,
  });

  final String id;
  final DateTime day;
  final Meal meal;
  final String name;
  final double calories;
  final double protein;
  final double carbs;
  final double fat;

  Map<String, Object?> toRow() => {
    'id': id,
    'date': dayKey(day),
    'meal': meal.name,
    'name': name,
    'calories': calories,
    'protein': protein,
    'carbs': carbs,
    'fat': fat,
  };

  factory FoodEntry.fromRow(Map<String, Object?> r) => FoodEntry(
    id: r['id']! as String,
    day: parseDay(r['date']! as String),
    meal: Meal.parse(r['meal'] as String?),
    name: r['name']! as String,
    calories: (r['calories']! as num).toDouble(),
    protein: (r['protein']! as num).toDouble(),
    carbs: (r['carbs']! as num).toDouble(),
    fat: (r['fat']! as num).toDouble(),
  );
}

class Journal {
  const Journal({
    this.meals = '',
    this.workout = '',
    this.strength = '',
    this.problems = '',
    this.observations = '',
    this.notes = '',
    this.energy,
    this.appetite,
  });

  final String meals;
  final String workout;
  final String strength;
  final String problems;
  final String observations;
  final String notes;

  /// 1 (very low) to 5 (very high); null when not rated.
  final int? energy;
  final int? appetite;

  bool get hasText => [
    meals,
    workout,
    strength,
    problems,
    observations,
    notes,
  ].any((t) => t.trim().isNotEmpty);

  bool get isEmpty => !hasText && energy == null && appetite == null;

  Map<String, Object?> toRow(DateTime day) => {
    'date': dayKey(day),
    'meals': meals,
    'workout': workout,
    'strength': strength,
    'problems': problems,
    'observations': observations,
    'notes': notes,
    'energy': energy,
    'appetite': appetite,
  };

  factory Journal.fromRow(Map<String, Object?> r) => Journal(
    meals: r['meals'] as String? ?? '',
    workout: r['workout'] as String? ?? '',
    strength: r['strength'] as String? ?? '',
    problems: r['problems'] as String? ?? '',
    observations: r['observations'] as String? ?? '',
    notes: r['notes'] as String? ?? '',
    energy: r['energy'] as int?,
    appetite: r['appetite'] as int?,
  );
}
