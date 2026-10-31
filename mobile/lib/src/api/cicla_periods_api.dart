part of 'cicla_api_client.dart';

mixin _CiclaPeriodsApi on _CiclaApiTransport {
  Future<PeriodRegistration> createPeriod(DateTime startDate) async {
    final response = await _personalRequest(
      (headers) => _httpClient.post(
        config.periodsUri,
        headers: headers,
        body: jsonEncode({'startDate': _formatDate(startDate)}),
      ),
    );

    if (response.statusCode != 201) {
      throw CiclaApiException.fromResponse(
        response,
        fallbackMessage:
            'Period registration failed with status ${response.statusCode}',
      );
    }

    return PeriodRegistration.fromJson(
      jsonDecode(response.body) as Map<String, dynamic>,
    );
  }

  /// Atomically replaces the complete period history of the current patient.
  Future<List<PeriodRegistration>> replacePeriods(
    List<PeriodDateRange> periods,
  ) async {
    final response = await _personalRequest(
      (headers) => _httpClient.put(
        config.periodsUri,
        headers: headers,
        body: jsonEncode({
          'periods': [
            for (final period in periods)
              {
                'startDate': _formatDate(period.start),
                'endDate': _formatDate(period.end),
              },
          ],
        }),
      ),
    );
    if (response.statusCode != 200) {
      throw CiclaApiException.fromResponse(
        response,
        fallbackMessage:
            'Period replacement failed with status ${response.statusCode}',
      );
    }
    return (jsonDecode(response.body) as List<dynamic>)
        .map(
          (period) =>
              PeriodRegistration.fromJson(period as Map<String, dynamic>),
        )
        .toList();
  }

  Future<PeriodRegistration> updatePeriodDates(
    int id, {
    required DateTime startDate,
    required DateTime endDate,
  }) async {
    final response = await _personalRequest(
      (headers) => _httpClient.patch(
        config.periodsUri.replace(path: '${config.periodsUri.path}/$id'),
        headers: headers,
        body: jsonEncode({
          'startDate': _formatDate(startDate),
          'endDate': _formatDate(endDate),
        }),
      ),
    );
    if (response.statusCode != 200) {
      throw CiclaApiException.fromResponse(
        response,
        fallbackMessage:
            'Period update failed with status ${response.statusCode}',
      );
    }
    return PeriodRegistration.fromJson(
      jsonDecode(response.body) as Map<String, dynamic>,
    );
  }

  Future<PeriodRegistration> updatePeriodStart(
    int id,
    DateTime startDate,
  ) async {
    final response = await _personalRequest(
      (headers) => _httpClient.patch(
        config.periodsUri.replace(path: '${config.periodsUri.path}/$id'),
        headers: headers,
        body: jsonEncode({'startDate': _formatDate(startDate)}),
      ),
    );
    if (response.statusCode != 200) {
      throw CiclaApiException.fromResponse(
        response,
        fallbackMessage:
            'Period update failed with status ${response.statusCode}',
      );
    }
    return PeriodRegistration.fromJson(
      jsonDecode(response.body) as Map<String, dynamic>,
    );
  }

  Future<void> deletePeriod(int id) async {
    final response = await _personalRequest(
      (headers) => _httpClient.delete(
        config.periodsUri.replace(path: '${config.periodsUri.path}/$id'),
        headers: headers,
      ),
    );
    if (response.statusCode != 204) {
      throw CiclaApiException.fromResponse(
        response,
        fallbackMessage:
            'Period deletion failed with status ${response.statusCode}',
      );
    }
  }

  Future<PeriodRegistration> updatePeriodEnd(int id, DateTime endDate) async {
    final response = await _personalRequest(
      (headers) => _httpClient.patch(
        config.periodsUri.replace(path: '${config.periodsUri.path}/$id'),
        headers: headers,
        body: jsonEncode({'endDate': _formatDate(endDate)}),
      ),
    );
    if (response.statusCode != 200) {
      throw CiclaApiException.fromResponse(
        response,
        fallbackMessage:
            'Period update failed with status ${response.statusCode}',
      );
    }
    return PeriodRegistration.fromJson(
      jsonDecode(response.body) as Map<String, dynamic>,
    );
  }
}
