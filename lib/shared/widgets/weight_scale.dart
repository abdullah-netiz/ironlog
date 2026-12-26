import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utilities/format.dart';
import '../../core/utilities/progress.dart';
import '../../models/goal.dart';

/// Weight progress drawn as the beam of a balance scale: a ruler from the start
/// weight to the target, filled to the current weight, with a pointer under it
/// where the plan expects you to be today.
class WeightScale extends StatelessWidget {
  const WeightScale({
    super.key,
    required this.goal,
    required this.currentKg,
    required this.expectedKg,
  });

  final Goal goal;
  final double currentKg;
  final double expectedKg;

  @override
  Widget build(BuildContext context) {
    final percent = weightProgressPercent(goal, currentKg);
    return Semantics(
      label:
          'Weight progress ${percent.round()} percent. '
          '${Fmt.kg(currentKg)} kilograms now, '
          '${Fmt.kg1(expectedKg)} expected today, '
          'target ${Fmt.kg(goal.targetKg)}.',
      child: TweenAnimationBuilder<double>(
        tween: Tween(end: clampedFraction(percent)),
        duration: context.reduceMotion
            ? Duration.zero
            : const Duration(milliseconds: 600),
        curve: Curves.easeOutCubic,
        builder: (context, v, _) => CustomPaint(
          size: Size(
            double.infinity,
            44 + MediaQuery.textScalerOf(context).scale(14),
          ),
          painter: _ScalePainter(
            goal: goal,
            fraction: v,
            expected: clampedFraction(weightProgressPercent(goal, expectedKg)),
            colors: context.colors,
            label: context.text.labelSmall!,
            scaler: MediaQuery.textScalerOf(context),
          ),
        ),
      ),
    );
  }
}

class _ScalePainter extends CustomPainter {
  _ScalePainter({
    required this.goal,
    required this.fraction,
    required this.expected,
    required this.colors,
    required this.label,
    required this.scaler,
  });

  final Goal goal;
  final double fraction;
  final double expected;
  final IronColors colors;
  final TextStyle label;
  final TextScaler scaler;

  static const _bar = 14.0;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final track = RRect.fromRectAndRadius(
      Rect.fromLTWH(0, 0, w, _bar),
      const Radius.circular(4),
    );
    canvas.drawRRect(track, Paint()..color = colors.track);
    if (fraction > 0) {
      canvas.save();
      canvas.clipRRect(track);
      canvas.drawRRect(
        RRect.fromRectAndCorners(
          Rect.fromLTWH(0, 0, w * fraction, _bar),
          topRight: const Radius.circular(4),
          bottomRight: const Radius.circular(4),
        ),
        Paint()..color = colors.accent,
      );
      canvas.restore();
    }

    // Ruler marks. The step widens for long scales so labels never collide.
    final span = goal.targetKg - goal.startKg;
    final tick = Paint()
      ..color = colors.faint
      ..strokeWidth = 1;
    final sample = _text(Fmt.kg(goal.targetKg));
    final room = math.max(1, (w / (sample.width + 34)).floor());
    final step = [
      0.5,
      1,
      2,
      5,
      10,
      20,
      50,
      100,
    ].firstWhere((s) => span / s <= room, orElse: () => 200).toDouble();
    const top = _bar + 12;
    final marks = <double>[
      goal.startKg,
      for (
        var kg = (goal.startKg / step).floor() * step + step;
        kg < goal.targetKg - 1e-6;
        kg += step
      )
        if (kg - goal.startKg > step * .6 && goal.targetKg - kg > step * .6) kg,
      goal.targetKg,
    ];
    for (final kg in marks) {
      final x = (kg - goal.startKg) / span * w;
      canvas.drawLine(
        Offset(x.clamp(.5, w - .5), top),
        Offset(x.clamp(.5, w - .5), top + 7),
        tick,
      );
      final t = _text(Fmt.kg(kg));
      t.paint(
        canvas,
        Offset((x - t.width / 2).clamp(0, w - t.width), top + 11),
      );
    }
    if (span / step <= 40 && step >= 1) {
      final minor = Paint()
        ..color = colors.border
        ..strokeWidth = 1;
      final small = step / (step == 2 ? 4 : 5);
      for (var kg = goal.startKg + small; kg < goal.targetKg; kg += small) {
        final x = (kg - goal.startKg) / span * w;
        canvas.drawLine(Offset(x, top), Offset(x, top + 4), minor);
      }
    }

    // Pointer: where the plan expects today's weight.
    final x = (expected * w).clamp(5.0, math.max(5.0, w - 5)).toDouble();
    canvas.drawPath(
      Path()
        ..moveTo(x, _bar + 2)
        ..lineTo(x - 5, _bar + 10)
        ..lineTo(x + 5, _bar + 10)
        ..close(),
      Paint()..color = colors.text,
    );
  }

  TextPainter _text(String s) => TextPainter(
    text: TextSpan(text: s, style: label),
    textDirection: TextDirection.ltr,
    textScaler: scaler,
  )..layout();

  @override
  bool shouldRepaint(_ScalePainter old) =>
      old.fraction != fraction ||
      old.expected != expected ||
      old.goal != goal ||
      old.colors != colors ||
      old.scaler != scaler;
}
