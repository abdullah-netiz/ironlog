import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utilities/format.dart';
import '../../models/day_log.dart';
import '../../models/records.dart';
import '../../providers/app_data.dart';
import '../../shared/components/feedback.dart';
import '../../shared/widgets/basics.dart';
import 'workout_editor.dart';

IconData workoutIcon(WorkoutCategory c) => switch (c) {
  WorkoutCategory.cardio => Icons.directions_run_rounded,
  WorkoutCategory.rest => Icons.bedtime_outlined,
  _ => Icons.fitness_center_rounded,
};

class WorkoutSummary extends ConsumerWidget {
  const WorkoutSummary({
    super.key,
    required this.workout,
    this.showDate = false,
  });
  final Workout workout;
  final bool showDate;

  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    final yes = await confirm(
      context,
      title: 'Delete this workout?',
      message: workout.exercises.isEmpty
          ? '${workout.title} on ${Fmt.fullDate(workout.day)} will be removed.'
          : '${workout.title} on ${Fmt.fullDate(workout.day)} and its '
                '${workout.exercises.length == 1 ? 'exercise' : '${workout.exercises.length} exercises'} will be removed.',
      action: 'Delete workout',
    );
    if (yes && context.mounted) {
      await guard(
        context,
        () => ref.read(actionsProvider).deleteWorkout(workout.id),
        success: 'Workout deleted',
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final facts = [
      if (showDate) Fmt.fullDate(workout.day),
      if (workout.minutes != null) '${workout.minutes} min',
      if (workout.exercises.isNotEmpty)
        workout.exercises.length == 1
            ? '1 exercise'
            : '${workout.exercises.length} exercises',
    ].join(', ');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(workoutIcon(workout.category), size: 20, color: c.text),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    workout.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.titleMedium,
                  ),
                  if (facts.isNotEmpty)
                    Text(facts, style: context.text.bodySmall),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Edit workout',
              onPressed: () => openWorkoutEditor(
                context,
                workout: workout,
                day: workout.day,
              ),
              icon: const Icon(Icons.edit_outlined, size: 18),
            ),
            IconButton(
              tooltip: 'Delete workout',
              onPressed: () => _delete(context, ref),
              icon: const Icon(Icons.delete_outline_rounded, size: 18),
            ),
          ],
        ),
        for (final e in workout.exercises)
          Padding(
            padding: const EdgeInsets.only(left: 32, top: 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(e.name, style: context.text.bodyMedium),
                      if (e.note.isNotEmpty)
                        Text(e.note, style: context.text.bodySmall),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  describeSets(e),
                  style: context.text.bodyMedium!.copyWith(color: c.muted),
                ),
              ],
            ),
          ),
        if (workout.note.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(left: 32, top: 8),
            child: Text(workout.note, style: context.text.bodySmall),
          ),
      ],
    );
  }
}

class DayWorkoutsCard extends ConsumerWidget {
  const DayWorkoutsCard({super.key, required this.log, required this.locked});
  final DayLog log;
  final bool locked;

  @override
  Widget build(BuildContext context, WidgetRef ref) => SectionCard(
    title: 'Workout',
    trailing: locked
        ? null
        : OutlinedButton(
            onPressed: () => openWorkoutEditor(context, day: log.day),
            child: const Text('Add workout'),
          ),
    child: log.workouts.isEmpty
        ? Text(
            'No workout for this day. Log a rest day to excuse it.',
            style: context.text.bodyMedium!.copyWith(
              color: context.colors.muted,
            ),
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (i, w) in log.workouts.indexed) ...[
                if (i > 0)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 12),
                    child: Divider(),
                  ),
                WorkoutSummary(workout: w),
              ],
            ],
          ),
  );
}
