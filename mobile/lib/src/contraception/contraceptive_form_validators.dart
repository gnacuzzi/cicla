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
    if (name.runes.length > 100) {
      return 'El nombre no puede superar los 100 caracteres.';
    }
    return null;
  }
}
