import 'package:material_ui/material_ui.dart';

import '../../core/constants/defaults.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utilities/day.dart';
import '../../core/utilities/format.dart';
import '../../models/goal.dart';
import '../widgets/basics.dart';
import '../widgets/date_field.dart';

/// Every plan setting. Shared by onboarding and Settings.
class GoalForm extends StatefulWidget {
  const GoalForm({
    super.key,
    required this.initial,
    required this.submitLabel,
    required this.onSubmit,
  });

  final Goal initial;
  final String submitLabel;
  final Future<void> Function(Goal) onSubmit;

  @override
  State<GoalForm> createState() => _GoalFormState();
}

class _GoalFormState extends State<GoalForm> {
  final _form = GlobalKey<FormState>();
  late final _start = _text(Fmt.kg(widget.initial.startKg));
  late final _target = _text(Fmt.kg(widget.initial.targetKg));
  late final _days = _text('${widget.initial.totalDays}');
  late final _tolerance = _text(Fmt.kg(widget.initial.toleranceKg));
  late final _calories = _text('${widget.initial.calorieTarget}');
  late final _protein = _text('${widget.initial.proteinTarget}');
  late final _water = _text(Fmt.kg(widget.initial.waterTargetMl / 1000));
  late DateTime _date = widget.initial.startDate;
  String? _problem;
  bool _saving = false;

  static TextEditingController _text(String s) =>
      TextEditingController(text: s);

  @override
  void dispose() {
    for (final c in [
      _start, _target, _days, _tolerance, _calories, _protein, _water, //
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Goal? _read() {
    if (!_form.currentState!.validate()) return null;
    return Goal(
      startKg: parseDecimal(_start.text)!,
      targetKg: parseDecimal(_target.text)!,
      startDate: _date,
      totalDays: int.parse(_days.text),
      toleranceKg: parseDecimal(_tolerance.text)!,
      calorieTarget: int.parse(_calories.text),
      proteinTarget: int.parse(_protein.text),
      waterTargetMl: (parseDecimal(_water.text)! * 1000).round(),
    );
  }

  Future<void> _submit() async {
    if (_saving) return;
    final goal = _read();
    if (goal == null) return;
    if (goal.targetKg <= goal.startKg) {
      setState(
        () => _problem =
            'IRONLOG tracks weight gain, so the target must be above the starting weight.',
      );
      return;
    }
    setState(() {
      _problem = null;
      _saving = true;
    });
    await widget.onSubmit(goal);
    if (mounted) setState(() => _saving = false);
  }

  Widget _pair(Widget a, Widget b) => Padding(
    padding: const EdgeInsets.only(bottom: Insets.m),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: a),
        const SizedBox(width: Insets.m),
        Expanded(child: b),
      ],
    ),
  );

  /// What the numbers ask for, so an unrealistic plan is visible before saving.
  String? get _pace {
    final a = parseDecimal(_start.text), b = parseDecimal(_target.text);
    final d = int.tryParse(_days.text);
    if (a == null || b == null || d == null || d < 1 || b <= a) return null;
    final weekly = (b - a) / d * 7;
    final base =
        'This plan asks for ${Fmt.kg(double.parse(weekly.toStringAsFixed(2)))} kg a week.';
    return weekly > 0.5
        ? '$base That is fast: 0.25 to 0.5 kg a week is the usual advice for gaining mostly muscle.'
        : base;
  }

  @override
  Widget build(BuildContext context) => Form(
    key: _form,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _pair(
          NumberField(
            controller: _start,
            label: 'Starting weight',
            unit: 'kg',
            decimal: true,
            required: true,
            min: Limits.minKg,
            max: Limits.maxKg,
            onChanged: (_) => setState(() {}),
          ),
          NumberField(
            controller: _target,
            label: 'Target weight',
            unit: 'kg',
            decimal: true,
            required: true,
            min: Limits.minKg,
            max: Limits.maxKg,
            onChanged: (_) => setState(() {}),
          ),
        ),
        _pair(
          DateField(
            label: 'Start date',
            value: _date,
            first: makeDay(2000, 1, 1),
            last: makeDay(2100, 12, 31),
            onChanged: (d) => setState(() => _date = d),
          ),
          NumberField(
            controller: _days,
            label: 'Length',
            unit: 'days',
            required: true,
            min: Limits.minDays,
            max: Limits.maxDays,
            onChanged: (_) => setState(() {}),
          ),
        ),
        if (_pace != null) ...[
          Text(_pace!, style: context.text.bodySmall),
          const SizedBox(height: Insets.l),
        ],
        _pair(
          NumberField(
            controller: _calories,
            label: 'Daily calories',
            unit: 'kcal',
            required: true,
            min: 500,
            max: Limits.maxCalories,
          ),
          NumberField(
            controller: _protein,
            label: 'Daily protein',
            unit: 'g',
            required: true,
            min: 1,
            max: Limits.maxGrams,
          ),
        ),
        _pair(
          NumberField(
            controller: _water,
            label: 'Daily water',
            unit: 'L',
            decimal: true,
            required: true,
            min: 0.1,
            max: Limits.maxWaterMl / 1000,
          ),
          NumberField(
            controller: _tolerance,
            label: 'On-track margin',
            unit: 'kg',
            decimal: true,
            required: true,
            min: 0.1,
            max: 10,
            helper: 'How far from the plan still counts as on track',
          ),
        ),
        if (_problem != null) ...[
          Text(
            _problem!,
            style: context.text.bodyMedium!.copyWith(
              color: context.colors.danger,
            ),
          ),
          const SizedBox(height: Insets.m),
        ],
        const SizedBox(height: Insets.s),
        FilledButton(
          onPressed: _saving ? null : _submit,
          child: Text(widget.submitLabel),
        ),
      ],
    ),
  );
}
