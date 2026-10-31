part of 'cicla_api_client.dart';

mixin _CiclaStudiesApi on _CiclaApiTransport {
  Future<List<BloodAnalysis>> getBloodAnalyses() async {
    final response = await _personalRequest(
      (headers) => _httpClient.get(config.analysesUri, headers: headers),
    );
    if (response.statusCode != 200) {
      throw CiclaApiException(
        'Blood analysis history failed with status ${response.statusCode}',
      );
    }
    return (jsonDecode(response.body) as List<dynamic>)
        .map((item) => BloodAnalysis.fromJson(item as Map<String, dynamic>))
        .toList();
  }

  Future<BiomarkerEvolution> getBiomarkerEvolution(
    String code, {
    DateTime? from,
    DateTime? to,
  }) async {
    final response = await _personalRequest(
      (headers) => _httpClient.get(
        config
            .biomarkerEvolutionUri(code)
            .replace(
              queryParameters: {
                if (from != null) 'from': _formatDate(from),
                if (to != null) 'to': _formatDate(to),
              },
            ),
        headers: headers,
      ),
    );
    if (response.statusCode != 200) {
      throw const CiclaApiException(
        'No pudimos cargar la evolución de este biomarcador.',
      );
    }
    return BiomarkerEvolution.fromJson(
      jsonDecode(response.body) as Map<String, dynamic>,
    );
  }

  Future<List<BloodAnalysis>> getPendingBloodAnalyses() async {
    final uri = config.analysesUri.replace(
      queryParameters: const {'status': 'PENDING_REVIEW'},
    );
    final response = await _personalRequest(
      (headers) => _httpClient.get(uri, headers: headers),
    );
    if (response.statusCode != 200) {
      throw CiclaApiException(
        'Pending blood analysis load failed with status ${response.statusCode}',
      );
    }
    return (jsonDecode(response.body) as List<dynamic>)
        .map((item) => BloodAnalysis.fromJson(item as Map<String, dynamic>))
        .toList();
  }

  Future<BloodAnalysis> getBloodAnalysis(int analysisId) async {
    final response = await _personalRequest(
      (headers) =>
          _httpClient.get(config.analysisUri(analysisId), headers: headers),
    );
    if (response.statusCode != 200) {
      throw CiclaApiException(
        'Blood analysis detail failed with status ${response.statusCode}',
      );
    }
    return BloodAnalysis.fromJson(
      jsonDecode(response.body) as Map<String, dynamic>,
    );
  }

  Future<Uint8List> getBloodAnalysisDocument(int analysisId) async {
    final response = await _personalRequest(
      (headers) => _httpClient.get(
        config.analysisDocumentUri(analysisId),
        headers: headers,
      ),
    );
    if (response.statusCode != 200) {
      throw CiclaApiException(
        'Blood analysis document failed with status ${response.statusCode}',
      );
    }
    return response.bodyBytes;
  }

  Future<void> deleteBloodAnalysis(int analysisId) async {
    final response = await _personalRequest(
      (headers) =>
          _httpClient.delete(config.analysisUri(analysisId), headers: headers),
    );
    if (response.statusCode != 204) {
      throw CiclaApiException(
        'Blood analysis deletion failed with status ${response.statusCode}',
      );
    }
  }

  Future<BloodAnalysis> updatePendingBloodAnalysis({
    required int analysisId,
    required int version,
    required DateTime? analysisDate,
    required List<BloodAnalysisResultUpdate> results,
  }) => _updateBloodAnalysis(
    analysisId: analysisId,
    version: version,
    analysisDate: analysisDate,
    results: results,
  );

  Future<BloodAnalysis> updateConfirmedBloodAnalysis({
    required int analysisId,
    required int version,
    required DateTime analysisDate,
    required List<BloodAnalysisResultUpdate> results,
  }) => _updateBloodAnalysis(
    analysisId: analysisId,
    version: version,
    analysisDate: analysisDate,
    results: results,
  );

  Future<BloodAnalysis> _updateBloodAnalysis({
    required int analysisId,
    required int version,
    required DateTime? analysisDate,
    required List<BloodAnalysisResultUpdate> results,
  }) async {
    final response = await _personalRequest(
      (headers) => _httpClient.patch(
        config.analysisUri(analysisId),
        headers: {...headers, 'Content-Type': 'application/json'},
        body: jsonEncode({
          'version': version,
          'analysisDate': analysisDate == null
              ? null
              : _formatDate(analysisDate),
          'results': results.map((result) => result.toJson()).toList(),
        }),
      ),
    );
    if (response.statusCode != 200) {
      if (response.statusCode == 400 || response.statusCode == 409) {
        throw BloodAnalysisApiException.fromResponse(response.body);
      }
      throw CiclaApiException(
        'Blood analysis update failed with status ${response.statusCode}',
      );
    }
    return BloodAnalysis.fromJson(
      jsonDecode(response.body) as Map<String, dynamic>,
    );
  }

  Future<BloodAnalysis> confirmBloodAnalysis({
    required int analysisId,
    required int version,
    required DateTime analysisDate,
    required List<BloodAnalysisResultUpdate> results,
  }) async {
    final response = await _personalRequest(
      (headers) => _httpClient.put(
        config.analysisConfirmationUri(analysisId),
        headers: {...headers, 'Content-Type': 'application/json'},
        body: jsonEncode({
          'version': version,
          'analysisDate': _formatDate(analysisDate),
          'results': results.map((result) => result.toJson()).toList(),
        }),
      ),
    );
    if (response.statusCode != 200) {
      if (response.statusCode == 400 || response.statusCode == 409) {
        throw BloodAnalysisApiException.fromResponse(response.body);
      }
      throw CiclaApiException(
        'Blood analysis confirmation failed with status ${response.statusCode}',
      );
    }
    return BloodAnalysis.fromJson(
      jsonDecode(response.body) as Map<String, dynamic>,
    );
  }

  Future<BloodAnalysis> uploadBloodAnalysis({
    required Uint8List bytes,
    required String fileName,
    required String idempotencyKey,
  }) async {
    final json = await _uploadStudyDocument(
      uri: config.analysesUri,
      bytes: bytes,
      fileName: fileName,
      idempotencyKey: idempotencyKey,
    );
    return BloodAnalysis.fromJson(json);
  }

  Future<List<OtherStudy>> getOtherStudies() async {
    final response = await _personalRequest(
      (headers) => _httpClient.get(config.otherStudiesUri, headers: headers),
    );
    if (response.statusCode != 200) {
      throw CiclaApiException(
        'Other studies load failed with status ${response.statusCode}',
      );
    }
    return (jsonDecode(utf8.decode(response.bodyBytes)) as List<dynamic>)
        .map((item) => OtherStudy.fromJson(item as Map<String, dynamic>))
        .toList();
  }

  Future<Uint8List> getOtherStudyDocument(int studyId) async {
    final response = await _personalRequest(
      (headers) => _httpClient.get(
        config.otherStudiesUri.replace(
          path: '${config.otherStudiesUri.path}/$studyId/document',
        ),
        headers: headers,
      ),
    );
    if (response.statusCode == 404) throw const OtherStudyNotFoundException();
    if (response.statusCode != 200) {
      throw CiclaApiException(
        'Other study document failed with status ${response.statusCode}',
      );
    }
    return response.bodyBytes;
  }

  Future<void> deleteOtherStudy(int studyId) async {
    final response = await _personalRequest(
      (headers) => _httpClient.delete(
        config.otherStudiesUri.replace(
          path: '${config.otherStudiesUri.path}/$studyId',
        ),
        headers: headers,
      ),
    );
    // Un reintento después de una respuesta perdida puede encontrar el estudio ya eliminado.
    if (response.statusCode != 204 && response.statusCode != 404) {
      throw CiclaApiException(
        'Other study deletion failed with status ${response.statusCode}',
      );
    }
  }

  Future<OtherStudy> updateOtherStudy({
    required int studyId,
    required String name,
    required DateTime studyDate,
    required OtherStudyCategory category,
  }) async {
    final response = await _personalRequest(
      (headers) => _httpClient.patch(
        config.otherStudiesUri.replace(
          path: '${config.otherStudiesUri.path}/$studyId',
        ),
        headers: {...headers, 'Content-Type': 'application/json'},
        body: jsonEncode({
          'name': name.trim(),
          'studyDate': _formatDate(studyDate),
          'category': category.code,
        }),
      ),
    );
    if (response.statusCode == 404) throw const OtherStudyNotFoundException();
    if (response.statusCode == 409 &&
        CiclaApiClient._errorBody(response)?['code'] ==
            'STUDY_NAME_ALREADY_EXISTS') {
      throw const DuplicateStudyNameException();
    }
    if (response.statusCode == 400) {
      throw OtherStudyValidationException.fromResponse(response.body);
    }
    if (response.statusCode != 200) {
      throw CiclaApiException(
        'Other study update failed with status ${response.statusCode}',
      );
    }
    return OtherStudy.fromJson(
      jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>,
    );
  }

  Future<OtherStudy> uploadOtherStudy({
    required Uint8List bytes,
    required String fileName,
    required String idempotencyKey,
    required DateTime studyDate,
    required OtherStudyCategory category,
  }) async {
    final json = await _uploadStudyDocument(
      uri: config.otherStudiesUri,
      bytes: bytes,
      fileName: fileName,
      idempotencyKey: idempotencyKey,
      fields: {'studyDate': _formatDate(studyDate), 'category': category.code},
    );
    return OtherStudy.fromJson(json);
  }

  Future<Map<String, dynamic>> _uploadStudyDocument({
    required Uri uri,
    required Uint8List bytes,
    required String fileName,
    required String idempotencyKey,
    Map<String, String> fields = const {},
  }) async {
    _requireSecureTransport();
    final token = _accessToken;
    final abort = Completer<void>();
    final request =
        http.AbortableMultipartRequest('POST', uri, abortTrigger: abort.future)
          ..fields.addAll(fields)
          ..headers.addAll({
            if (token != null) 'Authorization': 'Bearer $token',
            'Idempotency-Key': idempotencyKey,
          })
          ..files.add(
            http.MultipartFile.fromBytes(
              'document',
              bytes,
              filename: fileName,
              contentType: MediaType('application', 'pdf'),
            ),
          );
    final http.Response response;
    try {
      // One budget covers sending, response headers and the complete body. The
      // abort trigger releases the request without closing the shared client.
      response = await _sendAndRead(request).timeout(
        _documentUploadTimeout,
        onTimeout: () {
          if (!abort.isCompleted) abort.complete();
          throw const AnalysisUploadException.connection();
        },
      );
    } on TimeoutException {
      throw const AnalysisUploadException.connection();
    } on http.ClientException {
      throw const AnalysisUploadException.connection();
    }
    _requireSameSession(token, response);
    if (response.statusCode == 201) {
      return jsonDecode(utf8.decode(response.bodyBytes))
          as Map<String, dynamic>;
    }
    if ([503, 504].contains(response.statusCode)) {
      final error = CiclaApiClient._errorBody(response);
      if (const {
        'PDF_PROCESSING_BUSY',
        'PDF_PROCESSING_TIMEOUT',
        'PDF_PROCESSING_UNAVAILABLE',
      }.contains(error?['code'])) {
        throw AnalysisUploadException(
          error?['message'] as String? ??
              'No pudimos procesar el PDF. Reintentá esta carga.',
          code: error?['code'] as String?,
          retryable: true,
        );
      }
    }
    if ([400, 409, 413, 415, 422].contains(response.statusCode)) {
      final error = CiclaApiClient._errorBody(response);
      throw AnalysisUploadException(
        error?['message'] as String? ??
            'No pudimos cargar el archivo. Elegí otro PDF.',
        code: error?['code'] as String?,
        retryable: false,
      );
    }
    throw const AnalysisUploadException(
      'No pudimos cargar el estudio. Intentá de nuevo en unos minutos.',
      retryable: true,
    );
  }

  Future<http.Response> _sendAndRead(http.BaseRequest request) async =>
      http.Response.fromStream(await _httpClient.send(request));
}
