import 'package:flutter/material.dart';

import '../api/cicla_api_client.dart';
import '../calendar/calendar_dates.dart';
import '../theme/cicla_action_dialog.dart';
import '../theme/cicla_app_bar.dart';
import '../theme/cicla_theme.dart';
import 'blood_analysis_document_screen.dart';
import 'blood_analysis_review_screen.dart';
import 'file_size_label.dart';
import 'result_classification_badge.dart';
import 'result_classification_explanation.dart';
import 'study_style.dart';

class BloodAnalysisDetailScreen extends StatefulWidget {
  const BloodAnalysisDetailScreen({
    super.key,
    required this.apiClient,
    required this.analysisId,
  });

  final CiclaApiClient apiClient;
  final int analysisId;

  @override
  State<BloodAnalysisDetailScreen> createState() =>
      _BloodAnalysisDetailScreenState();
}

class _BloodAnalysisDetailScreenState extends State<BloodAnalysisDetailScreen> {
  BloodAnalysis? _analysis;
  bool _loading = true;
  bool _failed = false;
  bool _deleting = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final analysis = await widget.apiClient.getBloodAnalysis(
        widget.analysisId,
      );
      if (mounted) setState(() => _analysis = analysis);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _openDocument(BloodAnalysis analysis) {
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => BloodAnalysisDocumentScreen(
          apiClient: widget.apiClient,
          analysisId: analysis.id,
          fileName: analysis.document.fileName,
        ),
      ),
    );
  }

  Future<void> _edit(BloodAnalysis analysis) async {
    final updated = await Navigator.of(context).push<BloodAnalysis>(
      MaterialPageRoute(
        builder: (_) => BloodAnalysisReviewScreen(
          apiClient: widget.apiClient,
          analysis: analysis,
          startEditing: true,
        ),
      ),
    );
    if (!mounted || updated == null) return;
    setState(() => _analysis = updated);
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        const SnackBar(content: Text('Guardamos tus correcciones.')),
      );
  }

  Future<void> _requestDeletion(BloodAnalysis analysis) async {
    if (_deleting) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => CiclaActionDialog(
        title: '¿Eliminar estudio?',
        icon: Icons.delete_outline_rounded,
        destructive: true,
        content: const Text(
          'Se borrarán el documento PDF y todos sus resultados, también de tu historia médica. No se puede deshacer.',
        ),
        cancelKey: const Key('cancel-delete-analysis'),
        confirmKey: const Key('confirm-delete-analysis'),
        onCancel: () => Navigator.of(dialogContext).pop(false),
        onConfirm: () => Navigator.of(dialogContext).pop(true),
        confirmLabel: 'Eliminar',
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _deleting = true);
    try {
      await widget.apiClient.deleteBloodAnalysis(analysis.id);
      if (mounted) Navigator.of(context).pop(true);
    } catch (_) {
      if (!mounted) return;
      setState(() => _deleting = false);
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          const SnackBar(
            content: Text('No pudimos eliminar el estudio. Intentá de nuevo.'),
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final analysis = _analysis;
    final idle = !_loading && !_deleting;
    return Scaffold(
      appBar: ciclaAppBar(
        context,
        'Análisis',
        actions: [
          if (analysis != null) ...[
            StudyHeaderAction(
              key: const Key('edit-confirmed-analysis'),
              tooltip: 'Editar estudio',
              icon: Icons.edit_outlined,
              color: CiclaColors.primaryStrong,
              onPressed: idle ? () => _edit(analysis) : null,
            ),
            const SizedBox(width: CiclaSpace.xs),
            StudyHeaderAction(
              key: const Key('delete-analysis'),
              tooltip: 'Eliminar estudio',
              icon: Icons.delete_outline_rounded,
              color: CiclaColors.error,
              onPressed: idle ? () => _requestDeletion(analysis) : null,
            ),
            const SizedBox(width: CiclaSpace.md),
          ],
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: switch ((_loading, _failed, analysis)) {
              (true, _, _) => const Center(child: CircularProgressIndicator()),
              (_, true, _) => _DetailError(onRetry: _load),
              (_, _, final analysis?) => _DetailContent(
                analysis: analysis,
                onOpenDocument: () => _openDocument(analysis),
              ),
              _ => _DetailError(onRetry: _load),
            },
          ),
        ),
      ),
    );
  }
}

class _DetailContent extends StatelessWidget {
  const _DetailContent({required this.analysis, required this.onOpenDocument});

  final BloodAnalysis analysis;
  final VoidCallback onOpenDocument;

  @override
  Widget build(BuildContext context) {
    final date = analysis.date;
    final count = analysis.results.length;
    final outOfRange = analysis.results
        .where(
          (result) =>
              result.classification == 'ABOVE_RANGE' ||
              result.classification == 'BELOW_RANGE',
        )
        .length;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
      children: [
        Container(
          key: const Key('analysis-summary'),
          padding: const EdgeInsets.all(CiclaSpace.md),
          decoration: BoxDecoration(
            color: CiclaColors.surface,
            borderRadius: BorderRadius.circular(CiclaRadius.lg),
            boxShadow: CiclaShadows.card,
          ),
          child: Column(
            children: [
              Row(
                children: [
                  const StudyIcon(StudyStyle.bloodAnalysis, size: 52),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          StudyStyle.bloodAnalysis.label.toUpperCase(),
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1,
                            color: CiclaColors.menstruation,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          date == null ? 'Fecha sin informar' : dateLabel(date),
                          style: CiclaText.body.copyWith(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                            height: 1.3,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          [
                            '$count ${count == 1 ? 'resultado' : 'resultados'}',
                            if (outOfRange > 0) '$outOfRange fuera de rango',
                          ].join(' · '),
                          style: CiclaText.secondary,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: CiclaSpace.sm),
              const Divider(height: 1, color: CiclaColors.border),
              InkWell(
                key: const Key('open-analysis-document'),
                onTap: onOpenDocument,
                borderRadius: BorderRadius.circular(CiclaRadius.sm),
                child: Padding(
                  padding: const EdgeInsets.only(top: CiclaSpace.sm),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.picture_as_pdf_outlined,
                        size: 18,
                        color: CiclaColors.primaryStrong,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              analysis.document.fileName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: CiclaText.label.copyWith(fontSize: 14),
                            ),
                            Text(
                              fileSizeLabel(analysis.document.sizeBytes),
                              style: CiclaText.secondary.copyWith(fontSize: 12),
                            ),
                          ],
                        ),
                      ),
                      Text(
                        'Ver PDF',
                        style: CiclaText.label.copyWith(
                          fontWeight: FontWeight.w700,
                          color: CiclaColors.primaryStrong,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        const StudySectionTitle('Resultados'),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: CiclaSpace.md),
          decoration: BoxDecoration(
            color: CiclaColors.surface,
            borderRadius: BorderRadius.circular(CiclaRadius.lg),
            boxShadow: CiclaShadows.card,
          ),
          child: analysis.results.isEmpty
              ? const Padding(
                  padding: EdgeInsets.symmetric(vertical: 18),
                  child: Text(
                    'Este estudio no tiene resultados registrados.',
                    style: CiclaText.secondary,
                  ),
                )
              : Column(
                  children: [
                    for (final (index, result) in analysis.results.indexed) ...[
                      if (index > 0)
                        const Divider(height: 1, color: CiclaColors.border),
                      _ResultRow(result: result),
                    ],
                  ],
                ),
        ),
      ],
    );
  }
}

class _ResultRow extends StatelessWidget {
  const _ResultRow({required this.result});

  final BloodAnalysisResult result;

  @override
  Widget build(BuildContext context) {
    final name = result.originalName?.trim();
    final value = [
      result.value?.trim(),
      result.unit?.trim(),
    ].whereType<String>().where((part) => part.isNotEmpty).join(' ');
    final range = _rangeLabel(result.referenceRange);
    return Padding(
      key: Key('analysis-result-${result.id}'),
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name == null || name.isEmpty ? 'Resultado sin nombre' : name,
                  style: CiclaText.body.copyWith(
                    fontWeight: FontWeight.w700,
                    height: 1.3,
                  ),
                ),
                if (range != null)
                  Text(
                    'Rango de referencia: $range',
                    style: CiclaText.secondary.copyWith(fontSize: 12),
                  ),
                ResultClassificationExplanation(
                  classification: result.classification,
                  reason: result.classificationReason,
                ),
              ],
            ),
          ),
          const SizedBox(width: CiclaSpace.sm),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                value.isEmpty ? 'No informado' : value,
                style: CiclaText.body.copyWith(
                  fontWeight: FontWeight.w700,
                  height: 1.3,
                ),
              ),
              const SizedBox(height: CiclaSpace.xxs),
              ResultClassificationBadge(classification: result.classification),
            ],
          ),
        ],
      ),
    );
  }
}

class _DetailError extends StatelessWidget {
  const _DetailError({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            'No pudimos cargar este estudio.',
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 14),
          OutlinedButton(onPressed: onRetry, child: const Text('Reintentar')),
        ],
      ),
    ),
  );
}

String? _rangeLabel(BloodAnalysisReferenceRange? range) {
  if (range == null) return null;
  final original = range.originalText?.trim();
  if (original != null && original.isNotEmpty) return original;
  final minimum = range.minimum?.trim();
  final maximum = range.maximum?.trim();
  if (minimum != null && minimum.isNotEmpty) {
    if (maximum != null && maximum.isNotEmpty) return '$minimum – $maximum';
    return 'Desde $minimum';
  }
  if (maximum != null && maximum.isNotEmpty) return 'Hasta $maximum';
  return null;
}
