import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utilities/day.dart';
import '../../core/utilities/format.dart';
import '../../core/utilities/progress.dart';
import '../../models/day_log.dart';
import '../../models/goal.dart';

/// The whole plan as one notch per day. Height shows how much of that day's
/// checklist was done, so the bar shows consistency as well as elapsed time.
class DayNotches extends StatefulWidget {
  const DayNotches({
    super.key,
    required this.goal,
    required this.logOf,
    required this.today,
    required this.onOpen,
  });

  final Goal goal;
  final DayLog Function(DateTime) logOf;
  final DateTime today;
  final ValueChanged<DateTime> onOpen;

  @override
  State<DayNotches> createState() => _DayNotchesState();
}

class _DayNotchesState extends State<DayNotches> {
  int? _hover;

  @override
  Widget build(BuildContext context) {
    final goal = widget.goal;
    final elapsed = elapsedDays(goal, widget.today);
    final hovered = _hover == null
        ? null
        : widget.logOf(addDays(goal.startDate, _hover!));
    return LayoutBuilder(
      builder: (context, box) {
        int indexAt(double x) => (x / box.maxWidth * goal.totalDays)
            .floor()
            .clamp(0, goal.totalDays - 1);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              label: '$elapsed of ${goal.totalDays} days complete',
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                onHover: (e) =>
                    setState(() => _hover = indexAt(e.localPosition.dx)),
                onExit: (_) => setState(() => _hover = null),
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapUp: (d) => widget.onOpen(
                    addDays(goal.startDate, indexAt(d.localPosition.dx)),
                  ),
                  child: CustomPaint(
                    size: Size(box.maxWidth, 48),
                    painter: _NotchPainter(
                      goal: goal,
                      fractions: [
                        for (var i = 0; i < goal.totalDays; i++)
                          widget.logOf(addDays(goal.startDate, i)).completion,
                      ],
                      todayIndex: daysBetween(goal.startDate, widget.today),
                      hover: _hover,
                      colors: context.colors,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              hovered == null
                  ? '${Fmt.shortDate(goal.startDate)} to ${Fmt.fullDate(goal.lastDay)}'
                  : 'Day ${_hover! + 1}, ${Fmt.shortDate(hovered.day)}: '
                        '${hovered.statusOn(widget.today).label.toLowerCase()}'
                        '${hovered.hasActivity ? ', ${Fmt.percent(hovered.completion)}' : ''}',
              style: context.text.bodySmall,
            ),
          ],
        );
      },
    );
  }
}

class _NotchPainter extends CustomPainter {
  _NotchPainter({
    required this.goal,
    required this.fractions,
    required this.todayIndex,
    required this.hover,
    required this.colors,
  });

  final Goal goal;
  final List<double> fractions;
  final int todayIndex;
  final int? hover;
  final IronColors colors;

  @override
  void paint(Canvas canvas, Size size) {
    final n = fractions.length;
    final pitch = size.width / n;
    final gap = pitch > 6 ? 2.0 : pitch * .32;
    final width = pitch - gap;
    final radius = Radius.circular((width / 2).clamp(0, 2));
    for (var i = 0; i < n; i++) {
      final x = i * pitch;
      final past = i <= todayIndex;
      canvas.drawRRect(
        RRect.fromLTRBR(
          x,
          past ? 0 : size.height - 12,
          x + width,
          size.height,
          radius,
        ),
        Paint()..color = past ? colors.track : colors.border,
      );
      final f = fractions[i];
      if (past && f > 0) {
        canvas.drawRRect(
          RRect.fromLTRBR(
            x,
            size.height * (1 - f.clamp(.08, 1.0)),
            x + width,
            size.height,
            radius,
          ),
          Paint()
            ..color = f >= 1
                ? colors.accent
                : colors.accent.withValues(alpha: .6),
        );
      }
      if (i == todayIndex || i == hover) {
        canvas.drawRRect(
          RRect.fromLTRBR(x - 1, -3, x + width + 1, size.height + 3, radius),
          Paint()
            ..color = i == hover ? colors.muted : colors.text
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.2,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_NotchPainter old) => true;
}
