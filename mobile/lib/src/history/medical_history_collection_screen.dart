import 'package:flutter/material.dart';

import '../analysis/biomarker_evolution_card.dart';
import '../api/cicla_api_client.dart';
import '../theme/cicla_feedback_panel.dart';
import '../theme/cicla_retained_scroll_view.dart';
import '../theme/cicla_theme.dart';
import 'medical_history_controller.dart';
import 'medical_history_documents.dart';
import 'medical_history_filters.dart';
import 'medical_history_state.dart';

enum MedicalHistoryCollection { biomarkers, documents }

/// Shares the history's filters and source snapshot while consulting all records.
class MedicalHistoryCollectionScreen extends StatelessWidget {
  const MedicalHistoryCollectionScreen({
    super.key,
    required this.collection,
    required this.controller,
    required this.apiClient,
    required this.onOpenStudy,
    required this.onEditOtherStudy,
    required this.onOpenMeasurements,
  });
  final MedicalHistoryCollection collection;
  final MedicalHistoryController controller;
  final CiclaApiClient apiClient;
  final ValueChanged<MedicalHistoryStudy> onOpenStudy;
  final ValueChanged<OtherStudy> onEditOtherStudy;
  final ValueChanged<BiomarkerEvolution> onOpenMeasurements;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) {
      final state = controller.state;
      final view = state.view;
      return Scaffold(
        appBar: AppBar(
          title: Text(
            collection == MedicalHistoryCollection.biomarkers
                ? 'Biomarcadores'
                : 'PDFs cargados',
            style: editorialStyle.copyWith(fontSize: 24),
          ),
          actions: [
            IconButton(
              tooltip: 'Actualizar historia médica',
              onPressed: state.status == MedicalHistoryLoadStatus.loading
                  ? null
                  : controller.load,
              icon: const Icon(Icons.refresh_rounded),
            ),
          ],
        ),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: CiclaRetainedScrollView(
                key: PageStorageKey('history-all-${collection.name}'),
                contentReady: state.status == MedicalHistoryLoadStatus.ready,
                resetKey: (apiClient, state.filters),
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                children: [
                  MedicalHistoryFilterBar(
                    filters: state.filters,
                    onApply: controller.setFilters,
                  ),
                  const SizedBox(height: 16),
                  if (state.status == MedicalHistoryLoadStatus.loading)
                    const Center(child: CircularProgressIndicator())
                  else if (state.status == MedicalHistoryLoadStatus.failure)
                    CiclaFeedbackPanel(
                      icon: Icons.cloud_off_outlined,
                      title: 'No pudimos cargar tu historia médica.',
                      description: 'Revisá tu conexión e intentá de nuevo.',
                      actionLabel: 'Reintentar',
                      onAction: controller.load,
                    ),
                  if (view != null)
                    if (collection == MedicalHistoryCollection.biomarkers)
                      MedicalHistoryBiomarkers(
                        view: view,
                        apiClient: apiClient,
                        filtered: state.filters.isActive,
                        onOpen: onOpenMeasurements,
                      )
                    else
                      MedicalHistoryDocuments(
                        studies: view.studies,
                        onOpen: onOpenStudy,
                        onEditOtherStudy: onEditOtherStudy,
                        filtered: state.filters.isActive,
                      ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}

class MedicalHistoryBiomarkers extends StatelessWidget {
  const MedicalHistoryBiomarkers({
    super.key,
    required this.view,
    required this.apiClient,
    required this.filtered,
    required this.onOpen,
    this.limit,
  });
  final MedicalHistoryView view;
  final CiclaApiClient apiClient;
  final bool filtered;
  final ValueChanged<BiomarkerEvolution> onOpen;
  final int? limit;

  @override
  Widget build(BuildContext context) {
    final biomarkers = view.biomarkers;
    if (biomarkers.isEmpty) {
      return Text(
        filtered ? 'No hay biomarcadores asociados a los PDFs seleccionados.' : 'Todavía no hay biomarcadores asociados a tus análisis confirmados.',
        style: const TextStyle(color: CiclaColors.muted, height: 1.6),
      );
    }
    final entries = biomarkers.entries
        .take(limit ?? biomarkers.length)
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var index = 0; index < entries.length; index++) ...[
          if (index > 0) const SizedBox(height: 12),
          BiomarkerEvolutionCard(
            key: ValueKey('history-biomarker-${entries[index].key}'),
            apiClient: apiClient,
            code: entries[index].key,
            name: entries[index].value,
            loadEvolution: () async => view.restrictEvolution(
              await apiClient.getBiomarkerEvolution(entries[index].key),
            ),
            onOpen: onOpen,
          ),
        ],
      ],
    );
  }
}
