import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

import '../validation/form_limits.dart';

/// Límite del contrato para el PDF de un análisis.
const maxAnalysisDocumentBytes = FormLimits.analysisDocumentBytes;

/// PDF elegido por la paciente. El contenido se lee recién al subirlo.
class SelectedPdf {
  const SelectedPdf({
    required this.name,
    required this.sizeBytes,
    required this.readBytes,
  });

  final String name;

  /// `null` si el sistema no informó el tamaño sin leer el archivo.
  final int? sizeBytes;
  final Future<Uint8List> Function() readBytes;

  bool get hasPdfExtension => name.toLowerCase().endsWith('.pdf');

  bool get exceedsLimit => (sizeBytes ?? 0) > maxAnalysisDocumentBytes;
}

typedef PdfPicker = Future<SelectedPdf?> Function();

/// Abre el selector de documentos del sistema filtrando PDFs. Devuelve `null` si se cancela.
Future<SelectedPdf?> pickPdfFromDevice() async {
  final file = await FilePicker.pickFile(
    type: FileType.custom,
    allowedExtensions: const ['pdf'],
  );
  if (file == null) return null;
  return SelectedPdf(
    name: file.name,
    sizeBytes: file.lengthSync() ?? await file.length(),
    readBytes: file.readAsBytes,
  );
}
