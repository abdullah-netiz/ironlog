import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utilities/day.dart';
import '../../core/utilities/format.dart';
import '../../core/utilities/progress.dart';
import '../../models/day_log.dart';
import '../../providers/app_data.dart';
import '../../providers/preferences.dart';
import '../../providers/sync.dart';
import '../../shared/widgets/basics.dart';
import '../../shared/widgets/day_notches.dart';
import '../../shared/widgets/weight_chart.dart';
import '../../shared/widgets/weight_scale.dart';
import '../weight_tracking/weight_form.dart';
import '../weight_tracking/weight_screen.dart';

class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(dataProvider);
    final today = ref.watch(todayProvider);
    final goal = data.goal;
    const gap = SizedBox(height: Insets.m);
    void logWeight() => showWeightForm(context, ref, day: today);

    final number = goal.dayNumber(today);
    final subtitle = number < 1
        ? 'Your plan starts ${number == 0 ? 'tomorrow' : 'in ${Fmt.days(1 - number)}'}, ${Fmt.shortDate(goal.startDate)}'
        : number > goal.totalDays
        ? 'Plan finished on ${Fmt.fullDate(goal.lastDay)}'
        : '${Fmt.longDate(today)}, day $number of ${goal.totalDays}';

    final chart = SectionCard(
      title: 'Actual and expected weight',
      child: data.weights.isEmpty
          ? EmptyState(
              icon: Icons.show_chart_rounded,
              title: 'Your graph starts with one weigh-in',
              message:
                  'Each weigh-in is drawn against the line from ${Fmt.kg(goal.startKg)} to ${Fmt.kg(goal.targetKg)} kg.',
              action: FilledButton(
                onPressed: logWeight,
                child: const Text('Log weight'),
              ),
            )
          : WeightChart(
              goal: goal,
              weights: data.weights,
              average: data.average,
              from: goal.startDate.isBefore(data.weights.first.day)
                  ? goal.startDate
                  : data.weights.first.day,
              to: _later(
                addDays(goal.startDate, goal.totalDays),
                data.weights.last.day,
              ),
              height: 240,
            ),
    );

    return PageFrame(
      title: 'Dashboard',
      subtitle: subtitle,
      actions: [
        FilledButton.icon(
          onPressed: logWeight,
          icon: const Icon(Icons.add_rounded, size: 18),
          label: const Text('Log weight'),
        ),
      ],
      floatingAction: FloatingActionButton.extended(
        onPressed: logWeight,
        icon: const Icon(Icons.add_rounded),
        label: const Text('Log weight'),
      ),
      children: [
        const _SyncProblem(),
        const _BackupReminder(),
        _WeightHero(data: data, today: today),
        gap,
        _PlanCard(data: data, today: today),
        gap,
        LayoutBuilder(
          builder: (context, box) {
            final side = Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _TodayCard(log: data.log(today), today: today),
                gap,
                _RecentCard(data: data, today: today),
              ],
            );
            if (box.maxWidth < 860) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [chart, gap, side],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 5, child: chart),
                const SizedBox(width: Insets.m),
                Expanded(flex: 3, child: side),
              ],
            );
          },
        ),
      ],
    );
  }

  static DateTime _later(DateTime a, DateTime b) => a.isAfter(b) ? a : b;
}

class _WeightHero extends StatelessWidget {
  const _WeightHero({required this.data, required this.today});
  final AppData data;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final goal = data.goal;
    final current = data.currentKg;
    final gained = current - goal.startKg;
    final remaining = goal.targetKg - current;
    final percent = weightProgressPercent(goal, current);
    final expected = expectedWeight(goal, today);
    final latest = data.latestWeight;
    final c = context.colors;

    final figure = MergeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Current weight', style: context.text.labelMedium),
          const SizedBox(height: 6),
          Text.rich(
            TextSpan(
              text: Fmt.kg(current),
              style: context.text.displayLarge,
              children: [
                TextSpan(
                  text: ' kg',
                  style: context.text.titleLarge!.copyWith(color: c.muted),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Text(
            latest == null
                ? 'Your starting weight. No weigh-ins yet.'
                : 'Weighed ${Fmt.relativeDay(latest.day, today).toLowerCase()}',
            style: context.text.bodySmall,
          ),
        ],
      ),
    );

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(
            builder: (context, box) {
              final pace = PaceLine(
                pace: assessPace(goal, data.weights, today),
              );
              if (box.maxWidth < 620) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [figure, const SizedBox(height: 18), pace],
                );
              }
              return Row(
                children: [
                  Expanded(child: figure),
                  SizedBox(width: 320, child: pace),
                ],
              );
            },
          ),
          const SizedBox(height: 26),
          WeightScale(goal: goal, currentKg: current, expectedKg: expected),
          const SizedBox(height: 6),
          Text(
            'The pointer marks ${Fmt.kg1(expected)} kg, where the plan expects you today.',
            style: context.text.bodySmall,
          ),
          const SizedBox(height: 22),
          AutoGrid(
            minWidth: 118,
            maxColumns: 5,
            children: [
              Stat(label: 'Starting', value: Fmt.kg(goal.startKg), unit: 'kg'),
              Stat(label: 'Target', value: Fmt.kg(goal.targetKg), unit: 'kg'),
              Stat(
                label: gained < 0 ? 'Lost' : 'Gained',
                value: Fmt.kg(gained.abs()),
                unit: 'kg',
              ),
              Stat(
                label: 'Remaining',
                value: Fmt.kg(remaining < 0 ? 0 : remaining),
                unit: 'kg',
              ),
              Stat(
                label: 'Goal completion',
                value: '${percent.clamp(0, 100).round()}%',
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PlanCard extends StatelessWidget {
  const _PlanCard({required this.data, required this.today});
  final AppData data;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final goal = data.goal;
    final run = streaks(data.planLogsUntil(today), today);
    final change = weeklyChange(data.weights, today);
    return SectionCard(
      title: '${goal.totalDays}-day plan',
      subtitle:
          'One notch per day, filled by how much of the checklist you did',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DayNotches(
            goal: goal,
            logOf: data.log,
            today: today,
            onOpen: (d) => context.go('/calendar/day/${dayKey(d)}'),
          ),
          const SizedBox(height: 20),
          AutoGrid(
            minWidth: 130,
            maxColumns: 4,
            children: [
              Stat(
                label: 'Days completed',
                value: '${elapsedDays(goal, today)}',
                caption:
                    '${(elapsedDays(goal, today) / goal.totalDays * 100).round()}% of the plan',
              ),
              Stat(
                label: 'Days remaining',
                value: '${remainingDays(goal, today)}',
              ),
              Stat(
                label: 'Current streak',
                value: '${run.current}',
                unit: run.current == 1 ? 'day' : 'days',
                caption: 'Fully completed in a row',
              ),
              Stat(
                label: 'Weekly change',
                value: change == null ? '–' : Fmt.signedKg(change),
                unit: change == null ? null : 'kg',
                caption: change == null
                    ? 'Needs two weeks of weigh-ins'
                    : 'Average against the week before',
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _TodayCard extends StatelessWidget {
  const _TodayCard({required this.log, required this.today});
  final DayLog log;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final early = log.day.isBefore(log.goal.startDate);
    final open = log.checklist.where((c) => c.required && !c.done).toList();
    return SectionCard(
      title: 'Today',
      trailing: Text(
        Fmt.percent(log.completion),
        style: context.text.titleMedium,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ProgressBar(log.completion),
          const SizedBox(height: Insets.m),
          if (early)
            Text(
              'Your plan has not started. Anything you log today is kept but does not count towards it.',
              style: context.text.bodyMedium,
            )
          else if (open.isEmpty)
            Text('Everything required is done.', style: context.text.bodyMedium)
          else ...[
            Text('Still to do', style: context.text.labelMedium),
            const SizedBox(height: 4),
            for (final c in open)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Text(c.item.title, style: context.text.bodyMedium),
              ),
          ],
          const SizedBox(height: Insets.m),
          OutlinedButton(
            onPressed: () => context.go('/log'),
            child: const Text('Open today'),
          ),
        ],
      ),
    );
  }
}

class _RecentCard extends StatelessWidget {
  const _RecentCard({required this.data, required this.today});
  final AppData data;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final days =
        data.logs.values
            .where((l) => l.hasActivity && !l.day.isAfter(today))
            .toList()
          ..sort((a, b) => b.day.compareTo(a.day));
    final items = <(DateTime, IconData, String)>[
      for (final l in days.take(6)) ...[
        if (l.weight != null)
          (
            l.day,
            Icons.monitor_weight_outlined,
            'Weighed ${Fmt.kg(l.weight!.kg)} kg',
          ),
        for (final w in l.workouts)
          (
            l.day,
            Icons.fitness_center_rounded,
            w.isRest ? 'Took a rest day' : '${w.title} workout',
          ),
        if (l.food.isNotEmpty)
          (
            l.day,
            Icons.restaurant_rounded,
            'Ate ${Fmt.whole(l.calories)} kcal',
          ),
        if (l.journal.hasText)
          (l.day, Icons.edit_note_rounded, 'Wrote in the journal'),
      ],
    ];
    return SectionCard(
      title: 'Recent activity',
      child: items.isEmpty
          ? Text(
              'Weigh-ins, workouts and meals you log appear here.',
              style: context.text.bodyMedium!.copyWith(
                color: context.colors.muted,
              ),
            )
          : Column(
              children: [
                for (final (day, icon, text) in items.take(6))
                  InkWell(
                    borderRadius: BorderRadius.circular(Radii.control),
                    onTap: () => context.go('/calendar/day/${dayKey(day)}'),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: 9,
                        horizontal: 2,
                      ),
                      child: Row(
                        children: [
                          Icon(icon, size: 18),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              text,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: context.text.bodyMedium,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            Fmt.relativeDay(day, today),
                            style: context.text.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
    );
  }
}

class _BackupReminder extends ConsumerWidget {
  const _BackupReminder();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(backupDueProvider)) return const SizedBox();
    final last = ref.watch(preferencesProvider).lastBackup;
    return Padding(
      padding: const EdgeInsets.only(bottom: Insets.m),
      child: AppCard(
        padding: const EdgeInsets.fromLTRB(20, 12, 12, 12),
        child: Row(
          children: [
            Icon(Icons.save_alt_rounded, color: context.colors.warning),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                last == null
                    ? 'No backup yet. Save one, so your records survive a lost device or a mistake.'
                    : 'Last backup: ${Fmt.fullDate(last)}. Time for a new one.',
                style: context.text.bodyMedium,
              ),
            ),
            const SizedBox(width: 8),
            TextButton(
              onPressed: () => context.go('/settings'),
              child: const Text('Back up'),
            ),
            IconButton(
              tooltip: 'Remind me in 3 days',
              onPressed: () =>
                  ref.read(preferencesProvider.notifier).snoozeBackup(),
              icon: const Icon(Icons.close_rounded, size: 18),
            ),
          ],
        ),
      ),
    );
  }
}

/// Sync works quietly, so it has to speak up when it has stopped.
class _SyncProblem extends ConsumerWidget {
  const _SyncProblem();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final problem = ref.watch(syncProvider.select((s) => s.problem));
    if (problem == null) return const SizedBox();
    return Padding(
      padding: const EdgeInsets.only(bottom: Insets.m),
      child: AppCard(
        padding: const EdgeInsets.fromLTRB(20, 12, 12, 12),
        child: Row(
          children: [
            Icon(Icons.sync_problem_rounded, color: context.colors.warning),
            const SizedBox(width: 12),
            Expanded(child: Text(problem, style: context.text.bodyMedium)),
            const SizedBox(width: 8),
            TextButton(
              onPressed: () => context.go('/settings'),
              child: const Text('Open settings'),
            ),
          ],
        ),
      ),
    );
  }
}
