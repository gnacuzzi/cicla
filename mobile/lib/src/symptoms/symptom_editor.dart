import 'package:flutter/material.dart';

import '../api/cicla_api_client.dart';
import '../calendar/calendar_dates.dart';
import '../theme/cicla_action_dialog.dart';
import '../theme/cicla_theme.dart';
import 'symptom_fields.dart';
import 'symptom_options.dart';
import 'symptom_validation.dart';

Future<SymptomRegistration?> editSymptom(
  BuildContext context,
  SymptomRegistration symptom,
  CiclaApiClient apiClient, {
  required List<SymptomRegistration> history,
}) async {
  final updated = await showDialog<SymptomRegistration>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _SymptomEditor(
      symptom: symptom,
      apiClient: apiClient,
      history: history,
    ),
  );
  if (updated != null && context.mounted) {
    _notify(context, 'Síntoma actualizado');
  }
  return updated;
}

Future<bool> deleteSymptomWithConfirmation(
  BuildContext context,
  SymptomRegistration symptom,
  CiclaApiClient apiClient,
) async {
  final deleted =
      await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (_) =>
            _DeleteSymptomDialog(symptom: symptom, apiClient: apiClient),
      ) ??
      false;
  if (deleted && context.mounted) _notify(context, 'Síntoma eliminado');
  return deleted;
}

void _notify(BuildContext context, String message) =>
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message, style: const TextStyle(color: CiclaColors.text)),
        backgroundColor: CiclaColors.blush,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
    );

class _SymptomEditor extends StatefulWidget {
  const _SymptomEditor({
    required this.symptom,
    required this.apiClient,
    required this.history,
  });
  final SymptomRegistration symptom;
  final CiclaApiClient apiClient;
  final List<SymptomRegistration> history;

  @override
  State<_SymptomEditor> createState() => _SymptomEditorState();
}

class _SymptomEditorState extends State<_SymptomEditor> {
  final _form = GlobalKey<FormState>();
  final _text = TextEditingController();
  late final String _initialSelection;
  late String? _selected;
  bool _saving = false;
  String? _failureMessage;

  @override
  void initState() {
    super.initState();
    final saved = widget.symptom.symptom.trim();
    _initialSelection = predefinedSymptoms.firstWhere(
      (option) => option.toLowerCase() == saved.toLowerCase(),
      orElse: () => 'Otro',
    );
    _selected = _initialSelection;
    if (_selected == 'Otro') _text.text = saved;
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || !_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _saving = true;
      _failureMessage = null;
    });
    try {
      final updated = await widget.apiClient.updateSymptom(
        widget.symptom.id,
        _selected == 'Otro' ? _text.text.trim() : _selected!,
      );
      if (mounted) Navigator.pop(context, updated);
    } on DuplicateSymptomException {
      if (mounted) {
        setState(() {
          _saving = false;
          _failureMessage = duplicateSymptomMessage;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _failureMessage = 'No pudimos guardar el síntoma. Intentá de nuevo.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_saving,
    child: CiclaActionDialog(
      title: 'Editar síntoma',
      content: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Fecha · ${dateLabel(DateTime.parse(widget.symptom.date))}'),
            const SizedBox(height: 20),
            SymptomFields(
              options: orderedSymptomOptions(widget.history),
              selected: _selected,
              initialSelection: _initialSelection,
              controller: _text,
              validateSymptom: (text) => validateUniqueSymptom(
                text,
                widget.history.where(
                  (record) => record.patientId == widget.symptom.patientId,
                ),
                widget.symptom.date,
                excludedId: widget.symptom.id,
              ),
              enabled: !_saving,
              keyPrefix: 'edit-symptom',
              onChanged: (value) => setState(() {
                _selected = value;
                _failureMessage = null;
              }),
            ),
            if (_failureMessage != null)
              Padding(
                padding: EdgeInsets.only(top: 12),
                child: Text(
                  _failureMessage!,
                  style: TextStyle(color: CiclaColors.error),
                ),
              ),
          ],
        ),
      ),
      onCancel: _saving ? null : () => Navigator.pop(context),
      onConfirm: _saving ? null : _save,
      confirmLabel: _saving ? 'Guardando…' : 'Guardar',
    ),
  );
}

class _DeleteSymptomDialog extends StatefulWidget {
  const _DeleteSymptomDialog({required this.symptom, required this.apiClient});
  final SymptomRegistration symptom;
  final CiclaApiClient apiClient;

  @override
  State<_DeleteSymptomDialog> createState() => _DeleteSymptomDialogState();
}

class _DeleteSymptomDialogState extends State<_DeleteSymptomDialog> {
  bool _saving = false;
  bool _failed = false;

  Future<void> _delete() async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _failed = false;
    });
    try {
      await widget.apiClient.deleteSymptom(widget.symptom.id);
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
      title: '¿Eliminar síntoma?',
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Se eliminará «${widget.symptom.symptom}» del ${dateLabel(DateTime.parse(widget.symptom.date))}. Esta acción no se puede deshacer.',
          ),
          if (_failed)
            const Padding(
              padding: EdgeInsets.only(top: 12),
              child: Text(
                'No pudimos eliminar el síntoma. Intentá de nuevo.',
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
