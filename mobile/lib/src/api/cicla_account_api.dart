part of 'cicla_api_client.dart';

mixin _CiclaAccountApi on _CiclaApiTransport {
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

  Future<List<ContraceptiveMethod>> getContraceptiveMethods() async {
    final response = await _personalRequest(
      (headers) => _httpClient.get(
        config.registerUri.replace(path: '/api/contraception/methods'),
        headers: headers,
      ),
    );
    if (response.statusCode != 200) {
      throw const CiclaApiException(
        'No pudimos cargar los métodos. Intentá de nuevo.',
      );
    }
    return (jsonDecode(response.body) as List)
        .map(
          (item) => ContraceptiveMethod.fromJson(item as Map<String, dynamic>),
        )
        .toList();
  }

  Future<ContraceptiveSelection?> getCurrentContraceptive() async {
    final response = await _personalRequest(
      (headers) => _httpClient.get(
        config.registerUri.replace(path: '/api/contraception/current'),
        headers: headers,
      ),
    );
    if (response.statusCode == 204) return null;
    if (response.statusCode != 200) {
      throw const CiclaApiException(
        'No pudimos cargar tu método actual. Intentá de nuevo.',
      );
    }
    return ContraceptiveSelection.fromJson(
      jsonDecode(response.body) as Map<String, dynamic>,
    );
  }

  Future<MedicalHistoryData> getMedicalHistory({
    DateTime? from,
    DateTime? to,
    Iterable<String> categories = const [],
  }) async {
    final query = <String, String>{
      if (from != null) 'from': _formatDate(from),
      if (to != null) 'to': _formatDate(to),
      if (categories.isNotEmpty) 'categories': categories.join(','),
    };
    final response = await _personalRequest(
      (headers) => _httpClient.get(
        config.medicalHistoryUri.replace(queryParameters: query),
        headers: headers,
      ),
    );
    if (response.statusCode != 200) {
      throw const CiclaApiException(
        'No pudimos cargar tu historia médica. Intentá de nuevo.',
      );
    }
    return MedicalHistoryData.fromJson(
      jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>,
    );
  }

  Future<MedicalHistoryData> getMedicalHistorySummary({
    DateTime? from,
    DateTime? to,
    Iterable<String> categories = const [],
  }) async {
    final query = <String, String>{
      if (from != null) 'from': _formatDate(from),
      if (to != null) 'to': _formatDate(to),
      if (categories.isNotEmpty) 'categories': categories.join(','),
    };
    final response = await _personalRequest(
      (headers) => _httpClient.get(
        config.medicalHistoryUri.replace(
          path: '/api/medical-history/summary',
          queryParameters: query,
        ),
        headers: headers,
      ),
    );
    if (response.statusCode != 200) {
      throw CiclaApiException.fromResponse(
        response,
        fallbackMessage:
            'No pudimos cargar tu historia médica. Intentá de nuevo.',
      );
    }
    return MedicalHistoryData.fromJson(
      jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>,
    );
  }

  Future<StudyPageData> getStudyPage({
    DateTime? from,
    DateTime? to,
    Iterable<String> categories = const [],
    int limit = 20,
    String? cursor,
  }) async {
    final response = await _personalRequest(
      (headers) => _httpClient.get(
        config.medicalHistoryUri.replace(
          path: '/api/medical-history/studies',
          queryParameters: {
            if (from != null) 'from': _formatDate(from),
            if (to != null) 'to': _formatDate(to),
            if (categories.isNotEmpty) 'categories': categories.join(','),
            'limit': '$limit',
            'cursor': ?cursor,
          },
        ),
        headers: headers,
      ),
    );
    if (response.statusCode != 200) {
      final error = CiclaApiClient._errorBody(response);
      throw CiclaApiException(
        error?['message'] as String? ?? 'No pudimos cargar tus estudios.',
        errorCode: error?['code'] as String?,
        statusCode: response.statusCode,
      );
    }
    return StudyPageData.fromJson(
      jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>,
    );
  }

  Future<List<ContraceptiveSelection>> getContraceptiveHistory() async {
    final response = await _personalRequest(
      (headers) => _httpClient.get(
        config.registerUri.replace(path: '/api/contraception/history'),
        headers: headers,
      ),
    );
    if (response.statusCode != 200) {
      throw const CiclaApiException(
        'No pudimos cargar tu historial. Intentá de nuevo.',
      );
    }
    return (jsonDecode(response.body) as List)
        .map(
          (item) =>
              ContraceptiveSelection.fromJson(item as Map<String, dynamic>),
        )
        .toList();
  }

  Future<ContraceptiveSelection> selectContraceptive(
    String methodCode,
    String? methodName,
  ) async {
    final response = await _personalRequest(
      (headers) => _httpClient.put(
        config.registerUri.replace(path: '/api/contraception/current'),
        headers: headers,
        body: jsonEncode({'methodCode': methodCode, 'methodName': methodName}),
      ),
    );
    if (response.statusCode == 400 || response.statusCode == 404) {
      final error = jsonDecode(response.body) as Map<String, dynamic>;
      throw ContraceptiveApiException(
        error['message'] as String,
        code: error['code'] as String,
        fieldErrors: Map<String, String>.from(error['fieldErrors'] as Map),
      );
    }
    if (response.statusCode != 200) {
      throw const CiclaApiException(
        'No pudimos guardar tu método. Intentá de nuevo.',
      );
    }
    return ContraceptiveSelection.fromJson(
      jsonDecode(response.body) as Map<String, dynamic>,
    );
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
}
