import '../api/cicla_api_client.dart';

const duplicateSymptomMessage = 'Ya registraste este síntoma para ese día.';

/// Compares symptoms ignoring case and repeated spaces.
String normalizeSymptom(String text) =>
    text.trim().replaceAll(RegExp(r'\s+', unicode: true), ' ').toLowerCase();

String? validateUniqueSymptom(
  String text,
  Iterable<SymptomRegistration> history,
  String date, {
  int? excludedId,
}) {
  final key = normalizeSymptom(text);
  return history.any(
        (record) =>
            record.id != excludedId &&
            record.date == date &&
            normalizeSymptom(record.symptom) == key,
      )
      ? duplicateSymptomMessage
      : null;
}
