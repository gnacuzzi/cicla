import 'package:flutter/material.dart';

import '../theme/cicla_theme.dart';
import 'symptom_options.dart';

/// A logged symptom as a soft pill with its icon. Tapping it opens the
/// symptoms screen for that day.
class SymptomPill extends StatelessWidget {
  const SymptomPill({super.key, required this.symptom, this.onTap});
  final String symptom;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: CiclaColors.surfaceSoft,
    shape: const StadiumBorder(),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(6, 6, 12, 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 24,
              height: 24,
              decoration: const BoxDecoration(
                color: CiclaColors.surface,
                shape: BoxShape.circle,
              ),
              child: Icon(
                symptomIcon(symptom),
                size: 15,
                color: CiclaColors.primaryStrong,
              ),
            ),
            const SizedBox(width: CiclaSpace.xs - 2),
            Flexible(
              child: Text(
                symptom,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: CiclaColors.text,
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
