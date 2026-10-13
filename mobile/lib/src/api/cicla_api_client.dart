import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../config/app_config.dart';

class CiclaApiClient {
  CiclaApiClient({required this.config, http.Client? httpClient})
    : _httpClient = httpClient ?? http.Client();

  final AppConfig config;
  final http.Client _httpClient;

  String? _accessToken;
  VoidCallback? onSessionExpired;

  void setAccessToken(String? value) {
    _accessToken = value;
  }

  void _requireSecureTransport() {
    if (kReleaseMode && config.registerUri.scheme != 'https') {
      throw const CiclaApiException(
        'Necesitás una conexión segura. Revisá la configuración de la app.',
      );
    }
  }

  Future<AuthSession> login(String email, String password) async {
    _requireSecureTransport();
    final response = await _httpClient
        .post(
          config.registerUri.replace(path: '/api/auth/login'),
          headers: const {'Content-Type': 'application/json'},
          body: jsonEncode({
            'email': email.trim().toLowerCase(),
            'password': password,
          }),
        )
        .timeout(const Duration(seconds: 30));
    if ([400, 401, 403, 429].contains(response.statusCode)) {
      final error = jsonDecode(response.body) as Map<String, dynamic>;
      throw LoginApiException(
        error['message'] as String,
        code: error['code'] as String,
        fieldErrors: Map<String, String>.from(error['fieldErrors'] as Map),
      );
    }
    if (response.statusCode != 200) {
      throw const CiclaApiException(
        'No pudimos iniciar sesión. Intentá de nuevo.',
      );
    }
    final data = jsonDecode(response.body) as Map<String, dynamic>;
    return AuthSession(
      token: data['accessToken'] as String,
      expiresAt: DateTime.parse(data['expiresAt'] as String),
      patient: PatientAccount.fromJson(data['patient'] as Map<String, dynamic>),
    );
  }

  Future<void> logout() async {
    final response = await _personalRequest(
      (headers) => _httpClient.post(
        config.registerUri.replace(path: '/api/auth/logout'),
        headers: headers,
      ),
    );
    if (response.statusCode != 204) {
      throw const CiclaApiException(
        'No pudimos cerrar sesión. Intentá de nuevo.',
      );
    }
  }

  Future<PatientAccount> updateProfile({
    required String firstName,
    required String lastName,
    required DateTime birthDate,
  }) async {
    final response = await _personalRequest(
      (headers) => _httpClient.patch(
        config.registerUri.replace(path: '/api/auth/me'),
        headers: headers,
        body: jsonEncode({
          'firstName': firstName.trim(),
          'lastName': lastName.trim(),
          'birthDate': _formatDate(birthDate),
        }),
      ),
    );
    if (response.statusCode == 400) {
      final error = jsonDecode(response.body) as Map<String, dynamic>;
      throw RegistrationApiException(
        error['message'] as String,
        code: error['code'] as String,
        fieldErrors: Map<String, String>.from(error['fieldErrors'] as Map),
      );
    }
    if (response.statusCode != 200) {
      throw const CiclaApiException(
        'No pudimos guardar tus datos. Intentá de nuevo.',
      );
    }
    return PatientAccount.fromJson(
      jsonDecode(response.body) as Map<String, dynamic>,
    );
  }

  Future<AuthSession> getCurrentSession() async {
    final token = _accessToken;
    final response = await _personalRequest(
      (headers) => _httpClient.get(
        config.registerUri.replace(path: '/api/auth/me'),
        headers: headers,
      ),
    );
    if (response.statusCode != 200 || token == null) {
      throw const CiclaApiException(
        'No pudimos comprobar tu sesión. Intentá de nuevo.',
      );
    }
    final data = jsonDecode(response.body) as Map<String, dynamic>;
    return AuthSession(
      token: token,
      expiresAt: DateTime.parse(data['expiresAt'] as String),
      patient: PatientAccount.fromJson(data['patient'] as Map<String, dynamic>),
    );
  }

  Future<http.Response> _personalRequest(
    Future<http.Response> Function(Map<String, String>) send,
  ) async {
    _requireSecureTransport();
    final token = _accessToken;
    final response = await send({
      'Content-Type': 'application/json',
      if (token != null) 'Authorization': 'Bearer $token',
    }).timeout(const Duration(seconds: 10));
    // An old response must never repopulate a different or expired session.
    if (token != _accessToken) throw const SessionExpiredException();
    if (response.statusCode == 401) {
      onSessionExpired?.call();
      throw const SessionExpiredException();
    }
    return response;
  }

  Future<PatientAccount> registerPatient({
    required String firstName,
    required String lastName,
    required String email,
    required DateTime birthDate,
    required String password,
  }) async {
    if (kReleaseMode && config.registerUri.scheme != 'https') {
      throw const CiclaApiException(
        'El registro necesita una conexión segura. Revisá la configuración de la app.',
      );
    }
    final response = await _httpClient
        .post(
          config.registerUri,
          headers: const {'Content-Type': 'application/json'},
          body: jsonEncode({
            'firstName': firstName.trim(),
            'lastName': lastName.trim(),
            'email': email.trim().toLowerCase(),
            'birthDate': _formatDate(birthDate),
            'password': password,
          }),
        )
        .timeout(const Duration(seconds: 30));
    if (response.statusCode == 400 ||
        response.statusCode == 409 ||
        response.statusCode == 429 ||
        response.statusCode == 503) {
      final error = jsonDecode(response.body) as Map<String, dynamic>;
      throw RegistrationApiException(
        error['message'] as String,
        code: error['code'] as String,
        fieldErrors: Map<String, String>.from(error['fieldErrors'] as Map),
      );
    }
    if (response.statusCode != 201) {
      throw const CiclaApiException(
        'No pudimos crear tu cuenta. Intentá de nuevo.',
      );
    }
    return PatientAccount.fromJson(
      jsonDecode(response.body) as Map<String, dynamic>,
    );
  }

  Future<void> requestPasswordReset(String email) async {
    _requireSecureTransport();
    final response = await _httpClient
        .post(
          config.registerUri.replace(path: '/api/auth/forgot-password'),
          headers: const {'Content-Type': 'application/json'},
          body: jsonEncode({'email': email.trim().toLowerCase()}),
        )
        .timeout(const Duration(seconds: 30));
    if (response.statusCode == 202) return;
    if ([400, 429, 503].contains(response.statusCode)) {
      final error = jsonDecode(response.body) as Map<String, dynamic>;
      throw RegistrationApiException(
        error['message'] as String,
        code: error['code'] as String,
        fieldErrors: Map<String, String>.from(error['fieldErrors'] as Map),
      );
    }
    throw const CiclaApiException(
      'No pudimos enviar el correo de recuperación. Intentá de nuevo.',
    );
  }

  Future<void> resendVerification(String email) async {
    if (kReleaseMode && config.registerUri.scheme != 'https') {
      throw const CiclaApiException('El envío necesita una conexión segura.');
    }
    final response = await _httpClient
        .post(
          config.registerUri.replace(path: '/api/auth/resend-verification'),
          headers: const {'Content-Type': 'application/json'},
          body: jsonEncode({'email': email.trim().toLowerCase()}),
        )
        .timeout(const Duration(seconds: 30));
    if (response.statusCode == 202) return;
    if (response.statusCode == 429 || response.statusCode == 503) {
      final error = jsonDecode(response.body) as Map<String, dynamic>;
      throw CiclaApiException(error['message'] as String);
    }
    throw const CiclaApiException(
      'No pudimos reenviar el correo. Intentá de nuevo.',
    );
  }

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
    if (response.statusCode != 201) {
      throw CiclaApiException(
        'Symptom registration failed with status ${response.statusCode}',
      );
    }
    return SymptomRegistration.fromJson(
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

  Future<PeriodRegistration> createPeriod(DateTime startDate) async {
    final response = await _personalRequest(
      (headers) => _httpClient.post(
        config.periodsUri,
        headers: headers,
        body: jsonEncode({'startDate': _formatDate(startDate)}),
      ),
    );

    if (response.statusCode != 201) {
      throw CiclaApiException(
        'Period registration failed with status ${response.statusCode}',
      );
    }

    return PeriodRegistration.fromJson(
      jsonDecode(response.body) as Map<String, dynamic>,
    );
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
      throw CiclaApiException(
        'Period update failed with status ${response.statusCode}',
      );
    }
    return PeriodRegistration.fromJson(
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

class PeriodRegistration {
  const PeriodRegistration({
    required this.id,
    required this.patientId,
    required this.startDate,
    this.durationDays = 5,
  });

  final int id;
  final int patientId;
  final String startDate;
  final int durationDays;

  DateTime get start => DateTime.parse(startDate);

  DateTime get end =>
      DateTime(start.year, start.month, start.day + durationDays - 1);

  Iterable<DateTime> get menstruationDates sync* {
    final first = start;
    for (var offset = 0; offset < durationDays; offset++) {
      yield DateTime(first.year, first.month, first.day + offset);
    }
  }

  factory PeriodRegistration.fromJson(Map<String, dynamic> json) {
    return PeriodRegistration(
      id: json['id'] as int,
      patientId: json['patientId'] as int,
      startDate: json['startDate'] as String,
      durationDays: json['durationDays'] as int? ?? 5,
    );
  }
}

class SymptomRegistration {
  const SymptomRegistration({
    required this.id,
    required this.patientId,
    required this.date,
    required this.symptom,
  });

  final int id;
  final int patientId;
  final String date;
  final String symptom;

  factory SymptomRegistration.fromJson(Map<String, dynamic> json) =>
      SymptomRegistration(
        id: json['id'] as int,
        patientId: json['patientId'] as int,
        date: json['date'] as String,
        symptom: json['symptom'] as String,
      );
}

class CiclaApiException implements Exception {
  const CiclaApiException(this.message);

  final String message;

  @override
  String toString() => message;
}

class RegistrationApiException extends CiclaApiException {
  const RegistrationApiException(
    super.message, {
    required this.code,
    required this.fieldErrors,
  });

  final String code;
  final Map<String, String> fieldErrors;
}

class PatientAccount {
  const PatientAccount({
    required this.id,
    required this.firstName,
    required this.lastName,
    required this.email,
    required this.birthDate,
    required this.status,
    this.age,
    this.verificationEmailSent = false,
  });

  final int id;
  final String firstName;
  final String lastName;
  final String email;
  final String? birthDate;
  final String status;
  final int? age;
  final bool verificationEmailSent;

  factory PatientAccount.fromJson(Map<String, dynamic> json) => PatientAccount(
    id: json['id'] as int,
    firstName: json['firstName'] as String,
    lastName: json['lastName'] as String,
    email: json['email'] as String,
    birthDate: json['birthDate'] as String?,
    status: json['status'] as String,
    age: json['age'] as int?,
    verificationEmailSent: json['verificationEmailSent'] as bool? ?? false,
  );
}

class AuthSession {
  const AuthSession({
    required this.token,
    required this.expiresAt,
    required this.patient,
  });
  final String token;
  final DateTime expiresAt;
  final PatientAccount patient;
  @override
  String toString() => 'AuthSession[redacted]';
}

class LoginApiException extends RegistrationApiException {
  const LoginApiException(
    super.message, {
    required super.code,
    required super.fieldErrors,
  });
}

class SessionExpiredException extends CiclaApiException {
  const SessionExpiredException()
    : super('Tu sesión venció. Volvé a iniciar sesión.');
}
