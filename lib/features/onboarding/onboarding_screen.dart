import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/defaults.dart';
import '../../core/theme/app_theme.dart';
import '../../models/goal.dart';
import '../../providers/app_data.dart';
import '../../providers/sync.dart';
import '../../shared/components/feedback.dart';
import '../../shared/components/goal_form.dart';
import '../../shared/widgets/basics.dart';
import '../settings/data_section.dart';
import '../settings/sync_section.dart';

/// First run: confirm the plan, or bring records over from a backup.
class OnboardingScreen extends ConsumerWidget {
  const OnboardingScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    body: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(AppInfo.name, style: context.text.displayMedium),
                const SizedBox(height: 10),
                Text(
                  'Set the plan you want to follow. You can change any of this later in Settings.',
                  style: context.text.bodyLarge!.copyWith(
                    color: context.colors.muted,
                  ),
                ),
                const SizedBox(height: Insets.xl),
                AppCard(
                  child: GoalForm(
                    initial: Goal.defaults(),
                    submitLabel: 'Start this plan',
                    onSubmit: (goal) => guard(
                      context,
                      () => ref.read(actionsProvider).completeOnboarding(goal),
                    ),
                  ),
                ),
                const SizedBox(height: Insets.m),
                if (ref.watch(syncProvider).on)
                  Text(
                    'Sync is on, but this account has no plan yet. Set one here and it will be shared.',
                    textAlign: TextAlign.center,
                    style: context.text.bodyMedium,
                  )
                else if (ref.watch(cloudProvider).configured)
                  TextButton(
                    onPressed: () => showSyncForm(context),
                    child: const Text('Get records from my other device'),
                  ),
                TextButton(
                  onPressed: () => importBackup(context, ref),
                  child: const Text('Restore from a backup instead'),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
