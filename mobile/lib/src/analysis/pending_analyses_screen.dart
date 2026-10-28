import 'package:flutter/material.dart';

import '../api/cicla_api_client.dart';
import '../calendar/calendar_dates.dart';
import '../theme/cicla_app_bar.dart';
import '../theme/cicla_feedback_panel.dart';
import '../theme/cicla_theme.dart';
import 'blood_analysis_review_screen.dart';
import 'study_style.dart';

/// Uploaded analyses whose extracted results still need a review.
class PendingAnalysesScreen extends StatefulWidget {
  const PendingAnalysesScreen({super.key, required this.apiClient});

  final CiclaApiClient apiClient;

  @override
  State<PendingAnalysesScreen> createState() => _PendingAnalysesScreenState();
}

class _PendingAnalysesScreenState extends State<PendingAnalysesScreen> {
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
      final pending = await widget.apiClient.getPendingBloodAnalyses();
      if (mounted) setState(() => _pending = pending);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _review(BloodAnalysis analysis) async {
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

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: ciclaAppBar(context, 'Pendientes de revisión'),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: RefreshIndicator(
            onRefresh: _load,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
              children: [
                if (_loading)
                  const Padding(
                    padding: EdgeInsets.all(32),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (_failed)
                  CiclaFeedbackPanel(
                    icon: Icons.cloud_off_outlined,
                    title: 'No pudimos cargar los pendientes.',
                    description: 'Revisá tu conexión e intentá de nuevo.',
                    actionLabel: 'Reintentar',
                    onAction: _load,
                  )
                else if (_pending.isEmpty)
                  const CiclaFeedbackPanel(
                    icon: Icons.task_alt_rounded,
                    title: 'No tenés análisis pendientes.',
                    description: 'Cuando cargues un análisis, lo vas a revisar acá antes de guardarlo.',
                  )
                else ...[
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Text(
                      'Revisá lo que leímos de cada PDF. Cuando lo confirmes, el análisis pasa a tus estudios.',
                      style: CiclaText.secondary.copyWith(fontSize: 14),
                    ),
                  ),
                  const SizedBox(height: CiclaSpace.md),
                  for (final analysis in _pending) ...[
                    _PendingCard(
                      analysis: analysis,
                      onReview: () => _review(analysis),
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

class _PendingCard extends StatelessWidget {
  const _PendingCard({required this.analysis, required this.onReview});

  final BloodAnalysis analysis;
  final VoidCallback onReview;

  @override
  Widget build(BuildContext context) {
    final count = analysis.results.length;
    final read = count > 0;
    final date = analysis.date;
    final ink = read ? CiclaColors.success : CiclaColors.primaryStrong;
    return Container(
      key: Key('pending-analysis-${analysis.id}'),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: CiclaColors.surface,
        borderRadius: BorderRadius.circular(CiclaRadius.lg),
        boxShadow: CiclaShadows.card,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const StudyIcon(StudyStyle.bloodAnalysis),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      StudyStyle.bloodAnalysis.label,
                      style: CiclaText.body.copyWith(
                        fontWeight: FontWeight.w700,
                        height: 1.3,
                      ),
                    ),
                    Text(
                      date == null
                          ? analysis.document.fileName
                          : '${analysis.document.fileName} · ${date.day} de ${monthNames[date.month - 1]}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: CiclaText.secondary,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: read ? const Color(0xFFE4F1ED) : CiclaColors.surfaceSoft,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                Icon(
                  read ? Icons.check_rounded : Icons.error_outline_rounded,
                  size: 16,
                  color: ink,
                ),
                const SizedBox(width: CiclaSpace.xs),
                Expanded(
                  child: Text(
                    read
                        ? 'Leímos $count ${count == 1 ? 'resultado' : 'resultados'}'
                        : 'No pudimos leerlo: cargá los datos a mano',
                    style: CiclaText.label.copyWith(color: ink),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          FilledButton(
            key: Key('review-pending-analysis-${analysis.id}'),
            onPressed: onReview,
            child: const Text('Revisar'),
          ),
        ],
      ),
    );
  }
}
