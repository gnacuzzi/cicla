import 'package:cicla_mobile/src/contraception/contraceptive_form_validators.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('normalizes method names before applying presentation rules', () {
    expect(
      ContraceptiveFormValidators.normalizeName('  Marca   A  '),
      'Marca A',
    );
    expect(
      ContraceptiveFormValidators.methodName(' ', methodCode: 'OTHER'),
      'Completá el nombre del método.',
    );
    expect(
      ContraceptiveFormValidators.methodName('', methodCode: 'PILL'),
      isNull,
    );
  });

  test('requires a selected method', () {
    expect(
      ContraceptiveFormValidators.methodCode(null),
      'Elegí un método anticonceptivo.',
    );
    expect(ContraceptiveFormValidators.methodCode('PILL'), isNull);
  });
}
