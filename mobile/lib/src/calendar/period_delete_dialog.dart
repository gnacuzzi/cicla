import 'package:flutter/material.dart';

import '../api/cicla_api_client.dart';
import '../theme/cicla_theme.dart';

const _symptomWarning =
    'Se eliminarán los síntomas de los días que retires del período.';

Future<bool> confirmPeriodSymptomRemoval(BuildContext context) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => _PeriodConfirmationDialog(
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
    child: _PeriodConfirmationDialog(
      title: '¿Eliminar período?',
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Se eliminará este período. $_symptomWarning Esta acción no se puede deshacer.',
          ),
          if (_failed)
            const Padding(
              padding: EdgeInsets.only(top: 12),
              child: Text('No pudimos eliminar el período. Intentá de nuevo.'),
            ),
        ],
      ),
      onCancel: _saving ? null : () => Navigator.pop(context, false),
      onConfirm: _saving ? null : _delete,
      confirmLabel: _saving ? 'Eliminando…' : 'Eliminar',
    ),
  );
}

class _PeriodConfirmationDialog extends StatelessWidget {
  const _PeriodConfirmationDialog({
    required this.title,
    required this.content,
    required this.onCancel,
    required this.onConfirm,
    required this.confirmLabel,
  });

  final String title;
  final Widget content;
  final VoidCallback? onCancel;
  final VoidCallback? onConfirm;
  final String confirmLabel;

  @override
  Widget build(BuildContext context) => Dialog(
    backgroundColor: CiclaColors.background,
    surfaceTintColor: Colors.transparent,
    insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 420),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: editorialStyle.copyWith(fontSize: 28)),
            const SizedBox(height: 16),
            DefaultTextStyle.merge(
              style: const TextStyle(
                color: CiclaColors.muted,
                fontSize: 14,
                height: 1.6,
              ),
              child: content,
            ),
            const SizedBox(height: 24),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: onCancel,
                    style: OutlinedButton.styleFrom(
                      backgroundColor: Colors.transparent,
                      foregroundColor: CiclaColors.primary,
                      minimumSize: const Size(0, 52),
                      side: const BorderSide(color: CiclaColors.primary),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(18),
                      ),
                      textStyle: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    child: const Text('Cancelar'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    onPressed: onConfirm,
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 52),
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
