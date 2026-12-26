import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/defaults.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utilities/format.dart';
import '../../models/goal.dart';
import '../../providers/app_data.dart';
import '../../providers/preferences.dart';
import '../../shared/components/feedback.dart';
import '../../shared/components/goal_form.dart';
import '../../shared/widgets/basics.dart';
import 'checklist_section.dart';
import 'data_section.dart';
import 'reminders_section.dart';
import 'sync_section.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final goal = ref.watch(dataProvider).goal;
    final prefs = ref.watch(preferencesProvider);
    const gap = SizedBox(height: Insets.m);

    final appearance = SectionCard(
      title: 'Appearance',
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final (mode, label) in const [
            (ThemeMode.dark, 'Dark'),
            (ThemeMode.light, 'Light'),
            (ThemeMode.system, 'Match system'),
          ])
            ChoiceChip(
              label: Text(label),
              selected: prefs.themeMode == mode,
              onSelected: (_) =>
                  ref.read(preferencesProvider.notifier).setTheme(mode),
            ),
        ],
      ),
    );

    const about = SectionCard(
      title: '${AppInfo.name} ${AppInfo.version}',
      subtitle: AppInfo.tagline,
      child: Text(
        'Your records are stored on this device. The app connects to the internet only if you turn on sync.',
      ),
    );

    return PageFrame(
      title: 'Settings',
      children: [
        LayoutBuilder(
          builder: (context, box) {
            final left = [
              _PlanSection(goal: goal),
              gap,
              const ChecklistSection(),
            ];
            final right = [
              appearance, gap, //
              const RemindersSection(), gap, //
              const DataSection(), gap, about,
            ];
            if (box.maxWidth < 860) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SyncSection(), gap, ...left, gap, ...right, //
                ],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: left,
                  ),
                ),
                const SizedBox(width: Insets.m),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [const SyncSection(), gap, ...right],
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

class _PlanSection extends ConsumerWidget {
  const _PlanSection({required this.goal});
  final Goal goal;

  void _edit(BuildContext context, WidgetRef ref) => showForm(
    context,
    title: 'Edit plan',
    child: Builder(
      builder: (context) => GoalForm(
        initial: goal,
        submitLabel: 'Save plan',
        onSubmit: (next) async {
          final ok = await guard(
            context,
            () => ref.read(actionsProvider).saveGoal(next),
          );
          if (ok && context.mounted) Navigator.pop(context);
        },
      ),
    ),
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rows = [
      ('Weight', '${Fmt.kg(goal.startKg)} to ${Fmt.kg(goal.targetKg)} kg'),
      ('Dates', '${Fmt.fullDate(goal.startDate)}, ${Fmt.days(goal.totalDays)}'),
      ('Calories', '${Fmt.whole(goal.calorieTarget)} kcal a day'),
      ('Protein', '${Fmt.whole(goal.proteinTarget)} g a day'),
      ('Water', '${Fmt.litres(goal.waterTargetMl)} a day'),
      ('On-track margin', '${Fmt.kg(goal.toleranceKg)} kg'),
    ];
    return SectionCard(
      title: 'Plan',
      subtitle: 'Changing the plan never deletes records',
      trailing: OutlinedButton(
        onPressed: () => _edit(context, ref),
        child: const Text('Edit plan'),
      ),
      child: Column(
        children: [
          for (final (label, value) in rows)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 7),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      label,
                      style: context.text.bodyMedium!.copyWith(
                        color: context.colors.muted,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Flexible(
                    flex: 2,
                    child: Text(
                      value,
                      textAlign: TextAlign.right,
                      style: context.text.labelLarge,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
