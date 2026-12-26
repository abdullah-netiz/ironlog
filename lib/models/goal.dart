import '../core/constants/defaults.dart';
import '../core/utilities/day.dart';

/// The user's plan: weights, dates and daily targets.
class Goal {
  const Goal({
    required this.startKg,
    required this.targetKg,
    required this.startDate,
    required this.totalDays,
    required this.toleranceKg,
    required this.calorieTarget,
    required this.proteinTarget,
    required this.waterTargetMl,
  });

  factory Goal.defaults() => Goal(
    startKg: Defaults.startKg,
    targetKg: Defaults.targetKg,
    startDate: Defaults.startDate,
    totalDays: Defaults.totalDays,
    toleranceKg: Defaults.toleranceKg,
    calorieTarget: Defaults.calorieTarget,
    proteinTarget: Defaults.proteinTarget,
    waterTargetMl: Defaults.waterTargetMl,
  );

  final double startKg;
  final double targetKg;
  final DateTime startDate;
  final int totalDays;

  /// How far the average may sit from the expected line and still be on track.
  final double toleranceKg;
  final int calorieTarget;
  final int proteinTarget;
  final int waterTargetMl;

  /// The last day that belongs to the plan (day [totalDays]).
  DateTime get lastDay => addDays(startDate, totalDays - 1);

  /// 1 on the start date. Zero or negative before the plan begins.
  int dayNumber(DateTime day) => daysBetween(startDate, day) + 1;

  bool contains(DateTime day) {
    final n = dayNumber(day);
    return n >= 1 && n <= totalDays;
  }

  Goal copyWith({
    double? startKg,
    double? targetKg,
    DateTime? startDate,
    int? totalDays,
    double? toleranceKg,
    int? calorieTarget,
    int? proteinTarget,
    int? waterTargetMl,
  }) => Goal(
    startKg: startKg ?? this.startKg,
    targetKg: targetKg ?? this.targetKg,
    startDate: startDate ?? this.startDate,
    totalDays: totalDays ?? this.totalDays,
    toleranceKg: toleranceKg ?? this.toleranceKg,
    calorieTarget: calorieTarget ?? this.calorieTarget,
    proteinTarget: proteinTarget ?? this.proteinTarget,
    waterTargetMl: waterTargetMl ?? this.waterTargetMl,
  );

  Map<String, String> toSettings() => {
    'start_kg': '$startKg',
    'target_kg': '$targetKg',
    'start_date': dayKey(startDate),
    'total_days': '$totalDays',
    'tolerance_kg': '$toleranceKg',
    'calorie_target': '$calorieTarget',
    'protein_target': '$proteinTarget',
    'water_target_ml': '$waterTargetMl',
  };

  /// Null when onboarding has not stored a plan yet. A single unreadable value
  /// falls back to its default rather than locking the user out of their data.
  static Goal? fromSettings(Map<String, String> s) {
    if (!s.containsKey('start_kg') || !s.containsKey('target_kg')) return null;
    final d = Goal.defaults();
    return Goal(
      startKg: double.tryParse(s['start_kg']!) ?? d.startKg,
      targetKg: double.tryParse(s['target_kg']!) ?? d.targetKg,
      startDate: tryParseDay(s['start_date']) ?? d.startDate,
      totalDays: int.tryParse(s['total_days'] ?? '') ?? d.totalDays,
      toleranceKg: double.tryParse(s['tolerance_kg'] ?? '') ?? d.toleranceKg,
      calorieTarget: int.tryParse(s['calorie_target'] ?? '') ?? d.calorieTarget,
      proteinTarget: int.tryParse(s['protein_target'] ?? '') ?? d.proteinTarget,
      waterTargetMl:
          int.tryParse(s['water_target_ml'] ?? '') ?? d.waterTargetMl,
    );
  }
}
