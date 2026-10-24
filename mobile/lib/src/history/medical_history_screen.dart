import 'dart:async';

import 'package:flutter/material.dart';

import '../analysis/biomarker_evolution_card.dart';
import '../analysis/biomarker_evolution_screen.dart';
import '../analysis/blood_analysis_detail_screen.dart';
import '../analysis/blood_analysis_document_screen.dart';
import '../api/cicla_api_client.dart';
import '../theme/cicla_feedback_panel.dart';
import '../theme/cicla_theme.dart';
import 'medical_history_controller.dart';
import 'medical_history_documents.dart';
import 'medical_history_filters.dart';
import 'medical_history_state.dart';
import 'medical_history_summary.dart';

class MedicalHistoryScreen extends StatefulWidget {
  const MedicalHistoryScreen({super.key, required this.apiClient});

  final CiclaApiClient apiClient;

  @override
  State<MedicalHistoryScreen> createState() => _MedicalHistoryScreenState();
}

class _MedicalHistoryScreenState extends State<MedicalHistoryScreen> {
  late MedicalHistoryController _controller;

  @override
  void initState() {
    super.initState();
    _startController();
  }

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
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => BloodAnalysisDocumentScreen(
          apiClient: widget.apiClient,
          analysisId: study.identity.id,
          fileName: study.document.fileName,
          isOtherStudy: study is MedicalHistoryOtherStudy,
          displayName: study is MedicalHistoryOtherStudy
              ? study.study.name
              : null,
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
              child: ListView(
                key: const PageStorageKey('medical-history'),
                padding: const EdgeInsets.fromLTRB(24, 20, 24, 32),
                children: [
                  const Text(
                    'Tu información de salud, en un solo lugar.',
                    style: TextStyle(color: CiclaColors.muted, height: 1.6),
                  ),
                  const SizedBox(height: 26),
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
                      description: 'Revisá tu conexión e intentá de nuevo.',
                      actionLabel: 'Reintentar',
                      onAction: _controller.load,
                    ),
                  if (state.status != MedicalHistoryLoadStatus.ready)
                    const SizedBox(height: 20),
                  MedicalHistoryFilterControls(
                    key: const Key('medical-history-filters'),
                    filters: state.filters,
                    onApply: _controller.setFilters,
                  ),
                  const SizedBox(height: 20),
                  if (view != null) ...[
                    MedicalHistorySection(
                      key: const Key('medical-history-contraceptive'),
                      icon: Icons.medication_outlined,
                      title: 'Anticonceptivo actual',
                      description:
                          'El método anticonceptivo que usás actualmente.',
                      child: MedicalHistoryContraceptiveSummary(
                        selection: view.currentContraceptive,
                      ),
                    ),
                    const SizedBox(height: 20),
                    MedicalHistorySection(
                      key: const Key('medical-history-menstruations'),
                      icon: Icons.water_drop_outlined,
                      title: 'Últimas tres menstruaciones',
                      description:
                          'Sus fechas y los síntomas más comunes de sus días.',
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
                                        vertical: 20,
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
                                  ),
                                ],
                              ],
                            ),
                    ),
                    const SizedBox(height: 20),
                    MedicalHistorySection(
                      key: const Key('medical-history-biomarkers'),
                      icon: Icons.show_chart_rounded,
                      title: 'Biomarcadores',
                      description: 'La evolución de tus mediciones y su estudio de origen.',
                      child: view.biomarkers.isEmpty
                          ? Text(
                              state.filters.isActive
                                  ? 'No hay biomarcadores asociados a los PDFs seleccionados.'
                                  : 'Todavía no hay biomarcadores asociados a tus análisis confirmados.',
                              style: const TextStyle(
                                color: CiclaColors.muted,
                                height: 1.6,
                              ),
                            )
                          : Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                for (final biomarker
                                    in view.biomarkers.entries) ...[
                                  BiomarkerEvolutionCard(
                                    key: ValueKey(
                                      'history-biomarker-${biomarker.key}',
                                    ),
                                    apiClient: widget.apiClient,
                                    code: biomarker.key,
                                    name: biomarker.value,
                                    loadEvolution: () async {
                                      final evolution = await widget.apiClient
                                          .getBiomarkerEvolution(biomarker.key);
                                      return view.restrictEvolution(evolution);
                                    },
                                    onOpen: _openMeasurements,
                                  ),
                                  const SizedBox(height: 20),
                                ],
                              ],
                            ),
                    ),
                    const SizedBox(height: 20),
                    MedicalHistorySection(
                      key: const Key('medical-history-documents'),
                      icon: Icons.picture_as_pdf_outlined,
                      title: 'PDFs cargados',
                      description: 'Los análisis de sangre confirmados y los otros estudios que cargaste.',
                      child: MedicalHistoryDocuments(
                        studies: view.studies,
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
    required this.description,
    this.child,
  });

  final IconData icon;
  final String title;
  final String description;
  final Widget? child;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(20),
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
              child: Icon(icon, color: CiclaColors.primary, size: 24),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Semantics(
                header: true,
                child: Text(
                  title,
                  style: editorialStyle.copyWith(fontSize: 25),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Text(
          description,
          style: const TextStyle(color: CiclaColors.muted, height: 1.6),
        ),
        if (child != null) ...[const SizedBox(height: 20), child!],
      ],
    ),
  );
}
