import 'package:flutter/material.dart';

import '../theme/cicla_theme.dart';
import 'result_classification.dart';

class ResultClassificationExplanation extends StatelessWidget {
  const ResultClassificationExplanation({
    super.key,
    required this.classification,
    required this.reason,
  });

  final String classification;
  final String? reason;

  @override
  Widget build(BuildContext context) {
    final explanation = ResultClassification.fromApi(classification)
        .explanation(reason);
    if (explanation == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Text(
        explanation,
        style: const TextStyle(
          fontSize: 12,
          color: CiclaColors.muted,
          height: 1.5,
        ),
      ),
    );
  }
}
