class AnalysisFormValidator {
  const AnalysisFormValidator._();

  static String? requiredText(
    String? value, {
    required int maximum,
    required String emptyMessage,
  }) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) return emptyMessage;
    return maximumLength(text, maximum);
  }

  static String? maximumLength(String? value, int maximum) {
    if ((value?.trim().length ?? 0) > maximum) {
      return 'No puede superar los $maximum caracteres.';
    }
    return null;
  }
}
