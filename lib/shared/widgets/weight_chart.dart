import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utilities/day.dart';
import '../../core/utilities/format.dart';
import '../../core/utilities/progress.dart';
import '../../models/goal.dart';
import '../../models/records.dart';

/// Weigh-ins, their 7-day average and the expected line on one kilogram axis.
///
/// Only the average wears the accent colour: it is the line worth reading,
/// while single weigh-ins stay as quiet dots.
class WeightChart extends StatelessWidget {
  const WeightChart({
    super.key,
    required this.goal,
    required this.weights,
    required this.average,
    required this.from,
    required this.to,
    this.height = 260,
  });

  final Goal goal;
  final List<WeightEntry> weights;
  final List<AveragePoint> average;
  final DateTime from;
  final DateTime to;
  final double height;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    double x(DateTime d) => daysBetween(from, d).toDouble();
    bool inRange(DateTime d) => !d.isBefore(from) && !d.isAfter(to);
    final maxX = math.max(1.0, x(to));

    final actual = [
      for (final e in weights)
        if (inRange(e.day)) FlSpot(x(e.day), e.kg),
    ];
    final trend = [
      for (final p in average)
        if (inRange(p.day)) FlSpot(x(p.day), p.kg),
    ];
    // Corners of the expected line; it is straight between them.
    final corners = {
      from,
      to,
      for (final d in [goal.startDate, addDays(goal.startDate, goal.totalDays)])
        if (inRange(d)) d,
    }.toList()..sort();
    final expected = [
      for (final d in corners) FlSpot(x(d), expectedWeight(goal, d)),
    ];

    final values = [...actual, ...expected].map((s) => s.y);
    final low = values.reduce(math.min), high = values.reduce(math.max);
    final step = _niceStep(math.max(high - low, 1) / 4);
    final minY = ((low - step * .25) / step).floor() * step;
    final maxY = ((high + step * .25) / step).ceil() * step;
    final axis = context.text.labelSmall!.copyWith(
      fontFeatures: const [FontFeature.tabularFigures()],
    );

    return LayoutBuilder(
      builder: (context, box) {
        final labelRoom = MediaQuery.textScalerOf(context).scale(84);
        final labels = (box.maxWidth / labelRoom).floor().clamp(2, 7);
        final every = math.max(1, (maxX / labels).ceil());
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 18,
              runSpacing: 6,
              children: [
                _Key(label: 'Weigh-ins', color: c.muted, dot: true),
                if (trend.isNotEmpty)
                  _Key(label: '7-day average', color: c.accent),
                _Key(label: 'Expected', color: c.faint, dashed: true),
              ],
            ),
            const SizedBox(height: 16),
            SizedBox(
              height: height,
              child: Semantics(
                label:
                    'Weight chart from ${Fmt.shortDate(from)} to '
                    '${Fmt.shortDate(to)} with ${actual.length} weigh-ins. '
                    'The same figures are listed in weight history.',
                child: LineChart(
                  duration: context.reduceMotion
                      ? Duration.zero
                      : const Duration(milliseconds: 250),
                  LineChartData(
                    minX: 0,
                    maxX: maxX,
                    minY: minY,
                    maxY: maxY,
                    clipData: const FlClipData.none(),
                    borderData: FlBorderData(show: false),
                    gridData: FlGridData(
                      drawVerticalLine: false,
                      horizontalInterval: step,
                      getDrawingHorizontalLine: (_) =>
                          FlLine(color: c.border, strokeWidth: 1),
                    ),
                    titlesData: FlTitlesData(
                      topTitles: const AxisTitles(),
                      rightTitles: const AxisTitles(),
                      leftTitles: AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          interval: step,
                          reservedSize: MediaQuery.textScalerOf(
                            context,
                          ).scale(38),
                          getTitlesWidget: (v, meta) => SideTitleWidget(
                            meta: meta,
                            child: Text(Fmt.kg(v), style: axis),
                          ),
                        ),
                      ),
                      bottomTitles: AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          interval: every.toDouble(),
                          reservedSize: MediaQuery.textScalerOf(
                            context,
                          ).scale(28),
                          getTitlesWidget: (v, meta) {
                            // fl_chart also labels the end, which can collide.
                            if (v.round() % every != 0 ||
                                v != v.roundToDouble()) {
                              return const SizedBox();
                            }
                            return SideTitleWidget(
                              meta: meta,
                              fitInside: SideTitleFitInsideData.fromTitleMeta(
                                meta,
                              ),
                              child: Text(
                                Fmt.shortDate(addDays(from, v.round())),
                                style: axis,
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                    lineTouchData: LineTouchData(
                      touchSpotThreshold: 24,
                      getTouchedSpotIndicator: (bar, spots) => [
                        for (final _ in spots)
                          TouchedSpotIndicatorData(
                            FlLine(color: c.faint, strokeWidth: 1),
                            FlDotData(
                              getDotPainter: (_, _, _, _) => FlDotCirclePainter(
                                radius: 4.5,
                                color: bar.color ?? c.text,
                                strokeWidth: 2,
                                strokeColor: c.surface,
                              ),
                            ),
                          ),
                      ],
                      touchTooltipData: LineTouchTooltipData(
                        fitInsideHorizontally: true,
                        fitInsideVertically: true,
                        getTooltipColor: (_) => c.raised,
                        tooltipBorder: BorderSide(color: c.border),
                        getTooltipItems: (spots) => [
                          for (final (i, s) in spots.indexed)
                            LineTooltipItem(
                              i == 0
                                  ? '${Fmt.shortDate(addDays(from, s.x.round()))}\n'
                                  : '',
                              context.text.labelSmall!,
                              textAlign: TextAlign.left,
                              children: [
                                TextSpan(
                                  text: '${Fmt.kg1(s.y)} kg ',
                                  style: context.text.titleSmall,
                                ),
                                TextSpan(
                                  text: switch (s.barIndex) {
                                    0 => 'expected',
                                    1 => 'weigh-in',
                                    _ => '7-day average',
                                  },
                                  style: context.text.labelSmall,
                                ),
                              ],
                            ),
                        ],
                      ),
                    ),
                    lineBarsData: [
                      LineChartBarData(
                        spots: expected,
                        color: c.faint,
                        barWidth: 1.5,
                        dashArray: const [6, 4],
                        dotData: const FlDotData(show: false),
                      ),
                      LineChartBarData(
                        spots: actual,
                        color: c.muted,
                        barWidth: trend.isEmpty ? 1.5 : 0,
                        dotData: FlDotData(
                          getDotPainter: (_, _, _, _) => FlDotCirclePainter(
                            radius: actual.length > 60 ? 2.5 : 4,
                            color: c.muted,
                            strokeWidth: 2,
                            strokeColor: c.surface,
                          ),
                        ),
                      ),
                      LineChartBarData(
                        spots: trend,
                        color: c.accent,
                        barWidth: 2.5,
                        isStrokeCapRound: true,
                        isStrokeJoinRound: true,
                        dotData: FlDotData(show: trend.length == 1),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  static double _niceStep(double raw) {
    for (final s in [.25, .5, 1.0, 2.0, 5.0, 10.0, 20.0, 50.0]) {
      if (raw <= s) return s;
    }
    return 100;
  }
}

class _Key extends StatelessWidget {
  const _Key({
    required this.label,
    required this.color,
    this.dot = false,
    this.dashed = false,
  });
  final String label;
  final Color color;
  final bool dot;
  final bool dashed;

  @override
  Widget build(BuildContext context) {
    Widget line(double w) => Container(
      width: w,
      height: 2.5,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(2),
      ),
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (dot)
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          )
        else if (dashed) ...[
          line(6),
          const SizedBox(width: 3),
          line(6),
        ] else
          line(16),
        const SizedBox(width: 7),
        Text(label, style: context.text.labelSmall),
      ],
    );
  }
}
