import 'dart:async';

import 'package:flutter/material.dart';

import '../analysis/biomarker_evolution_screen.dart';
import '../analysis/study_list.dart';
import '../api/cicla_api_client.dart';
import '../contraception/contraceptive_editor.dart';
import '../theme/cicla_feedback_panel.dart';
import '../theme/cicla_retained_scroll_view.dart';
import '../theme/cicla_theme.dart';
import 'medical_history_controller.dart';
import 'medical_history_collection_screen.dart';
import 'medical_history_documents.dart';
import 'medical_history_filters.dart';
import 'medical_history_state.dart';
import 'medical_history_summary.dart';
import 'period_detail_screen.dart';
import 'period_history_screen.dart';

class MedicalHistoryScreen extends StatefulWidget {
  const MedicalHistoryScreen({
    super.key,
    required this.apiClient,
    this.refresh,
  });

  final CiclaApiClient apiClient;

  /// Reloads the history each time it notifies.
  final Listenable? refresh;

  @override
  State<MedicalHistoryScreen> createState() => _MedicalHistoryScreenState();
}

class _MedicalHistoryScreenState extends State<MedicalHistoryScreen> {
  late MedicalHistoryController _controller;
  bool _openingContraceptiveEditor = false;

  @override
  void initState() {
    super.initState();
    widget.refresh?.addListener(_reload);
    _startController();
  }

  void _reload() => unawaited(_controller.load());

  void _startController() {
    _controller = MedicalHistoryController(apiClient: widget.apiClient);
    unawaited(_controller.load());
  }

  @override
  void didUpdateWidget(covariant MedicalHistoryScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.apiClient != widget.apiClient) {
      _controller.dispose();
      _startController();
    }
  }

  @override
  void dispose() {
    widget.refresh?.removeListener(_reload);
    _controller.dispose();
    super.dispose();
  }

  /// The evolution restricted to the history's PDFs. Except for the first
  /// load, the history reloads too: an analysis may have changed meanwhile.
  BiomarkerEvolutionLoader _evolutionLoader(String code) {
    var first = true;
    return () async {
      if (!first) await _controller.load();
      first = false;
      var view = _controller.state.view;
      if (view == null) {
        throw const CiclaApiException(
          'No pudimos actualizar tu historia médica.',
        );
      }
      final evolution = await widget.apiClient.getBiomarkerEvolution(code);
      final filters = _controller.state.filters;
      if (filters.studyCategories.isNotEmpty &&
          !filters.studyCategories.contains(
            MedicalHistoryStudyCategory.bloodAnalysis,
          )) {
        view = MedicalHistorySnapshot.fromData(
          await widget.apiClient.getMedicalHistory(
            from: filters.dateRange?.from,
            to: filters.dateRange?.to,
          ),
        );
      }
      return view.restrictEvolution(evolution);
    };
  }

  Future<void> _openBiomarker(MedicalHistoryBiomarker biomarker) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => BiomarkerMeasurementsScreen(
          apiClient: widget.apiClient,
          biomarkerCode: biomarker.code,
          name: biomarker.name,
          loadEvolution: _evolutionLoader(biomarker.code),
        ),
      ),
    );
    if (mounted) await _controller.load();
  }

  Future<void> _openPeriod(PeriodRegistration period) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) =>
            PeriodDetailScreen(period: period, apiClient: widget.apiClient),
      ),
    );
    if (mounted) await _controller.load();
  }

  Future<void> _editContraceptive(ContraceptiveSelection? current) async {
    if (_openingContraceptiveEditor) return;
    setState(() => _openingContraceptiveEditor = true);
    try {
      final saved = await Navigator.of(context).push<ContraceptiveSelection>(
        MaterialPageRoute(
          builder: (_) => ContraceptiveEditor(
            apiClient: widget.apiClient,
            current: current,
          ),
        ),
      );
      if (!mounted || saved == null) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Guardaste tu método anticonceptivo.')),
      );
      await _controller.load();
    } finally {
      if (mounted) setState(() => _openingContraceptiveEditor = false);
    }
  }

  Future<void> _openStudy(StudyListEntry entry) async {
    final deleted = await openStudyDetail(context, widget.apiClient, entry);
    if (!mounted) return;
    await _controller.load();
    if (mounted && deleted == true) {
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(const SnackBar(content: Text('Eliminamos el estudio.')));
    }
  }

  Future<void> _openPeriods() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => PeriodHistoryScreen(
          apiClient: widget.apiClient,
          initialDateRange: _controller.state.filters.dateRange,
          onDateRangeChanged: (range) => _controller.setFilters(
            MedicalHistoryFilters(
              dateRange: range,
              studyCategories: _controller.state.filters.studyCategories,
            ),
          ),
        ),
      ),
    );
    if (mounted) await _controller.load();
  }

  void _openCollection(MedicalHistoryCollection collection) {
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => MedicalHistoryCollectionScreen(
          collection: collection,
          controller: _controller,
          apiClient: widget.apiClient,
          onOpenStudy: _openStudy,
          onOpenBiomarker: _openBiomarker,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _controller,
    builder: (context, _) {
      final state = _controller.state;
      final view = state.view;
      final biomarkers = view?.biomarkerSummaries ?? const [];
      return Scaffold(
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: RefreshIndicator(
                onRefresh: _controller.load,
                child: CiclaRetainedScrollView(
                  key: const PageStorageKey('medical-history'),
                  contentReady: state.status == MedicalHistoryLoadStatus.ready,
                  resetKey: (widget.apiClient, state.filters),
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Semantics(
                            header: true,
                            child: Text(
                              'Historia médica',
                              style: Theme.of(context).textTheme.headlineMedium,
                            ),
                          ),
                        ),
                        MedicalHistoryFilterButton(
                          key: const Key('medical-history-filters'),
                          withStudyTypes: true,
                          filters: state.filters,
                          onApply: _controller.setFilters,
                        ),
                      ],
                    ),
                    if (state.filters.isActive) ...[
                      const SizedBox(height: CiclaSpace.sm),
                      MedicalHistoryActiveFilters(
                        filters: state.filters,
                        onApply: _controller.setFilters,
                      ),
                    ],
                    const SizedBox(height: CiclaSpace.md),
                    if (state.status == MedicalHistoryLoadStatus.loading)
                      const Padding(
                        padding: EdgeInsets.all(24),
                        child: Center(
                          child: CircularProgressIndicator(
                            key: Key('medical-history-loading'),
                            semanticsLabel: 'Cargando tu historia médica',
                          ),
                        ),
                      )
                    else if (state.status == MedicalHistoryLoadStatus.failure)
                      CiclaFeedbackPanel(
                        key: const Key('medical-history-load-error'),
                        icon: Icons.cloud_off_outlined,
                        title: 'No pudimos cargar tu historia médica.',
                        description: 'Revisá tu conexión e intentá de nuevo.',
                        actionLabel: 'Reintentar',
                        onAction: _controller.load,
                      ),
                    if (view != null) ...[
                      MedicalHistorySection(
                        key: const Key('medical-history-contraceptive'),
                        title: 'Anticonceptivo actual',
                        child: MedicalHistoryCard(
                          child: MedicalHistoryContraceptiveSummary(
                            selection: view.currentContraceptive,
                            onEdit: _openingContraceptiveEditor
                                ? null
                                : () => _editContraceptive(
                                    view.currentContraceptive,
                                  ),
                          ),
                        ),
                      ),
                      MedicalHistorySection(
                        key: const Key('medical-history-menstruations'),
                        title: 'Últimas menstruaciones',
                        action: TextButton(
                          key: const Key('history-all-periods'),
                          onPressed: _openPeriods,
                          child: const Text('Ver todas'),
                        ),
                        child: view.menstruations.isEmpty
                            ? MedicalHistoryEmptyCard(
                                state.filters.dateRange != null
                                    ? 'No hay menstruaciones para el intervalo elegido.'
                                    : 'Todavía no registraste menstruaciones.',
                              )
                            : MedicalHistoryCard(
                                children: [
                                  for (final menstruation in view.menstruations)
                                    MedicalHistoryMenstruationSummary(
                                      key: ValueKey(
                                        'medical-history-menstruation-${menstruation.period.id}',
                                      ),
                                      menstruation: menstruation,
                                      onOpen: () =>
                                          _openPeriod(menstruation.period),
                                    ),
                                ],
                              ),
                      ),
                      MedicalHistorySection(
                        key: const Key('medical-history-biomarkers'),
                        title: 'Biomarcadores',
                        action: biomarkers.length > 3
                            ? TextButton(
                                key: const Key('history-all-biomarkers'),
                                onPressed: () => _openCollection(
                                  MedicalHistoryCollection.biomarkers,
                                ),
                                child: Text('Ver todos (${biomarkers.length})'),
                              )
                            : null,
                        child: MedicalHistoryBiomarkers(
                          biomarkers: biomarkers.take(3).toList(),
                          filtered: state.filters.dateRange != null,
                          onOpen: _openBiomarker,
                        ),
                      ),
                      MedicalHistorySection(
                        key: const Key('medical-history-documents'),
                        title: 'Estudios',
                        action: TextButton(
                          key: const Key('history-all-documents'),
                          onPressed: () => _openCollection(
                            MedicalHistoryCollection.documents,
                          ),
                          child: Text('Ver todos (${view.studies.length})'),
                        ),
                        child: MedicalHistoryDocuments(
                          studies: view.studies.take(3).toList(),
                          onOpen: _openStudy,
                          filtered: state.filters.isActive,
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

/// Sections share the screen's scroll: a small uppercase title, an optional
/// action at its end and the section's card.
class MedicalHistorySection extends StatelessWidget {
  const MedicalHistorySection({
    super.key,
    required this.title,
    required this.child,
    this.action,
  });

  final String title;
  final Widget child;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: CiclaSpace.md),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, constraints) => ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: Row(
              children: [
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Semantics(
                      header: true,
                      child: Text(
                        title.toUpperCase(),
                        style: CiclaText.secondary.copyWith(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1,
                        ),
                      ),
                    ),
                  ),
                ),
                // At the end of the row; with large text it wraps instead
                // of pushing the title out.
                if (action != null)
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: constraints.maxWidth * 0.6,
                    ),
                    child: action!,
                  ),
              ],
            ),
          ),
        ),
        child,
      ],
    ),
  );
}

/// White card for a section; [children] are separated by dividers.
class MedicalHistoryCard extends StatelessWidget {
  const MedicalHistoryCard({super.key, this.child, this.children})
    : assert((child == null) != (children == null));

  final Widget? child;
  final List<Widget>? children;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: CiclaColors.surface,
      borderRadius: BorderRadius.circular(CiclaRadius.lg),
      boxShadow: CiclaShadows.card,
    ),
    clipBehavior: Clip.antiAlias,
    child: Material(
      type: MaterialType.transparency,
      child:
          child ??
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (index, row) in children!.indexed) ...[
                if (index > 0)
                  const Divider(
                    height: 1,
                    indent: 16,
                    endIndent: 16,
                    color: CiclaColors.border,
                  ),
                row,
              ],
            ],
          ),
    ),
  );
}
