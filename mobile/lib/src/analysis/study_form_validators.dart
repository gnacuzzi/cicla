import '../validation/form_limits.dart';

class StudyFormValidators {
  const StudyFormValidators._();

  static String? name(String? value) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) return 'Ingresá un nombre para el estudio.';
    if (text.length > FormLimits.studyName) {
      return 'El nombre no puede superar los ${FormLimits.studyName} caracteres.';
    }
    return null;
  }

  static String? category(Object? value) =>
      value == null ? 'Elegí el tipo de estudio.' : null;

  static String? date(
    DateTime? value,
    DateTime today, {
    String requiredMessage = 'Elegí la fecha del estudio.',
  }) {
    if (value == null) return requiredMessage;
    final current = DateTime(today.year, today.month, today.day);
    return value.isAfter(current)
        ? 'La fecha no puede ser posterior a hoy.'
        : null;
  }
}
