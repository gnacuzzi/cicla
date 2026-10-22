import '../api/cicla_api_client.dart';

const duplicateSymptomMessage = 'Ya registraste este síntoma para ese día.';

String _symptomKey(String text) =>
    text.trim().replaceAll(RegExp(r'\s+', unicode: true), ' ').toLowerCase();

String? validateUniqueSymptom(
  String text,
  Iterable<SymptomRegistration> history,
  String date, {
  int? excludedId,
}) {
  final key = _symptomKey(text);
  return history.any(
        (record) =>
            record.id != excludedId &&
            record.date == date &&
            _symptomKey(record.symptom) == key,
      )
      ? duplicateSymptomMessage
      : null;
}
