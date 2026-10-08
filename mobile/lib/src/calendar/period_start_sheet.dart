import 'package:flutter/material.dart';

import '../theme/cicla_theme.dart';
import 'calendar_dates.dart';

class PeriodStartSheet extends StatefulWidget {
  const PeriodStartSheet({
    super.key,
    required this.date,
    required this.isRegistered,
    required this.onSave,
  });

  final DateTime date;
  final bool isRegistered;
  final Future<void> Function() onSave;

  @override
  State<PeriodStartSheet> createState() => _PeriodStartSheetState();
}

class _PeriodStartSheetState extends State<PeriodStartSheet> {
  bool _saving = false;
  bool _failed = false;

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
                    widget.isRegistered ? 'TU REGISTRO' : 'UN NUEVO REGISTRO',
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
              widget.isRegistered
                  ? 'Un inicio registrado.'
                  : 'Un nuevo comienzo.',
              style: editorialStyle.copyWith(fontSize: 31, letterSpacing: -1),
            ),
            const SizedBox(height: 12),
            Text(
              widget.isRegistered
                  ? 'Ya guardaste el inicio de tu período en esta fecha.'
                  : '¿Comenzó tu período este día? Guardá la fecha en tu calendario.',
              style: const TextStyle(
                fontSize: 14,
                height: 1.6,
                color: CiclaColors.muted,
              ),
            ),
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
                          dateLabel(widget.date),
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
            const SizedBox(height: 24),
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
