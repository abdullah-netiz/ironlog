import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/defaults.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utilities/day.dart';
import '../../core/utilities/format.dart';
import '../../core/utilities/ids.dart';
import '../../models/records.dart';
import '../../providers/app_data.dart';
import '../../shared/components/feedback.dart';
import '../../shared/widgets/basics.dart';
import '../../shared/widgets/date_field.dart';

/// Full screen on phones, a large dialog on desktop.
Future<void> openWorkoutEditor(
  BuildContext context, {
  Workout? workout,
  required DateTime day,
}) {
  final editor = WorkoutEditor(workout: workout, day: day);
  if (MediaQuery.sizeOf(context).width < Breakpoints.sidebar) {
    return Navigator.of(
      context,
      rootNavigator: true,
    ).push(MaterialPageRoute(fullscreenDialog: true, builder: (_) => editor));
  }
  return showDialog(
    context: context,
    barrierDismissible: false,
    builder: (_) => Dialog(
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760, maxHeight: 820),
        child: editor,
      ),
    ),
  );
}

class _Row {
  _Row([Exercise? e])
    : id = e?.id ?? newId(),
      name = TextEditingController(text: e?.name ?? ''),
      sets = TextEditingController(text: e?.sets?.toString() ?? ''),
      reps = TextEditingController(text: e?.reps?.toString() ?? ''),
      kg = TextEditingController(text: e?.kg == null ? '' : Fmt.kg(e!.kg!)),
      note = TextEditingController(text: e?.note ?? '');

  final String id;
  final TextEditingController name, sets, reps, kg, note;
  final focus = FocusNode();

  List<TextEditingController> get all => [name, sets, reps, kg, note];

  Exercise read() => Exercise(
    id: id,
    name: name.text.trim(),
    sets: int.tryParse(sets.text),
    reps: int.tryParse(reps.text),
    kg: parseDecimal(kg.text),
    note: note.text.trim(),
  );

  void dispose() {
    for (final c in all) {
      c.dispose();
    }
    focus.dispose();
  }
}

class WorkoutEditor extends ConsumerStatefulWidget {
  const WorkoutEditor({super.key, this.workout, required this.day});
  final Workout? workout;
  final DateTime day;

  @override
  ConsumerState<WorkoutEditor> createState() => _WorkoutEditorState();
}

class _WorkoutEditorState extends ConsumerState<WorkoutEditor> {
  final _form = GlobalKey<FormState>();
  late final String _id = widget.workout?.id ?? newId();
  late DateTime _day = widget.workout?.day ?? widget.day;
  late WorkoutCategory _category =
      widget.workout?.category ?? WorkoutCategory.push;
  late final _custom = TextEditingController(
    text: widget.workout?.customName ?? '',
  );
  late final _minutes = TextEditingController(
    text: widget.workout?.minutes?.toString() ?? '',
  );
  late final _note = TextEditingController(text: widget.workout?.note ?? '');
  late final List<_Row> _rows = [
    for (final e in widget.workout?.exercises ?? const <Exercise>[]) _Row(e),
  ];
  late final String _original;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    if (widget.workout == null) _rows.add(_Row());
    _original = _snapshot();
  }

  @override
  void dispose() {
    _custom.dispose();
    _minutes.dispose();
    _note.dispose();
    for (final r in _rows) {
      r.dispose();
    }
    super.dispose();
  }

  String _snapshot() => [
    dayKey(_day),
    _category.name,
    _custom.text,
    _minutes.text,
    _note.text,
    for (final r in _rows) ...r.all.map((c) => c.text),
  ].join('\u0000');

  bool get _isRest => _category == WorkoutCategory.rest;

  Future<void> _save() async {
    if (_saving || !_form.currentState!.validate()) return;
    setState(() => _saving = true);
    final workout = Workout(
      id: _id,
      day: _day,
      category: _category,
      customName: _category == WorkoutCategory.custom
          ? _custom.text.trim()
          : '',
      minutes: _isRest ? null : int.tryParse(_minutes.text),
      note: _note.text.trim(),
      exercises: _isRest
          ? const []
          : _rows.map((r) => r.read()).where((e) => e.name.isNotEmpty).toList(),
    );
    final ok = await guard(
      context,
      () => ref.read(actionsProvider).saveWorkout(workout),
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) Navigator.pop(context);
  }

  Future<void> _close() async {
    final leave =
        _snapshot() == _original ||
        await confirm(
          context,
          title: 'Discard this workout?',
          message: 'Your changes have not been saved.',
          action: 'Discard',
        );
    if (leave && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    const gap = SizedBox(height: Insets.m);
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) _close();
      },
      child: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.escape): _close,
          const SingleActivator(LogicalKeyboardKey.enter, control: true): _save,
        },
        child: Scaffold(
          backgroundColor: context.colors.surface,
          appBar: AppBar(
            backgroundColor: context.colors.surface,
            leading: IconButton(
              tooltip: 'Close',
              onPressed: _close,
              icon: const Icon(Icons.close_rounded),
            ),
            title: Text(
              widget.workout == null ? 'New workout' : 'Edit workout',
            ),
            actions: [
              Padding(
                padding: const EdgeInsets.only(right: 16),
                child: FilledButton(
                  onPressed: _saving ? null : _save,
                  child: const Text('Save workout'),
                ),
              ),
            ],
          ),
          body: Form(
            key: _form,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final c in WorkoutCategory.values)
                      ChoiceChip(
                        label: Text(c.label),
                        selected: _category == c,
                        onSelected: (_) => setState(() => _category = c),
                      ),
                  ],
                ),
                const SizedBox(height: Insets.l),
                if (_category == WorkoutCategory.custom) ...[
                  TextFormField(
                    controller: _custom,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(
                      labelText: 'Workout name',
                    ),
                    validator: (v) =>
                        (v ?? '').trim().isEmpty ? 'Name this workout' : null,
                  ),
                  gap,
                ],
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: DateField(
                        label: 'Date',
                        value: _day,
                        first: makeDay(2000, 1, 1),
                        last: ref.watch(todayProvider),
                        onChanged: (d) => setState(() => _day = d),
                      ),
                    ),
                    if (!_isRest) ...[
                      const SizedBox(width: Insets.m),
                      Expanded(
                        child: NumberField(
                          controller: _minutes,
                          label: 'Duration',
                          unit: 'min',
                          max: 1440,
                        ),
                      ),
                    ],
                  ],
                ),
                gap,
                TextFormField(
                  controller: _note,
                  minLines: 1,
                  maxLines: 4,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    labelText: 'Notes (optional)',
                  ),
                ),
                const SizedBox(height: Insets.xl),
                if (_isRest)
                  Text(
                    'A rest day excuses the workout on your checklist, so it does not count against you.',
                    style: context.text.bodyMedium!.copyWith(
                      color: context.colors.muted,
                    ),
                  )
                else ...[
                  Text('Exercises', style: context.text.titleMedium),
                  gap,
                  for (final (i, r) in _rows.indexed) ...[
                    _ExerciseFields(
                      key: ValueKey(r.id),
                      row: r,
                      index: i,
                      day: _day,
                      workoutId: _id,
                      onRemove: () => setState(() {
                        final removed = _rows.removeAt(i);
                        WidgetsBinding.instance.addPostFrameCallback(
                          (_) => removed.dispose(),
                        );
                      }),
                    ),
                    gap,
                  ],
                  OutlinedButton.icon(
                    onPressed: () => setState(() => _rows.add(_Row())),
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: const Text('Add exercise'),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ExerciseFields extends ConsumerStatefulWidget {
  const _ExerciseFields({
    super.key,
    required this.row,
    required this.index,
    required this.day,
    required this.workoutId,
    required this.onRemove,
  });

  final _Row row;
  final int index;
  final DateTime day;
  final String workoutId;
  final VoidCallback onRemove;

  @override
  ConsumerState<_ExerciseFields> createState() => _ExerciseFieldsState();
}

class _ExerciseFieldsState extends ConsumerState<_ExerciseFields> {
  PreviousPerformance? _previous;
  int _lookup = 0;

  @override
  void initState() {
    super.initState();
    widget.row.name.addListener(_find);
    _find();
  }

  @override
  void didUpdateWidget(_ExerciseFields old) {
    super.didUpdateWidget(old);
    if (old.day != widget.day) _find();
  }

  @override
  void dispose() {
    widget.row.name.removeListener(_find);
    super.dispose();
  }

  Future<void> _find() async {
    final ticket = ++_lookup;
    final name = widget.row.name.text.trim();
    PreviousPerformance? found;
    if (name.isNotEmpty) {
      try {
        found = await ref
            .read(workoutRepoProvider)
            .previous(
              name,
              before: widget.day,
              excludeWorkout: widget.workoutId,
            );
      } catch (e) {
        debugPrint('Previous performance lookup failed: $e');
      }
    }
    // Typing starts a new lookup each time; only the newest may show.
    if (mounted && ticket == _lookup && found != _previous) {
      setState(() => _previous = found);
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.row;
    final c = context.colors;
    final names = {
      for (final w in ref.watch(dataProvider).workouts)
        for (final e in w.exercises) e.name.toLowerCase(): e.name,
    }.values.toList();
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        border: Border.all(color: c.border),
        borderRadius: BorderRadius.circular(Radii.card),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: LayoutBuilder(
                  builder: (context, box) => RawAutocomplete<String>(
                    textEditingController: r.name,
                    focusNode: r.focus,
                    optionsBuilder: (v) {
                      final q = v.text.trim().toLowerCase();
                      if (q.isEmpty) return const [];
                      return names
                          .where(
                            (n) =>
                                n.toLowerCase().contains(q) &&
                                n.toLowerCase() != q,
                          )
                          .take(5);
                    },
                    fieldViewBuilder: (context, controller, focus, submit) =>
                        TextFormField(
                          controller: controller,
                          focusNode: focus,
                          textCapitalization: TextCapitalization.sentences,
                          decoration: InputDecoration(
                            labelText: 'Exercise ${widget.index + 1}',
                            hintText: 'Bench press',
                          ),
                          onFieldSubmitted: (_) => submit(),
                          validator: (v) {
                            final others = [r.sets, r.reps, r.kg, r.note];
                            return (v ?? '').trim().isEmpty &&
                                    others.any((c) => c.text.trim().isNotEmpty)
                                ? 'Name this exercise'
                                : null;
                          },
                        ),
                    optionsViewBuilder: (context, select, options) => Align(
                      alignment: Alignment.topLeft,
                      child: Material(
                        color: c.raised,
                        elevation: 4,
                        borderRadius: BorderRadius.circular(Radii.control),
                        clipBehavior: Clip.antiAlias,
                        child: SizedBox(
                          width: box.maxWidth,
                          child: ListView(
                            padding: EdgeInsets.zero,
                            shrinkWrap: true,
                            children: [
                              for (final o in options)
                                ListTile(
                                  dense: true,
                                  title: Text(
                                    o,
                                    style: context.text.bodyMedium,
                                  ),
                                  onTap: () => select(o),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 4),
              IconButton(
                tooltip: 'Remove exercise ${widget.index + 1}',
                onPressed: widget.onRemove,
                icon: const Icon(Icons.delete_outline_rounded),
              ),
            ],
          ),
          if (_previous case final p?) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                const Icon(Icons.history_rounded, size: 16),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Last time, ${Fmt.shortDate(p.day)}: ${describeSets(p.exercise)}',
                    style: context.text.bodySmall,
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: Insets.m),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: NumberField(controller: r.sets, label: 'Sets', max: 100),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: NumberField(
                  controller: r.reps,
                  label: 'Reps',
                  max: 1000,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: NumberField(
                  controller: r.kg,
                  label: 'Weight',
                  unit: 'kg',
                  decimal: true,
                  max: 1000,
                ),
              ),
            ],
          ),
          const SizedBox(height: Insets.m),
          TextFormField(
            controller: r.note,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Notes (optional)'),
          ),
        ],
      ),
    );
  }
}

/// `3 × 8 at 40 kg`, leaving out whatever was not recorded.
String describeSets(Exercise e) {
  final volume = switch ((e.sets, e.reps)) {
    (final s?, final r?) => '$s × $r',
    (final s?, null) => s == 1 ? '1 set' : '$s sets',
    (null, final r?) => r == 1 ? '1 rep' : '$r reps',
    _ => '',
  };
  final load = e.kg == null ? '' : '${Fmt.kg(e.kg!)} kg';
  if (volume.isEmpty && load.isEmpty) return 'no numbers recorded';
  if (volume.isEmpty) return load;
  return load.isEmpty ? volume : '$volume at $load';
}
