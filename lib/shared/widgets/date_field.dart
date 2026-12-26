import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utilities/day.dart';
import '../../core/utilities/format.dart';

class DateField extends StatelessWidget {
  const DateField({
    super.key,
    required this.label,
    required this.value,
    required this.first,
    required this.last,
    required this.onChanged,
  });

  final String label;
  final DateTime value;
  final DateTime first;
  final DateTime last;
  final ValueChanged<DateTime> onChanged;

  Future<void> _pick(BuildContext context) async {
    // The picker works in local time; only the calendar date is kept.
    DateTime local(DateTime d) => DateTime(d.year, d.month, d.day);
    final picked = await showDatePicker(
      context: context,
      initialDate: local(value.isAfter(last) ? last : value),
      firstDate: local(first),
      lastDate: local(last),
    );
    if (picked != null) onChanged(dayOf(picked));
  }

  @override
  Widget build(BuildContext context) => InkWell(
    borderRadius: BorderRadius.circular(Radii.control),
    onTap: () => _pick(context),
    child: InputDecorator(
      decoration: InputDecoration(
        labelText: label,
        suffixIcon: const Icon(Icons.calendar_today_outlined, size: 18),
      ),
      child: Text(Fmt.fullDate(value), style: context.text.bodyMedium),
    ),
  );
}

/// Steps through days, with a shortcut back to today.
class DayStepper extends StatelessWidget {
  const DayStepper({
    super.key,
    required this.day,
    required this.today,
    required this.onChanged,
    this.last,
  });

  final DateTime day;
  final DateTime today;
  final DateTime? last;
  final ValueChanged<DateTime> onChanged;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      if (day != today)
        TextButton(
          onPressed: () => onChanged(today),
          child: const Text('Today'),
        ),
      IconButton(
        tooltip: 'Previous day',
        onPressed: () => onChanged(addDays(day, -1)),
        icon: const Icon(Icons.chevron_left_rounded),
      ),
      IconButton(
        tooltip: 'Next day',
        onPressed: last != null && !day.isBefore(last!)
            ? null
            : () => onChanged(addDays(day, 1)),
        icon: const Icon(Icons.chevron_right_rounded),
      ),
    ],
  );
}
