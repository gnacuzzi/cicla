import 'package:flutter/foundation.dart';

import '../api/cicla_api_client.dart';
import '../analysis/study_list.dart';
import 'medical_history_state.dart';

/// Owns one filtered keyset traversal. Clinical summaries never read this page state.
class StudyPageController extends ChangeNotifier {
  StudyPageController({required this.apiClient}) {
    apiClient.sessionRevision.addListener(_sessionChanged);
  }

  final CiclaApiClient apiClient;
  MedicalHistoryFilters filters = const MedicalHistoryFilters.none();
  List<StudyListEntry> items = const [];
  int total = 0, pendingCount = 0;
  String? nextCursor;
  bool loading = false, loadingMore = false, failed = false, moreFailed = false;
  int _version = 0;
  bool _disposed = false;
  Future<void>? _firstFlight;

  static String filterKey(MedicalHistoryFilters filters) {
    final categories = filters.studyCategories.map((c) => c.code).toList()
      ..sort();
    return '${filters.dateRange?.from}|${filters.dateRange?.to}|$categories';
  }

  void _sessionChanged() {
    if (_disposed) return;
    _version++;
    items = const [];
    total = pendingCount = 0;
    nextCursor = null;
    loading = loadingMore = failed = moreFailed = false;
    _firstFlight = null;
    notifyListeners();
  }

  Future<void> load([MedicalHistoryFilters? selected]) {
    if (_disposed) return Future.value();
    final target = selected ?? filters;
    final same = filterKey(target) == filterKey(filters);
    if (loading && same) return _firstFlight ?? Future.value();
    filters = target;
    final version = ++_version;
    if (!same) {
      items = const [];
      total = pendingCount = 0;
    }
    nextCursor = null;
    loading = true;
    loadingMore = failed = moreFailed = false;
    _firstFlight = _fetch(version, first: true);
    return _firstFlight!;
  }

  Future<void> loadMore() {
    if (_disposed || loading || loadingMore || nextCursor == null) {
      return Future.value();
    }
    loadingMore = true;
    moreFailed = false;
    return _fetch(_version, first: false);
  }

  Future<void> _fetch(int version, {required bool first}) async {
    final session = apiClient.sessionRevision.value;
    final cursor = first ? null : nextCursor;
    final selected = filters;
    bool current() =>
        !_disposed &&
        version == _version &&
        session == apiClient.sessionRevision.value;
    notifyListeners();
    try {
      final page = await apiClient.getStudyPage(
        from: selected.dateRange?.from,
        to: selected.dateRange?.to,
        categories: selected.studyCategories.map((c) => c.code),
        cursor: cursor,
      );
      if (!current()) return;
      final loaded = page.items.map(StudyListEntry.summary).toList();
      final seen = <(bool, int)>{};
      items = List.unmodifiable([
        for (final row in [if (!first) ...items, ...loaded])
          if (seen.add((row.isAnalysis, row.id))) row,
      ]);
      total = page.total;
      pendingCount = page.pendingCount;
      nextCursor = page.nextCursor;
      if (nextCursor != null && nextCursor == cursor) {
        // A broken continuation must not cause an automatic request loop.
        moreFailed = true;
      }
    } catch (_) {
      if (!current()) return;
      if (first) {
        failed = true;
      } else {
        moreFailed = true;
      }
    } finally {
      if (current()) {
        loading = loadingMore = false;
        _firstFlight = null;
        notifyListeners();
      }
    }
  }

  @override
  void dispose() {
    apiClient.sessionRevision.removeListener(_sessionChanged);
    _disposed = true;
    _version++;
    super.dispose();
  }
}
