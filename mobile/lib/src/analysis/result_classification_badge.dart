import 'package:flutter/material.dart';

import 'result_classification.dart';

class ResultClassificationBadge extends StatelessWidget {
  const ResultClassificationBadge({super.key, required this.classification});

  final String classification;

  @override
  Widget build(BuildContext context) {
    final presentation = ResultClassification.fromApi(classification);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: presentation.background,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        presentation.label,
        style: TextStyle(
          color: presentation.foreground,
          fontSize: 11,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
