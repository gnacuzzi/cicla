import 'package:flutter/material.dart';

import '../api/cicla_api_client.dart';
import '../theme/cicla_banner.dart';
import '../theme/cicla_theme.dart';
import 'calendar_dates.dart';
import 'period_inline_editor.dart';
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

  /// Pending edits of a registered period; its actions stay at the bottom.
  late final PeriodEditController? _edit = widget.isRegistered
      ? (PeriodEditController(widget.registration!, widget.apiClient)
          ..addListener(_rebuild))
      : null;

  void _rebuild() => setState(() {});

  bool get _editing => _edit?.dirty ?? false;

  @override
  void dispose() {
    _edit?.dispose();
    super.dispose();
  }

  Future<void> _savePeriod() async {
    final updated = await _edit!.save(context);
    if (updated == null || !mounted) return;
    widget.onUpdated?.call(updated);
    Navigator.of(context).pop();
  }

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
          CiclaSpace.lg,
          CiclaSpace.sm,
          CiclaSpace.lg,
          CiclaSpace.lg + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 5,
                decoration: BoxDecoration(
                  color: CiclaColors.border,
                  borderRadius: BorderRadius.circular(CiclaRadius.pill),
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
                    style: Theme.of(context).textTheme.labelSmall
                        ?.copyWith(color: CiclaColors.primaryStrong),
                  ),
                ),
                IconButton(
                  tooltip: 'Cerrar',
                  onPressed: _saving ? null : () => Navigator.of(context).pop(),
                  style: IconButton.styleFrom(
                    backgroundColor: CiclaColors.surface,
                    side: const BorderSide(color: CiclaColors.border),
                  ),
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
              style: Theme.of(context).textTheme.headlineMedium,
            ),
            if (!widget.isRegistered && !_offerExtension) ...[
              const SizedBox(height: 12),
              const Text(
                '¿Comenzó tu período este día? Asignaremos inicialmente cinco días desde esta fecha.',
                style: TextStyle(
                  fontSize: 15,
                  height: 1.55,
                  color: CiclaColors.muted,
                ),
              ),
            ],
            if (!_offerExtension && widget.isRegistered) ...[
              const SizedBox(height: CiclaSpace.lg - CiclaSpace.xxs),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: CiclaSpace.md),
                decoration: BoxDecoration(
                  color: CiclaColors.surface,
                  borderRadius: BorderRadius.circular(CiclaRadius.md),
                  boxShadow: CiclaShadows.card,
                ),
                child: InlinePeriodEditor(controller: _edit!),
              ),
            ],
            if (!_offerExtension && !widget.isRegistered) ...[
              const SizedBox(height: CiclaSpace.lg - CiclaSpace.xxs),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: CiclaSpace.md),
                decoration: BoxDecoration(
                  color: CiclaColors.surface,
                  borderRadius: BorderRadius.circular(CiclaRadius.md),
                  boxShadow: CiclaShadows.card,
                ),
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: CiclaSpace.md - 2,
                      ),
                      child: Row(
                        children: [
                          const _SheetIcon(
                            icon: Icons.water_drop_outlined,
                            color: CiclaColors.menstruation,
                            background: CiclaColors.menstruationSoft,
                          ),
                          const SizedBox(width: CiclaSpace.sm + 2),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Inicio de período',
                                  style: CiclaText.secondary,
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  dateLabel(widget.start),
                                  key: const Key('registration-date'),
                                  style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Divider(height: 1, color: CiclaColors.border),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: CiclaSpace.md - 2,
                      ),
                      child: Row(
                        children: [
                          const _SheetIcon(
                            icon: Icons.schedule_rounded,
                            color: CiclaColors.primaryStrong,
                            background: CiclaColors.surfaceSoft,
                          ),
                          const SizedBox(width: CiclaSpace.sm + 2),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Duración asignada: ${widget.durationDays} ${widget.durationDays == 1 ? 'día' : 'días'}',
                                  style: CiclaText.secondary,
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'Hasta el ${dateLabel(widget.end)}, inclusive.',
                                  style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              if (_failed) ...[
                const SizedBox(height: 16),
                const CiclaBanner(
                  message: 'No pudimos guardar el inicio. Revisá la conexión e intentá de nuevo.',
                  tone: CiclaBannerTone.error,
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
                const CiclaBanner(
                  message: 'No pudimos agregar el día. Revisá la conexión e intentá de nuevo.',
                  tone: CiclaBannerTone.error,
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
            if (widget.isRegistered && _editing) ...[
              const SizedBox(height: 16),
              Center(
                child: TextButton.icon(
                  key: const Key('period-discard-changes'),
                  onPressed: _edit!.saving ? null : _edit.discard,
                  icon: const Icon(Icons.undo_rounded),
                  label: const Text('Descartar cambios'),
                ),
              ),
            ],
            if (widget.isRegistered && !_editing) ...[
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
            const SizedBox(height: 24),
            if (_editing)
              FilledButton(
                key: const Key('period-save-changes'),
                onPressed: _edit!.saving ? null : _savePeriod,
                child: Text(_edit.saving ? 'Guardando…' : 'Guardar cambios'),
              )
            else if (!_offerExtension)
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
                  style: TextButton.styleFrom(
                    textStyle: const TextStyle(
                      fontFamily: ciclaFontFamily,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  child: const Text('Ahora no'),
                ),
              ),
            ],
          ],
        ),
      ),
    ),
  );
}

class _SheetIcon extends StatelessWidget {
  const _SheetIcon({
    required this.icon,
    required this.color,
    required this.background,
  });
  final IconData icon;
  final Color color, background;

  @override
  Widget build(BuildContext context) => Container(
    width: 44,
    height: 44,
    decoration: BoxDecoration(
      color: background,
      borderRadius: BorderRadius.circular(CiclaRadius.sm),
    ),
    child: Icon(icon, size: 20, color: color),
  );
}
