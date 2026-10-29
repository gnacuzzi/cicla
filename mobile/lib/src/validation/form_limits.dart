/// Copia para validación de UX de los límites publicados por el contrato del backend.
/// El backend continúa siendo la autoridad y vuelve a validar todos estos valores.
abstract final class FormLimits {
  static const personName = 100;
  static const email = 254;
  static const passwordMinimum = 8;
  static const passwordMaximum = 128;
  static const contraceptiveMethodName = 100;
  static const studyName = 255;
  static const analysisResultName = 255;
  static const analysisResultValue = 255;
  static const analysisUnit = 100;
  static const analysisRangeText = 500;
  static const analysisDocumentBytes = 10 * 1024 * 1024;
}
