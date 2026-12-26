import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/defaults.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utilities/day.dart';
import '../../core/utilities/format.dart';
import '../../core/utilities/ids.dart';
import '../../models/records.dart';
import '../../providers/app_data.dart';
import '../../repositories/weight_repository.dart';
import '../../shared/components/feedback.dart';
import '../../shared/widgets/basics.dart';
import '../../shared/widgets/date_field.dart';

/// Opens the weigh-in form. Editing the reading for [day] when there is one.
Future<void> showWeightForm(
  BuildContext context,
  WidgetRef ref, {
  WeightEntry? entry,
  DateTime? day,
}) {
  final data = ref.read(dataProvider);
  final DateTime today = ref.read(todayProvider);
  final target = day ?? today;
  final existing = entry ?? data.logs[target]?.weight;
  return showForm(
    context,
    title: existing == null ? 'Log weight' : 'Edit weight',
    child: _WeightForm(existing: existing, day: existing?.day ?? target),
  );
}

class _WeightForm extends ConsumerStatefulWidget {
  const _WeightForm({required this.existing, required this.day});
  final WeightEntry? existing;
  final DateTime day;

  @override
  ConsumerState<_WeightForm> createState() => _WeightFormState();
}

class _WeightFormState extends ConsumerState<_WeightForm> {
  final _form = GlobalKey<FormState>();
  late final _kg = TextEditingController(
    text: widget.existing == null ? '' : Fmt.kg(widget.existing!.kg),
  );
  late final _note = TextEditingController(text: widget.existing?.note ?? '');
  late DateTime _day = widget.day;
  bool _saving = false;

  @override
  void dispose() {
    _kg.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || !_form.currentState!.validate()) return;
    setState(() => _saving = true);
    final entry = WeightEntry(
      id: widget.existing?.id ?? newId(),
      day: _day,
      kg: parseDecimal(_kg.text)!,
      note: _note.text.trim(),
    );
    final saved = await _store(entry);
    if (!mounted) return;
    setState(() => _saving = false);
    if (saved) Navigator.pop(context);
  }

  /// False when it failed or the user chose to keep the existing reading.
  Future<bool> _store(WeightEntry entry) async {
    final actions = ref.read(actionsProvider);
    WeightEntry? clash;
    final ok = await guard(context, () async {
      try {
        await actions.saveWeight(entry);
      } on WeightConflict catch (e) {
        clash = e.existing;
      }
    });
    if (clash == null) return ok;
    if (!mounted) return false;
    final replace = await confirm(
      context,
      title: 'Replace this weigh-in?',
      message:
          '${Fmt.fullDate(entry.day)} already has '
          '${Fmt.kg(clash!.kg)} kg. Saving replaces it with '
          '${Fmt.kg(entry.kg)} kg.',
      action: 'Replace',
    );
    if (!replace || !mounted) return false;
    return guard(
      context,
      () => actions.saveWeight(entry, replaceExisting: true),
    );
  }

  @override
  Widget build(BuildContext context) {
    final latest = ref.watch(dataProvider).latestWeight;
    return Form(
      key: _form,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          NumberField(
            controller: _kg,
            label: 'Weight',
            unit: 'kg',
            decimal: true,
            required: true,
            autofocus: true,
            min: Limits.minKg,
            max: Limits.maxKg,
            helper: latest == null || widget.existing != null
                ? null
                : 'Last: ${Fmt.kg(latest.kg)} kg on ${Fmt.shortDate(latest.day)}',
            onSubmitted: _save,
          ),
          const SizedBox(height: Insets.m),
          DateField(
            label: 'Date',
            value: _day,
            first: makeDay(2000, 1, 1),
            last: ref.watch(todayProvider),
            onChanged: (d) => setState(() => _day = d),
          ),
          const SizedBox(height: Insets.m),
          TextFormField(
            controller: _note,
            decoration: const InputDecoration(
              labelText: 'Note (optional)',
              hintText: 'Before breakfast',
            ),
            maxLength: 200,
            buildCounter:
                (
                  _, {
                  required currentLength,
                  required isFocused,
                  required maxLength,
                }) => null,
          ),
          const SizedBox(height: Insets.xl),
          FilledButton(
            onPressed: _saving ? null : _save,
            child: const Text('Save weight'),
          ),
        ],
      ),
    );
  }
}
