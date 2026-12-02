import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../domain/adherence_report.dart';

/// One bar per day: the pale part is what was planned, the solid part what
/// was taken. Tapping a day, or sliding a finger across (30 bars are too thin
/// to hit one by one), selects it; the report shows its details below.
class DayBars extends StatelessWidget {
  const DayBars({super.key, required this.days, required this.selected, required this.onSelect});

  final List<DayReport> days;
  final int selected;
  final ValueChanged<int> onSelect;

  static const _height = 132.0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final week = days.length <= 7;
    final most = days.fold<int>(1, (n, d) => d.count.due > n ? d.count.due : n);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(builder: (context, constraints) {
          void pick(Offset at) {
            final i = (at.dx / constraints.maxWidth * days.length).floor().clamp(0, days.length - 1);
            if (i != selected) onSelect(i);
          }

          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            excludeFromSemantics: true, // each bar has its own
            onTapDown: (d) => pick(d.localPosition),
            onHorizontalDragUpdate: (d) => pick(d.localPosition),
            child: SizedBox(
              height: _height,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (final (i, day) in days.indexed)
                    Expanded(
                      child: Semantics(
                        button: true,
                        selected: i == selected,
                        label: '${DateFormat('EEEE d MMMM').format(day.date)}: '
                            '${day.count.taken} of ${day.count.due} taken',
                        excludeSemantics: true,
                        onTap: () => onSelect(i),
                        child: Align(
                          alignment: Alignment.bottomCenter,
                          child: _Bar(
                            height: _height,
                            width: week ? 24 : 6,
                            planned: day.count.due / most,
                            taken: day.count.taken / most,
                            color: scheme.primary,
                            emphasized: i == selected,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          );
        }),
        Container(height: 1, color: scheme.outlineVariant),
        const SizedBox(height: 8),
        if (week)
          Row(
            children: [
              for (final (i, day) in days.indexed)
                Expanded(
                  child: ExcludeSemantics(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        i == days.length - 1 ? 'Today' : DateFormat('E').format(day.date),
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontSize: 13,
                          fontWeight: i == selected ? FontWeight.w800 : FontWeight.w500,
                          color: i == selected ? scheme.onSurface : scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          )
        else
          ExcludeSemantics(
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                for (final (i, d) in [days.first, days[days.length ~/ 2], days.last].indexed)
                  Text(
                    i == 2 ? 'Today' : DateFormat('d MMM').format(d.date),
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontSize: 13,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

class _Bar extends StatelessWidget {
  const _Bar({
    required this.height,
    required this.width,
    required this.planned,
    required this.taken,
    required this.color,
    required this.emphasized,
  });

  final double height;
  final double width;
  final double planned;
  final double taken;
  final Color color;
  final bool emphasized;

  @override
  Widget build(BuildContext context) {
    const top = BorderRadius.vertical(top: Radius.circular(4));
    if (planned == 0) {
      // Nothing was planned: a small mark, so the day is not mistaken for a miss.
      return Container(
        width: width,
        height: 3,
        color: Theme.of(context).colorScheme.outlineVariant,
      );
    }
    return Container(
      width: width,
      height: height * planned,
      alignment: Alignment.bottomCenter,
      decoration: BoxDecoration(
        color: color.withValues(alpha: emphasized ? 0.30 : 0.16),
        borderRadius: top,
      ),
      child: Container(
        width: width,
        height: height * taken,
        decoration: BoxDecoration(
          color: emphasized ? color : color.withValues(alpha: 0.72),
          borderRadius: top,
        ),
      ),
    );
  }
}
