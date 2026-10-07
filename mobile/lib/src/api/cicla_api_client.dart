import 'dart:convert';

import 'package:http/http.dart' as http;

import '../config/app_config.dart';

class CiclaApiClient {
  CiclaApiClient({required this.config, http.Client? httpClient})
    : _httpClient = httpClient ?? http.Client();

  final AppConfig config;
  final http.Client _httpClient;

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

class BackendHealth {
  const BackendHealth({
    required this.status,
    required this.application,
    required this.database,
  });

  final String status;
  final String application;
  final String database;

  factory BackendHealth.fromJson(Map<String, dynamic> json) {
    return BackendHealth(
      status: json['status'] as String? ?? 'UNKNOWN',
      application: json['application'] as String? ?? 'UNKNOWN',
      database: json['database'] as String? ?? 'UNKNOWN',
    );
  }
}

class CiclaApiException implements Exception {
  const CiclaApiException(this.message);

  final String message;

  @override
  String toString() => message;
}
