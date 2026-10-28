import 'package:flutter/material.dart';

import 'cicla_theme.dart';

/// Centered confirmation dialog. [destructive] paints the icon and the
/// confirm button in the error color.
class CiclaActionDialog extends StatelessWidget {
  const CiclaActionDialog({
    super.key,
    required this.title,
    required this.content,
    required this.onCancel,
    required this.onConfirm,
    required this.confirmLabel,
    this.icon,
    this.destructive = false,
    this.cancelKey,
    this.confirmKey,
  });

  final String title;
  final Widget content;
  final VoidCallback? onCancel;
  final VoidCallback? onConfirm;
  final String confirmLabel;
  final IconData? icon;
  final bool destructive;
  final Key? cancelKey;
  final Key? confirmKey;

  @override
  Widget build(BuildContext context) => Dialog(
    backgroundColor: CiclaColors.surface,
    surfaceTintColor: Colors.transparent,
    insetPadding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(CiclaRadius.lg),
    ),
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 380),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 24, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: destructive
                      ? CiclaColors.errorSoft
                      : CiclaColors.softRose,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  icon,
                  size: 24,
                  color: destructive
                      ? CiclaColors.error
                      : CiclaColors.primaryStrong,
                ),
              ),
              const SizedBox(height: 14),
            ],
            Text(
              title,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleLarge
                  ?.copyWith(fontSize: 20, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 10),
            DefaultTextStyle.merge(
              textAlign: TextAlign.center,
              style: CiclaText.secondary.copyWith(fontSize: 14, height: 1.5),
              child: content,
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: TextButton(
                    key: cancelKey,
                    onPressed: onCancel,
                    style: TextButton.styleFrom(
                      foregroundColor: CiclaColors.primaryStrong,
                      minimumSize: const Size(0, 52),
                    ),
                    child: const Text('Cancelar'),
                  ),
                ),
                const SizedBox(width: CiclaSpace.xs),
                Expanded(
                  child: FilledButton(
                    key: confirmKey,
                    onPressed: onConfirm,
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 52),
                      backgroundColor: destructive ? CiclaColors.error : null,
                    ),
                    child: Text(confirmLabel),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}
