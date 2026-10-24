import 'dart:async';

import 'package:flutter/foundation.dart';

import '../api/cicla_api_client.dart';
import 'medical_history_state.dart';

class MedicalHistoryController extends ChangeNotifier {
  MedicalHistoryController({required this.apiClient});

  final CiclaApiClient apiClient;
  MedicalHistoryState _state = const MedicalHistoryState.initial();
  int _loadVersion = 0;
  bool _disposed = false;

  MedicalHistoryState get state => _state;

  void setFilters(MedicalHistoryFilters filters) {
    if (_disposed) return;
    _state = switch (_state.status) {
      MedicalHistoryLoadStatus.initial => MedicalHistoryState.initial(
        filters: filters,
      ),
      MedicalHistoryLoadStatus.loading => MedicalHistoryState.loading(
        filters: filters,
      ),
      MedicalHistoryLoadStatus.failure => MedicalHistoryState.failure(
        filters: filters,
      ),
      MedicalHistoryLoadStatus.ready => MedicalHistoryState.ready(
        filters: filters,
        data: _state.snapshot!,
      ),
    };
    notifyListeners();
  }

  Future<void> load() async {
    if (_disposed) return;
    final version = ++_loadVersion;
    final filters = _state.filters;
    _state = MedicalHistoryState.loading(filters: filters);
    notifyListeners();

    try {
      final (current, periods, symptoms, analyses, otherStudies) = await (
        apiClient.getCurrentContraceptive(),
        apiClient.getPeriods(),
        apiClient.getSymptoms(),
        apiClient.getBloodAnalyses(),
        apiClient.getOtherStudies(),
      ).wait;
      if (_disposed || version != _loadVersion) return;
      final snapshot = MedicalHistorySnapshot(
        currentContraceptive: current,
        periods: periods,
        symptoms: symptoms,
        analyses: analyses,
        otherStudies: otherStudies,
      );
      _state = MedicalHistoryState.ready(
        filters: _state.filters,
        data: snapshot,
      );
    } catch (_) {
      if (_disposed || version != _loadVersion) return;
      _state = MedicalHistoryState.failure(filters: _state.filters);
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _loadVersion++;
    super.dispose();
  }
}
