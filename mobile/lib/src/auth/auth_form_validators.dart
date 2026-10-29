import '../validation/form_limits.dart';

class AuthFormValidators {
  const AuthFormValidators._();

  static final RegExp _email = RegExp(
    r'^[A-Za-z0-9_%+\-]+(?:\.[A-Za-z0-9_%+\-]+)*@(?:[A-Za-z0-9](?:[A-Za-z0-9\-]*[A-Za-z0-9])?\.)+[A-Za-z]{2,63}$',
  );
  static final RegExp _displayDate = RegExp(r'^\d{2}/\d{2}/\d{4}$');

  static String? name(String? value, {required String fieldName}) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) return 'Debés completar el $fieldName.';
    if (text.length > FormLimits.personName) {
      return 'El $fieldName no puede superar los ${FormLimits.personName} caracteres.';
    }
    return null;
  }

  static String? email(String? value) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) return 'Debés completar el email.';
    if (text.length > FormLimits.email) return 'El email es demasiado largo.';
    return _email.hasMatch(text) ? null : 'Ingresá un email válido.';
  }

  static String? registrationPassword(String? value) {
    final raw = value ?? '';
    if (raw.trim().isEmpty) return 'Debés completar la contraseña.';
    if (raw.length < FormLimits.passwordMinimum) {
      return 'La contraseña debe tener al menos ${FormLimits.passwordMinimum} caracteres.';
    }
    if (raw.length > FormLimits.passwordMaximum) {
      return 'La contraseña no puede superar los ${FormLimits.passwordMaximum} caracteres.';
    }
    return null;
  }

  static String? loginPassword(String? value) {
    final raw = value ?? '';
    if (raw.trim().isEmpty) return 'Debés completar la contraseña.';
    if (raw.length > FormLimits.passwordMaximum) {
      return 'La contraseña no puede superar los ${FormLimits.passwordMaximum} caracteres.';
    }
    return null;
  }

  static String? passwordConfirmation(String? value, String password) {
    final raw = value ?? '';
    if (raw.isEmpty) return 'Debés confirmar la contraseña.';
    return raw == password ? null : 'Las contraseñas no coinciden.';
  }

  static DateTime? parseDisplayDate(String? value) {
    final text = value?.trim() ?? '';
    if (!_displayDate.hasMatch(text)) return null;
    final parts = text.split('/').map(int.parse).toList();
    final date = DateTime(parts[2], parts[1], parts[0]);
    if (parts[2] < 1 ||
        date.year != parts[2] ||
        date.month != parts[1] ||
        date.day != parts[0]) {
      return null;
    }
    return date;
  }

  static String? birthDateText(String? value, DateTime today) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) return 'Debés completar la fecha de nacimiento.';
    final date = parseDisplayDate(text);
    if (date == null) return 'Ingresá una fecha válida (DD/MM/AAAA).';
    return birthDate(date, today);
  }

  static String? birthDate(DateTime? value, DateTime today) {
    if (value == null) return 'Debés completar la fecha de nacimiento.';
    return value.isAfter(_dateOnly(today))
        ? 'La fecha de nacimiento no puede ser posterior a hoy.'
        : null;
  }

  static DateTime _dateOnly(DateTime value) =>
      DateTime(value.year, value.month, value.day);
}
