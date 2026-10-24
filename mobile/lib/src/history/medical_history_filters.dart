import 'package:flutter/material.dart';

import '../calendar/calendar_dates.dart';
import '../calendar/cicla_date_picker.dart';
import '../theme/cicla_theme.dart';
import 'medical_history_state.dart';

class MedicalHistoryFilterControls extends StatefulWidget {
  const MedicalHistoryFilterControls({
    super.key,
    required this.filters,
    required this.onApply,
  });

  final MedicalHistoryFilters filters;
  final ValueChanged<MedicalHistoryFilters> onApply;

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
    final selected = await showDialog<DateTime>(
      context: context,
      builder: (_) => CiclaDatePicker(
        initialDate:
            (from ? _from ?? _to : _to ?? _from) ??
            DateUtils.dateOnly(DateTime.now()),
        firstDate: DateTime(1),
        title: from ? 'DESDE' : 'HASTA',
        showDuration: false,
        allowYearSelection: true,
      ),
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
        studyCategories: _categories,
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

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: CiclaColors.surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: CiclaColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Filtrar historia',
            style: editorialStyle.copyWith(fontSize: 25),
          ),
          const SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: OutlinedButton(
                  key: const Key('history-filter-from'),
                  onPressed: () => _chooseDate(from: true),
                  child: Text(
                    _from == null
                        ? 'Desde'
                        : 'Desde\n${shortDateLabel(_from!)}',
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: OutlinedButton(
                  key: const Key('history-filter-to'),
                  onPressed: () => _chooseDate(from: false),
                  child: Text(
                    _to == null ? 'Hasta' : 'Hasta\n${shortDateLabel(_to!)}',
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
            ],
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Semantics(
              liveRegion: true,
              child: Text(
                _error!,
                key: const Key('history-filter-error'),
                style: const TextStyle(color: CiclaColors.error, height: 1.5),
              ),
            ),
          ],
          const SizedBox(height: 20),
          const Text(
            'Tipos de estudio',
            style: TextStyle(fontWeight: FontWeight.w600, height: 1.5),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilterChip(
                key: const Key('history-filter-all-types'),
                label: const Text('Todos'),
                selected: _categories.isEmpty,
                onSelected: (_) => setState(() => _categories.clear()),
              ),
              for (final category in MedicalHistoryStudyCategory.values)
                FilterChip(
                  key: ValueKey('history-filter-type-${category.name}'),
                  label: Text(
                    category.otherStudyCategory?.label ?? 'Análisis de sangre',
                  ),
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
          const SizedBox(height: 20),
          FilledButton(
            key: const Key('history-apply-filters'),
            onPressed: _apply,
            child: const Text('Aplicar filtros'),
          ),
          const SizedBox(height: 4),
          TextButton(
            key: const Key('history-clear-filters'),
            onPressed:
                _from != null ||
                    _to != null ||
                    _categories.isNotEmpty ||
                    widget.filters.isActive
                ? _clear
                : null,
            child: const Text('Limpiar filtros'),
          ),
        ],
      ),
    );
  }
}

/// The panel edits a draft; dismissing it leaves applied filters unchanged.
class MedicalHistoryFilterBar extends StatelessWidget {
  const MedicalHistoryFilterBar({
    super.key,
    required this.filters,
    required this.onApply,
  });
  final MedicalHistoryFilters filters;
  final ValueChanged<MedicalHistoryFilters> onApply;

  Future<void> _open(BuildContext context) async {
    final selected = await showModalBottomSheet<MedicalHistoryFilters>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (context) => SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              IconButton(
                tooltip: 'Cerrar filtros',
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close_rounded),
              ),
              MedicalHistoryFilterControls(
                filters: filters,
                onApply: (value) => Navigator.of(context).pop(value),
              ),
            ],
          ),
        ),
      ),
    );
    if (context.mounted && selected != null) onApply(selected);
  }

  @override
  Widget build(BuildContext context) {
    final range = filters.dateRange;
    final summary = [
      if (range != null)
        '${shortDateLabel(range.from)} – ${shortDateLabel(range.to)}',
      for (final category in MedicalHistoryStudyCategory.values)
        if (filters.studyCategories.contains(category))
          category.otherStudyCategory?.label ?? 'Análisis de sangre',
    ].join(' · ');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: Alignment.centerRight,
          child: OutlinedButton.icon(
            key: const Key('history-open-filters'),
            onPressed: () => _open(context),
            icon: Icon(
              filters.isActive ? Icons.filter_alt : Icons.filter_alt_outlined,
            ),
            label: const Text('Filtros'),
          ),
        ),
        if (filters.isActive) ...[
          const SizedBox(height: 4),
          Text(
            summary,
            key: const Key('history-active-filters'),
            style: const TextStyle(color: CiclaColors.muted, height: 1.5),
          ),
        ],
      ],
    );
  }
}
