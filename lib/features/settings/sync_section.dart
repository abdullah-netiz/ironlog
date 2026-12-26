import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utilities/format.dart';
import '../../providers/app_data.dart';
import '../../providers/sync.dart';
import '../../shared/components/feedback.dart';
import '../../shared/widgets/basics.dart';
import 'data_section.dart';

Future<void> showSyncForm(BuildContext context) => showForm(
  context,
  title: 'Sync with another device',
  child: const _AccountForm(),
);

String syncSummary(SyncStatus s, DateTime now) {
  if (s.busy) return 'Syncing';
  final waiting = switch (s.waiting) {
    0 => '',
    1 => '1 change waiting. ',
    final n => '$n changes waiting. ',
  };
  if (s.offline) return 'Offline. ${waiting}It will sync when you reconnect.';
  final last = s.lastSync;
  if (last == null) return '${waiting}Not synced yet';
  final ago = now.difference(last);
  final when = ago.inMinutes < 1
      ? 'just now'
      : ago.inHours < 1
      ? '${ago.inMinutes} min ago'
      : ago.inDays < 1
      ? '${ago.inHours} h ago'
      : 'on ${Fmt.fullDate(last)}';
  return '${waiting}Synced $when';
}

class SyncSection extends ConsumerWidget {
  const SyncSection({super.key});

  Future<void> _signOut(BuildContext context, WidgetRef ref) async {
    final yes = await confirm(
      context,
      title: 'Stop syncing this device?',
      message:
          'Your records stay on this device and in the online copy. Changes made here are no longer shared until you sign in again.',
      action: 'Stop syncing',
      destructive: false,
    );
    if (yes && context.mounted) {
      await guard(context, ref.read(syncProvider.notifier).signOut);
    }
  }

  void _delete(BuildContext context) => showForm(
    context,
    title: 'Delete the online copy?',
    child: const _DeleteForm(),
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(syncProvider);
    final c = context.colors;
    if (!s.on && !ref.watch(cloudProvider).configured) {
      return const SectionCard(
        title: 'Sync',
        subtitle: 'Not included in this build',
        child: Text(
          'This copy of IRONLOG was built without a sync service. Everything else works as normal.',
        ),
      );
    }
    if (!s.on) {
      return SectionCard(
        title: 'Sync',
        subtitle: 'Off. Records stay on this device.',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Keep your phone and computer up to date with each other. Records are encrypted before they leave this device.',
            ),
            const SizedBox(height: Insets.l),
            FilledButton(
              onPressed: () => showSyncForm(context),
              child: const Text('Set up sync'),
            ),
          ],
        ),
      );
    }
    return SectionCard(
      title: 'Sync',
      subtitle: s.email,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (s.busy)
                const SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              else
                Icon(
                  s.problem != null
                      ? Icons.error_outline_rounded
                      : s.offline
                      ? Icons.cloud_off_rounded
                      : Icons.cloud_done_outlined,
                  size: 18,
                  color: s.problem != null
                      ? c.warning
                      : s.offline
                      ? c.muted
                      : c.accent,
                ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  s.problem != null && !s.busy
                      ? s.problem!
                      : syncSummary(s, ref.watch(clockProvider)()),
                ),
              ),
            ],
          ),
          const SizedBox(height: Insets.l),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton(
                onPressed: s.busy
                    ? null
                    : () => ref.read(syncProvider.notifier).sync(),
                child: const Text('Sync now'),
              ),
              TextButton(
                onPressed: () => showSyncForm(context),
                child: const Text('Sign in again'),
              ),
              TextButton(
                onPressed: () => _signOut(context, ref),
                child: const Text('Stop syncing'),
              ),
              TextButton(
                style: TextButton.styleFrom(foregroundColor: c.danger),
                onPressed: () => _delete(context),
                child: const Text('Delete online copy'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _AccountForm extends ConsumerStatefulWidget {
  const _AccountForm();
  @override
  ConsumerState<_AccountForm> createState() => _AccountFormState();
}

class _AccountFormState extends ConsumerState<_AccountForm> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _create = true;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (ref.read(syncProvider).email case final email?) {
      _email.text = email;
      _create = false;
    }
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy || !_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final sync = ref.read(syncProvider.notifier);
    final backup = ref.read(backupRepoProvider);
    final files = ref.read(filesProvider);
    final error = await explain(() async {
      if (await backup.recordCount() > 0) {
        // Joining merges two sets of records; this is the way back.
        await files.saveSafetyCopy(await backup.exportJson());
      }
      await sync.signIn(_email.text, _password.text, create: _create);
    });
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = error;
    });
    if (error == null) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => Form(
    key: _form,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (create, label) in const [
              (true, 'First device'),
              (false, 'I already have an account'),
            ])
              ChoiceChip(
                label: Text(label),
                selected: _create == create,
                onSelected: _busy
                    ? null
                    : (_) => setState(() {
                        _create = create;
                        _error = null;
                      }),
              ),
          ],
        ),
        const SizedBox(height: Insets.l),
        AutofillGroup(
          child: Column(
            children: [
              TextFormField(
                controller: _email,
                enabled: !_busy,
                keyboardType: TextInputType.emailAddress,
                autofillHints: const [AutofillHints.email],
                autocorrect: false,
                decoration: const InputDecoration(labelText: 'Email'),
                validator: (v) =>
                    RegExp(r'^\S+@\S+\.\S+$').hasMatch(v?.trim() ?? '')
                    ? null
                    : 'Enter an email address',
              ),
              const SizedBox(height: Insets.m),
              PasswordField(
                controller: _password,
                label: 'Password',
                enabled: !_busy,
                isNew: _create,
                validator: (v) => _create && (v?.length ?? 0) < 10
                    ? 'Use at least 10 characters'
                    : (v ?? '').isEmpty
                    ? 'Enter your password'
                    : null,
                onSubmitted: _submit,
              ),
              if (_create) ...[
                const SizedBox(height: Insets.m),
                PasswordField(
                  label: 'Password again',
                  enabled: !_busy,
                  isNew: true,
                  validator: (v) => v == _password.text
                      ? null
                      : 'The two passwords are different',
                  onSubmitted: _submit,
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: Insets.m),
        Text(
          _create
              ? 'This password also encrypts your records, so nobody can reset it for you. Write it down. If you lose it, your records stay on your devices, and you can set up sync again with another email.'
              : 'Records on this device and in your account are combined. Where both have the same entry, the newest one is kept.',
          style: context.text.bodySmall,
        ),
        if (_error != null) ...[
          const SizedBox(height: Insets.m),
          Semantics(
            liveRegion: true,
            child: Text(
              _error!,
              style: context.text.bodyMedium!.copyWith(
                color: context.colors.danger,
              ),
            ),
          ),
        ],
        const SizedBox(height: Insets.l),
        FilledButton(
          onPressed: _busy ? null : _submit,
          child: Text(
            _busy
                ? 'Connecting'
                : _create
                ? 'Create account and sync'
                : 'Sign in and sync',
          ),
        ),
      ],
    ),
  );
}

class _DeleteForm extends ConsumerStatefulWidget {
  const _DeleteForm();
  @override
  ConsumerState<_DeleteForm> createState() => _DeleteFormState();
}

class _DeleteFormState extends ConsumerState<_DeleteForm> {
  final _password = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy || _password.text.isEmpty) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final error = await explain(
      () => ref.read(syncProvider.notifier).deleteOnline(_password.text),
    );
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = error;
    });
    if (error == null) {
      showMessage(context, 'Online copy deleted');
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const Text(
        'This deletes your sync account and everything stored online. Syncing stops on all your devices, and each one keeps its own records.',
      ),
      const SizedBox(height: Insets.l),
      PasswordField(
        controller: _password,
        label: 'Sync password',
        enabled: !_busy,
        onSubmitted: _submit,
      ),
      if (_error != null) ...[
        const SizedBox(height: Insets.m),
        Text(
          _error!,
          style: context.text.bodyMedium!.copyWith(
            color: context.colors.danger,
          ),
        ),
      ],
      const SizedBox(height: Insets.l),
      FilledButton(
        style: FilledButton.styleFrom(
          backgroundColor: context.colors.danger,
          foregroundColor: Theme.of(context).colorScheme.onError,
        ),
        onPressed: _busy ? null : _submit,
        child: Text(_busy ? 'Deleting' : 'Delete online copy'),
      ),
    ],
  );
}

class PasswordField extends StatefulWidget {
  const PasswordField({
    super.key,
    this.controller,
    required this.label,
    required this.onSubmitted,
    this.enabled = true,
    this.isNew = false,
    this.validator,
  });

  final TextEditingController? controller;
  final String label;
  final VoidCallback onSubmitted;
  final bool enabled;
  final bool isNew;
  final FormFieldValidator<String>? validator;

  @override
  State<PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<PasswordField> {
  bool _hidden = true;

  @override
  Widget build(BuildContext context) => TextFormField(
    controller: widget.controller,
    enabled: widget.enabled,
    obscureText: _hidden,
    autofillHints: [
      widget.isNew ? AutofillHints.newPassword : AutofillHints.password,
    ],
    validator: widget.validator,
    onFieldSubmitted: (_) => widget.onSubmitted(),
    decoration: InputDecoration(
      labelText: widget.label,
      suffixIcon: IconButton(
        tooltip: _hidden ? 'Show password' : 'Hide password',
        onPressed: () => setState(() => _hidden = !_hidden),
        icon: Icon(
          _hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined,
          size: 20,
        ),
      ),
    ),
  );
}
