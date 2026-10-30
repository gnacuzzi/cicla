import 'package:flutter/material.dart';

import '../api/cicla_api_client.dart';
import '../history/medical_history_filters.dart';
import '../history/medical_history_state.dart';
import '../history/study_page_controller.dart';
import '../history/paged_studies_view.dart';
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
  late StudyPageController _pages;
  MedicalHistoryFilters _filters = const MedicalHistoryFilters.none();

  @override
  void initState() {
    super.initState();
    _pages = StudyPageController(apiClient: widget.apiClient);
    widget.refresh?.addListener(_load);
    _load();
  }

  @override
  void didUpdateWidget(covariant BloodAnalysisHistoryScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refresh != widget.refresh) {
      oldWidget.refresh?.removeListener(_load);
      widget.refresh?.addListener(_load);
    }
    if (oldWidget.apiClient != widget.apiClient) {
      _pages.dispose();
      _pages = StudyPageController(apiClient: widget.apiClient);
      _filters = const MedicalHistoryFilters.none();
      _load();
    }
  }

  @override
  void dispose() {
    _pages.dispose();
    widget.refresh?.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() => _pages.load(_filters);

  void _filter(MedicalHistoryFilters filters) {
    setState(() => _filters = filters);
    _load();
  }

  void _showDeleted() => ScaffoldMessenger.of(context)
      .showSnackBar(const SnackBar(content: Text('Eliminamos el estudio.')));

  Future<void> _open(StudyListEntry entry) async {
    final deleted = await openStudyDetail(context, widget.apiClient, entry);
    if (!mounted) return;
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
      if (mounted) await _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: PagedStudiesView(
              controller: _pages,
              onOpen: _open,
              header: () => [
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
                            color: CiclaColors.primary.withValues(alpha: 0.28),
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
                if (_pages.pendingCount > 0) ...[
                  _PendingBanner(
                    count: _pages.pendingCount,
                    onTap: _openPending,
                  ),
                  const SizedBox(height: CiclaSpace.md),
                ],
              ],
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
