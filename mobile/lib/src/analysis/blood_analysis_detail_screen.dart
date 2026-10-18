import 'package:flutter/material.dart';

import '../api/cicla_api_client.dart';
import '../calendar/calendar_dates.dart';
import '../theme/cicla_theme.dart';
import 'blood_analysis_document_screen.dart';
import 'blood_analysis_review_screen.dart';
import 'file_size_label.dart';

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
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Guardamos tus correcciones.')),
    );
  }

  Future<void> _requestDeletion(BloodAnalysis analysis) async {
    if (_deleting) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => _DeleteAnalysisDialog(
        onCancel: () => Navigator.of(dialogContext).pop(false),
        onConfirm: () => Navigator.of(dialogContext).pop(true),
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
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No pudimos eliminar el estudio. Intentá de nuevo.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(
        'Detalle del estudio',
        style: editorialStyle.copyWith(fontSize: 24),
      ),
      actions: [
        if (_analysis case final analysis?)
          IconButton(
            key: const Key('delete-analysis'),
            tooltip: 'Eliminar estudio',
            onPressed: _loading || _deleting
                ? null
                : () => _requestDeletion(analysis),
            icon: const Icon(Icons.delete_outline_rounded),
          ),
        if (_analysis case final analysis?)
          IconButton(
            key: const Key('edit-confirmed-analysis'),
            tooltip: 'Editar estudio',
            onPressed: _loading || _deleting ? null : () => _edit(analysis),
            icon: const Icon(Icons.edit_outlined),
          ),
      ],
    ),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: switch ((_loading, _failed, _analysis)) {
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

class _DeleteAnalysisDialog extends StatelessWidget {
  const _DeleteAnalysisDialog({
    required this.onCancel,
    required this.onConfirm,
  });

  final VoidCallback onCancel;
  final VoidCallback onConfirm;

  @override
  Widget build(BuildContext context) => Dialog(
    child: Stack(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.only(right: 32),
                child: Text(
                  '¿Eliminar estudio?',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
              ),
              const SizedBox(height: 18),
              const Text(
                'Se eliminarán el documento PDF y todos sus resultados. El estudio dejará de aparecer en tu historial y en las visualizaciones. Esta acción no se puede deshacer.',
                style: TextStyle(height: 1.45),
              ),
              const SizedBox(height: 24),
              FilledButton(
                key: const Key('confirm-delete-analysis'),
                onPressed: onConfirm,
                child: const Text('Eliminar estudio'),
              ),
            ],
          ),
        ),
        Positioned(
          top: 4,
          right: 4,
          child: IconButton(
            key: const Key('cancel-delete-analysis'),
            tooltip: 'Cerrar',
            onPressed: onCancel,
            icon: const Icon(Icons.close_rounded),
          ),
        ),
      ],
    ),
  );
}

class _DetailContent extends StatelessWidget {
  const _DetailContent({required this.analysis, required this.onOpenDocument});

  final BloodAnalysis analysis;
  final VoidCallback onOpenDocument;

  @override
  Widget build(BuildContext context) {
    final date = analysis.date;
    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 12, 24, 32),
      children: [
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: CiclaColors.softRose,
            borderRadius: BorderRadius.circular(24),
          ),
          child: Row(
            children: [
              const Icon(
                Icons.biotech_outlined,
                color: CiclaColors.primary,
                size: 30,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      date == null ? 'Fecha no informada' : dateLabel(date),
                      style: editorialStyle.copyWith(fontSize: 23),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Análisis de sangre confirmado',
                      style: TextStyle(fontSize: 12, color: CiclaColors.muted),
                    ),
                  ],
                ),
              ),
              const Icon(
                Icons.check_circle_rounded,
                color: CiclaColors.success,
                size: 20,
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        Text(
          'Documento original',
          style: editorialStyle.copyWith(fontSize: 22),
        ),
        const SizedBox(height: 10),
        Material(
          color: CiclaColors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: const BorderSide(color: CiclaColors.border),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            key: const Key('open-analysis-document'),
            onTap: onOpenDocument,
            child: Padding(
              padding: const EdgeInsets.all(17),
              child: Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: const BoxDecoration(
                      color: CiclaColors.softRose,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.picture_as_pdf_outlined,
                      color: CiclaColors.primary,
                      size: 21,
                    ),
                  ),
                  const SizedBox(width: 13),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          analysis.document.fileName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          fileSizeLabel(analysis.document.sizeBytes),
                          style: const TextStyle(
                            fontSize: 12,
                            color: CiclaColors.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  const Icon(Icons.chevron_right_rounded),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 28),
        Row(
          children: [
            Expanded(
              child: Text(
                'Resultados',
                style: editorialStyle.copyWith(fontSize: 25),
              ),
            ),
            Text(
              '${analysis.results.length}',
              style: const TextStyle(
                color: CiclaColors.muted,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (analysis.results.isEmpty)
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: CiclaColors.surface,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: CiclaColors.border),
            ),
            child: const Text('Este estudio no tiene resultados registrados.'),
          )
        else
          for (final result in analysis.results) ...[
            _ResultCard(result: result),
            const SizedBox(height: 12),
          ],
      ],
    );
  }
}

class _ResultCard extends StatelessWidget {
  const _ResultCard({required this.result});

  final BloodAnalysisResult result;

  @override
  Widget build(BuildContext context) {
    final name = result.originalName?.trim();
    final value = result.value?.trim();
    final unit = result.unit?.trim();
    final classification = _classification(result.classification);
    final range = _rangeLabel(result.referenceRange);
    return Container(
      key: Key('analysis-result-${result.id}'),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: CiclaColors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: CiclaColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            name == null || name.isEmpty ? 'Resultado sin nombre' : name,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                [
                      if (value != null && value.isNotEmpty) value,
                      if (unit != null && unit.isNotEmpty) unit,
                    ].join(' ').isEmpty
                    ? 'No informado'
                    : [
                        if (value != null && value.isNotEmpty) value,
                        if (unit != null && unit.isNotEmpty) unit,
                      ].join(' '),
                style: editorialStyle.copyWith(fontSize: 24),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                decoration: BoxDecoration(
                  color: classification.background,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  classification.label,
                  style: TextStyle(
                    color: classification.foreground,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          if (range != null) ...[
            const SizedBox(height: 10),
            Text(
              'Rango de referencia: $range',
              style: const TextStyle(fontSize: 12, color: CiclaColors.muted),
            ),
          ],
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

({String label, Color foreground, Color background}) _classification(
  String value,
) => switch (value) {
  'WITHIN_RANGE' => (
    label: 'Dentro del rango',
    foreground: CiclaColors.success,
    background: const Color(0xFFE4F1ED),
  ),
  'BELOW_RANGE' => (
    label: 'Bajo',
    foreground: CiclaColors.primary,
    background: CiclaColors.softRose,
  ),
  'ABOVE_RANGE' => (
    label: 'Alto',
    foreground: CiclaColors.error,
    background: CiclaColors.softRose,
  ),
  _ => (
    label: 'Sin clasificar',
    foreground: CiclaColors.muted,
    background: CiclaColors.background,
  ),
};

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
