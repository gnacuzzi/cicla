import 'package:flutter/material.dart';

import 'cicla_theme.dart';

class CiclaFeedbackPanel extends StatelessWidget {
  const CiclaFeedbackPanel({
    super.key,
    required this.icon,
    required this.title,
    this.description,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String? description;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(24),
    decoration: BoxDecoration(
      color: CiclaColors.softRose,
      borderRadius: BorderRadius.circular(24),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: CiclaColors.primary, size: 28),
        const SizedBox(height: 16),
        Semantics(
          liveRegion: true,
          child: Text(
            title,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              height: 1.5,
            ),
          ),
        ),
        if (description != null) ...[
          const SizedBox(height: 8),
          Text(
            description!,
            style: const TextStyle(color: CiclaColors.muted, height: 1.6),
          ),
        ],
        if (onAction != null && actionLabel != null) ...[
          const SizedBox(height: 20),
          OutlinedButton(onPressed: onAction, child: Text(actionLabel!)),
        ],
      ],
    ),
  );
}
