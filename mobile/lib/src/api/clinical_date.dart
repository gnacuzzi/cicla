// DateTime.parse normalizes impossible dates such as February 30. Clinical
// dates must preserve the exact calendar day supplied by the source.
DateTime parseClinicalDate(String value) {
  final date = DateTime.tryParse(value);
  if (date == null || date.toIso8601String().split('T').first != value) {
    throw const FormatException('La fecha clínica no es válida.');
  }
  return date;
}
