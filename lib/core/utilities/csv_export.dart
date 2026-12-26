import '../../models/day_log.dart';
import '../../models/goal.dart';
import '../../models/records.dart';
import 'day.dart';
import 'progress.dart';

String _cell(Object? value) {
  if (value == null) return '';
  var text = '$value';
  // A leading = + - @ in typed text would run as a formula in a spreadsheet.
  if (value is String && RegExp(r'^[=+\-@\t\r]').hasMatch(text)) {
    text = "'$text";
  }
  return RegExp('[",\n\r]').hasMatch(text)
      ? '"${text.replaceAll('"', '""')}"'
      : text;
}

String toCsv(List<List<Object?>> rows) =>
    '${rows.map((r) => r.map(_cell).join(',')).join('\r\n')}\r\n';

String weightsCsv(Goal goal, List<WeightEntry> entries) {
  final average = {for (final p in movingAverage(entries)) p.day: p.kg};
  return toCsv([
    ['date', 'weight_kg', 'average_7_day_kg', 'expected_kg', 'note'],
    for (final e in sortedByDay(entries))
      [
        dayKey(e.day),
        e.kg,
        average[e.day]?.toStringAsFixed(2),
        expectedWeight(goal, e.day).toStringAsFixed(2),
        e.note,
      ],
  ]);
}

String dailyCsv(Goal goal, Iterable<DayLog> logs, DateTime today) {
  final sorted = [...logs]..sort((a, b) => a.day.compareTo(b.day));
  return toCsv([
    [
      'date', 'plan_day', 'status', 'checklist_percent', 'weight_kg', //
      'calories', 'protein_g', 'carbs_g', 'fat_g', 'water_ml', 'workouts',
      'energy_1_to_5', 'appetite_1_to_5', 'journal_meals', 'journal_workout',
      'journal_strength', 'journal_problems', 'journal_observations',
      'journal_notes',
    ],
    for (final l in sorted)
      [
        dayKey(l.day),
        goal.contains(l.day) ? goal.dayNumber(l.day) : null,
        l.statusOn(today).label,
        (l.completion * 100).round(),
        l.weight?.kg,
        l.calories.round(),
        l.protein.round(),
        l.carbs.round(),
        l.fat.round(),
        l.waterMl,
        l.workouts.map((w) => w.title).join('; '),
        l.journal.energy,
        l.journal.appetite,
        l.journal.meals,
        l.journal.workout,
        l.journal.strength,
        l.journal.problems,
        l.journal.observations,
        l.journal.notes,
      ],
  ]);
}
