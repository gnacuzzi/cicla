import 'package:flutter/material.dart';

import '../api/cicla_api_client.dart';
import '../calendar/calendar_dates.dart';
import '../theme/cicla_theme.dart';
import 'blood_analysis_document_screen.dart';
import 'file_size_label.dart';

/// Vista de solo lectura del borrador extraído. La edición corresponde a SCRUM-43.
class BloodAnalysisReviewScreen extends StatelessWidget {
  const BloodAnalysisReviewScreen({
    super.key,
    required this.apiClient,
    required this.analysis,
  });

  final CiclaApiClient apiClient;
  final BloodAnalysis analysis;

  void _openDocument(BuildContext context) {
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => BloodAnalysisDocumentScreen(
          apiClient: apiClient,
          analysisId: analysis.id,
          fileName: analysis.document.fileName,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(
        'Revisar estudio',
        style: editorialStyle.copyWith(fontSize: 24),
      ),
    ),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(24, 12, 24, 32),
            children: [
              _ReviewSummary(analysis: analysis),
              const SizedBox(height: 24),
              Text(
                'Documento original',
                style: editorialStyle.copyWith(fontSize: 22),
              ),
              const SizedBox(height: 10),
              _DocumentCard(
                analysis: analysis,
                onTap: () => _openDocument(context),
              ),
              const SizedBox(height: 28),
              _AnalysisDate(analysis: analysis),
              const SizedBox(height: 28),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Resultados extraídos',
                      style: editorialStyle.copyWith(fontSize: 24),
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
                const _NoResults()
              else
                for (final result in analysis.results) ...[
                  _ReviewResultCard(
                    result: result,
                    issues: analysis.extractionIssues
                        .where((issue) => issue.resultId == result.id)
                        .toList(),
                  ),
                  const SizedBox(height: 12),
                ],
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: CiclaColors.softRose,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: const Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.info_outline_rounded,
                      size: 20,
                      color: CiclaColors.primary,
                    ),
                    SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Estos datos todavía no están confirmados. Comparalos con el PDF antes de guardarlos.',
                        style: TextStyle(height: 1.5, color: CiclaColors.muted),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _ReviewSummary extends StatelessWidget {
  const _ReviewSummary({required this.analysis});

  final BloodAnalysis analysis;

  @override
  Widget build(BuildContext context) {
    final failed = analysis.extractionStatus == 'FAILED';
    final hasIssues = analysis.extractionIssues.isNotEmpty;
    return Container(
      key: const Key('analysis-review-summary'),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: CiclaColors.softRose,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            failed
                ? Icons.document_scanner_outlined
                : Icons.fact_check_outlined,
            color: CiclaColors.primary,
            size: 30,
          ),
          const SizedBox(height: 14),
          Text(
            'Revisá la extracción',
            style: editorialStyle.copyWith(fontSize: 24),
          ),
          const SizedBox(height: 8),
          Text(
            failed
                ? 'No pudimos extraer resultados automáticamente. El documento original quedó guardado.'
                : hasIssues
                ? 'Encontramos datos, pero algunos necesitan que los revises en el documento.'
                : 'Encontramos estos datos en el documento. Revisalos antes de confirmarlos.',
            style: const TextStyle(height: 1.55, color: CiclaColors.muted),
          ),
        ],
      ),
    );
  }
}

class _DocumentCard extends StatelessWidget {
  const _DocumentCard({required this.analysis, required this.onTap});

  final BloodAnalysis analysis;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: CiclaColors.surface,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(20),
      side: const BorderSide(color: CiclaColors.border),
    ),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      key: const Key('open-review-document'),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(17),
        child: Row(
          children: [
            const Icon(
              Icons.picture_as_pdf_outlined,
              color: CiclaColors.primary,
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
            const Icon(Icons.chevron_right_rounded),
          ],
        ),
      ),
    ),
  );
}

class _AnalysisDate extends StatelessWidget {
  const _AnalysisDate({required this.analysis});

  final BloodAnalysis analysis;

  @override
  Widget build(BuildContext context) {
    final issues = analysis.extractionIssues
        .where((issue) => issue.field == 'analysisDate')
        .toList();
    return Column(
      key: const Key('review-analysis-date'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Fecha del análisis',
          style: editorialStyle.copyWith(fontSize: 22),
        ),
        const SizedBox(height: 8),
        Text(
          analysis.date == null
              ? 'No se pudo identificar'
              : dateLabel(analysis.date!),
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
        for (final issue in issues) ...[
          const SizedBox(height: 7),
          _IssueMessage(issue.message),
        ],
      ],
    );
  }
}

class _ReviewResultCard extends StatelessWidget {
  const _ReviewResultCard({required this.result, required this.issues});

  final BloodAnalysisResult result;
  final List<BloodAnalysisExtractionIssue> issues;

  @override
  Widget build(BuildContext context) {
    final name = result.originalName?.trim();
    final value = result.value?.trim();
    final unit = result.unit?.trim();
    final range = _rangeLabel(result.referenceRange);
    return Container(
      key: Key('review-result-${result.id}'),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: CiclaColors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: issues.isEmpty ? CiclaColors.border : CiclaColors.rose,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            name == null || name.isEmpty ? 'Resultado sin nombre' : name,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 10),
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
          const SizedBox(height: 8),
          Text(
            range == null
                ? 'Rango de referencia no informado'
                : 'Rango de referencia: $range',
            style: const TextStyle(
              fontSize: 12,
              color: CiclaColors.muted,
              height: 1.4,
            ),
          ),
          for (final issue in issues) ...[
            const SizedBox(height: 9),
            _IssueMessage(issue.message),
          ],
        ],
      ),
    );
  }
}

class _IssueMessage extends StatelessWidget {
  const _IssueMessage(this.message);

  final String message;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Icon(
        Icons.warning_amber_rounded,
        size: 17,
        color: CiclaColors.error,
      ),
      const SizedBox(width: 7),
      Expanded(
        child: Text(
          message,
          style: const TextStyle(
            fontSize: 12,
            height: 1.4,
            color: CiclaColors.error,
          ),
        ),
      ),
    ],
  );
}

class _NoResults extends StatelessWidget {
  const _NoResults();

  @override
  Widget build(BuildContext context) => Container(
    key: const Key('review-no-results'),
    padding: const EdgeInsets.all(20),
    decoration: BoxDecoration(
      color: CiclaColors.surface,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: CiclaColors.border),
    ),
    child: const Text(
      'No se detectaron resultados. En el próximo paso vas a poder registrarlos manualmente.',
      style: TextStyle(height: 1.5, color: CiclaColors.muted),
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
