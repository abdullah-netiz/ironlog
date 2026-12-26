import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utilities/format.dart';
import '../../models/records.dart';
import '../../providers/app_data.dart';
import '../../shared/widgets/basics.dart';
import '../../shared/widgets/date_field.dart';
import '../shell/back_to_log.dart';
import 'nutrition_widgets.dart';

class NutritionScreen extends ConsumerStatefulWidget {
  const NutritionScreen({super.key});

  @override
  ConsumerState<NutritionScreen> createState() => _NutritionScreenState();
}

class _NutritionScreenState extends ConsumerState<NutritionScreen> {
  DateTime? _picked;

  @override
  Widget build(BuildContext context) {
    final today = ref.watch(todayProvider);
    final day = _picked ?? today;
    final log = ref.watch(dataProvider).log(day);

    final totals = SectionCard(
      title: 'Daily totals',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          NutritionTotals(log: log),
          const SizedBox(height: Insets.xl),
          WaterButtons(log: log),
        ],
      ),
    );
    final meals = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final meal in Meal.values)
          Padding(
            padding: const EdgeInsets.only(bottom: Insets.m),
            child: Builder(
              builder: (context) {
                final entries = log.food.where((f) => f.meal == meal).toList();
                final kcal = entries.fold(0.0, (s, f) => s + f.calories);
                return SectionCard(
                  title: meal.label,
                  subtitle: entries.isEmpty
                      ? 'Nothing logged'
                      : '${Fmt.whole(kcal)} kcal',
                  trailing: IconButton(
                    tooltip: 'Add to ${meal.label.toLowerCase()}',
                    onPressed: () =>
                        showFoodForm(context, day: day, meal: meal),
                    icon: Icon(Icons.add_rounded, color: context.colors.text),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [for (final f in entries) FoodRow(entry: f)],
                  ),
                );
              },
            ),
          ),
      ],
    );

    return PageFrame(
      title: 'Nutrition',
      subtitle: day == today
          ? 'Today, ${Fmt.shortDate(day)}'
          : Fmt.longDate(day),
      leading: backToLog(context),
      actions: [
        DayStepper(
          day: day,
          today: today,
          last: today,
          onChanged: (d) => setState(() => _picked = d == today ? null : d),
        ),
      ],
      children: [
        LayoutBuilder(
          builder: (context, box) => box.maxWidth < 760
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    totals,
                    const SizedBox(height: Insets.m),
                    meals,
                  ],
                )
              : Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: 4, child: totals),
                    const SizedBox(width: Insets.m),
                    Expanded(flex: 5, child: meals),
                  ],
                ),
        ),
      ],
    );
  }
}
