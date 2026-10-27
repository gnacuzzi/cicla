const monthNames = [
  'enero',
  'febrero',
  'marzo',
  'abril',
  'mayo',
  'junio',
  'julio',
  'agosto',
  'septiembre',
  'octubre',
  'noviembre',
  'diciembre',
];

const weekdayNames = [
  'lunes',
  'martes',
  'miércoles',
  'jueves',
  'viernes',
  'sábado',
  'domingo',
];

String dateLabel(DateTime date) =>
    '${date.day} de ${monthNames[date.month - 1]} de ${date.year}';

String dateKey(DateTime date) =>
    '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

String shortDateLabel(DateTime date) =>
    '${date.day} ${monthNames[date.month - 1].substring(0, 3)} ${date.year}';

/// "26 – 30 de octubre", "28 de septiembre – 2 de octubre"; the year is
/// added when the range crosses years or [withYear] is set.
String rangeLabel(DateTime start, DateTime end, {bool withYear = false}) {
  final crossesYear = start.year != end.year;
  final endLabel =
      '${end.day} de ${monthNames[end.month - 1]}${withYear || crossesYear ? ' de ${end.year}' : ''}';
  if (start.year == end.year && start.month == end.month) {
    return start.day == end.day ? endLabel : '${start.day} – $endLabel';
  }
  final startLabel =
      '${start.day} de ${monthNames[start.month - 1]}${crossesYear ? ' de ${start.year}' : ''}';
  return '$startLabel – $endLabel';
}
