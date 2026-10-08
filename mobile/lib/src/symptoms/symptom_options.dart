import '../api/cicla_api_client.dart';

const predefinedSymptoms = [
  'Dolor de cabeza',
  'Dolor abdominal',
  'Dolor de espalda',
  'Cansancio',
  'Hinchazón',
  'Náuseas',
  'Sensibilidad en los senos',
  'Cambios de ánimo',
];

List<String> orderedSymptomOptions(Iterable<SymptomRegistration> history) {
  final options = <String, String>{
    for (final symptom in predefinedSymptoms) symptom.toLowerCase(): symptom,
  };
  final counts = <String, int>{};
  for (final record in history) {
    final label = record.symptom.trim();
    final key = label.toLowerCase();
    if (key.isEmpty || key == 'otro') continue;
    options.putIfAbsent(key, () => label);
    counts[key] = (counts[key] ?? 0) + 1;
  }
  final originalOrder = options.keys.toList();
  final sorted = originalOrder.toList()
    ..sort((a, b) {
      final byCount = (counts[b] ?? 0).compareTo(counts[a] ?? 0);
      return byCount != 0
          ? byCount
          : originalOrder.indexOf(a).compareTo(originalOrder.indexOf(b));
    });
  return [for (final key in sorted) options[key]!, 'Otro'];
}
