import 'package:flutter/material.dart';

import '../api/cicla_api_client.dart';
import '../theme/cicla_action_dialog.dart';
import '../theme/cicla_banner.dart';
import '../theme/cicla_theme.dart';
import 'calendar_dates.dart';
import 'period_delete_dialog.dart';
import 'period_selection.dart';

/// Opens the period editor over the tab bar, scrolled to [focus]. Returns
/// true when periods were saved.
Future<bool> openPeriodEditor(
  BuildContext context, {
  required CiclaApiClient apiClient,
  required DateTime focus,
  DateTime? today,
}) async {
  final saved = await Navigator.of(context, rootNavigator: true).push<bool>(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => PeriodCalendarEditor(
        apiClient: apiClient,
        focus: focus,
        today: today,
      ),
    ),
  );
  return saved ?? false;
}

/// Every period on one scrolling calendar: tapping days marks or unmarks
/// them (see [PeriodSelection.toggle]) and "Guardar" applies the result.
class PeriodCalendarEditor extends StatefulWidget {
  const PeriodCalendarEditor({
    super.key,
    required this.apiClient,
    required this.focus,
    this.today,
  });

  final CiclaApiClient apiClient;
  final DateTime focus;
  final DateTime? today;

  @override
  State<PeriodCalendarEditor> createState() => _PeriodCalendarEditorState();
}

class _PeriodCalendarEditorState extends State<PeriodCalendarEditor> {
  late final DateTime _today = DateUtils.dateOnly(
    widget.today ?? DateTime.now(),
  );
  final _focusMonth = GlobalKey();
  List<PeriodRegistration> _saved = [];
  Set<DateTime> _selected = {};
  bool _loading = true, _failed = false, _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load(scrollToFocus: true);
  }

  Future<void> _load({bool scrollToFocus = false}) async {
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final periods = await widget.apiClient.getPeriods();
      if (!mounted) return;
      setState(() {
        _saved = periods;
        _selected = PeriodSelection.daysOf(periods);
      });
      if (scrollToFocus) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          final target = _focusMonth.currentContext;
          if (target != null) Scrollable.ensureVisible(target);
        });
      }
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  PeriodChanges get _changes => PeriodSelection.changes(_saved, _selected);

  void _tap(DateTime day) => setState(() {
    _selected = PeriodSelection.toggle(_selected, day);
    _error = null;
  });

  Future<void> _save() async {
    final changes = _changes;
    if (_saving || changes.isEmpty) return;
    if (changes.removesDays && !await confirmPeriodSymptomRemoval(context)) {
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final api = widget.apiClient;
      for (final id in changes.deletes) {
        await api.deletePeriod(id);
      }
      for (final update in changes.updates) {
        await api.updatePeriodDates(
          update.id,
          startDate: update.start,
          endDate: update.end,
        );
      }
      for (final create in changes.creates) {
        final period = await api.createPeriod(create.start);
        if (period.durationDays != create.days) {
          await api.updatePeriodDates(
            period.id,
            startDate: create.start,
            endDate: DateTime(
              create.start.year,
              create.start.month,
              create.start.day + create.days - 1,
            ),
          );
        }
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Períodos actualizados')));
      Navigator.of(context).pop(true);
    } catch (_) {
      if (!mounted) return;
      // Compare again with what did get saved, keeping the marked days.
      try {
        _saved = await widget.apiClient.getPeriods();
      } catch (_) {}
      if (mounted) {
        setState(
          () => _error =
              'No pudimos guardar todos los cambios. Intentá de nuevo.',
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _close() async {
    if (_saving) return;
    if (!_changes.isEmpty) {
      final discard = await showDialog<bool>(
        context: context,
        builder: (context) => CiclaActionDialog(
          title: 'Tenés cambios sin guardar',
          content: const Text('Si salís, se pierden los días que marcaste.'),
          confirmLabel: 'Descartar',
          confirmKey: const Key('discard-period-changes'),
          onCancel: () => Navigator.of(context).pop(false),
          onConfirm: () => Navigator.of(context).pop(true),
        ),
      );
      if (discard != true || !mounted) return;
    }
    Navigator.of(context).pop(false);
  }

  List<DateTime> get _months {
    var first = DateTime(_today.year - 1, _today.month);
    for (final day in [widget.focus, ..._saved.map((period) => period.start)]) {
      final month = DateTime(day.year, day.month);
      if (month.isBefore(first)) first = month;
    }
    final last = DateTime(_today.year, _today.month);
    return [
      for (
        var month = first;
        !month.isAfter(last);
        month = DateTime(month.year, month.month + 1)
      )
        month,
    ];
  }

  @override
  Widget build(BuildContext context) {
    final focusMonth = DateTime(widget.focus.year, widget.focus.month);
    final dayIndex = <DateTime, int>{
      for (final run in PeriodSelection.runsOf(_selected))
        for (var i = 0; i < run.days; i++)
          DateTime(run.start.year, run.start.month, run.start.day + i): i + 1,
    };
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _close();
      },
      child: Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          toolbarHeight: 64,
          leadingWidth: 68,
          leading: Center(
            child: DecoratedBox(
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                boxShadow: CiclaShadows.card,
              ),
              child: IconButton(
                tooltip: 'Cerrar',
                onPressed: _saving ? null : _close,
                style: IconButton.styleFrom(
                  backgroundColor: CiclaColors.surface,
                  minimumSize: const Size(44, 44),
                ),
                icon: const Icon(Icons.close_rounded, size: 20),
              ),
            ),
          ),
          centerTitle: false,
          titleSpacing: 4,
          title: Text(
            'Editar períodos',
            style: Theme.of(context).textTheme.headlineMedium
                ?.copyWith(fontSize: 26),
          ),
        ),
        bottomNavigationBar: SafeArea(
          minimum: const EdgeInsets.fromLTRB(20, 8, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_error != null) ...[
                CiclaBanner(message: _error!, tone: CiclaBannerTone.error),
                const SizedBox(height: CiclaSpace.sm),
              ],
              FilledButton(
                key: const Key('save-periods'),
                onPressed: _saving || _loading || _changes.isEmpty
                    ? null
                    : _save,
                child: Text(_saving ? 'Guardando…' : 'Guardar'),
              ),
            ],
          ),
        ),
        body: Column(
          children: [
            const _WeekdayHeader(),
            Container(
              width: double.infinity,
              color: CiclaColors.surfaceSoft,
              padding: const EdgeInsets.symmetric(
                horizontal: CiclaSpace.md,
                vertical: CiclaSpace.sm,
              ),
              child: const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.water_drop_rounded,
                    size: 18,
                    color: CiclaColors.primary,
                  ),
                  SizedBox(width: CiclaSpace.xs),
                  Flexible(
                    child: Text(
                      'Tocá las fechas para ajustar tus períodos.',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _failed
                  ? Padding(
                      padding: const EdgeInsets.all(CiclaSpace.lg),
                      child: CiclaBanner(
                        message: 'No pudimos cargar tus períodos.',
                        tone: CiclaBannerTone.error,
                        children: [
                          TextButton(
                            onPressed: () => _load(scrollToFocus: true),
                            child: const Text('Reintentar'),
                          ),
                        ],
                      ),
                    )
                  : SingleChildScrollView(
                      key: const Key('period-editor-months'),
                      padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
                      child: Column(
                        children: [
                          for (final month in _months)
                            _Month(
                              key: month == focusMonth ? _focusMonth : null,
                              month: month,
                              today: _today,
                              dayIndex: dayIndex,
                              onTap: _saving ? null : _tap,
                            ),
                        ],
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _WeekdayHeader extends StatelessWidget {
  const _WeekdayHeader();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
    child: Row(
      children: [
        for (final day in ['L', 'M', 'X', 'J', 'V', 'S', 'D'])
          Expanded(
            child: Center(
              child: Text(
                day,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: CiclaColors.muted,
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

class _Month extends StatelessWidget {
  const _Month({
    super.key,
    required this.month,
    required this.today,
    required this.dayIndex,
    required this.onTap,
  });
  final DateTime month, today;
  final Map<DateTime, int> dayIndex;
  final ValueChanged<DateTime>? onTap;

  @override
  Widget build(BuildContext context) {
    final offset = DateTime(month.year, month.month).weekday - 1;
    final days = DateTime(month.year, month.month + 1, 0).day;
    final name = monthNames[month.month - 1];
    return Padding(
      padding: const EdgeInsets.only(bottom: CiclaSpace.md),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: CiclaSpace.sm),
            child: Text(
              '${name[0].toUpperCase()}${name.substring(1)} ${month.year}',
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
            ),
          ),
          GridView(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            // Room for the day number at the reader's text size plus the
            // 32 px circle below it.
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 7,
              mainAxisExtent:
                  MediaQuery.textScalerOf(context).scale(16) * 1.4 + 50,
            ),
            children: [
              for (var i = 0; i < offset; i++) const SizedBox.shrink(),
              for (var day = 1; day <= days; day++)
                _Day(
                  date: DateTime(month.year, month.month, day),
                  today: today,
                  index: dayIndex[DateTime(month.year, month.month, day)],
                  onTap: onTap,
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Day extends StatelessWidget {
  const _Day({
    required this.date,
    required this.today,
    required this.index,
    required this.onTap,
  });
  final DateTime date, today;
  final int? index;
  final ValueChanged<DateTime>? onTap;

  @override
  Widget build(BuildContext context) {
    final marked = index != null;
    final isToday = date == today;
    final future = date.isAfter(today);
    final enabled = onTap != null && !future;
    final numberColor = marked
        ? CiclaColors.primary
        : future
        ? CiclaColors.muted.withValues(alpha: 0.5)
        : CiclaColors.text;
    return Semantics(
      label:
          '${dateLabel(date)}${isToday ? ', hoy' : ''}${marked ? ', día $index de período' : ''}',
      button: true,
      selected: marked,
      enabled: enabled,
      excludeSemantics: true,
      child: InkResponse(
        key: Key('edit-day-${dateKey(date)}'),
        onTap: enabled ? () => onTap!(date) : null,
        radius: 26,
        // Large text shrinks the cell content instead of overflowing it.
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '${date.day}',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: isToday || marked
                      ? FontWeight.w800
                      : FontWeight.w600,
                  color: numberColor,
                  decoration: isToday ? TextDecoration.underline : null,
                  decorationColor: CiclaColors.lilac,
                  decorationThickness: 2,
                ),
              ),
              const SizedBox(height: 6),
              Stack(
                clipBehavior: Clip.none,
                children: [
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: marked ? CiclaColors.primary : null,
                      border: marked
                          ? null
                          : Border.all(
                              color: future
                                  ? CiclaColors.border
                                  : CiclaColors.muted.withValues(alpha: 0.6),
                              width: 2,
                            ),
                    ),
                    child: marked
                        ? const Icon(
                            Icons.check_rounded,
                            size: 20,
                            color: CiclaColors.surface,
                          )
                        : null,
                  ),
                  if (marked)
                    Positioned(
                      left: -6,
                      top: -6,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        decoration: BoxDecoration(
                          color: CiclaColors.surface,
                          borderRadius: BorderRadius.circular(CiclaRadius.pill),
                        ),
                        child: Text(
                          '$index',
                          style: const TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: CiclaColors.text,
                          ),
                        ),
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
}
