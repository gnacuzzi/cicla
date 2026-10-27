import 'package:flutter/material.dart';

import 'cicla_theme.dart';

/// Visible label above a form field, as in the design system.
class CiclaFieldLabel extends StatelessWidget {
  const CiclaFieldLabel({super.key, required this.label, required this.child});
  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: CiclaText.label),
      const SizedBox(height: CiclaSpace.xs),
      child,
    ],
  );
}
