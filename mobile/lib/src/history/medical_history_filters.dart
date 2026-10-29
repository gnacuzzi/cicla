import 'package:flutter/material.dart';

import '../calendar/calendar_dates.dart';
import '../analysis/study_style.dart';
import '../calendar/cicla_date_picker.dart';
import '../theme/cicla_theme.dart';
import 'medical_history_state.dart';

class MedicalHistoryFilterControls extends StatefulWidget {
  const MedicalHistoryFilterControls({
    super.key,
    required this.filters,
    required this.onApply,
    this.withStudyTypes = false,
  });

  final MedicalHistoryFilters filters;
  final ValueChanged<MedicalHistoryFilters> onApply;

  /// Shows study types in Historia and Estudios; other sections only use dates.
  final bool withStudyTypes;

  @override
  State<MedicalHistoryFilterControls> createState() =>
      _MedicalHistoryFilterControlsState();
}

class _MedicalHistoryFilterControlsState
    extends State<MedicalHistoryFilterControls>
    with AutomaticKeepAliveClientMixin {
  DateTime? _from;
  DateTime? _to;
  Set<MedicalHistoryStudyCategory> _categories = {};
  String? _error;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _replaceFilters();
  }

  @override
  void didUpdateWidget(covariant MedicalHistoryFilterControls oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.filters != widget.filters) _replaceFilters();
  }

  void _replaceFilters() {
    _from = widget.filters.dateRange?.from;
    _to = widget.filters.dateRange?.to;
    _categories = Set.of(widget.filters.studyCategories);
    _error = null;
  }

  Future<void> _chooseDate({required bool from}) async {
    final selected = await showCiclaDatePicker(
      context,
      initialDate:
          (from ? _from ?? _to : _to ?? _from) ??
          DateUtils.dateOnly(DateTime.now()),
      firstDate: DateTime(1),
      title: from ? 'Desde' : 'Hasta',
    );
    if (!mounted || selected == null) return;
    setState(() {
      if (from) {
        _from = selected;
      } else {
        _to = selected;
      }
      _error = null;
    });
  }

  void _apply() {
    if ((_from == null) != (_to == null)) {
      setState(() => _error = 'Elegí ambas fechas para filtrar por intervalo.');
      return;
    }
    if (_from != null && _from!.isAfter(_to!)) {
      setState(
        () => _error = 'La fecha Desde debe ser anterior o igual a Hasta.',
      );
      return;
    }
    setState(() => _error = null);
    widget.onApply(
      MedicalHistoryFilters(
        dateRange: _from == null
            ? null
            : MedicalHistoryDateRange(from: _from!, to: _to!),
        studyCategories: widget.withStudyTypes ? _categories : const {},
      ),
    );
  }

  void _clear() {
    setState(() {
      _from = null;
      _to = null;
      _categories.clear();
      _error = null;
    });
    widget.onApply(const MedicalHistoryFilters.none());
  }

  /// Sets the interval to the last [months] months up to today, or clears it.
  void _preset(int? months) {
    final today = DateUtils.dateOnly(DateTime.now());
    setState(() {
      _from = switch (months) {
        null => null,
        0 => DateTime(today.year),
        _ => DateTime(today.year, today.month - months, today.day),
      };
      _to = months == null ? null : today;
      _error = null;
    });
  }

  bool _isPreset(int? months) {
    if (months == null) return _from == null && _to == null;
    final today = DateUtils.dateOnly(DateTime.now());
    final from = months == 0
        ? DateTime(today.year)
        : DateTime(today.year, today.month - months, today.day);
    return _from == from && _to == today;
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _FilterLabel('Período'),
        const SizedBox(height: 10),
        Wrap(
          spacing: CiclaSpace.xs,
          runSpacing: CiclaSpace.xs,
          children: [
            for (final (key, label, months) in [
              ('3m', 'Últimos 3 meses', 3),
              ('year', 'Este año', 0),
              ('all', 'Todo', null),
            ])
              _FilterPill(
                key: ValueKey('history-filter-preset-$key'),
                label: label,
                selected: _isPreset(months),
                onTap: () => _preset(months),
              ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _DateButton(
                key: const Key('history-filter-from'),
                label: 'Desde',
                date: _from,
                onTap: () => _chooseDate(from: true),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _DateButton(
                key: const Key('history-filter-to'),
                label: 'Hasta',
                date: _to,
                onTap: () => _chooseDate(from: false),
              ),
            ),
          ],
        ),
        if (_error != null) ...[
          const SizedBox(height: CiclaSpace.sm),
          Semantics(
            liveRegion: true,
            child: Text(
              _error!,
              key: const Key('history-filter-error'),
              style: const TextStyle(
                color: CiclaColors.error,
                fontSize: 13,
                fontWeight: FontWeight.w600,
                height: 1.5,
              ),
            ),
          ),
        ],
        if (widget.withStudyTypes) ...[
          const SizedBox(height: CiclaSpace.lg),
          const _FilterLabel('Tipo de estudio'),
          const SizedBox(height: 10),
          Wrap(
            spacing: CiclaSpace.xs,
            runSpacing: CiclaSpace.xs,
            children: [
              _typeChip(
                key: const Key('history-filter-all-types'),
                label: 'Todos',
                dot: CiclaColors.primary,
                selected: _categories.isEmpty,
                onSelected: (_) => setState(() => _categories.clear()),
              ),
              for (final category in MedicalHistoryStudyCategory.values)
                _typeChip(
                  key: ValueKey('history-filter-type-${category.name}'),
                  label: category.style.label,
                  dot: category.style.ink,
                  selected: _categories.contains(category),
                  onSelected: (selected) => setState(() {
                    if (selected) {
                      _categories.add(category);
                    } else {
                      _categories.remove(category);
                    }
                  }),
                ),
            ],
          ),
        ],
        const SizedBox(height: CiclaSpace.lg),
        Row(
          children: [
            Expanded(
              child: TextButton(
                key: const Key('history-clear-filters'),
                onPressed:
                    _from != null ||
                        _to != null ||
                        _categories.isNotEmpty ||
                        widget.filters.isActive
                    ? _clear
                    : null,
                style: TextButton.styleFrom(
                  foregroundColor: CiclaColors.primaryStrong,
                  minimumSize: const Size(0, 56),
                ),
                child: const Text('Limpiar'),
              ),
            ),
            const SizedBox(width: CiclaSpace.xs),
            Expanded(
              flex: 2,
              child: FilledButton(
                key: const Key('history-apply-filters'),
                onPressed: _apply,
                style: FilledButton.styleFrom(minimumSize: const Size(0, 56)),
                child: const Text('Aplicar filtros'),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

extension on MedicalHistoryStudyCategory {
  StudyStyle get style => otherStudyCategory?.style ?? StudyStyle.bloodAnalysis;
}

class _FilterLabel extends StatelessWidget {
  const _FilterLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 4),
    child: Semantics(
      header: true,
      child: Text(
        text.toUpperCase(),
        style: CiclaText.secondary.copyWith(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          letterSpacing: 1,
        ),
      ),
    ),
  );
}

class _FilterPill extends StatelessWidget {
  const _FilterPill({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ChoiceChip(
    label: Text(label),
    selected: selected,
    showCheckmark: false,
    onSelected: (_) => onTap(),
    labelStyle: CiclaText.label.copyWith(
      fontWeight: FontWeight.w700,
      color: selected ? CiclaColors.primaryStrong : CiclaColors.text,
    ),
    backgroundColor: CiclaColors.surface,
    selectedColor: CiclaColors.softRose,
    side: BorderSide(
      color: selected ? CiclaColors.primary : CiclaColors.border,
      width: 1.5,
    ),
    shape: const StadiumBorder(),
  );
}

/// A study type to filter by, marked with the type's color.
FilterChip _typeChip({
  required Key key,
  required String label,
  required Color dot,
  required bool selected,
  required ValueChanged<bool> onSelected,
}) => FilterChip(
  key: key,
  label: Text(label),
  selected: selected,
  showCheckmark: false,
  onSelected: onSelected,
  avatar: Container(
    width: 10,
    height: 10,
    decoration: BoxDecoration(color: dot, shape: BoxShape.circle),
  ),
  labelStyle: CiclaText.label.copyWith(
    fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
    color: CiclaColors.text,
  ),
  backgroundColor: CiclaColors.surface,
  selectedColor: CiclaColors.softRose,
  side: BorderSide(
    color: selected ? CiclaColors.primary : CiclaColors.border,
    width: 1.5,
  ),
  shape: const StadiumBorder(),
);

class _DateButton extends StatelessWidget {
  const _DateButton({
    super.key,
    required this.label,
    required this.date,
    required this.onTap,
  });

  final String label;
  final DateTime? date;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => OutlinedButton(
    onPressed: onTap,
    style: OutlinedButton.styleFrom(
      minimumSize: const Size(0, 64),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      alignment: Alignment.centerLeft,
      backgroundColor: CiclaColors.surface,
      side: const BorderSide(color: CiclaColors.border, width: 1.5),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(CiclaRadius.md),
      ),
    ),
    child: Row(
      children: [
        const Icon(
          Icons.calendar_today_outlined,
          size: 18,
          color: CiclaColors.primaryStrong,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: CiclaText.secondary.copyWith(fontSize: 12)),
              Text(
                date == null ? 'Elegir' : shortDateLabel(date!),
                style: CiclaText.body.copyWith(
                  fontWeight: FontWeight.w700,
                  color: date == null ? CiclaColors.muted : CiclaColors.text,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

/// Opens the filters in a bottom sheet. The sheet edits a draft; dismissing
/// it leaves the applied filters unchanged.
Future<void> showMedicalHistoryFilters(
  BuildContext context, {
  required MedicalHistoryFilters filters,
  required ValueChanged<MedicalHistoryFilters> onApply,
  String title = 'Filtrar historia',
  bool withStudyTypes = false,
}) async {
  final selected = await showModalBottomSheet<MedicalHistoryFilters>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: CiclaColors.background,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
    ),
    builder: (context) => SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(
                      title,
                      style: Theme.of(context).textTheme.titleLarge
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Cerrar filtros',
                  onPressed: () => Navigator.of(context).pop(),
                  style: IconButton.styleFrom(
                    backgroundColor: CiclaColors.surface,
                    side: const BorderSide(color: CiclaColors.border),
                    minimumSize: const Size(44, 44),
                  ),
                  icon: const Icon(Icons.close_rounded, size: 20),
                ),
              ],
            ),
            const SizedBox(height: CiclaSpace.md),
            MedicalHistoryFilterControls(
              filters: filters,
              withStudyTypes: withStudyTypes,
              onApply: (value) => Navigator.of(context).pop(value),
            ),
          ],
        ),
      ),
    ),
  );
  if (context.mounted && selected != null) onApply(selected);
}

/// Round header button; a dot marks that filters are applied.
class MedicalHistoryFilterButton extends StatelessWidget {
  const MedicalHistoryFilterButton({
    super.key,
    required this.filters,
    required this.onApply,
    this.title = 'Filtrar historia',
    this.withStudyTypes = false,
  });

  final MedicalHistoryFilters filters;
  final ValueChanged<MedicalHistoryFilters> onApply;
  final String title;
  final bool withStudyTypes;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      shape: BoxShape.circle,
      boxShadow: CiclaShadows.card,
    ),
    child: IconButton(
      key: const Key('history-open-filters'),
      tooltip: filters.isActive ? 'Filtros, hay filtros aplicados' : 'Filtros',
      onPressed: () => showMedicalHistoryFilters(
        context,
        filters: filters,
        onApply: onApply,
        title: title,
        withStudyTypes: withStudyTypes,
      ),
      style: IconButton.styleFrom(
        backgroundColor: CiclaColors.surface,
        minimumSize: const Size(48, 48),
      ),
      icon: Badge(
        isLabelVisible: filters.isActive,
        smallSize: 9,
        backgroundColor: CiclaColors.primary,
        child: const Icon(
          Icons.tune_rounded,
          size: 22,
          color: CiclaColors.primaryStrong,
        ),
      ),
    ),
  );
}

/// The applied filters as a removable chip; nothing when there are none.
class MedicalHistoryActiveFilters extends StatelessWidget {
  const MedicalHistoryActiveFilters({
    super.key,
    required this.filters,
    required this.onApply,
  });

  final MedicalHistoryFilters filters;
  final ValueChanged<MedicalHistoryFilters> onApply;

  @override
  Widget build(BuildContext context) {
    if (!filters.isActive) return const SizedBox.shrink();
    final range = filters.dateRange;
    final summary = [
      if (range != null)
        '${shortDateLabel(range.from)} – ${shortDateLabel(range.to)}',
      for (final category in MedicalHistoryStudyCategory.values)
        if (filters.studyCategories.contains(category)) category.style.label,
    ].join(' · ');
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        padding: const EdgeInsets.only(left: 14),
        decoration: BoxDecoration(
          color: CiclaColors.softRose,
          borderRadius: BorderRadius.circular(CiclaRadius.pill),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(
                summary,
                key: const Key('history-active-filters'),
                style: CiclaText.label.copyWith(
                  color: CiclaColors.primaryStrong,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            IconButton(
              key: const Key('history-remove-filters'),
              tooltip: 'Quitar filtros',
              onPressed: () => onApply(const MedicalHistoryFilters.none()),
              icon: const Icon(
                Icons.close_rounded,
                size: 16,
                color: CiclaColors.primaryStrong,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
