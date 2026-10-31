import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';

import '../config/app_config.dart';
import 'clinical_date.dart';

part 'cicla_api_transport.dart';
part 'cicla_api_models.dart';
part 'cicla_account_api.dart';
part 'cicla_tracking_api.dart';
part 'cicla_studies_api.dart';
part 'cicla_periods_api.dart';

class CiclaApiClient extends _CiclaApiTransport
    with
        _CiclaAccountApi,
        _CiclaTrackingApi,
        _CiclaStudiesApi,
        _CiclaPeriodsApi {
  CiclaApiClient({
    required super.config,
    super.httpClient,
    super.documentUploadTimeout = const Duration(seconds: 60),
  });

  static Map<String, dynamic>? _errorBody(http.Response response) {
    try {
      return jsonDecode(utf8.decode(response.bodyBytes))
          as Map<String, dynamic>;
    } on FormatException {
      return null;
    } on TypeError {
      return null;
    }
  }

  Future<BackendHealth> getHealth() async {
    final response = await _httpClient.get(config.healthUri);

    if (response.statusCode != 200 && response.statusCode != 503) {
      throw CiclaApiException(
        'Backend health check failed with status ${response.statusCode}',
      );
    }

    return BackendHealth.fromJson(
      jsonDecode(response.body) as Map<String, dynamic>,
    );
  }
}

String _formatDate(DateTime date) {
  final year = date.year.toString().padLeft(4, '0');
  final month = date.month.toString().padLeft(2, '0');
  final day = date.day.toString().padLeft(2, '0');
  return '$year-$month-$day';
}
