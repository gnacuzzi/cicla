import 'package:flutter/material.dart';

import '../api/cicla_api_client.dart';
import '../history/medical_history_filters.dart';
import '../history/medical_history_state.dart';
import '../theme/cicla_feedback_panel.dart';
import '../theme/cicla_theme.dart';
import 'blood_analysis_upload_screen.dart';
import 'pending_analyses_screen.dart';
import 'study_list.dart';

/// Estudios tab: confirmed analyses and other studies in one list, newest
/// first, with pending reviews behind a banner.
class BloodAnalysisHistoryScreen extends StatefulWidget {
  const BloodAnalysisHistoryScreen({
    super.key,
    required this.apiClient,
    this.refresh,
  });

  final CiclaApiClient apiClient;

  /// Reloads the list each time it notifies.
  final Listenable? refresh;

  @override
  State<BloodAnalysisHistoryScreen> createState() =>
      _BloodAnalysisHistoryScreenState();
}

class _BloodAnalysisHistoryScreenState
    extends State<BloodAnalysisHistoryScreen> {
  List<StudyListEntry> _studies = [];
  int _pendingCount = 0;
  MedicalHistoryFilters _filters = const MedicalHistoryFilters.none();
  bool _loading = true;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    widget.refresh?.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    widget.refresh?.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final loaded = await Future.wait<Object>([
        _loadStudies(_filters),
        widget.apiClient.getPendingBloodAnalyses(),
      ]);
      final studies = loaded[0] as List<StudyListEntry>;
      final pendingCount = (loaded[1] as List<BloodAnalysis>).length;
      if (mounted) {
        setState(() {
          _studies = studies;
          _pendingCount = pendingCount;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// With filters, the backend filters by date and type, as in Historia.
  Future<List<StudyListEntry>> _loadStudies(
    MedicalHistoryFilters filters,
  ) async {
    final List<StudyListEntry> studies;
    if (filters.isActive) {
      final history = await widget.apiClient.getMedicalHistory(
        from: filters.dateRange?.from,
        to: filters.dateRange?.to,
        categories: filters.studyCategories.map((type) => type.code),
      );
      studies = [
        for (final study in history.studies)
          if (study.analysis case final analysis?)
            StudyListEntry.analysis(analysis)
          else if (study.otherStudy case final other?)
            StudyListEntry.other(other),
      ];
    } else {
      final loaded = await Future.wait<Object>([
        widget.apiClient.getBloodAnalyses(),
        widget.apiClient.getOtherStudies(),
      ]);
      studies = [
        for (final analysis in loaded[0] as List<BloodAnalysis>)
          StudyListEntry.analysis(analysis),
        for (final study in loaded[1] as List<OtherStudy>)
          StudyListEntry.other(study),
      ];
    }
    return studies..sort(StudyListEntry.newestFirst);
  }

  void _filter(MedicalHistoryFilters filters) {
    setState(() => _filters = filters);
    _load();
  }

  void _showDeleted() => ScaffoldMessenger.of(context)
      .showSnackBar(const SnackBar(content: Text('Eliminamos el estudio.')));

  Future<void> _open(StudyListEntry entry) async {
    final deleted = await openStudyDetail(context, widget.apiClient, entry);
    if (!mounted) return;
    await _load();
    if (mounted && deleted == true) _showDeleted();
  }

  Future<void> _openPending() async {
    final result = await Navigator.of(context).push<BloodAnalysis>(
      MaterialPageRoute(
        builder: (_) => PendingAnalysesScreen(apiClient: widget.apiClient),
      ),
    );
    await _afterReview(result);
  }

  Future<void> _openUpload() async {
    final result = await Navigator.of(context).push<Object>(
      MaterialPageRoute(
        builder: (_) => BloodAnalysisUploadScreen(apiClient: widget.apiClient),
      ),
    );
    await _afterReview(result);
  }

  /// Reloads the list and, when an analysis was just confirmed, opens its
  /// detail over it, so leaving the detail returns here.
  Future<void> _afterReview(Object? result) async {
    if (!mounted) return;
    await _load();
    if (mounted && result is BloodAnalysis) {
      await _open(StudyListEntry.analysis(result));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Semantics(
                          header: true,
                          child: Text(
                            'Estudios',
                            style: Theme.of(context).textTheme.headlineMedium,
                          ),
                        ),
                      ),
                      MedicalHistoryFilterButton(
                        filters: _filters,
                        onApply: _filter,
                        title: 'Filtrar estudios',
                        withStudyTypes: true,
                      ),
                      const SizedBox(width: CiclaSpace.xs),
                      DecoratedBox(
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: CiclaColors.primary.withValues(
                                alpha: 0.28,
                              ),
                              blurRadius: 20,
                              offset: const Offset(0, 8),
                            ),
                          ],
                        ),
                        child: IconButton.filled(
                          key: const Key('open-analysis-upload'),
                          tooltip: 'Cargar estudio',
                          onPressed: _openUpload,
                          style: IconButton.styleFrom(
                            minimumSize: const Size(48, 48),
                          ),
                          icon: const Icon(Icons.add_rounded),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: CiclaSpace.md),
                  if (_filters.isActive) ...[
                    MedicalHistoryActiveFilters(
                      filters: _filters,
                      onApply: _filter,
                    ),
                    const SizedBox(height: CiclaSpace.md),
                  ],
                  if (_loading)
                    const Padding(
                      padding: EdgeInsets.all(32),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else if (_failed)
                    CiclaFeedbackPanel(
                      icon: Icons.cloud_off_outlined,
                      title: 'No pudimos cargar tus estudios.',
                      description: 'Revisá tu conexión e intentá de nuevo.',
                      actionLabel: 'Reintentar',
                      onAction: _load,
                    )
                  else ...[
                    if (_pendingCount > 0) ...[
                      _PendingBanner(count: _pendingCount, onTap: _openPending),
                      const SizedBox(height: CiclaSpace.md),
                    ],
                    if (_studies.isEmpty && _filters.isActive)
                      const CiclaFeedbackPanel(
                        icon: Icons.filter_alt_off_outlined,
                        title: 'No hay estudios para los filtros elegidos.',
                        description: 'Probá con otras fechas o tipos, o quitá los filtros.',
                      )
                    else if (_studies.isEmpty)
                      const CiclaFeedbackPanel(
                        icon: Icons.biotech_outlined,
                        title: 'Todavía no tenés estudios guardados.',
                        description: 'Cargá un estudio con el botón +. Tus análisis confirmados y otros PDFs van a aparecer acá.',
                      )
                    else
                      StudyYearSections(entries: _studies, onOpen: _open),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PendingBanner extends StatelessWidget {
  const _PendingBanner({required this.count, required this.onTap});

  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    key: const Key('open-pending-analyses'),
    color: CiclaColors.surfaceSoft,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(CiclaRadius.md),
      side: const BorderSide(color: CiclaColors.borderStrong),
    ),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: CiclaColors.surface,
                borderRadius: BorderRadius.circular(CiclaRadius.sm),
              ),
              child: const Icon(
                Icons.schedule_rounded,
                size: 20,
                color: CiclaColors.primaryStrong,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                'Pendientes de revisión',
                style: CiclaText.body.copyWith(fontWeight: FontWeight.w700),
              ),
            ),
            Container(
              constraints: const BoxConstraints(minWidth: 26),
              height: 26,
              padding: const EdgeInsets.symmetric(horizontal: 6),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: CiclaColors.primary,
                borderRadius: BorderRadius.circular(CiclaRadius.pill),
              ),
              child: Text(
                '$count',
                semanticsLabel: '$count pendientes',
                style: const TextStyle(
                  color: CiclaColors.surface,
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            const SizedBox(width: CiclaSpace.xs),
            const Icon(
              Icons.chevron_right_rounded,
              color: CiclaColors.muted,
              size: 20,
            ),
          ],
        ),
      ),
    ),
  );
}
