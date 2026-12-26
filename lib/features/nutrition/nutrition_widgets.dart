import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/defaults.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utilities/format.dart';
import '../../core/utilities/ids.dart';
import '../../models/day_log.dart';
import '../../models/records.dart';
import '../../providers/app_data.dart';
import '../../shared/components/feedback.dart';
import '../../shared/widgets/basics.dart';

/// Calories, protein and water against their targets, plus carbs and fat.
class NutritionTotals extends StatelessWidget {
  const NutritionTotals({super.key, required this.log});
  final DayLog log;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Meter(
        label: 'Calories',
        value: log.calories,
        target: log.goal.calorieTarget.toDouble(),
        unit: 'kcal',
      ),
      const SizedBox(height: Insets.l),
      Meter(
        label: 'Protein',
        value: log.protein,
        target: log.goal.proteinTarget.toDouble(),
        unit: 'g',
      ),
      const SizedBox(height: Insets.l),
      Meter(
        label: 'Water',
        value: log.waterMl.toDouble(),
        target: log.goal.waterTargetMl.toDouble(),
        unit: 'L',
        format: (v) => Fmt.kg(v / 1000),
      ),
      const SizedBox(height: Insets.l),
      Row(
        children: [
          Expanded(
            child: Text(
              'Carbohydrates ${Fmt.whole(log.carbs)} g',
              style: context.text.bodyMedium,
            ),
          ),
          Expanded(
            child: Text(
              'Fats ${Fmt.whole(log.fat)} g',
              style: context.text.bodyMedium,
            ),
          ),
        ],
      ),
    ],
  );
}

class WaterButtons extends ConsumerWidget {
  const WaterButtons({super.key, required this.log});
  final DayLog log;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    void add(int ml) =>
        guard(context, () => ref.read(actionsProvider).addWater(log.day, ml));
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (final ml in const [250, 500, 1000])
          OutlinedButton.icon(
            onPressed: log.waterMl + ml > Limits.maxWaterMl
                ? null
                : () => add(ml),
            icon: const Icon(Icons.water_drop_outlined, size: 16),
            label: Text('+${ml < 1000 ? '$ml ml' : '1 L'}'),
          ),
        TextButton(
          onPressed: log.waterMl == 0 ? null : () => add(-250),
          child: const Text('Remove 250 ml'),
        ),
      ],
    );
  }
}

class FoodRow extends ConsumerWidget {
  const FoodRow({super.key, required this.entry, this.showMeal = false});
  final FoodEntry entry;
  final bool showMeal;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final details = [
      if (showMeal) entry.meal.label,
      '${Fmt.whole(entry.protein)} g protein',
      if (entry.carbs > 0) '${Fmt.whole(entry.carbs)} g carbs',
      if (entry.fat > 0) '${Fmt.whole(entry.fat)} g fat',
    ].join(', ');
    return InkWell(
      borderRadius: BorderRadius.circular(Radii.control),
      onTap: () => showFoodForm(context, entry: entry, day: entry.day),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    entry.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.bodyLarge!.copyWith(height: 1.3),
                  ),
                  Text(details, style: context.text.bodySmall),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Text(
              '${Fmt.whole(entry.calories)} kcal',
              style: context.text.titleSmall,
            ),
            IconButton(
              tooltip: 'Delete ${entry.name}',
              onPressed: () => deleteFood(context, ref, entry),
              icon: const Icon(Icons.delete_outline_rounded, size: 18),
            ),
          ],
        ),
      ),
    );
  }
}

/// Deletes straight away and offers undo, which is quicker than a question for
/// something this small.
Future<void> deleteFood(
  BuildContext context,
  WidgetRef ref,
  FoodEntry entry,
) async {
  final actions = ref.read(actionsProvider);
  final ok = await guard(context, () => actions.deleteFood(entry.id));
  if (ok && context.mounted) {
    showMessage(
      context,
      'Deleted ${entry.name}',
      action: SnackBarAction(
        label: 'Undo',
        onPressed: () => actions.saveFood(entry),
      ),
    );
  }
}

class DayNutritionCard extends ConsumerWidget {
  const DayNutritionCard({super.key, required this.log, required this.locked});
  final DayLog log;
  final bool locked;

  @override
  Widget build(BuildContext context, WidgetRef ref) => SectionCard(
    title: 'Nutrition',
    trailing: locked
        ? null
        : OutlinedButton(
            onPressed: () => showFoodForm(context, day: log.day),
            child: const Text('Add food'),
          ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        NutritionTotals(log: log),
        if (!locked) ...[
          const SizedBox(height: Insets.l),
          WaterButtons(log: log),
        ],
        if (log.food.isNotEmpty) ...[
          const SizedBox(height: Insets.l),
          const Divider(),
          const SizedBox(height: Insets.s),
          for (final f in log.food) FoodRow(entry: f, showMeal: true),
        ],
      ],
    ),
  );
}

Future<void> showFoodForm(
  BuildContext context, {
  FoodEntry? entry,
  required DateTime day,
  Meal? meal,
}) => showForm(
  context,
  title: entry == null ? 'Add food' : 'Edit food',
  child: _FoodForm(entry: entry, day: day, meal: meal),
);

class _FoodForm extends ConsumerStatefulWidget {
  const _FoodForm({this.entry, required this.day, this.meal});
  final FoodEntry? entry;
  final DateTime day;
  final Meal? meal;

  @override
  ConsumerState<_FoodForm> createState() => _FoodFormState();
}

class _FoodFormState extends ConsumerState<_FoodForm> {
  final _form = GlobalKey<FormState>();
  late Meal _meal = widget.entry?.meal ?? widget.meal ?? _mealForNow();
  late final _name = TextEditingController(text: widget.entry?.name ?? '');
  late final _calories = _amount(widget.entry?.calories);
  late final _protein = _amount(widget.entry?.protein);
  late final _carbs = _amount(widget.entry?.carbs);
  late final _fat = _amount(widget.entry?.fat);
  bool _saving = false;

  static TextEditingController _amount(double? v) =>
      TextEditingController(text: v == null || v == 0 ? '' : Fmt.kg(v));

  static Meal _mealForNow() => switch (DateTime.now().hour) {
    >= 4 && < 11 => Meal.breakfast,
    >= 11 && < 16 => Meal.lunch,
    >= 18 && < 23 => Meal.dinner,
    _ => Meal.snacks,
  };

  @override
  void dispose() {
    for (final c in [_name, _calories, _protein, _carbs, _fat]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || !_form.currentState!.validate()) return;
    setState(() => _saving = true);
    double read(TextEditingController c) => parseDecimal(c.text) ?? 0;
    final ok = await guard(
      context,
      () => ref
          .read(actionsProvider)
          .saveFood(
            FoodEntry(
              id: widget.entry?.id ?? newId(),
              day: widget.day,
              meal: _meal,
              name: _name.text.trim(),
              calories: read(_calories),
              protein: read(_protein),
              carbs: read(_carbs),
              fat: read(_fat),
            ),
          ),
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    // Foods logged before, newest first, so a repeat meal is one tap.
    final past = <String, FoodEntry>{};
    final logs = ref.watch(dataProvider).logs.values.toList()
      ..sort((a, b) => b.day.compareTo(a.day));
    for (final f in logs.expand((l) => l.food.reversed)) {
      past.putIfAbsent(f.name.toLowerCase(), () => f);
    }
    const gap = SizedBox(height: Insets.m);
    return Form(
      key: _form,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final m in Meal.values)
                ChoiceChip(
                  label: Text(m.label),
                  selected: _meal == m,
                  onSelected: (_) => setState(() => _meal = m),
                ),
            ],
          ),
          const SizedBox(height: Insets.l),
          TextFormField(
            controller: _name,
            autofocus: widget.entry == null,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'Food',
              hintText: 'Oats with milk',
            ),
            validator: (v) =>
                (v ?? '').trim().isEmpty ? 'Enter what you ate' : null,
          ),
          if (widget.entry == null && past.isNotEmpty) ...[
            const SizedBox(height: Insets.s),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final f in past.values.take(5))
                  ActionChip(
                    label: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 160),
                      child: Text(f.name, overflow: TextOverflow.ellipsis),
                    ),
                    tooltip: 'Fill in ${f.name}',
                    onPressed: () {
                      _name.text = f.name;
                      _calories.text = Fmt.kg(f.calories);
                      _protein.text = Fmt.kg(f.protein);
                      _carbs.text = Fmt.kg(f.carbs);
                      _fat.text = Fmt.kg(f.fat);
                    },
                  ),
              ],
            ),
          ],
          gap,
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: NumberField(
                  controller: _calories,
                  label: 'Calories',
                  unit: 'kcal',
                  decimal: true,
                  required: true,
                  max: Limits.maxCalories,
                ),
              ),
              const SizedBox(width: Insets.m),
              Expanded(
                child: NumberField(
                  controller: _protein,
                  label: 'Protein',
                  unit: 'g',
                  decimal: true,
                  max: Limits.maxGrams,
                ),
              ),
            ],
          ),
          gap,
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: NumberField(
                  controller: _carbs,
                  label: 'Carbs',
                  unit: 'g',
                  decimal: true,
                  max: Limits.maxGrams,
                ),
              ),
              const SizedBox(width: Insets.m),
              Expanded(
                child: NumberField(
                  controller: _fat,
                  label: 'Fats',
                  unit: 'g',
                  decimal: true,
                  max: Limits.maxGrams,
                  onSubmitted: _save,
                ),
              ),
            ],
          ),
          const SizedBox(height: Insets.xl),
          FilledButton(
            onPressed: _saving ? null : _save,
            child: const Text('Save food'),
          ),
        ],
      ),
    );
  }
}
