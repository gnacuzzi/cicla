part of 'cicla_api_client.dart';

abstract class _CiclaApiTransport {
  _CiclaApiTransport({
    required this.config,
    http.Client? httpClient,
    Duration documentUploadTimeout = const Duration(seconds: 60),
  }) : assert(documentUploadTimeout > Duration.zero),
       _httpClient = httpClient ?? http.Client(),
       _documentUploadTimeout = documentUploadTimeout;

  final AppConfig config;
  final http.Client _httpClient;
  final Duration _documentUploadTimeout;

  String? _accessToken;
  final ValueNotifier<int> _sessionRevision = ValueNotifier(0);
  ValueListenable<int> get sessionRevision => _sessionRevision;
  VoidCallback? onSessionExpired;

  void setAccessToken(String? value) {
    if (_accessToken == value) return;
    _accessToken = value;
    _sessionRevision.value++;
  }

  void _requireSecureTransport() {
    if (kReleaseMode && config.registerUri.scheme != 'https') {
      throw const CiclaApiException(
        'Necesitás una conexión segura. Revisá la configuración de la app.',
      );
    }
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
    return _requireSameSession(token, response);
  }

  http.Response _requireSameSession(String? token, http.Response response) {
    // An old response must never repopulate a different or expired session.
    if (token != _accessToken) throw const SessionExpiredException();
    if (response.statusCode == 401) {
      onSessionExpired?.call();
      throw const SessionExpiredException();
    }
    return response;
  }
}
