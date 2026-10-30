import 'dart:async';

import 'package:flutter/foundation.dart';

import '../api/cicla_api_client.dart';
import 'medical_history_state.dart';

class MedicalHistoryController extends ChangeNotifier {
  MedicalHistoryController({required this.apiClient}) {
    apiClient.sessionRevision.addListener(_sessionChanged);
  }

  void _sessionChanged() {
    if (_disposed) return;
    _loadVersion++;
    _state = const MedicalHistoryState.initial();
    notifyListeners();
  }

  final CiclaApiClient apiClient;
  MedicalHistoryState _state = const MedicalHistoryState.initial();
  int _loadVersion = 0;
  bool _disposed = false;

  MedicalHistoryState get state => _state;

  void setFilters(MedicalHistoryFilters filters) {
    if (_disposed) return;
    unawaited(_load(filters));
  }

  Future<void> load() => _load(_state.filters);

  Future<void> _load(MedicalHistoryFilters filters) async {
    if (_disposed) return;
    final version = ++_loadVersion;
    _state = MedicalHistoryState.loading(filters: filters);
    notifyListeners();

    try {
      final data = await apiClient.getMedicalHistorySummary(
        from: filters.dateRange?.from,
        to: filters.dateRange?.to,
        categories: filters.studyCategories.map((category) => category.code),
      );
      if (_disposed || version != _loadVersion) return;
      final snapshot = MedicalHistorySnapshot.fromData(data);
      _state = MedicalHistoryState.ready(filters: filters, data: snapshot);
    } catch (_) {
      if (_disposed || version != _loadVersion) return;
      _state = MedicalHistoryState.failure(filters: filters);
    }
    notifyListeners();
  }

  @override
  void dispose() {
    apiClient.sessionRevision.removeListener(_sessionChanged);
    _disposed = true;
    _loadVersion++;
    super.dispose();
  }
}
