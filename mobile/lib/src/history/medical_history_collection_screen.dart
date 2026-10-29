import 'package:flutter/material.dart';

import '../analysis/result_classification.dart';
import '../analysis/study_list.dart';
import '../api/cicla_api_client.dart';
import '../theme/cicla_app_bar.dart';
import '../theme/cicla_feedback_panel.dart';
import '../theme/cicla_retained_scroll_view.dart';
import '../theme/cicla_theme.dart';
import 'medical_history_biomarker_row.dart';
import 'medical_history_controller.dart';
import 'medical_history_documents.dart';
import 'medical_history_filters.dart';
import 'medical_history_screen.dart';
import 'medical_history_state.dart';

enum MedicalHistoryCollection { biomarkers, documents }

/// Shares the history's date filter and source snapshot while consulting all
/// records. Only the studies list also filters by type, on its own.
class MedicalHistoryCollectionScreen extends StatefulWidget {
  const MedicalHistoryCollectionScreen({
    super.key,
    required this.collection,
    required this.controller,
    required this.apiClient,
    required this.onOpenStudy,
    required this.onOpenBiomarker,
  });
  final MedicalHistoryCollection collection;
  final MedicalHistoryController controller;
  final CiclaApiClient apiClient;
  final Future<void> Function(StudyListEntry) onOpenStudy;
  final ValueChanged<MedicalHistoryBiomarker> onOpenBiomarker;

  @override
  State<MedicalHistoryCollectionScreen> createState() =>
      _MedicalHistoryCollectionScreenState();
}

class _MedicalHistoryCollectionScreenState
    extends State<MedicalHistoryCollectionScreen> {
  bool get _documents =>
      widget.collection == MedicalHistoryCollection.documents;

  /// The studies list asks the backend for its own types; the history's
  /// other sections only depend on dates, so they keep the shared controller.
  late final MedicalHistoryController? _studies = _documents
      ? (MedicalHistoryController(apiClient: widget.apiClient)..setFilters(
          MedicalHistoryFilters(
            dateRange: widget.controller.state.filters.dateRange,
          ),
        ))
      : null;

  MedicalHistoryController get controller => _studies ?? widget.controller;
  MedicalHistoryCollection get collection => widget.collection;
  CiclaApiClient get apiClient => widget.apiClient;

  @override
  void initState() {
    super.initState();
    if (_studies != null) widget.controller.addListener(_followHistory);
  }

  @override
  void dispose() {
    if (_studies != null) widget.controller.removeListener(_followHistory);
    _studies?.dispose();
    super.dispose();
  }

  /// Whenever Historia reloads (after a change, or pulled down), so does
  /// this list, at the same time.
  void _followHistory() {
    final studies = _studies!;
    if (widget.controller.state.status == MedicalHistoryLoadStatus.loading &&
        studies.state.status != MedicalHistoryLoadStatus.loading) {
      studies.load();
    }
  }

  void _apply(MedicalHistoryFilters filters) {
    final dates = MedicalHistoryFilters(dateRange: filters.dateRange);
    if (_studies == null) {
      widget.controller.setFilters(dates);
      return;
    }
    _studies.setFilters(filters);
    // The dates are shared with the history; the types stay here.
    if (filters.dateRange != widget.controller.state.filters.dateRange) {
      widget.controller.setFilters(dates);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) {
      final state = controller.state;
      final view = state.view;
      final filters = state.filters;
      final studies = view?.studies ?? const <MedicalHistoryStudy>[];
      final biomarkers = view?.biomarkerSummaries ?? const [];
      List<MedicalHistoryBiomarker> where(Set<ResultClassification> group) => [
        for (final biomarker in biomarkers)
          if (group.contains(
            ResultClassification.fromApi(biomarker.latest.classification),
          ))
            biomarker,
      ];
      final outOfRange = where({
        ResultClassification.aboveRange,
        ResultClassification.belowRange,
      });
      final groups = [
        ('out-of-range', 'Fuera de rango', outOfRange),
        ('within-range', 'En rango', where({ResultClassification.withinRange})),
        (
          'unclassified',
          'Sin clasificar',
          where({ResultClassification.unclassified}),
        ),
      ];
      final summary = collection == MedicalHistoryCollection.biomarkers
          ? [
              '${biomarkers.length} ${biomarkers.length == 1 ? 'biomarcador' : 'biomarcadores'}',
              if (outOfRange.isNotEmpty) '${outOfRange.length} fuera de rango',
            ].join(' · ')
          : '${studies.length} ${studies.length == 1 ? 'estudio' : 'estudios'}';
      return Scaffold(
        appBar: ciclaAppBar(
          context,
          collection == MedicalHistoryCollection.biomarkers
              ? 'Biomarcadores'
              : 'Estudios',
          actions: [
            MedicalHistoryFilterButton(
              filters: filters,
              onApply: _apply,
              title: _documents ? 'Filtrar estudios' : 'Filtrar biomarcadores',
              withStudyTypes: _documents,
            ),
            const SizedBox(width: CiclaSpace.md),
          ],
        ),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: RefreshIndicator(
                onRefresh: controller.load,
                child: CiclaRetainedScrollView(
                  key: PageStorageKey('history-all-${collection.name}'),
                  contentReady: state.status == MedicalHistoryLoadStatus.ready,
                  resetKey: (apiClient, state.filters),
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
                  children: [
                    if (filters.isActive) ...[
                      MedicalHistoryActiveFilters(
                        filters: filters,
                        onApply: _apply,
                      ),
                      const SizedBox(height: CiclaSpace.sm),
                    ],
                    if (state.status == MedicalHistoryLoadStatus.loading)
                      const Padding(
                        padding: EdgeInsets.all(24),
                        child: Center(child: CircularProgressIndicator()),
                      )
                    else if (state.status == MedicalHistoryLoadStatus.failure)
                      CiclaFeedbackPanel(
                        icon: Icons.cloud_off_outlined,
                        title: 'No pudimos cargar tu historia médica.',
                        description: 'Revisá tu conexión e intentá de nuevo.',
                        actionLabel: 'Reintentar',
                        onAction: controller.load,
                      ),
                    if (view != null) ...[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
                        child: Text(summary, style: CiclaText.secondary),
                      ),
                      if (collection == MedicalHistoryCollection.documents)
                        MedicalHistoryDocuments(
                          studies: studies,
                          onOpen: widget.onOpenStudy,
                          filtered: filters.isActive,
                          byYear: true,
                        )
                      else if (biomarkers.isEmpty)
                        MedicalHistoryBiomarkers(
                          biomarkers: biomarkers,
                          filtered: state.filters.isActive,
                          onOpen: widget.onOpenBiomarker,
                        )
                      else
                        for (final (name, title, items) in groups)
                          if (items.isNotEmpty)
                            MedicalHistorySection(
                              key: Key('history-biomarkers-$name'),
                              title: title,
                              child: MedicalHistoryBiomarkers(
                                biomarkers: items,
                                filtered: state.filters.isActive,
                                onOpen: widget.onOpenBiomarker,
                              ),
                            ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}

/// Biomarkers in one card, a row each.
class MedicalHistoryBiomarkers extends StatelessWidget {
  const MedicalHistoryBiomarkers({
    super.key,
    required this.biomarkers,
    required this.filtered,
    required this.onOpen,
  });
  final List<MedicalHistoryBiomarker> biomarkers;
  final bool filtered;
  final ValueChanged<MedicalHistoryBiomarker> onOpen;

  @override
  Widget build(BuildContext context) {
    if (biomarkers.isEmpty) {
      return MedicalHistoryEmptyCard(
        filtered
            ? 'No hay biomarcadores en los análisis de los filtros elegidos.'
            : 'Todavía no hay biomarcadores en tus análisis confirmados.',
      );
    }
    return MedicalHistoryCard(
      children: [
        for (final biomarker in biomarkers)
          MedicalHistoryBiomarkerRow(
            key: ValueKey('history-biomarker-${biomarker.code}'),
            biomarker: biomarker,
            onTap: () => onOpen(biomarker),
          ),
      ],
    );
  }
}
