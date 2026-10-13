import 'package:flutter/material.dart';

import '../theme/cicla_theme.dart';

class RegistrationSuccessMark extends StatefulWidget {
  const RegistrationSuccessMark({super.key});

  @override
  State<RegistrationSuccessMark> createState() =>
      _RegistrationSuccessMarkState();
}

class _RegistrationSuccessMarkState extends State<RegistrationSuccessMark>
    with SingleTickerProviderStateMixin {
  late final _animation = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 950),
  );
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _animation.value = 1;
    } else if (!_started) {
      _animation.forward();
    }
    _started = true;
  }

  @override
  void dispose() {
    _animation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Cuenta creada',
    image: true,
    child: Center(
      child: SizedBox.square(
        dimension: 120,
        child: CustomPaint(painter: _SuccessPainter(_animation)),
      ),
    ),
  );
}

class _SuccessPainter extends CustomPainter {
  _SuccessPainter(this.animation) : super(repaint: animation);

  final Animation<double> animation;

  @override
  void paint(Canvas canvas, Size size) {
    final entrance = const Interval(
      0,
      0.5,
      curve: Curves.easeOutCubic,
    ).transform(animation.value);
    final check = const Interval(
      0.35,
      1,
      curve: Curves.easeOutCubic,
    ).transform(animation.value);
    final center = size.center(Offset.zero);
    final scale = 0.8 + 0.2 * entrance;
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.scale(scale);
    canvas.drawCircle(
      Offset.zero,
      56,
      Paint()..color = CiclaColors.softRose.withValues(alpha: entrance),
    );
    canvas.drawCircle(
      Offset.zero,
      44,
      Paint()..color = CiclaColors.blush.withValues(alpha: entrance * 0.7),
    );
    canvas.drawCircle(
      Offset.zero,
      32,
      Paint()..color = CiclaColors.primary.withValues(alpha: entrance),
    );

    final path = Path()
      ..moveTo(-14, 0)
      ..lineTo(-4, 10)
      ..lineTo(16, -11);
    final metric = path.computeMetrics().first;
    canvas.drawPath(
      metric.extractPath(0, metric.length * check),
      Paint()
        ..color = CiclaColors.surface
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_SuccessPainter oldDelegate) =>
      oldDelegate.animation != animation;
}
