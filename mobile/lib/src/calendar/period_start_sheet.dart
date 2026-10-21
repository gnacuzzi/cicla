import 'package:flutter/material.dart';

import '../api/cicla_api_client.dart';
import '../theme/cicla_theme.dart';
import '../symptoms/day_symptoms.dart';
import 'calendar_dates.dart';
import 'period_editor.dart';
import 'period_delete_dialog.dart';

class PeriodStartSheet extends StatefulWidget {
  const PeriodStartSheet({
    super.key,
    required this.date,
    required this.apiClient,
    this.registration,
    this.previousPeriod,
    required this.onSave,
    this.onUpdated,
    this.onDeleted,
  });

  final DateTime date;
  final CiclaApiClient apiClient;
  final PeriodRegistration? registration;
  final PeriodRegistration? previousPeriod;
  bool get isRegistered => registration != null;
  DateTime get start => registration?.start ?? date;
  int get durationDays => registration?.durationDays ?? 5;
  DateTime get end =>
      DateTime(start.year, start.month, start.day + durationDays - 1);
  final Future<void> Function() onSave;
  final ValueChanged<PeriodRegistration>? onUpdated;
  final VoidCallback? onDeleted;

  @override
  State<PeriodStartSheet> createState() => _PeriodStartSheetState();
}

class _PeriodStartSheetState extends State<PeriodStartSheet> {
  bool _saving = false;
  bool _failed = false;

  bool get _offerExtension =>
      !widget.isRegistered && widget.previousPeriod != null;

  Future<void> _save() async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _failed = false;
    });
    try {
      await widget.onSave();
      if (mounted) Navigator.of(context).pop(true);
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _failed = true;
        });
      }
    }
  }

  Future<void> _extendPrevious() async {
    final period = widget.previousPeriod;
    if (_saving || period == null) return;
    setState(() {
      _saving = true;
      _failed = false;
    });
    try {
      final updated = await widget.apiClient.updatePeriodEnd(
        period.id,
        widget.date,
      );
      if (!mounted) return;
      widget.onUpdated?.call(updated);
      if (mounted) Navigator.of(context).pop();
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
    child: SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          28,
          12,
          28,
          24 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: CiclaColors.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: Text(
                    widget.isRegistered || _offerExtension
                        ? 'TU REGISTRO'
                        : 'UN NUEVO REGISTRO',
                    style: const TextStyle(
                      fontSize: 10,
                      letterSpacing: 2,
                      color: CiclaColors.muted,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Cerrar',
                  onPressed: _saving ? null : () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded, size: 20),
                ),
              ],
            ),
            Text(
              _offerExtension
                  ? '¿Tu período continuó?'
                  : widget.isRegistered
                  ? 'Período'
                  : 'Un nuevo comienzo.',
              style: editorialStyle.copyWith(fontSize: 31, letterSpacing: -1),
            ),
            if (!widget.isRegistered && !_offerExtension) ...[
              const SizedBox(height: 12),
              const Text(
                '¿Comenzó tu período este día? Asignaremos inicialmente cinco días desde esta fecha.',
                style: TextStyle(
                  fontSize: 14,
                  height: 1.6,
                  color: CiclaColors.muted,
                ),
              ),
            ],
            if (!_offerExtension) ...[
              const SizedBox(height: 24),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: CiclaColors.softRose,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.water_drop_outlined,
                      color: CiclaColors.menstruation,
                      size: 26,
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Inicio de período',
                            style: TextStyle(
                              fontSize: 11,
                              color: CiclaColors.muted,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            dateLabel(widget.start),
                            key: const Key('registration-date'),
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (widget.isRegistered)
                      const Icon(
                        Icons.check_circle_outline_rounded,
                        color: CiclaColors.success,
                        size: 22,
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${widget.isRegistered ? 'Duración' : 'Duración asignada'}: ${widget.durationDays} ${widget.durationDays == 1 ? 'día' : 'días'}',
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  if (widget.isRegistered)
                    IconButton.outlined(
                      tooltip: 'Editar período',
                      onPressed: () async {
                        final updated = await editPeriod(
                          context,
                          widget.registration!,
                          widget.apiClient,
                        );
                        if (!mounted || !context.mounted || updated == null) {
                          return;
                        }
                        widget.onUpdated?.call(updated);
                        if (context.mounted) Navigator.of(context).pop();
                      },
                      icon: const Icon(Icons.edit_outlined, size: 18),
                    ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                'Hasta el ${dateLabel(widget.end)}, inclusive.',
                style: const TextStyle(
                  fontSize: 12,
                  height: 1.5,
                  color: CiclaColors.muted,
                ),
              ),
              if (_failed) ...[
                const SizedBox(height: 16),
                Semantics(
                  liveRegion: true,
                  child: Text(
                    'No pudimos guardar el inicio. Revisá la conexión e intentá de nuevo.',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                      fontSize: 13,
                      height: 1.5,
                    ),
                  ),
                ),
              ],
            ],
            if (_offerExtension) ...[
              const SizedBox(height: 20),
              Text(
                'Tu período quedará registrado hasta el ${dateLabel(widget.date)}, inclusive.',
                style: const TextStyle(
                  fontSize: 13,
                  height: 1.5,
                  color: CiclaColors.muted,
                ),
              ),
              const SizedBox(height: 24),
              if (_failed) ...[
                Semantics(
                  liveRegion: true,
                  child: Text(
                    'No pudimos agregar el día. Revisá la conexión e intentá de nuevo.',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                      fontSize: 13,
                      height: 1.5,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
              ],
              FilledButton.icon(
                onPressed: _saving ? null : _extendPrevious,
                icon: _saving
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.add_rounded, size: 18),
                label: Text(
                  _saving ? 'Guardando…' : 'Agregar día',
                  textAlign: TextAlign.center,
                ),
              ),
            ],
            if (widget.isRegistered) ...[
              const SizedBox(height: 16),
              Center(
                child: TextButton.icon(
                  onPressed: () async {
                    final deleted = await deletePeriodWithConfirmation(
                      context,
                      widget.registration!,
                      widget.apiClient,
                    );
                    if (!mounted || !context.mounted || !deleted) return;
                    widget.onDeleted?.call();
                    Navigator.of(context).pop();
                  },
                  icon: const Icon(Icons.delete_outline),
                  label: const Text('Eliminar período'),
                ),
              ),
            ],
            DaySymptoms(date: widget.date, apiClient: widget.apiClient),
            const SizedBox(height: 24),
            if (!_offerExtension)
              FilledButton(
                onPressed: _saving
                    ? null
                    : widget.isRegistered
                    ? () => Navigator.of(context).pop()
                    : _save,
                child: _saving
                    ? const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          SizedBox.square(
                            dimension: 17,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: CiclaColors.surface,
                            ),
                          ),
                          SizedBox(width: 10),
                          Text('Guardando…'),
                        ],
                      )
                    : Text(widget.isRegistered ? 'Listo' : 'Confirmar inicio'),
              ),
            if (!widget.isRegistered) ...[
              const SizedBox(height: 8),
              Center(
                child: TextButton(
                  onPressed: _saving ? null : () => Navigator.of(context).pop(),
                  child: const Text(
                    'Ahora no',
                    style: TextStyle(color: CiclaColors.muted),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    ),
  );
}
