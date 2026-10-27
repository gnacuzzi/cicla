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
