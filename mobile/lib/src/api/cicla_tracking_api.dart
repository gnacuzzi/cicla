part of 'cicla_api_client.dart';

mixin _CiclaTrackingApi on _CiclaApiTransport {
  Future<List<SymptomRegistration>> getSymptoms([DateTime? date]) async {
    final response = await _personalRequest(
      (headers) => _httpClient.get(
        config.symptomsUri.replace(
          queryParameters: date == null ? null : {'date': _formatDate(date)},
        ),
        headers: headers,
      ),
    );
    if (response.statusCode != 200) {
      throw CiclaApiException(
        'Symptom history failed with status ${response.statusCode}',
      );
    }
    return (jsonDecode(response.body) as List<dynamic>)
        .map(
          (item) => SymptomRegistration.fromJson(item as Map<String, dynamic>),
        )
        .toList();
  }

  Future<SymptomRegistration> createSymptom(
    DateTime date,
    String symptom,
  ) async {
    final response = await _personalRequest(
      (headers) => _httpClient.post(
        config.symptomsUri,
        headers: headers,
        body: jsonEncode({
          'date': _formatDate(date),
          'symptom': symptom.trim(),
        }),
      ),
    );
    if (response.statusCode == 409) throw const DuplicateSymptomException();
    if (response.statusCode != 201) {
      throw CiclaApiException.fromResponse(
        response,
        fallbackMessage:
            'Symptom registration failed with status ${response.statusCode}',
      );
    }
    return SymptomRegistration.fromJson(
      jsonDecode(response.body) as Map<String, dynamic>,
    );
  }

  Future<SymptomRegistration> updateSymptom(int id, String symptom) async {
    final response = await _personalRequest(
      (headers) => _httpClient.patch(
        config.symptomsUri.replace(path: '${config.symptomsUri.path}/$id'),
        headers: headers,
        body: jsonEncode({'symptom': symptom.trim()}),
      ),
    );
    if (response.statusCode == 409) throw const DuplicateSymptomException();
    if (response.statusCode != 200) {
      throw CiclaApiException.fromResponse(
        response,
        fallbackMessage:
            'Symptom update failed with status ${response.statusCode}',
      );
    }
    return SymptomRegistration.fromJson(
      jsonDecode(response.body) as Map<String, dynamic>,
    );
  }

  Future<void> deleteSymptom(int id) async {
    final response = await _personalRequest(
      (headers) => _httpClient.delete(
        config.symptomsUri.replace(path: '${config.symptomsUri.path}/$id'),
        headers: headers,
      ),
    );
    if (response.statusCode != 204) {
      throw CiclaApiException.fromResponse(
        response,
        fallbackMessage:
            'Symptom deletion failed with status ${response.statusCode}',
      );
    }
  }

  Future<List<CompletedCycle>> getRecentCompletedCycles() async {
    final response = await _personalRequest(
      (headers) => _httpClient.get(config.recentCyclesUri, headers: headers),
    );
    if (response.statusCode != 200) {
      throw CiclaApiException(
        'Recent cycles failed with status ${response.statusCode}',
      );
    }
    return (jsonDecode(response.body) as List<dynamic>)
        .map((item) => CompletedCycle.fromJson(item as Map<String, dynamic>))
        .toList();
  }

  Future<CycleSummary> getCycleSummary() async {
    final response = await _personalRequest(
      (headers) => _httpClient.get(config.cycleSummaryUri, headers: headers),
    );
    if (response.statusCode != 200) {
      throw CiclaApiException(
        'Cycle summary failed with status ${response.statusCode}',
      );
    }
    return CycleSummary.fromJson(
      jsonDecode(response.body) as Map<String, dynamic>,
    );
  }

  Future<List<PeriodRegistration>> getPeriods() async {
    final response = await _personalRequest(
      (headers) => _httpClient.get(config.periodsUri, headers: headers),
    );
    if (response.statusCode != 200) {
      throw CiclaApiException(
        'Period history failed with status ${response.statusCode}',
      );
    }
    return (jsonDecode(response.body) as List<dynamic>)
        .map(
          (item) => PeriodRegistration.fromJson(item as Map<String, dynamic>),
        )
        .toList();
  }

  /// Periods overlapping the inclusive [from]..[to]; the backend filters them.
  Future<List<PeriodRegistration>> getPeriodsBetween(
    DateTime from,
    DateTime to,
  ) async {
    final response = await _personalRequest(
      (headers) => _httpClient.get(
        config.periodsUri.replace(
          queryParameters: {'from': _formatDate(from), 'to': _formatDate(to)},
        ),
        headers: headers,
      ),
    );
    if (response.statusCode != 200) {
      throw CiclaApiException(
        'Period history failed with status ${response.statusCode}',
      );
    }
    return (jsonDecode(response.body) as List<dynamic>)
        .map(
          (item) => PeriodRegistration.fromJson(item as Map<String, dynamic>),
        )
        .toList();
  }
}
