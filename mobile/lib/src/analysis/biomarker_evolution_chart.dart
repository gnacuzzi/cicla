import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../api/cicla_api_client.dart';
import '../theme/cicla_theme.dart';

/// Each chart renders one backend series; incompatible units never share axes.
class BiomarkerEvolutionChart extends StatelessWidget {
  const BiomarkerEvolutionChart({
    super.key,
    required this.series,
    required this.onOpen,
  });

  final BiomarkerSeries series;
  final VoidCallback onOpen;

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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Valores en ${series.unit}',
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 200,
          child: InkWell(
            key: ValueKey('open-chart-${series.key}'),
            onTap: onOpen,
            child: Semantics(
              label:
                  'Gráfico en ${series.unit}. ${points.length} mediciones. Abrir tabla por fecha.',
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final geometry = _ChartGeometry(
                    points,
                    Size(constraints.maxWidth, 200),
                  );
                  return CustomPaint(
                    size: Size(constraints.maxWidth, 200),
                    painter: _EvolutionPainter(
                      geometry,
                      Theme.of(context).textTheme.bodySmall!
                          .copyWith(color: CiclaColors.muted, fontSize: 10),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
        Text(
          points.length == 1
              ? 'Hay una sola medición en esta unidad'
              : '',
          style: const TextStyle(
            fontSize: 12,
            color: CiclaColors.muted,
            height: 1.5,
          ),
        ),
      ],
    );
  }
}

class _ChartGeometry {
  _ChartGeometry(this.points, Size size)
    : plot = Rect.fromLTRB(60, 22, size.width - 24, size.height - 46) {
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
        width: 50,
        align: TextAlign.right,
      );
    }
    canvas.drawLine(plot.topLeft, plot.bottomLeft, grid);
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
        Offset(plot.left - 6, plot.bottom + 10),
        width: 80,
      );
      _text(
        canvas,
        _shortDate(geometry.points.last.date),
        Offset(plot.right - 74, plot.bottom + 10),
        width: 80,
        align: TextAlign.right,
      );
    }
    _text(
      canvas,
      'Fecha',
      Offset(plot.center.dx - 35, size.height - 14),
      width: 70,
      align: TextAlign.center,
    );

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
    for (final point in geometry.points) {
      final position = geometry.position(point);
      canvas.drawCircle(position, 5, Paint()..color = CiclaColors.primary);
      canvas.drawCircle(position, 2.5, Paint()..color = CiclaColors.surface);
    }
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

String _shortDate(DateTime date) =>
    '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${(date.year % 100).toString().padLeft(2, '0')}';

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
