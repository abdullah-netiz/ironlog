import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/defaults.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utilities/day.dart';
import '../../core/utilities/format.dart';
import '../../models/day_log.dart';
import '../../providers/app_data.dart';
import '../../shared/widgets/basics.dart';
import '../daily_log/day_view.dart';

/// Every day of the plan, grouped by month. On wide windows the chosen day
/// opens beside the grid; otherwise it opens as its own page.
class CalendarScreen extends ConsumerStatefulWidget {
  const CalendarScreen({super.key});

  @override
  ConsumerState<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends ConsumerState<CalendarScreen> {
  DateTime? _selected;

  @override
  Widget build(BuildContext context) {
    final data = ref.watch(dataProvider);
    final today = ref.watch(todayProvider);
    final goal = data.goal;
    final wide = MediaQuery.sizeOf(context).width >= Breakpoints.wide;
    final fallback = goal.contains(today)
        ? today
        : today.isBefore(goal.startDate)
        ? goal.startDate
        : goal.lastDay;
    final selected = _selected != null && goal.contains(_selected!)
        ? _selected!
        : fallback;

    final counts = <DayStatus, int>{};
    for (var i = 0; i < goal.totalDays; i++) {
      final s = data.log(addDays(goal.startDate, i)).statusOn(today);
      counts[s] = (counts[s] ?? 0) + 1;
    }

    void open(DateTime day) => wide
        ? setState(() => _selected = day)
        : context.go('/calendar/day/${dayKey(day)}');

    final grid = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 16,
          runSpacing: 8,
          children: [
            for (final s in [
              DayStatus.completed,
              DayStatus.partial,
              DayStatus.missed,
              DayStatus.notStarted,
            ])
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ExcludeSemantics(child: StatusMark(s, size: 15)),
                  const SizedBox(width: 6),
                  Text(
                    '${s.label} ${counts[s] ?? 0}',
                    style: context.text.labelMedium,
                  ),
                ],
              ),
          ],
        ),
        const SizedBox(height: Insets.xl),
        for (final month in _months(goal.startDate, goal.lastDay)) ...[
          Text(Fmt.month(month), style: context.text.titleLarge),
          const SizedBox(height: Insets.s),
          _MonthGrid(
            month: month,
            data: data,
            today: today,
            selected: wide ? selected : null,
            onOpen: open,
          ),
          const SizedBox(height: Insets.xl),
        ],
      ],
    );

    final subtitle =
        '${goal.totalDays} days, ${Fmt.shortDate(goal.startDate)} to ${Fmt.fullDate(goal.lastDay)}';
    if (!wide) {
      return PageFrame(
        title: 'Calendar',
        subtitle: subtitle,
        maxWidth: 720,
        children: [grid],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: PageFrame(
            title: 'Calendar',
            subtitle: subtitle,
            children: [grid],
          ),
        ),
        VerticalDivider(width: 1, color: context.colors.border),
        SizedBox(
          width: 500,
          child: PageFrame(
            key: ValueKey(selected),
            title: Fmt.longDate(selected),
            subtitle: dayTitle(goal, selected),
            actions: [
              IconButton(
                tooltip: 'Open full page',
                onPressed: () =>
                    context.go('/calendar/day/${dayKey(selected)}'),
                icon: const Icon(Icons.open_in_full_rounded, size: 18),
              ),
            ],
            children: [DayView(day: selected)],
          ),
        ),
      ],
    );
  }

  static List<DateTime> _months(DateTime first, DateTime last) => [
    for (
      var m = makeDay(first.year, first.month, 1);
      !m.isAfter(last);
      m = makeDay(m.year, m.month + 1, 1)
    )
      m,
  ];
}

class _MonthGrid extends StatelessWidget {
  const _MonthGrid({
    required this.month,
    required this.data,
    required this.today,
    required this.selected,
    required this.onOpen,
  });

  final DateTime month;
  final AppData data;
  final DateTime today;
  final DateTime? selected;
  final ValueChanged<DateTime> onOpen;

  @override
  Widget build(BuildContext context) {
    final daysInMonth = makeDay(month.year, month.month + 1, 0).day;
    // Rows with no plan days are left out, so a plan that starts on the 27th
    // does not open on three empty weeks.
    final weeks = <List<DateTime?>>[];
    var week = List<DateTime?>.filled(7, null);
    for (var d = 1; d <= daysInMonth; d++) {
      final day = makeDay(month.year, month.month, d);
      week[day.weekday - 1] = day;
      if (day.weekday == 7 || d == daysInMonth) {
        if (week.any((x) => x != null && data.goal.contains(x))) {
          weeks.add(week);
        }
        week = List<DateTime?>.filled(7, null);
      }
    }
    return Column(
      children: [
        Row(
          children: [
            for (final n in WeekdayPicker.names)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Text(
                    n.substring(0, 3),
                    textAlign: TextAlign.center,
                    style: context.text.labelSmall,
                  ),
                ),
              ),
          ],
        ),
        for (final w in weeks)
          Row(
            children: [
              for (final day in w)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.all(2.5),
                    child: day == null
                        ? const SizedBox()
                        : _DayCell(
                            log: data.log(day),
                            number: data.goal.contains(day)
                                ? data.goal.dayNumber(day)
                                : null,
                            today: today,
                            selected: day == selected,
                            onTap: () => onOpen(day),
                          ),
                  ),
                ),
            ],
          ),
      ],
    );
  }
}

class _DayCell extends StatelessWidget {
  const _DayCell({
    required this.log,
    required this.number,
    required this.today,
    required this.selected,
    required this.onTap,
  });

  final DayLog log;

  /// Null for dates outside the plan, which are shown only for orientation.
  final int? number;
  final DateTime today;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final height = MediaQuery.textScalerOf(
      context,
    ).scale(66).clamp(66.0, 110.0);
    if (number == null) {
      return SizedBox(
        height: height,
        child: Align(
          alignment: Alignment.topLeft,
          child: Padding(
            padding: const EdgeInsets.all(7),
            child: Text(
              '${log.day.day}',
              style: context.text.labelLarge!.copyWith(
                color: c.faint.withValues(alpha: .55),
              ),
            ),
          ),
        ),
      );
    }
    final status = log.statusOn(today);
    final isToday = log.day == today;
    final done = status == DayStatus.completed;
    return Semantics(
      button: true,
      selected: selected,
      label:
          'Day $number, ${Fmt.longDate(log.day)}, ${status.label}'
          '${isToday ? ', today' : ''}',
      excludeSemantics: true,
      child: Material(
        color: done ? c.accentSoft : c.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.control),
          side: BorderSide(
            color: selected
                ? c.accent
                : isToday
                ? c.text
                : c.border,
            width: selected || isToday ? 1.5 : 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            height: height,
            child: Padding(
              padding: const EdgeInsets.all(6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            '${log.day.day}',
                            style: context.text.titleSmall,
                          ),
                        ),
                      ),
                      if (status != DayStatus.notStarted)
                        StatusMark(status, size: 14),
                    ],
                  ),
                  const Spacer(),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      log.weight == null
                          ? 'Day $number'
                          : '${Fmt.kg(log.weight!.kg)} kg',
                      style: context.text.labelSmall!.copyWith(
                        color: log.weight == null ? c.faint : c.text,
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
