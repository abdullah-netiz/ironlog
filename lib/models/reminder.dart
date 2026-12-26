enum ReminderKind {
  weigh(
    'Weigh-in',
    'Time to weigh in',
    'Step on the scale before breakfast.',
    7,
    0,
    {1, 3, 5},
  ),
  workout('Workout', 'Workout time', 'Your session is waiting.', 17, 30, {
    1,
    2,
    4,
    5,
  }),
  breakfast('Breakfast', 'Breakfast', 'Eat, then log it.', 8, 0, _all),
  lunch('Lunch', 'Lunch', 'Eat, then log it.', 13, 0, _all),
  dinner('Dinner', 'Dinner', 'Eat, then log it.', 20, 0, _all),
  weeklyReview(
    'Weekly review',
    'Weekly review',
    'See how this week compared with your plan.',
    18,
    0,
    {7},
  );

  const ReminderKind(
    this.label,
    this.title,
    this.body,
    this.hour,
    this.minute,
    this.weekdays,
  );

  final String label;
  final String title;
  final String body;
  final int hour;
  final int minute;
  final Set<int> weekdays;

  static const _all = {1, 2, 3, 4, 5, 6, 7};
}

class Reminder {
  const Reminder({
    required this.kind,
    required this.enabled,
    required this.hour,
    required this.minute,
    required this.weekdays,
  });

  factory Reminder.initial(ReminderKind k) => Reminder(
    kind: k,
    enabled: false,
    hour: k.hour,
    minute: k.minute,
    weekdays: k.weekdays,
  );

  final ReminderKind kind;
  final bool enabled;
  final int hour;
  final int minute;
  final Set<int> weekdays;

  bool get active => enabled && weekdays.isNotEmpty;

  /// Stable per kind and weekday, so rescheduling replaces and never duplicates.
  int notificationId(int weekday) => kind.index * 10 + weekday;

  Reminder copyWith({
    bool? enabled,
    int? hour,
    int? minute,
    Set<int>? weekdays,
  }) => Reminder(
    kind: kind,
    enabled: enabled ?? this.enabled,
    hour: hour ?? this.hour,
    minute: minute ?? this.minute,
    weekdays: weekdays ?? this.weekdays,
  );

  /// `1|7:00|135`
  String encode() =>
      '${enabled ? 1 : 0}|$hour:$minute|${(weekdays.toList()..sort()).join()}';

  static Reminder decode(ReminderKind kind, String? raw) {
    final m = RegExp(
      r'^([01])\|(\d{1,2}):(\d{1,2})\|([1-7]*)$',
    ).firstMatch(raw ?? '');
    if (m == null) return Reminder.initial(kind);
    final hour = int.parse(m[2]!), minute = int.parse(m[3]!);
    if (hour > 23 || minute > 59) return Reminder.initial(kind);
    return Reminder(
      kind: kind,
      enabled: m[1] == '1',
      hour: hour,
      minute: minute,
      weekdays: m[4]!
          .split('')
          .where((s) => s.isNotEmpty)
          .map(int.parse)
          .toSet(),
    );
  }
}

/// The reminders due in the half-open window ([after], [upTo]]. Linux has no
/// system scheduler for notifications, so the running app checks this itself.
List<Reminder> remindersDue(
  Iterable<Reminder> reminders,
  DateTime after,
  DateTime upTo,
) {
  final due = <Reminder>[];
  for (final r in reminders) {
    if (!r.active || !r.weekdays.contains(upTo.weekday)) continue;
    final at = DateTime(upTo.year, upTo.month, upTo.day, r.hour, r.minute);
    if (at.isAfter(after) && !at.isAfter(upTo)) due.add(r);
  }
  return due;
}
