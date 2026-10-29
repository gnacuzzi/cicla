import 'package:flutter/material.dart';

import '../api/cicla_api_client.dart';
import '../calendar/calendar_dates.dart';
import '../theme/cicla_theme.dart';

String durationLabel(int days) => '$days ${days == 1 ? 'día' : 'días'}';

/// One period as a list row: dates, a dot per day and "En curso".
class PeriodRow extends StatelessWidget {
  const PeriodRow({
    super.key,
    required this.period,
    required this.current,
    required this.last,
    this.onTap,
  });

  final PeriodRegistration period;
  final bool current, last;

  /// Opens the period; without it the row is informative only.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: Container(
      padding: const EdgeInsets.symmetric(vertical: 14),
      decoration: BoxDecoration(
        border: last
            ? null
            : const Border(bottom: BorderSide(color: CiclaColors.border)),
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: CiclaColors.menstruationSoft,
              borderRadius: BorderRadius.circular(CiclaRadius.sm),
            ),
            child: const Icon(
              Icons.water_drop_outlined,
              size: 20,
              color: CiclaColors.menstruation,
            ),
          ),
          const SizedBox(width: CiclaSpace.sm + 2),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  rangeLabel(period.start, period.end),
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: CiclaSpace.xxs),
                Row(
                  children: [
                    ExcludeSemantics(
                      child: Row(
                        children: [
                          for (
                            var i = 0;
                            i < period.durationDays.clamp(0, 10);
                            i++
                          )
                            Container(
                              width: 6,
                              height: 6,
                              margin: const EdgeInsets.only(right: 3),
                              decoration: const BoxDecoration(
                                color: CiclaColors.menstruation,
                                shape: BoxShape.circle,
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: CiclaSpace.xxs),
                    Flexible(
                      child: Text(
                        durationLabel(period.durationDays),
                        style: CiclaText.secondary,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (current)
            Container(
              margin: const EdgeInsets.only(right: CiclaSpace.xxs),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: CiclaColors.softRose,
                borderRadius: BorderRadius.circular(CiclaRadius.pill),
              ),
              child: const Text(
                'En curso',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: CiclaColors.primaryStrong,
                ),
              ),
            ),
          if (onTap != null)
            const Icon(
              Icons.chevron_right_rounded,
              size: 20,
              color: CiclaColors.muted,
            ),
        ],
      ),
    ),
  );
}
