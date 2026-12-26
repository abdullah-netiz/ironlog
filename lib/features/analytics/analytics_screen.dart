import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utilities/day.dart';
import '../../core/utilities/format.dart';
import '../../core/utilities/progress.dart';
import '../../providers/app_data.dart';
import '../../shared/widgets/basics.dart';
import '../../shared/widgets/weight_chart.dart';

enum _Range {
  week('7 days', 7),
  month('30 days', 30),
  quarter('90 days', 90),
  all('All time', null);

  const _Range(this.label, this.days);
  final String label;
  final int? days;
}

class AnalyticsScreen extends ConsumerStatefulWidget {
  const AnalyticsScreen({super.key});

  @override
  ConsumerState<AnalyticsScreen> createState() => _AnalyticsScreenState();
}

class _AnalyticsScreenState extends ConsumerState<AnalyticsScreen> {
  _Range _range = _Range.month;

  @override
  Widget build(BuildContext context) {
    final data = ref.watch(dataProvider);
    final today = ref.watch(todayProvider);
    final goal = data.goal;
    final logs = data.planLogsUntil(today).toList();
    final weekly = averageWeeklyGain(goal, data.weights);
    final rate = workoutCompletion(logs, today);
    final run = streaks(logs, today);
    final reports = weeklyReports(goal, data.weights, data.logs, today);

    final first = data.weights.isEmpty ? today : data.weights.first.day;
    final from = _range.days == null
        ? (first.isBefore(goal.startDate) || goal.startDate.isAfter(today)
              ? first
              : goal.startDate)
        : addDays(today, -(_range.days! - 1));
    final hasPoints = data.weights.any(
      (w) => !w.day.isBefore(from) && !w.day.isAfter(today),
    );

    return PageFrame(
      title: 'Analytics',
      children: [
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Weight', style: context.text.titleMedium),
              const SizedBox(height: Insets.m),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final r in _Range.values)
                    ChoiceChip(
                      label: Text(r.label),
                      selected: _range == r,
                      onSelected: (_) => setState(() => _range = r),
                    ),
                ],
              ),
              const SizedBox(height: Insets.l),
              if (hasPoints)
                WeightChart(
                  goal: goal,
                  weights: data.weights,
                  average: data.average,
                  from: from,
                  to: today,
                  height: 300,
                )
              else
                Center(
                  child: EmptyState(
                    icon: Icons.show_chart_rounded,
                    title: data.weights.isEmpty
                        ? 'No weigh-ins yet'
                        : 'No weigh-ins in this range',
                    message: data.weights.isEmpty
                        ? 'Log your weight to see it here.'
                        : 'Choose a longer range to see earlier ones.',
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: Insets.m),
        SectionCard(
          title: 'Performance',
          child: AutoGrid(
            minWidth: 150,
            maxColumns: 5,
            children: [
              Stat(
                label: 'Total change',
                value: data.weights.isEmpty
                    ? '–'
                    : Fmt.signedKg(data.currentKg - goal.startKg),
                unit: data.weights.isEmpty ? null : 'kg',
              ),
              Stat(
                label: 'Average weekly gain',
                value: weekly == null ? '–' : Fmt.signedKg(weekly),
                unit: weekly == null ? null : 'kg',
                caption: weekly == null ? 'Shown after the first week' : null,
              ),
              Stat(
                label: 'Best streak',
                value: '${run.best}',
                unit: run.best == 1 ? 'day' : 'days',
              ),
              Stat(
                label: 'Total workouts',
                value: '${data.workouts.where((w) => !w.isRest).length}',
              ),
              Stat(
                label: 'Workout completion',
                value: rate == null ? '–' : Fmt.percent(rate),
                caption: 'Rest days excused',
              ),
            ],
          ),
        ),
        const SizedBox(height: Insets.m),
        SectionCard(
          title: 'Weekly report',
          subtitle: 'Gain compares each week\'s average with the week before',
          child: reports.isEmpty
              ? EmptyState(
                  icon: Icons.calendar_view_week_rounded,
                  title: 'Your first report starts with the plan',
                  message:
                      'The plan begins on ${Fmt.fullDate(goal.startDate)}.',
                )
              : _WeeklyReports(reports: reports.reversed.toList()),
        ),
      ],
    );
  }
}

class _WeeklyReports extends StatelessWidget {
  const _WeeklyReports({required this.reports});
  final List<WeekReport> reports;

  static String _kg(double? v) => v == null ? '–' : '${Fmt.kg1(v)} kg';
  static String _signed(double? v) => v == null ? '–' : '${Fmt.signedKg(v)} kg';

  static List<(String, String)> _cells(WeekReport r) => [
    ('Average', _kg(r.averageKg)),
    ('Gain', _signed(r.gainKg)),
    ('Expected', _kg(r.expectedKg)),
    ('Difference', _signed(r.differenceKg)),
    ('Checklist', Fmt.percent(r.completion)),
    ('Workouts', '${r.workouts}'),
  ];

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) =>
        box.maxWidth >= 760 ? _table(context) : _list(context),
  );

  Widget _week(BuildContext context, WeekReport r) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text('Week ${r.number}', style: context.text.titleSmall),
      Text(
        '${Fmt.shortDate(r.firstDay)} to ${Fmt.shortDate(r.lastDay)}',
        style: context.text.bodySmall,
      ),
    ],
  );

  Widget _table(BuildContext context) {
    final cell = context.text.bodyMedium!.copyWith(
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    Widget pad(Widget child, {bool right = true}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
      child: Align(
        alignment: right ? Alignment.centerRight : Alignment.centerLeft,
        child: child,
      ),
    );
    return Table(
      defaultVerticalAlignment: TableCellVerticalAlignment.middle,
      columnWidths: const {0: FlexColumnWidth(1.7)},
      border: TableBorder(
        horizontalInside: BorderSide(color: context.colors.border),
      ),
      children: [
        TableRow(
          children: [
            pad(Text('Week', style: context.text.labelMedium), right: false),
            for (final (label, _) in _cells(reports.first))
              pad(Text(label, style: context.text.labelMedium)),
          ],
        ),
        for (final r in reports)
          TableRow(
            children: [
              pad(_week(context, r), right: false),
              for (final (_, value) in _cells(r)) pad(Text(value, style: cell)),
            ],
          ),
      ],
    );
  }

  Widget _list(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final (i, r) in reports.indexed) ...[
        if (i > 0)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 14),
            child: Divider(),
          ),
        _week(context, r),
        const SizedBox(height: 10),
        AutoGrid(
          minWidth: 88,
          maxColumns: 3,
          children: [
            for (final (label, value) in _cells(r))
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: context.text.labelSmall),
                  const SizedBox(height: 2),
                  Text(value, style: context.text.titleSmall),
                ],
              ),
          ],
        ),
      ],
    ],
  );
}
