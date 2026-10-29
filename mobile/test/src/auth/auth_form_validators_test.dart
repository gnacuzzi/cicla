import 'package:cicla_mobile/src/auth/auth_form_validators.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('shares name and email validation across authentication forms', () {
    expect(
      AuthFormValidators.name(' ', fieldName: 'nombre'),
      'Debés completar el nombre.',
    );
    expect(
      AuthFormValidators.email('a..b@example.com'),
      'Ingresá un email válido.',
    );
    expect(AuthFormValidators.email(' ANA@EXAMPLE.COM '), isNull);
  });

  test('keeps registration and login password policies distinct', () {
    expect(
      AuthFormValidators.registrationPassword('short'),
      'La contraseña debe tener al menos 8 caracteres.',
    );
    expect(AuthFormValidators.loginPassword('short'), isNull);
    expect(
      AuthFormValidators.passwordConfirmation('otra', 'secreto-seguro'),
      'Las contraseñas no coinciden.',
    );
  });

  test('parses and validates the displayed birth date', () {
    final today = DateTime(2026, 10, 29);
    expect(AuthFormValidators.parseDisplayDate('31/02/2000'), isNull);
    expect(
      AuthFormValidators.birthDateText('30/10/2026', today),
      'La fecha de nacimiento no puede ser posterior a hoy.',
    );
    expect(AuthFormValidators.birthDateText('29/10/2026', today), isNull);
  });
}
