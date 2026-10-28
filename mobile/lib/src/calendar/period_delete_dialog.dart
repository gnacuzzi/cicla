import 'package:flutter/material.dart';

import '../api/cicla_api_client.dart';
import '../theme/cicla_action_dialog.dart';
import '../theme/cicla_theme.dart';

const _symptomWarning =
    'Se eliminarán los síntomas de los días que retires del período.';

Future<bool> confirmPeriodSymptomRemoval(BuildContext context) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => CiclaActionDialog(
        title: '¿Guardar la corrección?',
        content: const Text(_symptomWarning),
        onCancel: () => Navigator.pop(context, false),
        onConfirm: () => Navigator.pop(context, true),
        confirmLabel: 'Confirmar',
      ),
    ) ??
    false;

Future<bool> deletePeriodWithConfirmation(
  BuildContext context,
  PeriodRegistration period,
  CiclaApiClient apiClient,
) async =>
    await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _DeletePeriodDialog(period: period, apiClient: apiClient),
    ) ??
    false;

class _DeletePeriodDialog extends StatefulWidget {
  const _DeletePeriodDialog({required this.period, required this.apiClient});
  final PeriodRegistration period;
  final CiclaApiClient apiClient;

  @override
  State<_DeletePeriodDialog> createState() => _DeletePeriodDialogState();
}

class _DeletePeriodDialogState extends State<_DeletePeriodDialog> {
  bool _saving = false;
  bool _failed = false;

  Future<void> _delete() async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _failed = false;
    });
    try {
      await widget.apiClient.deletePeriod(widget.period.id);
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _failed = true;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_saving,
    child: CiclaActionDialog(
      title: '¿Eliminar período?',
      icon: Icons.delete_outline_rounded,
      destructive: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            'Se eliminará este período. $_symptomWarning Esta acción no se puede deshacer.',
          ),
          if (_failed)
            const Padding(
              padding: EdgeInsets.only(top: 12),
              child: Text(
                'No pudimos eliminar el período. Intentá de nuevo.',
                style: TextStyle(color: CiclaColors.error),
              ),
            ),
        ],
      ),
      onCancel: _saving ? null : () => Navigator.pop(context, false),
      onConfirm: _saving ? null : _delete,
      confirmLabel: _saving ? 'Eliminando…' : 'Eliminar',
    ),
  );
}
