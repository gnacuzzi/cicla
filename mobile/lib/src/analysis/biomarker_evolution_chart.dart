import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../api/cicla_api_client.dart';
import '../calendar/calendar_dates.dart';
import '../theme/cicla_theme.dart';
import 'result_classification.dart';

/// Each chart renders one backend series; incompatible units never share axes.
class BiomarkerEvolutionChart extends StatelessWidget {
  const BiomarkerEvolutionChart({
    super.key,
    required this.series,
    required this.measurements,
    this.referenceRange,
  });

  final BiomarkerSeries series;
  final List<BiomarkerMeasurement> measurements;

  /// Shaded behind the line where it can be read as numbers in this unit.
  final BloodAnalysisReferenceRange? referenceRange;

  @override
  Widget build(BuildContext context) {
    final points = series.points.where((point) => point.value.isFinite).toList()
      ..sort((a, b) {
        final byDate = a.date.compareTo(b.date);
        return byDate == 0 ? a.resultId.compareTo(b.resultId) : byDate;
      });
    if (points.isEmpty) {
      return const Text(
        'Esta serie no tiene valores disponibles para graficar.',
      );
    }
    final byResultId = {
      for (final measurement in measurements) measurement.resultId: measurement,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Valores en ${series.unit}',
          style: CiclaText.secondary.copyWith(fontSize: 12),
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 190,
          child: Semantics(
            explicitChildNodes: true,
            label: 'Gráfico en ${series.unit}. ${points.length} mediciones.',
            child: LayoutBuilder(
              builder: (context, constraints) {
                final geometry = _ChartGeometry(
                  points,
                  Size(constraints.maxWidth, 190),
                  _bound(referenceRange?.minimum),
                  _bound(referenceRange?.maximum),
                );
                return Stack(
                  children: [
                    CustomPaint(
                      size: Size(constraints.maxWidth, 190),
                      painter: _EvolutionPainter(
                        geometry,
                        Theme.of(context).textTheme.bodySmall!
                            .copyWith(color: CiclaColors.muted, fontSize: 10),
                      ),
                    ),
                    for (final point in points)
                      Positioned(
                        left: geometry.position(point).dx - 9,
                        top: geometry.position(point).dy - 9,
                        child: _pointMarker(point, byResultId[point.resultId]),
                      ),
                  ],
                );
              },
            ),
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          key: ValueKey('chart-legend-${series.key}'),
          spacing: 14,
          runSpacing: 8,
          children: [
            for (final classification in ResultClassification.values)
              if (points.any(
                (point) =>
                    ResultClassification.fromApi(
                      byResultId[point.resultId]?.classification,
                    ) ==
                    classification,
              ))
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _ClassificationMarker(classification: classification),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        classification.label,
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                  ],
                ),
          ],
        ),
        if (points.length == 1) ...[
          const SizedBox(height: 8),
          Text(
            'Hay una sola medición en esta unidad',
            style: const TextStyle(
              fontSize: 12,
              color: CiclaColors.muted,
              height: 1.5,
            ),
          ),
        ],
      ],
    );
  }

  Widget _pointMarker(BiomarkerPoint point, BiomarkerMeasurement? measurement) {
    final classification = ResultClassification.fromApi(
      measurement?.classification,
    );
    final explanation = classification.explanation(
      measurement?.classificationReason,
    );
    final description =
        '${_shortDate(point.date, fullYear: true)}: '
        '${measurement?.value ?? _axisNumber(point.value)} '
        '${series.unit}. ${classification.label}.'
        '${explanation == null ? '' : ' $explanation'}';
    return Semantics(
      key: ValueKey('chart-point-${series.key}-${point.resultId}'),
      container: true,
      label: description,
      child: Tooltip(
        message: description,
        excludeFromSemantics: true,
        child: _ClassificationMarker(classification: classification),
      ),
    );
  }
}

class _ClassificationMarker extends StatelessWidget {
  const _ClassificationMarker({required this.classification});

  final ResultClassification classification;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: 18,
    child: CustomPaint(painter: _MarkerPainter(classification)),
  );
}

class _MarkerPainter extends CustomPainter {
  const _MarkerPainter(this.classification);

  final ResultClassification classification;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    const radius = 6.0;
    final paint = Paint()..color = classification.foreground;
    // Keep the connecting line from changing the appearance of the symbol.
    canvas.drawCircle(center, 9, Paint()..color = CiclaColors.surface);
    if (classification == ResultClassification.unclassified) {
      canvas.drawCircle(center, 5, Paint()..color = const Color(0xFF757575));
      return;
    }
    if (classification == ResultClassification.withinRange) {
      canvas.drawCircle(center, radius, paint);
      canvas.drawCircle(center, 2.5, Paint()..color = CiclaColors.surface);
      return;
    }
    final direction = classification == ResultClassification.aboveRange
        ? -1
        : 1;
    final path = Path()
      ..moveTo(center.dx, center.dy + direction * radius)
      ..lineTo(center.dx + radius, center.dy - direction * radius)
      ..lineTo(center.dx - radius, center.dy - direction * radius);
    canvas.drawPath(path..close(), paint);
  }

  @override
  bool shouldRepaint(_MarkerPainter oldDelegate) =>
      classification != oldDelegate.classification;
}

class _ChartGeometry {
  _ChartGeometry(this.points, Size size, this.rangeMinimum, this.rangeMaximum)
    : plot = Rect.fromLTRB(44, 12, size.width - 12, size.height - 28) {
    // Scale before subtracting values to keep the axis finite for large numbers.
    scale = points.fold<double>(
      1,
      (value, point) => math.max(value, point.value.abs()),
    );
    final values = points.map((point) => point.value / scale);
    final minimum = values.reduce(math.min);
    final maximum = values.reduce(math.max);
    final padding = minimum == maximum
        ? math.max(minimum.abs() * 0.1, 0.1)
        : (maximum - minimum) * 0.1;
    lower = minimum - padding;
    upper = maximum + padding;
    firstDay = _day(points.first.date);
    lastDay = _day(points.last.date);
  }

  final List<BiomarkerPoint> points;
  final double? rangeMinimum;
  final double? rangeMaximum;
  final Rect plot;
  late final double scale;
  late final double lower;
  late final double upper;
  late final double firstDay;
  late final double lastDay;

  static double _day(DateTime date) => DateTime.utc(
    date.year,
    date.month,
    date.day,
  ).millisecondsSinceEpoch.toDouble();

  double y(double value) =>
      plot.bottom - (value / scale - lower) / (upper - lower) * plot.height;

  /// The reference range clipped to the plot, or null when it is not visible.
  Rect? get rangeBand {
    if (rangeMinimum == null && rangeMaximum == null) return null;
    final top = rangeMaximum == null ? plot.top : y(rangeMaximum!);
    final bottom = rangeMinimum == null ? plot.bottom : y(rangeMinimum!);
    final band = Rect.fromLTRB(
      plot.left,
      top.clamp(plot.top, plot.bottom),
      plot.right,
      bottom.clamp(plot.top, plot.bottom),
    );
    return band.height < 1 ? null : band;
  }

  Offset position(BiomarkerPoint point) => Offset(
    firstDay == lastDay
        ? plot.center.dx
        : plot.left +
              (_day(point.date) - firstDay) / (lastDay - firstDay) * plot.width,
    plot.bottom - (point.value / scale - lower) / (upper - lower) * plot.height,
  );
}

class _EvolutionPainter extends CustomPainter {
  _EvolutionPainter(this.geometry, this.axisStyle);

  final _ChartGeometry geometry;
  final TextStyle axisStyle;

  @override
  void paint(Canvas canvas, Size size) {
    final plot = geometry.plot;
    if (geometry.rangeBand case final band?) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(band, const Radius.circular(8)),
        Paint()..color = const Color(0xFFE4F1ED),
      );
    }
    final grid = Paint()
      ..color = CiclaColors.border
      ..strokeWidth = 1;
    for (var i = 0; i <= 3; i++) {
      final fraction = i / 3;
      final y = plot.bottom - fraction * plot.height;
      canvas.drawLine(Offset(plot.left, y), Offset(plot.right, y), grid);
      final value =
          (geometry.lower + fraction * (geometry.upper - geometry.lower)) *
          geometry.scale;
      _text(
        canvas,
        _axisNumber(value),
        Offset(0, y - 7),
        width: 38,
        align: TextAlign.right,
      );
    }
    if (geometry.firstDay == geometry.lastDay) {
      _text(
        canvas,
        _shortDate(geometry.points.first.date),
        Offset(plot.center.dx - 40, plot.bottom + 10),
        width: 80,
        align: TextAlign.center,
      );
    } else {
      _text(
        canvas,
        _shortDate(geometry.points.first.date),
        Offset(plot.left - 12, plot.bottom + 10),
        width: 80,
      );
      _text(
        canvas,
        _shortDate(geometry.points.last.date),
        Offset(plot.right - 68, plot.bottom + 10),
        width: 80,
        align: TextAlign.right,
      );
    }

    final line = Paint()
      ..color = CiclaColors.primary
      ..strokeWidth = 2.5
      ..style = PaintingStyle.stroke;
    final path = Path();
    for (var i = 0; i < geometry.points.length; i++) {
      final position = geometry.position(geometry.points[i]);
      if (i == 0) {
        path.moveTo(position.dx, position.dy);
      } else {
        path.lineTo(position.dx, position.dy);
      }
    }
    canvas.drawPath(path, line);
  }

  void _text(
    Canvas canvas,
    String text,
    Offset offset, {
    required double width,
    TextAlign align = TextAlign.left,
  }) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: axisStyle),
      textDirection: TextDirection.ltr,
      textAlign: align,
      maxLines: 1,
    )..layout(minWidth: width, maxWidth: width);
    painter.paint(canvas, offset);
  }

  @override
  bool shouldRepaint(_EvolutionPainter oldDelegate) =>
      geometry != oldDelegate.geometry || axisStyle != oldDelegate.axisStyle;
}

String _shortDate(DateTime date, {bool fullYear = false}) => fullYear
    ? '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}'
    : '${date.day} ${monthNames[date.month - 1].substring(0, 3)} ${(date.year % 100).toString().padLeft(2, '0')}';

double? _bound(String? text) =>
    text == null ? null : double.tryParse(text.trim().replaceAll(',', '.'));

String _axisNumber(double value) {
  if (value == 0) return '0';
  if (value.abs() >= 10000 || value.abs() < 0.01) {
    return value.toStringAsExponential(1);
  }
  return value
      .toStringAsFixed(2)
      .replaceFirst(RegExp(r'\.?0+$'), '')
      .replaceAll('.', ',');
}
