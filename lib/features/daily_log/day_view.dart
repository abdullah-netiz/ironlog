import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utilities/format.dart';
import '../../core/utilities/progress.dart';
import '../../models/day_log.dart';
import '../../models/goal.dart';
import '../../providers/app_data.dart';
import '../../shared/components/feedback.dart';
import '../../shared/widgets/basics.dart';
import '../nutrition/nutrition_widgets.dart';
import '../weight_tracking/weight_form.dart';
import '../workouts/workout_widgets.dart';
import 'journal_editor.dart';

String dayTitle(Goal goal, DateTime day) {
  final n = goal.dayNumber(day);
  if (n < 1) return 'Before the plan';
  if (n > goal.totalDays) return 'After the plan';
  return 'Day $n of ${goal.totalDays}';
}

/// The complete record for one day. Used by the Log tab, the day page and the
/// calendar's side pane.
class DayView extends ConsumerWidget {
  const DayView({super.key, required this.day});
  final DateTime day;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(dataProvider);
    final today = ref.watch(todayProvider);
    final log = data.log(day);
    final future = day.isAfter(today);

    final checklist = _ChecklistCard(log: log, locked: future);
    final weight = _WeightCard(log: log, locked: future);
    final workouts = DayWorkoutsCard(log: log, locked: future);
    final nutrition = DayNutritionCard(log: log, locked: future);
    final journal = JournalEditor(
      key: ValueKey(('journal', day)),
      day: day,
      journal: log.journal,
    );

    const gap = SizedBox(height: Insets.m);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (future) ...[
          const _Notice(
            'This day has not arrived yet. You can write journal notes for it now; everything else opens on the day.',
          ),
          gap,
        ],
        LayoutBuilder(
          builder: (context, box) {
            if (box.maxWidth < 860) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  checklist, gap, weight, gap, nutrition, gap, workouts, gap, //
                  journal,
                ],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [checklist, gap, weight, gap, nutrition],
                  ),
                ),
                const SizedBox(width: Insets.m),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [workouts, gap, journal],
                  ),
                ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: context.colors.raised,
      borderRadius: BorderRadius.circular(Radii.control),
    ),
    child: Row(
      children: [
        const Icon(Icons.schedule_rounded, size: 18),
        const SizedBox(width: 10),
        Expanded(child: Text(text, style: context.text.bodyMedium)),
      ],
    ),
  );
}

class _ChecklistCard extends ConsumerWidget {
  const _ChecklistCard({required this.log, required this.locked});
  final DayLog log;
  final bool locked;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = log.checklist;
    final status = log.statusOn(ref.watch(todayProvider));
    final required = list.where((c) => c.required);
    return SectionCard(
      title: 'Checklist',
      subtitle: required.isEmpty
          ? 'Nothing required today'
          : '${required.where((c) => c.done).length} of ${required.length} required tasks done',
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          StatusMark(status),
          const SizedBox(width: 6),
          Text(Fmt.percent(log.completion), style: context.text.titleMedium),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ProgressBar(log.completion),
          const SizedBox(height: Insets.s),
          if (list.isEmpty)
            const EmptyState(
              icon: Icons.checklist_rounded,
              title: 'No tasks for this day',
              message: 'Add checklist items in Settings.',
            ),
          for (final item in list)
            _CheckRow(
              state: item,
              onTap: locked || item.excused
                  ? null
                  : () {
                      HapticFeedback.selectionClick();
                      guard(
                        context,
                        () => ref.read(actionsProvider).toggle(log, item),
                      );
                    },
            ),
        ],
      ),
    );
  }
}

class _CheckRow extends StatelessWidget {
  const _CheckRow({required this.state, required this.onTap});
  final ChecklistState state;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final caption = state.excused
        ? 'Rest day, not counted'
        : state.derived
        ? 'Ticked from your records'
        : state.item.optional
        ? 'Optional'
        : null;
    return Semantics(
      checked: state.done,
      enabled: onTap != null,
      child: InkWell(
        borderRadius: BorderRadius.circular(Radii.control),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
            child: LayoutBuilder(
              builder: (context, box) => Row(
                children: [
                  AnimatedContainer(
                    duration: context.reduceMotion
                        ? Duration.zero
                        : const Duration(milliseconds: 140),
                    curve: Curves.easeOut,
                    width: 22,
                    height: 22,
                    decoration: BoxDecoration(
                      color: state.done ? c.accent : Colors.transparent,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                        color: state.done ? c.accent : c.faint,
                        width: 1.5,
                      ),
                    ),
                    child: state.done
                        ? Icon(Icons.check_rounded, size: 16, color: c.onAccent)
                        : null,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text(
                      state.item.title,
                      style: context.text.bodyLarge!.copyWith(
                        height: 1.3,
                        color: state.excused || onTap == null
                            ? c.muted
                            : c.text,
                      ),
                    ),
                  ),
                  if (caption != null)
                    // Takes only the room it needs, but never most of the row.
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: box.maxWidth * 0.48,
                      ),
                      child: Padding(
                        padding: const EdgeInsets.only(left: 10),
                        child: Text(
                          caption,
                          textAlign: TextAlign.end,
                          style: context.text.bodySmall,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _WeightCard extends ConsumerWidget {
  const _WeightCard({required this.log, required this.locked});
  final DayLog log;
  final bool locked;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final w = log.weight;
    final expected = expectedWeight(log.goal, log.day);
    return SectionCard(
      title: 'Weight',
      subtitle: 'Plan expects ${Fmt.kg1(expected)} kg',
      trailing: locked
          ? null
          : OutlinedButton(
              onPressed: () =>
                  showWeightForm(context, ref, entry: w, day: log.day),
              child: Text(w == null ? 'Log weight' : 'Edit'),
            ),
      child: w == null
          ? Text(
              'No weigh-in for this day.',
              style: context.text.bodyMedium!.copyWith(
                color: context.colors.muted,
              ),
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(Fmt.kg(w.kg), style: context.text.displaySmall),
                Text(' kg', style: context.text.bodyMedium),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    w.note,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.bodySmall,
                  ),
                ),
              ],
            ),
    );
  }
}
