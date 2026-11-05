import 'package:flutter/material.dart';

import '../api/cicla_api_client.dart';
import '../calendar/calendar_dates.dart';
import '../theme/cicla_action_dialog.dart';
import '../theme/cicla_app_bar.dart';
import '../theme/cicla_banner.dart';
import '../theme/cicla_theme.dart';
import 'symptom_options.dart';
import 'symptom_validation.dart';

/// Administrar síntomas: pick a day in the week strip, tick the symptoms
/// of that day and save. Ticking adds, unticking removes.
class SymptomScreen extends StatefulWidget {
  const SymptomScreen({super.key, required this.apiClient, required this.date});

  final CiclaApiClient apiClient;
  final DateTime date;

  @override
  State<SymptomScreen> createState() => _SymptomScreenState();
}

class _SymptomScreenState extends State<SymptomScreen> {
  late final DateTime _today = DateUtils.dateOnly(DateTime.now());
  late DateTime _date;
  List<SymptomRegistration> _history = [];
  Set<DateTime> _periodDays = {};

  /// Chosen symptoms for [_date], by normalized name.
  Map<String, String> _selected = {};
  bool _loading = true, _loadFailed = false, _saving = false;
  String? _error;
  int _loadVersion = 0;

  @override
  void initState() {
    super.initState();
    _date = DateUtils.dateOnly(widget.date);
    _load();
    _loadPeriodDays();
  }

  static DateTime _mondayOf(DateTime date) =>
      DateTime(date.year, date.month, date.day - (date.weekday - 1));

  List<SymptomRegistration> get _dayRecords =>
      _history.where((record) => record.date == dateKey(_date)).toList();

  bool get _dirty {
    final original = {
      for (final record in _dayRecords) normalizeSymptom(record.symptom),
    };
    return original.length != _selected.length ||
        !original.containsAll(_selected.keys);
  }

  void _resetSelection() {
    _selected = {
      for (final record in _dayRecords)
        normalizeSymptom(record.symptom): record.symptom,
    };
  }

  /// Period days only decorate the week strip; a failure leaves them out.
  Future<void> _loadPeriodDays() async {
    try {
      final periods = await widget.apiClient.getPeriods();
      if (mounted) {
        setState(
          () => _periodDays = {
            for (final period in periods) ...period.menstruationDates,
          },
        );
      }
    } catch (_) {}
  }

  Future<void> _load() async {
    final version = ++_loadVersion;
    setState(() {
      _loading = true;
      _loadFailed = false;
    });
    try {
      final history = await widget.apiClient.getSymptoms();
      if (mounted && version == _loadVersion) {
        setState(() {
          _history = history;
          _resetSelection();
        });
      }
    } catch (_) {
      if (mounted && version == _loadVersion) {
        setState(() => _loadFailed = true);
      }
    } finally {
      if (mounted && version == _loadVersion) {
        setState(() => _loading = false);
      }
    }
  }

  Future<bool> _confirmDiscard() async {
    if (!_dirty) return true;
    final discard = await showDialog<bool>(
      context: context,
      builder: (context) => CiclaActionDialog(
        title: 'Tenés cambios sin guardar',
        content: const Text('Si seguís, se pierden los síntomas que marcaste.'),
        confirmLabel: 'Descartar',
        confirmKey: const Key('discard-symptom-changes'),
        onCancel: () => Navigator.of(context).pop(false),
        onConfirm: () => Navigator.of(context).pop(true),
      ),
    );
    return discard ?? false;
  }

  Future<void> _selectDate(DateTime date) async {
    if (_saving || date == _date || !await _confirmDiscard()) return;
    if (!mounted) return;
    setState(() {
      _date = date;
      _error = null;
      _resetSelection();
    });
  }

  void _toggle(String option) {
    if (_saving) return;
    setState(() {
      _error = null;
      final key = normalizeSymptom(option);
      if (_selected.remove(key) == null) _selected[key] = option;
    });
  }

  Future<void> _save() async {
    if (_saving || !_dirty) return;
    final target = {..._selected};
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      for (final record in _dayRecords) {
        if (target.containsKey(normalizeSymptom(record.symptom))) continue;
        await widget.apiClient.deleteSymptom(record.id);
        if (!mounted) return;
        setState(() => _history.removeWhere((item) => item.id == record.id));
      }
      final existing = {
        for (final record in _dayRecords) normalizeSymptom(record.symptom),
      };
      for (final entry in target.entries) {
        if (existing.contains(entry.key)) continue;
        try {
          final saved = await widget.apiClient.createSymptom(
            _date,
            entry.value,
          );
          if (!mounted) return;
          setState(() => _history = [saved, ..._history]);
        } on DuplicateSymptomException {
          // Saved elsewhere in the meantime; the reload below shows it.
        }
      }
      if (!mounted) return;
      final history = await widget.apiClient.getSymptoms();
      if (!mounted) return;
      setState(() {
        _history = history;
        _resetSelection();
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Síntomas guardados · ${dateLabel(_date)}')),
      );
    } catch (_) {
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

  @override
  Widget build(BuildContext context) {
    final records = _dayRecords;
    final weekday = weekdayNames[_date.weekday - 1];
    // Older free-text records stay visible on their day so they can be
    // unticked; new ones only come from the predefined list.
    final options = orderedSymptomOptions(_history);
    final known = {for (final option in options) normalizeSymptom(option)};
    final legacy = [
      for (final record in records)
        if (!known.contains(normalizeSymptom(record.symptom))) record.symptom,
    ];
    return PopScope(
      canPop: !_saving && !_dirty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop || _saving) return;
        if (await _confirmDiscard() && context.mounted) {
          setState(_resetSelection);
          Navigator.of(context).pop();
        }
      },
      child: Scaffold(
        appBar: ciclaAppBar(context, 'Síntomas', canGoBack: !_saving),
        bottomNavigationBar: SafeArea(
          minimum: const EdgeInsets.fromLTRB(20, 8, 20, 16),
          child: FilledButton(
            key: const Key('save-symptoms'),
            onPressed: _saving || _loading || _loadFailed || !_dirty
                ? null
                : _save,
            child: Text(_saving ? 'Guardando…' : 'Guardar'),
          ),
        ),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: ListView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
                children: [
                  _WeekPicker(
                    initialWeek: _mondayOf(_date),
                    today: _today,
                    selected: _date,
                    withSymptoms: {
                      for (final record in _history)
                        DateTime.parse(record.date),
                    },
                    periodDays: _periodDays,
                    onSelect: _selectDate,
                    enabled: !_saving,
                  ),
                  const SizedBox(height: CiclaSpace.md),
                  Text(
                    '${weekday[0].toUpperCase()}${weekday.substring(1)} ${_date.day} de ${monthNames[_date.month - 1]}',
                    key: const Key('symptom-date'),
                    style: Theme.of(context).textTheme.titleMedium
                        ?.copyWith(fontSize: 17),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    _loading
                        ? 'Cargando tus síntomas…'
                        : records.isEmpty
                        ? 'Todavía no registraste síntomas en esta fecha.'
                        : '${records.length} ${records.length == 1 ? 'síntoma registrado' : 'síntomas registrados'}',
                    style: CiclaText.secondary,
                  ),
                  const SizedBox(height: CiclaSpace.md),
                  if (_loading)
                    const Padding(
                      padding: EdgeInsets.all(32),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else if (_loadFailed)
                    CiclaBanner(
                      message: 'No pudimos cargar los síntomas de este día.',
                      tone: CiclaBannerTone.error,
                      children: [
                        TextButton(
                          onPressed: _load,
                          child: const Text('Reintentar'),
                        ),
                      ],
                    )
                  else
                    _SymptomGrid(
                      options: [...options, ...legacy],
                      selected: _selected.keys.toSet(),
                      enabled: !_saving,
                      onToggle: _toggle,
                    ),
                  if (_error != null) ...[
                    const SizedBox(height: CiclaSpace.md),
                    CiclaBanner(message: _error!, tone: CiclaBannerTone.error),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Week strip that slides sideways: swiping changes the week.
class _WeekPicker extends StatefulWidget {
  const _WeekPicker({
    required this.initialWeek,
    required this.today,
    required this.selected,
    required this.withSymptoms,
    required this.periodDays,
    required this.onSelect,
    required this.enabled,
  });
  final DateTime initialWeek, today, selected;
  final Set<DateTime> withSymptoms, periodDays;
  final ValueChanged<DateTime> onSelect;
  final bool enabled;

  @override
  State<_WeekPicker> createState() => _WeekPickerState();
}

class _WeekPickerState extends State<_WeekPicker> {
  // Plenty of weeks on both sides of the starting one.
  static const _origin = 5000;
  final _controller = PageController(initialPage: _origin);
  late final DateTime _initialWeek = widget.initialWeek;
  late DateTime _visibleWeek = widget.initialWeek;

  int get _lastPage {
    final currentWeek = DateTime(
      widget.today.year,
      widget.today.month,
      widget.today.day - (widget.today.weekday - 1),
    );
    final weeks =
        DateTime.utc(currentWeek.year, currentWeek.month, currentWeek.day)
            .difference(
              DateTime.utc(
                _initialWeek.year,
                _initialWeek.month,
                _initialWeek.day,
              ),
            )
            .inDays ~/
        7;
    return _origin + (weeks < 0 ? 0 : weeks);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  DateTime _weekAt(int page) => DateTime(
    _initialWeek.year,
    _initialWeek.month,
    _initialWeek.day + 7 * (page - _origin),
  );

  @override
  Widget build(BuildContext context) {
    final middle = _visibleWeek.add(const Duration(days: 3));
    final month = monthNames[middle.month - 1];
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 12, 8, 10),
      decoration: BoxDecoration(
        color: CiclaColors.surface,
        borderRadius: BorderRadius.circular(CiclaRadius.lg),
        boxShadow: CiclaShadows.card,
      ),
      child: Column(
        children: [
          Text(
            '${month[0].toUpperCase()}${month.substring(1)} ${middle.year}',
            key: const Key('symptom-week-label'),
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: CiclaSpace.xs),
          SizedBox(
            height: 72,
            child: PageView.builder(
              key: const Key('symptom-week-strip'),
              controller: _controller,
              itemCount: _lastPage + 1,
              physics: widget.enabled
                  ? const PageScrollPhysics()
                  : const NeverScrollableScrollPhysics(),
              onPageChanged: (page) =>
                  setState(() => _visibleWeek = _weekAt(page)),
              itemBuilder: (context, page) => _week(_weekAt(page)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _week(DateTime monday) {
    const labels = ['LUN', 'MAR', 'MIÉ', 'JUE', 'VIE', 'SÁB', 'DOM'];
    return Row(
      children: [
        for (var i = 0; i < 7; i++)
          Expanded(
            child: Builder(
              builder: (context) {
                final date = DateTime(
                  monday.year,
                  monday.month,
                  monday.day + i,
                );
                final isToday = date == widget.today;
                final isSelected = date == widget.selected;
                final isFuture = date.isAfter(widget.today);
                final marked = widget.withSymptoms.contains(date);
                final period = widget.periodDays.contains(date);
                return Semantics(
                  label:
                      '${dateLabel(date)}${isToday ? ', hoy' : ''}${period ? ', día de período' : ''}${marked ? ', con síntomas' : ''}',
                  button: true,
                  enabled: widget.enabled && !isFuture,
                  selected: isSelected,
                  excludeSemantics: true,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: Material(
                      color: isToday ? CiclaColors.primary : Colors.transparent,
                      shape: StadiumBorder(
                        side: isSelected
                            ? BorderSide(
                                color: isToday
                                    ? CiclaColors.primaryStrong
                                    : CiclaColors.primary,
                                width: 2,
                              )
                            : BorderSide.none,
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        key: Key('symptom-day-${dateKey(date)}'),
                        onTap: widget.enabled && !isFuture
                            ? () => widget.onSelect(date)
                            : null,
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              labels[i],
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: isToday
                                    ? CiclaColors.surface
                                    : isFuture
                                    ? _futureDay
                                    : CiclaColors.muted,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${date.day}',
                              style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w700,
                                color: isToday
                                    ? CiclaColors.surface
                                    : isFuture
                                    ? _futureDay
                                    : CiclaColors.text,
                              ),
                            ),
                            const SizedBox(height: 3),
                            // Period first, then symptoms; white on today.
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                if (period)
                                  _Dot(
                                    key: const Key('period-dot'),
                                    color: isToday
                                        ? CiclaColors.surface
                                        : CiclaColors.menstruation,
                                  ),
                                if (period && marked) const SizedBox(width: 3),
                                if (marked)
                                  _Dot(
                                    key: const Key('symptom-dot'),
                                    color: isToday
                                        ? CiclaColors.surface
                                        : CiclaColors.lilac,
                                  ),
                                if (!period && !marked)
                                  const _Dot(color: Colors.transparent),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
      ],
    );
  }
}

/// The date pickers' color for days that cannot be chosen.
const _futureDay = Color(0xFFC9BDC3);

class _Dot extends StatelessWidget {
  const _Dot({super.key, required this.color});
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    width: 5,
    height: 5,
    decoration: BoxDecoration(color: color, shape: BoxShape.circle),
  );
}

class _SymptomGrid extends StatelessWidget {
  const _SymptomGrid({
    required this.options,
    required this.selected,
    required this.enabled,
    required this.onToggle,
  });
  final List<String> options;
  final Set<String> selected;
  final bool enabled;
  final ValueChanged<String> onToggle;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(10, 18, 10, 14),
    decoration: BoxDecoration(
      color: CiclaColors.surface,
      borderRadius: BorderRadius.circular(CiclaRadius.lg),
      boxShadow: CiclaShadows.card,
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: Text(
            '¿CÓMO TE SENTÍS?',
            style: Theme.of(context).textTheme.labelSmall
                ?.copyWith(color: CiclaColors.primaryStrong),
          ),
        ),
        const SizedBox(height: CiclaSpace.md - 2),
        LayoutBuilder(
          builder: (context, constraints) {
            final columns = constraints.maxWidth >= 360 ? 4 : 3;
            return Wrap(
              runSpacing: CiclaSpace.md - 2,
              children: [
                for (final option in options)
                  SizedBox(
                    width: constraints.maxWidth / columns,
                    child: _SymptomOption(
                      label: option,
                      selected: selected.contains(normalizeSymptom(option)),
                      onTap: enabled ? () => onToggle(option) : null,
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    ),
  );
}

class _SymptomOption extends StatelessWidget {
  const _SymptomOption({
    required this.label,
    required this.selected,
    required this.onTap,
  });
  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      child: InkResponse(
        key: Key('symptom-option-$label'),
        onTap: onTap,
        radius: 40,
        child: Column(
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  width: 60,
                  height: 60,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: selected
                        ? CiclaColors.primary
                        : CiclaColors.surfaceSoft,
                  ),
                  child: Icon(
                    symptomIcon(label),
                    size: 26,
                    color: selected ? CiclaColors.surface : CiclaColors.muted,
                  ),
                ),
                if (selected)
                  Positioned(
                    right: -2,
                    top: -2,
                    child: Container(
                      width: 22,
                      height: 22,
                      decoration: BoxDecoration(
                        color: CiclaColors.text,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: CiclaColors.surface,
                          width: 2,
                        ),
                      ),
                      child: const Icon(
                        Icons.check_rounded,
                        size: 13,
                        color: CiclaColors.surface,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: Text(
                label,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  height: 1.25,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                  color: selected ? CiclaColors.text : CiclaColors.muted,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
