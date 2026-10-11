import 'package:flutter/material.dart';

import '../api/cicla_api_client.dart';
import '../theme/cicla_theme.dart';
import 'cicla_date_picker.dart';

Future<PeriodRegistration?> editPeriodEnd(
  BuildContext context,
  PeriodRegistration period,
  CiclaApiClient apiClient, {
  DateTime? initialDate,
}) async {
  PeriodRegistration? updated;
  await showDialog<DateTime>(
    context: context,
    barrierDismissible: false,
    builder: (_) => CiclaDatePicker(
      initialDate: initialDate ?? period.end,
      firstDate: period.start,
      onConfirm: (date) async {
        updated = await apiClient.updatePeriodEnd(period.id, date);
      },
    ),
  );
  if (updated != null && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Text(
          'Finalización del período guardada',
          style: TextStyle(color: CiclaColors.text),
        ),
        backgroundColor: CiclaColors.blush,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
    );
  }
  return updated;
}
