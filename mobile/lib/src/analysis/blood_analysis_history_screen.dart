import 'package:flutter/material.dart';

import '../api/cicla_api_client.dart';
import '../calendar/calendar_dates.dart';
import '../theme/cicla_theme.dart';
import 'blood_analysis_detail_screen.dart';
import 'blood_analysis_review_screen.dart';
import 'blood_analysis_upload_screen.dart';
import 'file_size_label.dart';
import 'biomarker_evolution_screen.dart';

class BloodAnalysisHistoryScreen extends StatefulWidget {
  const BloodAnalysisHistoryScreen({super.key, required this.apiClient});

  final CiclaApiClient apiClient;

  @override
  State<BloodAnalysisHistoryScreen> createState() =>
      _BloodAnalysisHistoryScreenState();
}

class _BloodAnalysisHistoryScreenState
    extends State<BloodAnalysisHistoryScreen> {
  List<BloodAnalysis> _analyses = [];
  List<BloodAnalysis> _pending = [];
  bool _loading = true;
  bool _failed = false;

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
      final loaded = await Future.wait([
        widget.apiClient.getBloodAnalyses(),
        widget.apiClient.getPendingBloodAnalyses(),
      ]);
      final analyses = List<BloodAnalysis>.of(loaded[0])
        ..sort((a, b) {
          final aDate = a.date;
          final bDate = b.date;
          if (aDate == null && bDate == null) return b.id.compareTo(a.id);
          if (aDate == null) return 1;
          if (bDate == null) return -1;
          final byDate = bDate.compareTo(aDate);
          return byDate == 0 ? b.id.compareTo(a.id) : byDate;
        });
      if (mounted) {
        setState(() {
          _analyses = analyses;
          _pending = List<BloodAnalysis>.of(loaded[1]);
        });
      }
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openAnalysis(BloodAnalysis analysis) async {
    final deleted = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => BloodAnalysisDetailScreen(
          apiClient: widget.apiClient,
          analysisId: analysis.id,
        ),
      ),
    );
    if (!mounted || deleted != true) return;
    await _load();
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Eliminamos el estudio.')));
  }

  Future<void> _openPending(BloodAnalysis analysis) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => BloodAnalysisReviewScreen(
          apiClient: widget.apiClient,
          analysis: analysis,
        ),
      ),
    );
    if (mounted) await _load();
  }

  Future<void> _openUpload() async {
    await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => BloodAnalysisUploadScreen(apiClient: widget.apiClient),
      ),
    );
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(
        'Estudios médicos',
        style: editorialStyle.copyWith(fontSize: 24),
      ),
      actions: [
        IconButton(
          key: const Key('open-biomarker-evolution'),
          tooltip: 'Evolución de biomarcadores',
          onPressed: () => Navigator.of(context).push<void>(
            MaterialPageRoute(
              builder: (_) =>
                  BiomarkerEvolutionScreen(apiClient: widget.apiClient),
            ),
          ),
          icon: const Icon(Icons.show_chart_rounded),
        ),
        IconButton(
          key: const Key('open-analysis-upload'),
          tooltip: 'Cargar estudio',
          onPressed: _openUpload,
          icon: const Icon(Icons.add_rounded),
        ),
      ],
    ),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: RefreshIndicator(
            onRefresh: _load,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(24, 12, 24, 32),
              children: [
                if (_loading)
                  const Padding(
                    padding: EdgeInsets.all(32),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (_failed) ...[
                  const Text('No pudimos cargar tus análisis.'),
                  const SizedBox(height: 12),
                  OutlinedButton(
                    onPressed: _load,
                    child: const Text('Reintentar'),
                  ),
                ] else ...[
                  if (_pending.isNotEmpty) ...[
                    Text(
                      'Pendientes de revisión',
                      style: editorialStyle.copyWith(fontSize: 23),
                    ),
                    const SizedBox(height: 12),
                    for (final analysis in _pending) ...[
                      _PendingAnalysisCard(
                        analysis: analysis,
                        onTap: () => _openPending(analysis),
                      ),
                      const SizedBox(height: 14),
                    ],
                    const SizedBox(height: 10),
                  ],
                  if (_analyses.isNotEmpty && _pending.isNotEmpty) ...[
                    Text(
                      'Confirmados',
                      style: editorialStyle.copyWith(fontSize: 23),
                    ),
                    const SizedBox(height: 12),
                  ],
                  if (_analyses.isEmpty)
                    Container(
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(
                        color: CiclaColors.softRose,
                        borderRadius: BorderRadius.circular(24),
                      ),
                      child: const Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(Icons.biotech_outlined),
                          SizedBox(height: 16),
                          Text('Todavía no tenés estudios confirmados.'),
                          SizedBox(height: 8),
                          Text(
                            'Cuando revises y confirmes un análisis, lo vas a encontrar acá.',
                            style: TextStyle(
                              height: 1.6,
                              color: CiclaColors.muted,
                            ),
                          ),
                        ],
                      ),
                    )
                  else
                    for (final analysis in _analyses) ...[
                      _AnalysisCard(
                        analysis: analysis,
                        onTap: () => _openAnalysis(analysis),
                      ),
                      const SizedBox(height: 14),
                    ],
                ],
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class _PendingAnalysisCard extends StatelessWidget {
  const _PendingAnalysisCard({required this.analysis, required this.onTap});

  final BloodAnalysis analysis;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final count = analysis.results.length;
    return Material(
      key: Key('pending-analysis-${analysis.id}'),
      color: CiclaColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: const BorderSide(color: CiclaColors.rose),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Row(
            children: [
              const Icon(Icons.fact_check_outlined, color: CiclaColors.primary),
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
                    const SizedBox(height: 4),
                    Text(
                      '$count ${count == 1 ? 'resultado extraído' : 'resultados extraídos'}',
                      style: const TextStyle(
                        fontSize: 12,
                        color: CiclaColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              const Text(
                'Revisar',
                style: TextStyle(
                  color: CiclaColors.primary,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const Icon(Icons.chevron_right_rounded, size: 19),
            ],
          ),
        ),
      ),
    );
  }
}

class _AnalysisCard extends StatelessWidget {
  const _AnalysisCard({required this.analysis, required this.onTap});

  final BloodAnalysis analysis;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final date = analysis.date;
    final resultCount = analysis.results.length;
    return Container(
      key: Key('blood-analysis-${analysis.id}'),
      decoration: BoxDecoration(
        color: CiclaColors.surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: CiclaColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: const BoxDecoration(
                      color: CiclaColors.softRose,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.biotech_outlined,
                      color: CiclaColors.primary,
                      size: 21,
                    ),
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
                        const SizedBox(height: 5),
                        Text(
                          '$resultCount ${resultCount == 1 ? 'resultado' : 'resultados'}',
                          style: const TextStyle(
                            fontSize: 12,
                            color: CiclaColors.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: CiclaColors.softRose,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.check_circle_outline_rounded,
                          size: 14,
                          color: CiclaColors.success,
                        ),
                        SizedBox(width: 5),
                        Text(
                          'Confirmado',
                          style: TextStyle(
                            color: CiclaColors.success,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              const Divider(height: 1, color: CiclaColors.border),
              const SizedBox(height: 15),
              Row(
                children: [
                  const Icon(
                    Icons.picture_as_pdf_outlined,
                    size: 18,
                    color: CiclaColors.muted,
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Text(
                      analysis.document.fileName,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 13),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    fileSizeLabel(analysis.document.sizeBytes),
                    style: const TextStyle(
                      fontSize: 11,
                      color: CiclaColors.muted,
                    ),
                  ),
                  const SizedBox(width: 5),
                  const Icon(Icons.chevron_right_rounded, size: 19),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
