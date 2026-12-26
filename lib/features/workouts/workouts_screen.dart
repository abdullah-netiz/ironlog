import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utilities/progress.dart';
import '../../core/utilities/format.dart';
import '../../models/records.dart';
import '../../providers/app_data.dart';
import '../../shared/widgets/basics.dart';
import '../shell/back_to_log.dart';
import 'workout_editor.dart';
import 'workout_widgets.dart';

class WorkoutsScreen extends ConsumerStatefulWidget {
  const WorkoutsScreen({super.key});

  @override
  ConsumerState<WorkoutsScreen> createState() => _WorkoutsScreenState();
}

class _WorkoutsScreenState extends ConsumerState<WorkoutsScreen> {
  static const _pageSize = 30;
  WorkoutCategory? _filter;
  int _shown = _pageSize;

  @override
  Widget build(BuildContext context) {
    final data = ref.watch(dataProvider);
    final today = ref.watch(todayProvider);
    void add() => openWorkoutEditor(context, day: today);

    final all = data.workouts;
    final used = {for (final w in all) w.category};
    final filter = used.contains(_filter) ? _filter : null;
    final list = [
      for (final w in all)
        if (filter == null || w.category == filter) w,
    ];
    final trained = all.where((w) => !w.isRest).toList();
    final rate = workoutCompletion(data.planLogsUntil(today), today);

    return PageFrame(
      title: 'Workouts',
      leading: backToLog(context),
      actions: [
        FilledButton.icon(
          onPressed: add,
          icon: const Icon(Icons.add_rounded, size: 18),
          label: const Text('New workout'),
        ),
      ],
      floatingAction: FloatingActionButton.extended(
        onPressed: add,
        icon: const Icon(Icons.add_rounded),
        label: const Text('New workout'),
      ),
      children: [
        if (all.isEmpty)
          AppCard(
            child: EmptyState(
              icon: Icons.fitness_center_rounded,
              title: 'No workouts yet',
              message:
                  'Log a session with its exercises. Next time you do the same lift, your last numbers appear beside it.',
              action: FilledButton(
                onPressed: add,
                child: const Text('Log first workout'),
              ),
            ),
          )
        else ...[
          AppCard(
            child: AutoGrid(
              minWidth: 130,
              maxColumns: 3,
              children: [
                Stat(label: 'Total workouts', value: '${trained.length}'),
                Stat(
                  label: 'Last 7 days',
                  value:
                      '${trained.where((w) => today.difference(w.day).inDays < 7).length}',
                ),
                Stat(
                  label: 'Planned workouts done',
                  value: rate == null ? '–' : Fmt.percent(rate),
                ),
              ],
            ),
          ),
          const SizedBox(height: Insets.l),
          if (used.length > 1) ...[
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ChoiceChip(
                  label: const Text('All'),
                  selected: filter == null,
                  onSelected: (_) => setState(() => _filter = null),
                ),
                for (final c in WorkoutCategory.values.where(used.contains))
                  ChoiceChip(
                    label: Text(c.label),
                    selected: filter == c,
                    onSelected: (_) => setState(() => _filter = c),
                  ),
              ],
            ),
            const SizedBox(height: Insets.l),
          ],
          for (final w in list.take(_shown))
            Padding(
              padding: const EdgeInsets.only(bottom: Insets.m),
              child: AppCard(
                padding: const EdgeInsets.fromLTRB(20, 14, 12, 16),
                child: WorkoutSummary(workout: w, showDate: true),
              ),
            ),
          if (list.length > _shown)
            OutlinedButton(
              onPressed: () => setState(() => _shown += _pageSize),
              child: Text(
                'Show ${(list.length - _shown).clamp(1, _pageSize)} more',
              ),
            ),
        ],
      ],
    );
  }
}
