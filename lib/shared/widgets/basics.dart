import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../core/constants/defaults.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utilities/format.dart';
import '../../models/day_log.dart';

class AppCard extends StatelessWidget {
  const AppCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(20),
    this.onTap,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Material(
      color: c.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Radii.card),
        side: BorderSide(color: c.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

/// A card with a heading and an optional control on the right.
class SectionCard extends StatelessWidget {
  const SectionCard({
    super.key,
    required this.title,
    required this.child,
    this.subtitle,
    this.trailing,
  });

  final String title;
  final String? subtitle;
  final Widget? trailing;
  final Widget child;

  @override
  Widget build(BuildContext context) => AppCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(
                    header: true,
                    child: Text(title, style: context.text.titleMedium),
                  ),
                  if (subtitle != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(subtitle!, style: context.text.bodySmall),
                    ),
                ],
              ),
            ),
            ?trailing,
          ],
        ),
        const SizedBox(height: Insets.m),
        child,
      ],
    ),
  );
}

/// Page frame shared by the main screens: title, actions and scrolling body.
class PageFrame extends StatelessWidget {
  const PageFrame({
    super.key,
    required this.title,
    required this.children,
    this.subtitle,
    this.actions = const [],
    this.floatingAction,
    this.maxWidth = 1160,
    this.leading,
  });

  final String title;
  final String? subtitle;
  final List<Widget> actions;

  /// Shown on phones in place of [actions], within thumb reach.
  final Widget? floatingAction;
  final List<Widget> children;
  final double maxWidth;
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    final desktop = MediaQuery.sizeOf(context).width >= Breakpoints.sidebar;
    final side = desktop ? Insets.xxl : Insets.l;
    return Scaffold(
      floatingActionButton: desktop ? null : floatingAction,
      body: SafeArea(
        bottom: false,
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: maxWidth + side * 2),
            child: ListView(
              padding: EdgeInsets.fromLTRB(
                side,
                desktop ? 28 : 16,
                side,
                floatingAction != null && !desktop ? 96 : 32,
              ),
              children: [
                Row(
                  children: [
                    if (leading != null) ...[
                      leading!,
                      const SizedBox(width: 8),
                    ],
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Semantics(
                            header: true,
                            child: Text(
                              title,
                              style: context.text.headlineMedium,
                            ),
                          ),
                          if (subtitle != null)
                            Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: Text(
                                subtitle!,
                                style: context.text.bodyMedium!.copyWith(
                                  color: context.colors.muted,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    if (desktop || floatingAction == null)
                      for (final a in actions)
                        Padding(
                          padding: const EdgeInsets.only(left: 8),
                          child: a,
                        ),
                  ],
                ),
                const SizedBox(height: Insets.xl),
                ...children,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Lays children out in equal columns, wrapping when they would get too narrow.
class AutoGrid extends StatelessWidget {
  const AutoGrid({
    super.key,
    required this.children,
    this.minWidth = 160,
    this.gap = Insets.m,
    this.maxColumns = 6,
  });

  final List<Widget> children;
  final double minWidth;
  final double gap;
  final int maxColumns;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final scaled = MediaQuery.textScalerOf(context).scale(minWidth * 10) / 10;
      final fit = ((box.maxWidth + gap) / (scaled + gap)).floor();
      final columns = fit
          .clamp(1, maxColumns)
          .clamp(1, children.length)
          .toInt();
      return Column(
        children: [
          for (var i = 0; i < children.length; i += columns)
            Padding(
              padding: EdgeInsets.only(top: i == 0 ? 0 : gap),
              child: IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var j = i; j < i + columns; j++) ...[
                      if (j > i) SizedBox(width: gap),
                      Expanded(
                        child: j < children.length
                            ? children[j]
                            : const SizedBox(),
                      ),
                    ],
                  ],
                ),
              ),
            ),
        ],
      );
    },
  );
}

class Stat extends StatelessWidget {
  const Stat({
    super.key,
    required this.label,
    required this.value,
    this.unit,
    this.caption,
  });

  final String label;
  final String value;
  final String? unit;
  final String? caption;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: context.text.labelMedium),
        const SizedBox(height: 6),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text.rich(
            TextSpan(
              text: value,
              style: context.text.displaySmall,
              children: [
                if (unit != null)
                  TextSpan(
                    text: ' $unit',
                    style: context.text.titleSmall!.copyWith(
                      color: context.colors.muted,
                    ),
                  ),
              ],
            ),
          ),
        ),
        if (caption != null) ...[
          const SizedBox(height: 4),
          Text(caption!, style: context.text.bodySmall),
        ],
      ],
    ),
  );
}

/// A labelled bar for an amount against its target.
class Meter extends StatelessWidget {
  const Meter({
    super.key,
    required this.label,
    required this.value,
    required this.target,
    required this.unit,
    this.format,
  });

  final String label;
  final double value;
  final double target;
  final String unit;
  final String Function(double)? format;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final f = format ?? Fmt.whole;
    final fraction = target <= 0 ? 0.0 : (value / target).clamp(0.0, 1.0);
    final reached = target > 0 && value >= target;
    return MergeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(label, style: context.text.labelLarge)),
              if (reached) ...[
                Icon(Icons.check_rounded, size: 16, color: c.accent),
                const SizedBox(width: 4),
              ],
              Text(
                '${f(value)} of ${f(target)} $unit',
                style: context.text.bodySmall,
              ),
            ],
          ),
          const SizedBox(height: 8),
          ProgressBar(fraction),
        ],
      ),
    );
  }
}

class ProgressBar extends StatelessWidget {
  const ProgressBar(this.fraction, {super.key, this.height = 8});
  final double fraction;
  final double height;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return ExcludeSemantics(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(height / 2),
        child: Container(
          height: height,
          color: c.track,
          alignment: Alignment.centerLeft,
          child: TweenAnimationBuilder<double>(
            tween: Tween(end: fraction.clamp(0.0, 1.0)),
            duration: context.reduceMotion
                ? Duration.zero
                : const Duration(milliseconds: 350),
            curve: Curves.easeOutCubic,
            builder: (context, v, _) => FractionallySizedBox(
              widthFactor: v,
              heightFactor: 1,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: c.accent,
                  borderRadius: BorderRadius.circular(height / 2),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.action,
  });

  final IconData icon;
  final String title;
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 12),
    child: Column(
      children: [
        Icon(icon, size: 28, color: context.colors.faint),
        const SizedBox(height: 12),
        Text(
          title,
          style: context.text.titleMedium,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 4),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 380),
          child: Text(
            message,
            textAlign: TextAlign.center,
            style: context.text.bodyMedium!.copyWith(
              color: context.colors.muted,
            ),
          ),
        ),
        if (action != null) ...[const SizedBox(height: 16), action!],
      ],
    ),
  );
}

/// Status is always shape plus colour, never colour alone.
class StatusMark extends StatelessWidget {
  const StatusMark(this.status, {super.key, this.size = 18});
  final DayStatus status;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final (icon, color) = switch (status) {
      DayStatus.completed => (Icons.check_circle_rounded, c.accent),
      DayStatus.partial => (Icons.contrast_rounded, c.warning),
      DayStatus.missed => (Icons.cancel_outlined, c.danger),
      DayStatus.notStarted => (Icons.circle_outlined, c.faint),
    };
    return Icon(icon, size: size, color: color, semanticLabel: status.label);
  }
}

class NumberField extends StatelessWidget {
  const NumberField({
    super.key,
    required this.controller,
    required this.label,
    this.unit,
    this.min = 0,
    this.max = double.infinity,
    this.decimal = false,
    this.required = false,
    this.autofocus = false,
    this.helper,
    this.onChanged,
    this.onSubmitted,
  });

  final TextEditingController controller;
  final String label;
  final String? unit;
  final num min;
  final num max;
  final bool decimal;
  final bool required;
  final bool autofocus;
  final String? helper;
  final ValueChanged<String>? onChanged;
  final VoidCallback? onSubmitted;

  String? _validate(String? raw) {
    final text = raw?.trim() ?? '';
    if (text.isEmpty) return required ? 'Enter a number' : null;
    final v = parseDecimal(text);
    if (v == null) return 'Enter a number';
    if (v < min || v > max) {
      return max.isFinite
          ? 'Enter ${Fmt.kg(min.toDouble())} to ${Fmt.kg(max.toDouble())}'
          : 'Enter ${Fmt.kg(min.toDouble())} or more';
    }
    return null;
  }

  @override
  Widget build(BuildContext context) => TextFormField(
    controller: controller,
    autofocus: autofocus,
    keyboardType: TextInputType.numberWithOptions(decimal: decimal),
    inputFormatters: [
      FilteringTextInputFormatter.allow(
        RegExp(decimal ? r'[0-9.,]' : r'[0-9]'),
      ),
      LengthLimitingTextInputFormatter(7),
    ],
    decoration: InputDecoration(
      labelText: label,
      suffixText: unit,
      helperText: helper,
    ),
    autovalidateMode: AutovalidateMode.onUserInteraction,
    validator: _validate,
    onChanged: onChanged,
    onFieldSubmitted: onSubmitted == null ? null : (_) => onSubmitted!(),
  );
}

/// Toggle buttons for days of the week, Monday first.
class WeekdayPicker extends StatelessWidget {
  const WeekdayPicker({
    super.key,
    required this.selected,
    required this.onChanged,
  });
  final Set<int> selected;
  final ValueChanged<Set<int>> onChanged;

  static const names = [
    'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', //
    'Sunday',
  ];

  static String describe(Set<int> days) {
    if (days.length == 7) return 'Every day';
    if (days.isEmpty) return 'No days';
    final sorted = days.toList()..sort();
    return sorted.map((d) => names[d - 1].substring(0, 3)).join(', ');
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (var d = 1; d <= 7; d++)
          Semantics(
            label: names[d - 1],
            button: true,
            selected: selected.contains(d),
            excludeSemantics: true,
            child: Material(
              color: selected.contains(d) ? c.accent : c.raised,
              borderRadius: BorderRadius.circular(Radii.control),
              child: InkWell(
                borderRadius: BorderRadius.circular(Radii.control),
                onTap: () => onChanged(
                  selected.contains(d)
                      ? ({...selected}..remove(d))
                      : {...selected, d},
                ),
                child: SizedBox(
                  width: 42,
                  height: 42,
                  child: Center(
                    child: Text(
                      names[d - 1].substring(0, 2),
                      style: context.text.labelLarge!.copyWith(
                        color: selected.contains(d) ? c.onAccent : c.muted,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
