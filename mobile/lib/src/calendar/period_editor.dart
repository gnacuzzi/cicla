import 'package:flutter/material.dart';

import '../api/cicla_api_client.dart';
import '../theme/cicla_theme.dart';
import 'calendar_dates.dart';
import 'cicla_date_picker.dart';
import 'period_delete_dialog.dart';

Future<PeriodRegistration?> editPeriod(
  BuildContext context,
  PeriodRegistration period,
  CiclaApiClient apiClient,
) async {
  final updated = await showDialog<PeriodRegistration>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _PeriodEditor(period: period, apiClient: apiClient),
  );
  if (updated != null && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Text(
          'Período actualizado',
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

class _PeriodEditor extends StatefulWidget {
  const _PeriodEditor({required this.period, required this.apiClient});
  final PeriodRegistration period;
  final CiclaApiClient apiClient;

  @override
  State<_PeriodEditor> createState() => _PeriodEditorState();
}

class _PeriodEditorState extends State<_PeriodEditor> {
  late DateTime _start = widget.period.start;
  late DateTime _end = widget.period.end;
  bool _saving = false;
  bool _failed = false;

  static int _daysBetween(DateTime start, DateTime end) => DateTime.utc(
    end.year,
    end.month,
    end.day,
  ).difference(DateTime.utc(start.year, start.month, start.day)).inDays;

  int get _durationDays => _daysBetween(_start, _end) + 1;

  Future<void> _pickDate({required bool start}) async {
    FocusScope.of(context).unfocus();
    final date = await showDialog<DateTime>(
      context: context,
      builder: (_) => CiclaDatePicker(
        initialDate: start ? _start : _end,
        firstDate: start ? DateTime(1) : _start,
        lastDate: start ? _end : null,
        title: start ? 'INICIO DE PERÍODO' : 'FIN DE PERÍODO',
        showDuration: false,
        allowYearSelection: true,
        periodStart: _start,
        periodEnd: _end,
        selectingPeriodStart: start,
      ),
    );
    if (!mounted || date == null) return;
    setState(() {
      if (start) {
        _start = date;
      } else {
        _end = date;
      }
      _failed = false;
    });
  }

  Future<void> _save() async {
    if (_saving) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _saving = true;
      _failed = false;
    });
    try {
      final removesDays =
          _start.isAfter(widget.period.start) ||
          _end.isBefore(widget.period.end);
      if (removesDays && !await confirmPeriodSymptomRemoval(context)) return;
      if (!mounted) return;
      final updated = await widget.apiClient.updatePeriodDates(
        widget.period.id,
        startDate: _start,
        endDate: _end,
      );
      if (mounted) Navigator.of(context).pop(updated);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_saving,
    child: Dialog(
      backgroundColor: CiclaColors.background,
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
              Text(
                'Editar período',
                style: editorialStyle.copyWith(fontSize: 28),
              ),
              const SizedBox(height: 8),
              const Text(
                'Ajustá las fechas de inicio y finalización.',
                style: TextStyle(color: CiclaColors.muted),
              ),
              const SizedBox(height: 24),
              _dateField('Inicio', _start, () => _pickDate(start: true)),
              const SizedBox(height: 12),
              _dateField('Finalización', _end, () => _pickDate(start: false)),
              const SizedBox(height: 20),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: CiclaColors.softRose,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Text(
                  'Duración: $_durationDays ${_durationDays == 1 ? 'día' : 'días'}',
                  key: const Key('period-duration'),
                  style: const TextStyle(
                    color: CiclaColors.text,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Se calcula automáticamente e incluye el inicio y la finalización.',
                style: TextStyle(color: CiclaColors.muted, fontSize: 12),
              ),
              if (_failed)
                const Padding(
                  padding: EdgeInsets.only(top: 16),
                  child: Text(
                    'No pudimos guardar el período. Intentá de nuevo.',
                    style: TextStyle(color: CiclaColors.error),
                  ),
                ),
              const SizedBox(height: 24),
              Row(
                children: [
                  Expanded(
                    child: TextButton(
                      onPressed: _saving ? null : () => Navigator.pop(context),
                      child: const Text('Cancelar'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton(
                      onPressed: _saving ? null : _save,
                      child: Text(_saving ? 'Guardando…' : 'Guardar'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _dateField(
    String label,
    DateTime date,
    VoidCallback onTap,
  ) => OutlinedButton(
    key: Key('period-edit-${label == 'Inicio' ? 'start' : 'end'}'),
    onPressed: _saving ? null : onTap,
    style: OutlinedButton.styleFrom(padding: const EdgeInsets.all(16)),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(color: CiclaColors.muted, fontSize: 12),
              ),
              const SizedBox(height: 4),
              Text(
                dateLabel(date),
                style: const TextStyle(color: CiclaColors.text, fontSize: 14),
              ),
            ],
          ),
        ),
        const Icon(Icons.calendar_today_outlined, size: 18),
      ],
    ),
  );
}
