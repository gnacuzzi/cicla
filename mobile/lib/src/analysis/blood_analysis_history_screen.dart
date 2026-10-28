import 'package:flutter/material.dart';

import '../api/cicla_api_client.dart';
import '../calendar/calendar_dates.dart';
import '../theme/cicla_feedback_panel.dart';
import '../theme/cicla_theme.dart';
import 'blood_analysis_detail_screen.dart';
import 'blood_analysis_upload_screen.dart';
import 'other_study_detail_screen.dart';
import 'pending_analyses_screen.dart';
import 'study_style.dart';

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
  List<_StudyEntry> _studies = [];
  int _pendingCount = 0;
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
        widget.apiClient.getBloodAnalyses(),
        widget.apiClient.getPendingBloodAnalyses(),
        widget.apiClient.getOtherStudies(),
      ]);
      final studies = [
        for (final analysis in loaded[0] as List<BloodAnalysis>)
          _StudyEntry.analysis(analysis),
        for (final study in loaded[2] as List<OtherStudy>)
          _StudyEntry.other(study),
      ]..sort(_StudyEntry.newestFirst);
      if (mounted) {
        setState(() {
          _studies = studies;
          _pendingCount = (loaded[1] as List<BloodAnalysis>).length;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _showDeleted() => ScaffoldMessenger.of(context)
      .showSnackBar(const SnackBar(content: Text('Eliminamos el estudio.')));

  Future<void> _open(_StudyEntry entry) async {
    final deleted = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => switch (entry) {
          _StudyEntry(analysis: final analysis?) => BloodAnalysisDetailScreen(
            apiClient: widget.apiClient,
            analysisId: analysis.id,
          ),
          _StudyEntry(other: final study?) => OtherStudyDetailScreen(
            apiClient: widget.apiClient,
            study: study,
          ),
          _ => throw StateError('Empty study entry'),
        },
      ),
    );
    if (!mounted) return;
    await _load();
    if (mounted && deleted == true) _showDeleted();
  }

  Future<void> _openPending() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => PendingAnalysesScreen(apiClient: widget.apiClient),
      ),
    );
    if (mounted) await _load();
  }

  Future<void> _openUpload() async {
    final isOtherStudy = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: false,
      builder: (sheetContext) => SafeArea(
        top: false,
        minimum: const EdgeInsets.only(top: 12, bottom: 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.science_outlined),
              title: const Text('Análisis de sangre'),
              subtitle: const Text('Cargar el PDF y revisar los resultados'),
              onTap: () => Navigator.of(sheetContext).pop(false),
            ),
            ListTile(
              leading: const Icon(Icons.note_add_outlined),
              title: const Text('Otro estudio'),
              subtitle: const Text('Guardar el PDF original'),
              onTap: () => Navigator.of(sheetContext).pop(true),
            ),
          ],
        ),
      ),
    );
    if (!mounted || isOtherStudy == null) return;
    await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => BloodAnalysisUploadScreen(
          apiClient: widget.apiClient,
          isOtherStudy: isOtherStudy,
        ),
      ),
    );
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final years = <String, List<_StudyEntry>>{};
    for (final entry in _studies) {
      final year = entry.date?.year.toString() ?? 'Sin fecha';
      years.putIfAbsent(year, () => []).add(entry);
    }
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
                    if (_studies.isEmpty)
                      const CiclaFeedbackPanel(
                        icon: Icons.biotech_outlined,
                        title: 'Todavía no tenés estudios guardados.',
                        description: 'Cargá un estudio con el botón +. Tus análisis confirmados y otros PDFs van a aparecer acá.',
                      )
                    else
                      for (final MapEntry(key: year, value: entries)
                          in years.entries) ...[
                        Padding(
                          padding: const EdgeInsets.fromLTRB(4, 4, 4, 10),
                          child: Semantics(
                            header: true,
                            child: Text(
                              year.toUpperCase(),
                              style: CiclaText.secondary.copyWith(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 1,
                              ),
                            ),
                          ),
                        ),
                        _StudyGroup(entries: entries, onOpen: _open),
                        const SizedBox(height: CiclaSpace.md),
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
}

/// One row of the unified list: a confirmed analysis or another study.
class _StudyEntry {
  const _StudyEntry._({this.analysis, this.other, required this.date});

  _StudyEntry.analysis(BloodAnalysis analysis)
    : this._(analysis: analysis, date: analysis.date);

  _StudyEntry.other(OtherStudy study)
    : this._(other: study, date: study.studyDate);

  final BloodAnalysis? analysis;
  final OtherStudy? other;
  final DateTime? date;

  int get _id => analysis?.id ?? other!.id;

  StudyStyle get style => other?.style ?? StudyStyle.bloodAnalysis;

  String get title => other?.name ?? StudyStyle.bloodAnalysis.label;

  String get meta {
    final date = this.date;
    final when = date == null
        ? 'Fecha sin informar'
        : '${date.day} de ${monthNames[date.month - 1]}';
    final analysis = this.analysis;
    if (analysis != null) {
      final count = analysis.results.length;
      return 'Análisis · $when · $count ${count == 1 ? 'resultado' : 'resultados'}';
    }
    return '${other!.category?.style.label ?? 'Sin tipo'} · $when';
  }

  Key get key => analysis != null
      ? Key('blood-analysis-${analysis!.id}')
      : Key('other-study-${other!.id}');

  /// Undated studies go last; ties keep the most recently created first.
  static int newestFirst(_StudyEntry a, _StudyEntry b) {
    final aDate = a.date;
    final bDate = b.date;
    if (aDate == null && bDate == null) return b._id.compareTo(a._id);
    if (aDate == null) return 1;
    if (bDate == null) return -1;
    final byDate = bDate.compareTo(aDate);
    return byDate == 0 ? b._id.compareTo(a._id) : byDate;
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

class _StudyGroup extends StatelessWidget {
  const _StudyGroup({required this.entries, required this.onOpen});

  final List<_StudyEntry> entries;
  final ValueChanged<_StudyEntry> onOpen;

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
      child: Column(
        children: [
          for (final (index, entry) in entries.indexed) ...[
            if (index > 0)
              const Divider(
                height: 1,
                indent: 16,
                endIndent: 16,
                color: CiclaColors.border,
              ),
            InkWell(
              key: entry.key,
              onTap: () => onOpen(entry),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
                child: Row(
                  children: [
                    StudyIcon(entry.style),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            entry.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: CiclaText.body.copyWith(
                              fontWeight: FontWeight.w700,
                              height: 1.3,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(entry.meta, style: CiclaText.secondary),
                        ],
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
          ],
        ],
      ),
    ),
  );
}
