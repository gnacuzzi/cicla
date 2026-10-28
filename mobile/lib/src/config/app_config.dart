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

  Uri get recentCyclesUri => Uri.parse('$apiBaseUrl/api/cycles/recent');

  Uri get cycleSummaryUri => Uri.parse('$apiBaseUrl/api/cycles/summary');

  Uri get symptomsUri => Uri.parse('$apiBaseUrl/api/symptoms');

  Uri get otherStudiesUri => Uri.parse('$apiBaseUrl/api/other-studies');

  Uri get analysesUri => Uri.parse('$apiBaseUrl/api/analyses');

  Uri get medicalHistoryUri => Uri.parse('$apiBaseUrl/api/medical-history');

  Uri biomarkerEvolutionUri(String code) =>
      Uri.parse(apiBaseUrl)
          .replace(pathSegments: ['api', 'biomarkers', code, 'evolution']);

  Uri analysisUri(int analysisId) =>
      analysesUri.replace(path: '${analysesUri.path}/$analysisId');

  Uri analysisDocumentUri(int analysisId) =>
      analysisUri(analysisId)
          .replace(path: '${analysisUri(analysisId).path}/document');

  Uri analysisConfirmationUri(int analysisId) =>
      analysisUri(analysisId)
          .replace(path: '${analysisUri(analysisId).path}/confirmation');

  Uri get registerUri => Uri.parse('$apiBaseUrl/api/auth/register');
}
