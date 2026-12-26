import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utilities/format.dart';
import '../../models/reminder.dart';
import '../../providers/notifications.dart';
import '../../providers/preferences.dart';
import '../../shared/components/feedback.dart';
import '../../shared/widgets/basics.dart';

class RemindersSection extends ConsumerWidget {
  const RemindersSection({super.key});

  Future<void> _set(
    BuildContext context,
    WidgetRef ref,
    Reminder next,
    bool turningOn,
  ) async {
    final service = ref.read(notificationsProvider);
    if (turningOn && !await service.requestPermission()) {
      if (context.mounted) {
        showMessage(
          context,
          'Notifications are blocked for IRONLOG. Allow them in system settings, then try again.',
        );
      }
      return;
    }
    await ref.read(preferencesProvider.notifier).setReminder(next);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final reminders = ref.watch(preferencesProvider).reminders;
    final service = ref.watch(notificationsProvider);
    return SectionCard(
      title: 'Reminders',
      subtitle: service.explanation,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final r in reminders)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  Expanded(
                    child: InkWell(
                      borderRadius: BorderRadius.circular(Radii.control),
                      onTap: () => showForm(
                        context,
                        title: '${r.kind.label} reminder',
                        child: _ReminderForm(
                          reminder: r,
                          onSave: (next) => _set(
                            context,
                            ref,
                            next,
                            next.enabled && !r.enabled,
                          ),
                        ),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(r.kind.label, style: context.text.bodyLarge),
                            Text(
                              '${Fmt.time(r.hour, r.minute)}, ${WeekdayPicker.describe(r.weekdays)}',
                              style: context.text.bodySmall,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Semantics(
                    label: '${r.kind.label} reminder',
                    child: Switch(
                      value: r.enabled,
                      onChanged: service.available
                          ? (v) => _set(context, ref, r.copyWith(enabled: v), v)
                          : null,
                    ),
                  ),
                ],
              ),
            ),
          if (service.available) ...[
            const SizedBox(height: Insets.s),
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton(
                onPressed: () async {
                  if (!await service.requestPermission() ||
                      !await service.showTest()) {
                    if (context.mounted) {
                      showMessage(
                        context,
                        'The notification could not be shown. Check that notifications are allowed for IRONLOG.',
                      );
                    }
                  }
                },
                child: const Text('Send a test notification'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ReminderForm extends StatefulWidget {
  const _ReminderForm({required this.reminder, required this.onSave});
  final Reminder reminder;
  final Future<void> Function(Reminder) onSave;

  @override
  State<_ReminderForm> createState() => _ReminderFormState();
}

class _ReminderFormState extends State<_ReminderForm> {
  late Reminder _r = widget.reminder;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      OutlinedButton.icon(
        onPressed: () async {
          final t = await showTimePicker(
            context: context,
            initialTime: TimeOfDay(hour: _r.hour, minute: _r.minute),
          );
          if (t != null) {
            setState(() => _r = _r.copyWith(hour: t.hour, minute: t.minute));
          }
        },
        icon: const Icon(Icons.schedule_rounded, size: 18),
        label: Text(Fmt.time(_r.hour, _r.minute)),
      ),
      const SizedBox(height: Insets.l),
      WeekdayPicker(
        selected: _r.weekdays,
        onChanged: (d) => setState(() => _r = _r.copyWith(weekdays: d)),
      ),
      if (_r.weekdays.isEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(
            'Choose at least one day',
            style: context.text.bodySmall!.copyWith(
              color: context.colors.danger,
            ),
          ),
        ),
      const SizedBox(height: Insets.xl),
      FilledButton(
        onPressed: _r.weekdays.isEmpty
            ? null
            : () async {
                await widget.onSave(_r);
                if (context.mounted) Navigator.pop(context);
              },
        child: const Text('Save reminder'),
      ),
    ],
  );
}
