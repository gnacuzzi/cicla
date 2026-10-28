import 'dart:async';

import 'package:flutter/material.dart';

import '../analysis/biomarker_evolution_screen.dart';
import '../analysis/blood_analysis_detail_screen.dart';
import '../analysis/blood_analysis_document_screen.dart';
import '../analysis/other_study_edit_screen.dart';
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

  Future<BiomarkerEvolution> _reloadEvolution(String code) async {
    await _controller.load();
    final view = _controller.state.view;
    if (view == null) {
      throw const CiclaApiException(
        'No pudimos actualizar tu historia médica.',
      );
    }
    final evolution = await widget.apiClient.getBiomarkerEvolution(code);
    return view.restrictEvolution(evolution);
  }

  Future<void> _openMeasurements(BiomarkerEvolution evolution) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => BiomarkerMeasurementsScreen(
          apiClient: widget.apiClient,
          biomarkerCode: evolution.code,
          initialEvolution: evolution,
          loadEvolution: () => _reloadEvolution(evolution.code),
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

  Future<void> _openStudy(MedicalHistoryStudy study) async {
    if (study is MedicalHistoryBloodAnalysis) {
      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => BloodAnalysisDetailScreen(
            apiClient: widget.apiClient,
            analysisId: study.analysis.id,
          ),
        ),
      );
      if (mounted) await _controller.load();
      return;
    }
    final otherStudy = (study as MedicalHistoryOtherStudy).study;
    final deleted = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => BloodAnalysisDocumentScreen(
          apiClient: widget.apiClient,
          analysisId: otherStudy.id,
          fileName: otherStudy.document.fileName,
          isOtherStudy: true,
          displayName: otherStudy.name,
          allowDeletion: true,
        ),
      ),
    );
    if (!mounted) return;
    await _controller.load();
    if (mounted && deleted == true) {
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(const SnackBar(content: Text('Eliminamos el estudio.')));
    }
  }

  Future<void> _editOtherStudy(OtherStudy study) async {
    final updated = await Navigator.of(context).push<OtherStudy>(
      MaterialPageRoute(
        builder: (_) =>
            OtherStudyEditScreen(apiClient: widget.apiClient, study: study),
      ),
    );
    if (!mounted) return;
    await _controller.load();
    if (mounted && updated != null) {
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          const SnackBar(content: Text('Actualizamos el estudio.')),
        );
    }
  }

  void _openCollection(MedicalHistoryCollection collection) {
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => MedicalHistoryCollectionScreen(
          collection: collection,
          controller: _controller,
          apiClient: widget.apiClient,
          onOpenStudy: _openStudy,
          onEditOtherStudy: _editOtherStudy,
          onOpenMeasurements: _openMeasurements,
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
      return Scaffold(
        appBar: AppBar(
          title: Text(
            'Historia médica',
            style: editorialStyle.copyWith(fontSize: 24),
          ),
          actions: [
            IconButton(
              key: const Key('refresh-medical-history'),
              tooltip: 'Actualizar historia médica',
              onPressed:
                  _controller.state.status == MedicalHistoryLoadStatus.loading
                  ? null
                  : _controller.load,
              icon: const Icon(Icons.refresh_rounded),
            ),
          ],
        ),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: CiclaRetainedScrollView(
                key: const PageStorageKey('medical-history'),
                contentReady: state.status == MedicalHistoryLoadStatus.ready,
                resetKey: (widget.apiClient, state.filters),
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                children: [
                  if (_controller.state.status ==
                      MedicalHistoryLoadStatus.loading)
                    const Padding(
                      padding: EdgeInsets.all(24),
                      child: Center(
                        child: CircularProgressIndicator(
                          key: Key('medical-history-loading'),
                          semanticsLabel: 'Cargando tu historia médica',
                        ),
                      ),
                    )
                  else if (_controller.state.status ==
                      MedicalHistoryLoadStatus.failure)
                    CiclaFeedbackPanel(
                      key: const Key('medical-history-load-error'),
                      icon: Icons.cloud_off_outlined,
                      title: 'No pudimos cargar tu historia médica.',
                      actionLabel: 'Reintentar',
                      onAction: _controller.load,
                    ),
                  if (state.status != MedicalHistoryLoadStatus.ready)
                    const SizedBox(height: 12),
                  MedicalHistoryFilterBar(
                    key: const Key('medical-history-filters'),
                    filters: state.filters,
                    onApply: _controller.setFilters,
                  ),
                  const SizedBox(height: 12),
                  if (view != null) ...[
                    MedicalHistorySection(
                      key: const Key('medical-history-contraceptive'),
                      icon: Icons.medication_outlined,
                      title: 'Anticonceptivo actual',
                      child: MedicalHistoryContraceptiveSummary(
                        selection: view.currentContraceptive,
                        onEdit: _openingContraceptiveEditor
                            ? null
                            : () =>
                                  _editContraceptive(view.currentContraceptive),
                      ),
                    ),
                    const SizedBox(height: 12),
                    MedicalHistorySection(
                      key: const Key('medical-history-menstruations'),
                      icon: Icons.water_drop_outlined,
                      title: 'Últimas tres menstruaciones',
                      child: view.menstruations.isEmpty
                          ? Text(
                              state.filters.dateRange != null
                                  ? 'No hay menstruaciones para el intervalo elegido.'
                                  : 'Todavía no registraste menstruaciones.',
                              style: const TextStyle(
                                color: CiclaColors.muted,
                                height: 1.6,
                              ),
                            )
                          : Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                for (
                                  var index = 0;
                                  index < view.menstruations.length;
                                  index++
                                ) ...[
                                  if (index > 0)
                                    const Padding(
                                      padding: EdgeInsets.symmetric(
                                        vertical: 12,
                                      ),
                                      child: Divider(
                                        height: 1,
                                        color: CiclaColors.border,
                                      ),
                                    ),
                                  MedicalHistoryMenstruationSummary(
                                    key: ValueKey(
                                      'medical-history-menstruation-${view.menstruations[index].period.id}',
                                    ),
                                    menstruation: view.menstruations[index],
                                    onOpen: () => _openPeriod(
                                      view.menstruations[index].period,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                    ),
                    const SizedBox(height: 12),
                    MedicalHistorySection(
                      key: const Key('medical-history-biomarkers'),
                      icon: Icons.show_chart_rounded,
                      title: 'Biomarcadores',
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          MedicalHistoryBiomarkers(
                            view: view,
                            apiClient: widget.apiClient,
                            filtered: state.filters.isActive,
                            onOpen: _openMeasurements,
                            limit: 3,
                          ),
                          if (view.biomarkers.length > 3)
                            TextButton(
                              key: const Key('history-all-biomarkers'),
                              onPressed: () => _openCollection(
                                MedicalHistoryCollection.biomarkers,
                              ),
                              child: Text(
                                'Ver todos (${view.biomarkers.length})',
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    MedicalHistorySection(
                      key: const Key('medical-history-documents'),
                      icon: Icons.picture_as_pdf_outlined,
                      title: 'PDFs cargados',
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          MedicalHistoryDocuments(
                            studies: view.studies.take(3).toList(),
                            onOpen: _openStudy,
                            onEditOtherStudy: _editOtherStudy,
                            compact: true,
                            filtered: state.filters.isActive,
                          ),
                          if (view.studies.length > 3)
                            TextButton(
                              key: const Key('history-all-documents'),
                              onPressed: () => _openCollection(
                                MedicalHistoryCollection.documents,
                              ),
                              child: Text('Ver todos (${view.studies.length})'),
                            ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}

/// Sections share the screen's scroll; their content is inserted in place.
class MedicalHistorySection extends StatelessWidget {
  const MedicalHistorySection({
    super.key,
    required this.icon,
    required this.title,
    this.description,
    this.child,
  });

  final IconData icon;
  final String title;
  final String? description;
  final Widget? child;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: CiclaColors.surface,
      borderRadius: BorderRadius.circular(24),
      border: Border.all(color: CiclaColors.border),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Icon(icon, color: CiclaColors.primary, size: 22),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Semantics(
                header: true,
                child: Text(
                  title,
                  style: editorialStyle.copyWith(fontSize: 21),
                ),
              ),
            ),
          ],
        ),
        if (description != null) ...[
          const SizedBox(height: 8),
          Text(
            description!,
            style: const TextStyle(color: CiclaColors.muted, height: 1.5),
          ),
        ],
        if (child != null) ...[const SizedBox(height: 12), child!],
      ],
    ),
  );
}
