import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../analysis/result_classification.dart';
import '../analysis/result_classification_badge.dart';
import '../calendar/calendar_dates.dart';
import '../theme/cicla_theme.dart';
import 'medical_history_state.dart';

/// Biomarker summary: name, how many measurements, the trend in its latest
/// unit and the latest value with its classification.
class MedicalHistoryBiomarkerRow extends StatelessWidget {
  const MedicalHistoryBiomarkerRow({
    super.key,
    required this.biomarker,
    required this.onTap,
  });

  final MedicalHistoryBiomarker biomarker;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final latest = biomarker.latest;
    final classification = ResultClassification.fromApi(latest.classification);
    final date = biomarker.latestDate;
    final count = biomarker.count;
    final meta =
        '$count ${count == 1 ? 'medición' : 'mediciones'} · ${date.day} ${monthNames[date.month - 1].substring(0, 3)}';
    final unit = latest.unit?.trim() ?? '';
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    biomarker.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: CiclaText.body.copyWith(
                      fontWeight: FontWeight.w700,
                      height: 1.3,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(meta, style: CiclaText.secondary.copyWith(fontSize: 12)),
                ],
              ),
            ),
            if (biomarker.trend.isNotEmpty) ...[
              const SizedBox(width: CiclaSpace.sm),
              ExcludeSemantics(
                child: CustomPaint(
                  size: const Size(64, 28),
                  painter: _SparklinePainter(
                    biomarker.trend,
                    classification.foreground,
                  ),
                ),
              ),
            ],
            const SizedBox(width: CiclaSpace.sm),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text.rich(
                  TextSpan(
                    text: latest.value?.trim() ?? '—',
                    style: CiclaText.body.copyWith(fontWeight: FontWeight.w700),
                    children: [
                      if (unit.isNotEmpty)
                        TextSpan(
                          text: ' $unit',
                          style: CiclaText.secondary.copyWith(
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 4),
                ResultClassificationBadge(
                  classification: latest.classification,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _SparklinePainter extends CustomPainter {
  const _SparklinePainter(this.values, this.lastColor);

  final List<double> values;
  final Color lastColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.length == 1) {
      canvas.drawCircle(
        size.center(Offset.zero),
        3.5,
        Paint()..color = lastColor,
      );
      return;
    }
    const inset = 4.0;
    final lowest = values.reduce(math.min);
    final highest = values.reduce(math.max);
    final span = highest - lowest;
    Offset at(int index) => Offset(
      inset + index / (values.length - 1) * (size.width - 2 * inset),
      span == 0
          ? size.height / 2
          : size.height -
                inset -
                (values[index] - lowest) / span * (size.height - 2 * inset),
    );
    final path = Path()..moveTo(at(0).dx, at(0).dy);
    for (var i = 1; i < values.length; i++) {
      path.lineTo(at(i).dx, at(i).dy);
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = CiclaColors.blush
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..style = PaintingStyle.stroke,
    );
    canvas.drawCircle(at(values.length - 1), 3.5, Paint()..color = lastColor);
  }

  @override
  bool shouldRepaint(_SparklinePainter oldDelegate) =>
      oldDelegate.lastColor != lastColor || oldDelegate.values != values;
}
