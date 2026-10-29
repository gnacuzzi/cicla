import '../validation/form_limits.dart';

class ContraceptiveFormValidators {
  const ContraceptiveFormValidators._();

  static String normalizeName(String? value) =>
      (value ?? '').replaceAll(RegExp(r'\s+', unicode: true), ' ').trim();

  static String? methodCode(String? value) =>
      value == null ? 'Elegí un método anticonceptivo.' : null;

  static String? methodName(String? value, {required String? methodCode}) {
    final name = normalizeName(value);
    if (methodCode == 'OTHER' && name.isEmpty) {
      return 'Completá el nombre del método.';
    }
    if (name.runes.length > FormLimits.contraceptiveMethodName) {
      return 'El nombre no puede superar los ${FormLimits.contraceptiveMethodName} caracteres.';
    }
    return null;
  }
}
