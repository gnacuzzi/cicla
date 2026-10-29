import 'package:cicla_mobile/src/analysis/analysis_form_validator.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('validates required text and maximum length for presentation', () {
    expect(
      AnalysisFormValidator.requiredText(
        '  ',
        maximum: 10,
        emptyMessage: 'Obligatorio',
      ),
      'Obligatorio',
    );
    expect(
      AnalysisFormValidator.requiredText(
        'aaaaaaaaaaa',
        maximum: 10,
        emptyMessage: 'Obligatorio',
      ),
      'No puede superar los 10 caracteres.',
    );
    expect(
      AnalysisFormValidator.requiredText(
        '  texto  ',
        maximum: 10,
        emptyMessage: 'Obligatorio',
      ),
      isNull,
    );
  });

  test('does not interpret the clinical meaning of a value', () {
    expect(
      AnalysisFormValidator.requiredText(
        'hola',
        maximum: 255,
        emptyMessage: 'Ingresá el valor.',
      ),
      isNull,
    );
  });
}
