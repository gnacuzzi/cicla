class AppConfig {
  const AppConfig({required this.apiBaseUrl});

  factory AppConfig.fromEnvironment() {
    return const AppConfig(
      apiBaseUrl: String.fromEnvironment(
        'API_BASE_URL',
        defaultValue: 'http://127.0.0.1:8080',
      ),
    );
  }

  final String apiBaseUrl;

  Uri get healthUri => Uri.parse('$apiBaseUrl/api/health');

  Uri get periodsUri => Uri.parse('$apiBaseUrl/api/periods');

  Uri get symptomsUri => Uri.parse('$apiBaseUrl/api/symptoms');

  Uri get analysesUri => Uri.parse('$apiBaseUrl/api/analyses');

  Uri get registerUri => Uri.parse('$apiBaseUrl/api/auth/register');
}
