import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/defaults.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utilities/day.dart';
import '../../core/utilities/format.dart';
import '../../providers/app_data.dart';
import '../../shared/widgets/basics.dart';
import '../../shared/widgets/date_field.dart';
import 'day_view.dart';

/// Today's record, with steps to nearby days. On phones it also links to the
/// weight, workout and nutrition screens that the bottom bar has no room for.
class LogScreen extends ConsumerStatefulWidget {
  const LogScreen({super.key});

  @override
  ConsumerState<LogScreen> createState() => _LogScreenState();
}

class _LogScreenState extends ConsumerState<LogScreen> {
  /// Null follows today, so the screen moves on at midnight.
  DateTime? _picked;

  @override
  Widget build(BuildContext context) {
    final today = ref.watch(todayProvider);
    final goal = ref.watch(dataProvider).goal;
    final day = _picked ?? today;
    final phone = MediaQuery.sizeOf(context).width < Breakpoints.sidebar;
    return PageFrame(
      title: day == today ? 'Today' : Fmt.longDate(day),
      subtitle: day == today
          ? '${Fmt.longDate(day)}, ${dayTitle(goal, day).toLowerCase()}'
          : dayTitle(goal, day),
      actions: [
        DayStepper(
          day: day,
          today: today,
          onChanged: (d) => setState(() => _picked = d == today ? null : d),
        ),
      ],
      children: [
        if (phone) ...[
          Row(
            children: [
              for (final (label, icon, path) in const [
                ('Weight', Icons.monitor_weight_outlined, '/weight'),
                ('Workouts', Icons.fitness_center_rounded, '/workouts'),
                ('Nutrition', Icons.restaurant_rounded, '/nutrition'),
              ])
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(left: label == 'Weight' ? 0 : 8),
                    child: AppCard(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      onTap: () => context.go(path),
                      child: Column(
                        children: [
                          Icon(icon, size: 20),
                          const SizedBox(height: 6),
                          Text(label, style: context.text.labelLarge),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: Insets.m),
        ],
        DayView(day: day),
      ],
    );
  }
}

/// A single day opened from the calendar or dashboard.
class DayScreen extends ConsumerWidget {
  const DayScreen({super.key, required this.day});
  final DateTime day;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final goal = ref.watch(dataProvider).goal;
    final today = ref.watch(todayProvider);
    return PageFrame(
      title: Fmt.longDate(day),
      subtitle: dayTitle(goal, day),
      leading: IconButton(
        tooltip: 'Back to calendar',
        onPressed: () => context.go('/calendar'),
        icon: const Icon(Icons.arrow_back_rounded),
      ),
      actions: [
        DayStepper(
          day: day,
          today: today,
          onChanged: (d) => context.go('/calendar/day/${dayKey(d)}'),
        ),
      ],
      children: [DayView(day: day)],
    );
  }
}
