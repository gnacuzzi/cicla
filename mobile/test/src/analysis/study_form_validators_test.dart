import 'package:cicla_mobile/src/analysis/study_form_validators.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('validates study metadata consistently', () {
    expect(StudyFormValidators.name(' '), 'Ingresá un nombre para el estudio.');
    expect(StudyFormValidators.category(null), 'Elegí el tipo de estudio.');
    expect(
      StudyFormValidators.date(
        DateTime(2026, 10, 30),
        DateTime(2026, 10, 29, 23, 30),
      ),
      'La fecha no puede ser posterior a hoy.',
    );
    expect(
      StudyFormValidators.date(
        DateTime(2026, 10, 29),
        DateTime(2026, 10, 29, 23, 30),
      ),
      isNull,
    );
  });
}
