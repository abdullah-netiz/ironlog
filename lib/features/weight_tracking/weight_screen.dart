import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utilities/day.dart';
import '../../core/utilities/format.dart';
import '../../core/utilities/progress.dart';
import '../../models/records.dart';
import '../../providers/app_data.dart';
import '../../shared/components/feedback.dart';
import '../../shared/widgets/basics.dart';
import '../../shared/widgets/weight_chart.dart';
import '../shell/back_to_log.dart';
import 'weight_form.dart';

class WeightScreen extends ConsumerWidget {
  const WeightScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(dataProvider);
    final today = ref.watch(todayProvider);
    final goal = data.goal;
    final weights = data.weights;
    void add() => showWeightForm(context, ref, day: today);

    return PageFrame(
      title: 'Weight history',
      leading: backToLog(context),
      actions: [
        FilledButton.icon(
          onPressed: add,
          icon: const Icon(Icons.add_rounded, size: 18),
          label: const Text('Log weight'),
        ),
      ],
      floatingAction: FloatingActionButton.extended(
        onPressed: add,
        icon: const Icon(Icons.add_rounded),
        label: const Text('Log weight'),
      ),
      children: [
        if (weights.isEmpty)
          AppCard(
            child: EmptyState(
              icon: Icons.monitor_weight_outlined,
              title: 'No weigh-ins yet',
              message:
                  'Weigh yourself at the same time of day, ideally before breakfast. Three readings in a week are enough to show a trend.',
              action: FilledButton(
                onPressed: add,
                child: const Text('Log first weigh-in'),
              ),
            ),
          )
        else ...[
          AppCard(
            child: WeightChart(
              goal: goal,
              weights: weights,
              average: data.average,
              from: weights.first.day.isBefore(goal.startDate)
                  ? weights.first.day
                  : goal.startDate,
              to: _chartEnd(weights.last.day, goal.startDate, today),
            ),
          ),
          const SizedBox(height: Insets.m),
          _PaceCard(pace: assessPace(goal, weights, today)),
          const SizedBox(height: Insets.m),
          AppCard(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(
              children: [
                for (var i = weights.length - 1; i >= 0; i--) ...[
                  if (i < weights.length - 1)
                    const Divider(indent: 20, endIndent: 20),
                  _WeightRow(
                    entry: weights[i],
                    change: i == 0 ? null : weights[i].kg - weights[i - 1].kg,
                    difference: goal.contains(weights[i].day)
                        ? weights[i].kg - expectedWeight(goal, weights[i].day)
                        : null,
                  ),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }

  /// At least two weeks wide, so the first few readings are not stretched.
  static DateTime _chartEnd(DateTime last, DateTime start, DateTime today) =>
      [last, today, addDays(start, 14)].reduce((a, b) => a.isAfter(b) ? a : b);
}

class _PaceCard extends StatelessWidget {
  const _PaceCard({required this.pace});
  final Pace pace;

  @override
  Widget build(BuildContext context) => AppCard(
    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
    child: PaceLine(pace: pace),
  );
}

/// The schedule verdict with the reasoning behind it.
class PaceLine extends StatelessWidget {
  const PaceLine({super.key, required this.pace});
  final Pace pace;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final (icon, color) = switch (pace.status) {
      PaceStatus.ahead => (Icons.trending_up_rounded, c.accent),
      PaceStatus.onTrack => (Icons.check_circle_outline_rounded, c.accent),
      PaceStatus.slightlyBehind => (Icons.trending_flat_rounded, c.warning),
      PaceStatus.behind => (Icons.trending_down_rounded, c.danger),
      PaceStatus.needsData => (Icons.hourglass_empty_rounded, c.muted),
    };
    final n = pace.readingsNeeded;
    final detail = pace.differenceKg == null
        ? 'Log ${n == 1 ? 'one more weigh-in' : '$n weigh-ins'} within a week. One reading alone can be off by a kilogram.'
        : 'Your last 7 days average ${Fmt.signedKg(pace.differenceKg!)} kg against the plan.';
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: color, size: 22),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(pace.status.label, style: context.text.titleMedium),
              const SizedBox(height: 2),
              Text(detail, style: context.text.bodySmall),
            ],
          ),
        ),
      ],
    );
  }
}

class _WeightRow extends ConsumerWidget {
  const _WeightRow({
    required this.entry,
    required this.change,
    required this.difference,
  });
  final WeightEntry entry;
  final double? change;
  final double? difference;

  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    final yes = await confirm(
      context,
      title: 'Delete this weigh-in?',
      message:
          '${Fmt.kg(entry.kg)} kg on ${Fmt.fullDate(entry.day)} will be removed.',
      action: 'Delete weigh-in',
    );
    if (yes && context.mounted) {
      await guard(
        context,
        () => ref.read(actionsProvider).deleteWeight(entry.id),
        success: 'Weigh-in deleted',
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final facts = [
      if (change != null)
        Fmt.kg1(change!) == '0.0'
            ? 'No change since the last one'
            : '${Fmt.signedKg(change!)} kg since the last one',
      if (difference != null) '${Fmt.signedKg(difference!)} kg against plan',
    ].join(', ');
    return InkWell(
      onTap: () => showWeightForm(context, ref, entry: entry),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 10, 8, 10),
        child: Row(
          children: [
            SizedBox(
              width: MediaQuery.textScalerOf(context).scale(84),
              child: Text.rich(
                TextSpan(
                  text: Fmt.kg(entry.kg),
                  style: context.text.titleLarge,
                  children: [
                    TextSpan(text: ' kg', style: context.text.bodySmall),
                  ],
                ),
              ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(Fmt.fullDate(entry.day), style: context.text.bodyMedium),
                  if (facts.isNotEmpty)
                    Text(facts, style: context.text.bodySmall),
                  if (entry.note.isNotEmpty)
                    Text(entry.note, style: context.text.bodySmall),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Edit weigh-in',
              onPressed: () => showWeightForm(context, ref, entry: entry),
              icon: const Icon(Icons.edit_outlined, size: 18),
            ),
            IconButton(
              tooltip: 'Delete weigh-in',
              onPressed: () => _delete(context, ref),
              icon: const Icon(Icons.delete_outline_rounded, size: 18),
            ),
          ],
        ),
      ),
    );
  }
}
