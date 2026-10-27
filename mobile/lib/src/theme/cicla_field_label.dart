import 'package:flutter/material.dart';

import 'cicla_theme.dart';

/// Small uppercase heading that groups fields inside a form.
class CiclaSectionLabel extends StatelessWidget {
  const CiclaSectionLabel(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Text(
      text.toUpperCase(),
      style: Theme.of(context).textTheme.labelSmall
          ?.copyWith(color: CiclaColors.primaryStrong),
    ),
  );
}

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
