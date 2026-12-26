import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utilities/csv_export.dart';
import '../../core/utilities/day.dart';
import '../../core/utilities/files.dart';
import '../../core/utilities/format.dart';
import '../../providers/app_data.dart';
import '../../providers/preferences.dart';
import '../../providers/sync.dart';
import '../../repositories/backup_repository.dart';
import '../../shared/components/feedback.dart';
import '../../shared/widgets/basics.dart';

final filesProvider = Provider<FileService>((ref) => FileService());

Future<void> exportBackup(BuildContext context, WidgetRef ref) async {
  final files = ref.read(filesProvider);
  final name = 'ironlog-backup-${dayKey(ref.read(todayProvider))}.json';
  var saved = false;
  final ok = await guard(context, () async {
    final json = await ref.read(backupRepoProvider).exportJson();
    saved = await files.save(name, json);
    if (saved) await ref.read(preferencesProvider.notifier).markBackedUp();
  });
  if (ok && saved && context.mounted) showMessage(context, 'Backup saved');
}

/// Pick, validate, explain, then restore. Nothing changes before the last step.
Future<void> importBackup(BuildContext context, WidgetRef ref) async {
  BackupData? data;
  final ok = await guard(context, () async {
    final text = await ref.read(filesProvider).open();
    if (text != null) data = BackupData.parse(text);
  });
  if (!ok || data == null || !context.mounted) return;
  final backup = data!;

  final empty = await ref.read(backupRepoProvider).recordCount() == 0;
  if (!context.mounted) return;
  final mode = await showDialog<RestoreMode>(
    context: context,
    builder: (_) => _RestoreDialog(
      data: backup,
      deviceIsEmpty: empty,
      synced: ref.read(syncProvider).on,
    ),
  );
  if (mode == null || !context.mounted) return;

  RestoreResult? result;
  final restored = await guard(context, () async {
    if (mode == RestoreMode.replace && !empty) {
      // The way back if the wrong file was chosen.
      await ref
          .read(filesProvider)
          .saveSafetyCopy(await ref.read(backupRepoProvider).exportJson());
    }
    result = await ref.read(actionsProvider).restore(backup, mode);
  });
  if (!restored || !context.mounted) return;
  showMessage(
    context,
    mode == RestoreMode.replace
        ? 'Backup restored'
        : 'Added ${result!.added} records. '
              'Kept ${result!.kept} already on this device.',
  );
}

class _RestoreDialog extends StatelessWidget {
  const _RestoreDialog({
    required this.data,
    required this.deviceIsEmpty,
    required this.synced,
  });
  final bool synced;
  final BackupData data;
  final bool deviceIsEmpty;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final made = data.exportedAt;
    final contents = [
      for (final (table, one, many) in const [
        ('weight_entries', 'weigh-in', 'weigh-ins'),
        ('workouts', 'workout', 'workouts'),
        ('nutrition_entries', 'food entry', 'food entries'),
        ('journal_entries', 'journal page', 'journal pages'),
      ])
        '${data.count(table)} ${data.count(table) == 1 ? one : many}',
    ].join(', ');
    return AlertDialog(
      title: const Text('Restore this backup?'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${made == null ? 'This backup has' : 'Saved on ${Fmt.fullDate(made.toLocal())} with'} $contents.',
            ),
            if (!deviceIsEmpty) ...[
              const SizedBox(height: 14),
              const Text(
                '"Add missing" keeps everything on this device and adds only records it does not have.',
              ),
              const SizedBox(height: 10),
              Text(
                '"Replace all" deletes the records ${synced ? 'on all your synced devices' : 'on this device'} first. A copy is kept in the app\'s data folder.',
              ),
            ],
          ],
        ),
      ),
      actionsOverflowButtonSpacing: 8,
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        if (deviceIsEmpty)
          FilledButton(
            onPressed: () => Navigator.pop(context, RestoreMode.replace),
            child: const Text('Restore'),
          )
        else ...[
          TextButton(
            style: TextButton.styleFrom(foregroundColor: c.danger),
            onPressed: () => Navigator.pop(context, RestoreMode.replace),
            child: const Text('Replace all'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, RestoreMode.merge),
            child: const Text('Add missing'),
          ),
        ],
      ],
    );
  }
}

class DataSection extends ConsumerWidget {
  const DataSection({super.key});

  Future<void> _csv(
    BuildContext context,
    WidgetRef ref,
    String name,
    String Function(AppData) build,
  ) async {
    var saved = false;
    final ok = await guard(context, () async {
      saved = await ref
          .read(filesProvider)
          .save(
            '$name-${dayKey(ref.read(todayProvider))}.csv',
            build(ref.read(dataProvider)),
          );
    });
    if (ok && saved && context.mounted) showMessage(context, 'File saved');
  }

  Future<void> _erase(BuildContext context, WidgetRef ref) async {
    final yes = await confirm(
      context,
      title: 'Erase all records?',
      message:
          'Every weigh-in, workout, meal and journal page on this device will be deleted, along with your plan. This cannot be undone unless you have a backup.'
          '${ref.read(syncProvider).on ? ' Syncing stops here first, so your other devices and the online copy keep their records.' : ''}',
      action: 'Erase everything',
    );
    if (yes && context.mounted) {
      final router = GoRouter.of(context);
      final actions = ref.read(actionsProvider);
      final sync = ref.read(syncProvider.notifier);
      await guard(context, () async {
        // First, so that erasing this device does not erase the others.
        await sync.signOut();
        await actions.eraseEverything();
      });
      router.go('/');
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final prefs = ref.watch(preferencesProvider);
    final last = prefs.lastBackup;
    return SectionCard(
      title: 'Backup and export',
      subtitle: last == null
          ? 'No backup saved yet'
          : 'Last backup ${Fmt.fullDate(last)}',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton(
                onPressed: () => exportBackup(context, ref),
                child: const Text('Save backup'),
              ),
              OutlinedButton(
                onPressed: () => importBackup(context, ref),
                child: const Text('Restore backup'),
              ),
              OutlinedButton(
                onPressed: () => _csv(
                  context,
                  ref,
                  'ironlog-weight',
                  (d) => weightsCsv(d.goal, d.weights),
                ),
                child: const Text('Export weight (CSV)'),
              ),
              OutlinedButton(
                onPressed: () => _csv(
                  context,
                  ref,
                  'ironlog-days',
                  (d) =>
                      dailyCsv(d.goal, d.logs.values, ref.read(todayProvider)),
                ),
                child: const Text('Export daily records (CSV)'),
              ),
            ],
          ),
          const SizedBox(height: Insets.xl),
          Text('Remind me to back up', style: context.text.labelLarge),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (days, label) in const [
                (7, 'Weekly'),
                (14, 'Every 2 weeks'),
                (30, 'Monthly'),
                (0, 'Never'),
              ])
                ChoiceChip(
                  label: Text(label),
                  selected: prefs.backupEveryDays == days,
                  onSelected: (_) => ref
                      .read(preferencesProvider.notifier)
                      .setBackupEvery(days),
                ),
            ],
          ),
          const SizedBox(height: Insets.xl),
          const Divider(),
          const SizedBox(height: Insets.m),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              style: TextButton.styleFrom(
                foregroundColor: context.colors.danger,
              ),
              onPressed: () => _erase(context, ref),
              child: const Text('Erase all records'),
            ),
          ),
        ],
      ),
    );
  }
}
