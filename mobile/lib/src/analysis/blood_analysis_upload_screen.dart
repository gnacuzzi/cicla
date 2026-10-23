import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../api/cicla_api_client.dart';
import '../calendar/calendar_dates.dart';
import '../calendar/cicla_date_picker.dart';
import 'study_category_style.dart';
import '../theme/cicla_theme.dart';
import 'blood_analysis_review_screen.dart';
import 'file_size_label.dart';
import 'idempotency_key.dart';
import 'selected_pdf.dart';

/// Carga PDFs de análisis de sangre u otros estudios desde el dispositivo.
///
/// Devuelve `true` al cerrar desde la confirmación de una carga.
class BloodAnalysisUploadScreen extends StatefulWidget {
  const BloodAnalysisUploadScreen({
    super.key,
    required this.apiClient,
    this.isOtherStudy = false,
    this.pickPdf = pickPdfFromDevice,
    this.newKey = newIdempotencyKey,
  });

  final CiclaApiClient apiClient;
  final bool isOtherStudy;
  final PdfPicker pickPdf;
  final String Function() newKey;

  @override
  State<BloodAnalysisUploadScreen> createState() =>
      _BloodAnalysisUploadScreenState();
}

class _BloodAnalysisUploadScreenState extends State<BloodAnalysisUploadScreen> {
  bool get _isOtherStudy => widget.isOtherStudy;
  SelectedPdf? _file;
  Uint8List? _bytes;

  /// Se genera al elegir el archivo y se conserva en cada reintento de ese archivo.
  String? _idempotencyKey;
  bool _picking = false;
  bool _uploading = false;
  String? _error;
  bool _canRetry = false;
  BloodAnalysis? _uploaded;
  OtherStudy? _otherUploaded;
  DateTime? _studyDate;
  OtherStudyCategory? _category;
  bool _showMetadataErrors = false;
  _OtherStudyUploadAttempt? _pendingOtherUpload;

  bool get _hasUnresolvedUpload => _pendingOtherUpload != null;

  void _metadataChanged() {
    _error = null;
    _canRetry = false;
    // Antes de enviar se pueden corregir los datos sin cambiar la operación.
    // Un intento enviado se conserva hasta conocer su resultado.
  }

  Future<void> _chooseStudyDate() async {
    if (_hasUnresolvedUpload || _uploading) return;
    final now = DateUtils.dateOnly(DateTime.now());
    final selected = await showDialog<DateTime>(
      context: context,
      builder: (_) => CiclaDatePicker(
        initialDate: _studyDate ?? now,
        firstDate: DateTime(1900),
        lastDate: now,
        title: 'FECHA DEL ESTUDIO',
        showDuration: false,
        allowYearSelection: true,
      ),
    );
    if (!mounted || selected == null || selected == _studyDate) return;
    setState(() {
      _studyDate = selected;
      _metadataChanged();
    });
  }

  Future<void> _choose() async {
    if (_hasUnresolvedUpload || _uploading) return;
    setState(() => _picking = true);
    try {
      final file = await widget.pickPdf();
      if (!mounted || file == null) return;
      if (!file.hasPdfExtension) {
        _showFileError('El archivo debe ser un PDF.');
      } else if (file.exceedsLimit) {
        _showFileError('El PDF no puede superar los 10 MB.');
      } else {
        setState(() {
          _file = file;
          _bytes = null;
          _idempotencyKey = widget.newKey();
          _error = null;
          _canRetry = false;
        });
      }
    } catch (_) {
      if (mounted) _showFileError('No pudimos abrir el archivo. Elegí otro.');
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  void _showFileError(String message) {
    setState(() {
      _file = null;
      _bytes = null;
      _idempotencyKey = null;
      _pendingOtherUpload = null;
      _error = message;
      _canRetry = false;
    });
  }

  Future<void> _upload() async {
    final file = _file;
    final key = _idempotencyKey;
    if (file == null || key == null || _uploading) return;
    if (_isOtherStudy && (_studyDate == null || _category == null)) {
      setState(() {
        _showMetadataErrors = true;
        _error = null;
      });
      return;
    }
    setState(() {
      _uploading = true;
      _error = null;
    });
    try {
      final bytes = _bytes ??= await file.readBytes();
      if (bytes.length > maxAnalysisDocumentBytes) {
        _showFileError('El PDF no puede superar los 10 MB.');
        return;
      }
      if (_isOtherStudy) {
        final attempt = _pendingOtherUpload ??= _OtherStudyUploadAttempt(
          bytes: bytes,
          fileName: file.name,
          idempotencyKey: key,
          studyDate: _studyDate!,
          category: _category!,
        );
        final study = await widget.apiClient.uploadOtherStudy(
          bytes: attempt.bytes,
          fileName: attempt.fileName,
          idempotencyKey: attempt.idempotencyKey,
          studyDate: attempt.studyDate,
          category: attempt.category,
        );
        if (mounted) {
          setState(() {
            _otherUploaded = study;
            _pendingOtherUpload = null;
          });
        }
      } else {
        final analysis = await widget.apiClient.uploadBloodAnalysis(
          bytes: bytes,
          fileName: file.name,
          idempotencyKey: key,
        );
        if (mounted) setState(() => _uploaded = analysis);
      }
    } on SessionExpiredException {
      // La app vuelve al inicio de sesión; no hay nada que mostrar acá.
    } on AnalysisUploadException catch (error) {
      if (!mounted) return;
      if (error.retryable) {
        setState(() {
          _error = error.message;
          _canRetry = true;
        });
      } else {
        _showFileError(error.message);
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = 'No pudimos cargar el estudio. Intentá de nuevo.';
          _canRetry = true;
        });
      }
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _review() async {
    final analysis = _uploaded;
    if (analysis == null) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => BloodAnalysisReviewScreen(
          apiClient: widget.apiClient,
          analysis: analysis,
        ),
      ),
    );
    if (!mounted) return;
    try {
      final updated = await widget.apiClient.getBloodAnalysis(analysis.id);
      if (mounted) setState(() => _uploaded = updated);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'No pudimos actualizar el estudio. Intentá de nuevo.',
            ),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_uploading,
    child: Scaffold(
      appBar: AppBar(
        title: Text(
          _isOtherStudy ? 'Cargar otro estudio' : 'Cargar estudio',
          style: editorialStyle.copyWith(fontSize: 24),
        ),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: ListView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.fromLTRB(24, 12, 24, 32),
              children: _uploaded == null && _otherUploaded == null
                  ? _selection()
                  : _success(),
            ),
          ),
        ),
      ),
    ),
  );

  List<Widget> _selection() {
    final file = _file;
    final busy = _picking || _uploading;
    final fieldsLocked = busy || _hasUnresolvedUpload;
    return [
      Text(
        _isOtherStudy
            ? 'Elegí el PDF de tu estudio. Lo guardamos tal como está, sin extraer ni interpretar su contenido.'
            : 'Elegí el PDF que te entregó el laboratorio. Lo guardamos tal como está '
                  'y después vas a poder revisar los resultados antes de confirmarlos.',
        style: TextStyle(height: 1.6, color: CiclaColors.muted),
      ),
      const SizedBox(height: 24),
      if (file == null)
        FilledButton.icon(
          key: const Key('upload-choose'),
          onPressed: fieldsLocked ? null : _choose,
          icon: const Icon(Icons.upload_file_rounded),
          label: const Text('Elegir PDF'),
        )
      else ...[
        _FileCard(file: file),
        const SizedBox(height: 12),
        OutlinedButton(
          onPressed: fieldsLocked ? null : _choose,
          child: const Text('Elegir otro archivo'),
        ),
        const SizedBox(height: 24),
      ],
      if (_isOtherStudy && file != null) ...[
        Text('Fecha del estudio', style: editorialStyle.copyWith(fontSize: 20)),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          key: const Key('other-study-date'),
          onPressed: fieldsLocked ? null : _chooseStudyDate,
          icon: const Icon(Icons.calendar_today_outlined),
          label: Text(
            _studyDate == null ? 'Elegir fecha' : shortDateLabel(_studyDate!),
          ),
        ),
        if (_showMetadataErrors && _studyDate == null) ...[
          const SizedBox(height: 6),
          const Text(
            'Elegí la fecha del estudio.',
            key: Key('other-study-date-error'),
            style: TextStyle(color: CiclaColors.error),
          ),
        ],
        const SizedBox(height: 16),
        DropdownButtonFormField<OtherStudyCategory>(
          key: const Key('other-study-category'),
          initialValue: _category,
          isExpanded: true,
          decoration: InputDecoration(
            labelText: 'Categoría',
            errorText: _showMetadataErrors && _category == null
                ? 'Seleccioná una categoría.'
                : null,
          ),
          items: [
            for (final category in OtherStudyCategory.values)
              DropdownMenuItem(
                value: category,
                child: Row(
                  children: [
                    Icon(category.icon, size: 22, color: CiclaColors.primary),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        category.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
          ],
          onChanged: fieldsLocked
              ? null
              : (category) {
                  if (category == _category) return;
                  setState(() {
                    _category = category;
                    _metadataChanged();
                  });
                },
        ),
        const SizedBox(height: 24),
      ],
      if (_hasUnresolvedUpload && !_uploading) ...[
        const Text(
          'No pudimos confirmar si el estudio se guardó. Reintentá con estos mismos datos para verificar la carga sin duplicarla.',
          key: Key('upload-unresolved'),
          style: TextStyle(height: 1.5, color: CiclaColors.muted),
        ),
        const SizedBox(height: 12),
      ],
      if (_error != null) ...[
        Text(
          _error!,
          key: const Key('upload-error'),
          style: const TextStyle(color: CiclaColors.error, height: 1.5),
        ),
        const SizedBox(height: 16),
      ],
      if (_uploading)
        const Padding(
          padding: EdgeInsets.all(16),
          child: Column(
            children: [
              CircularProgressIndicator(),
              SizedBox(height: 12),
              Text('Cargando estudio…'),
            ],
          ),
        )
      else if (file != null) ...[
        FilledButton(
          key: const Key('upload-submit'),
          onPressed: busy ? null : _upload,
          child: Text(_canRetry ? 'Reintentar' : 'Cargar estudio'),
        ),
      ],
    ];
  }

  List<Widget> _success() => [
    Container(
      key: const Key('upload-success'),
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: CiclaColors.softRose,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.check_circle_rounded,
            color: CiclaColors.success,
            size: 30,
          ),
          const SizedBox(height: 16),
          Text(
            'Guardamos tu estudio',
            style: editorialStyle.copyWith(fontSize: 23),
          ),
          const SizedBox(height: 8),
          Text(_otherUploaded?.name ?? _uploaded!.document.fileName),
          if (_otherUploaded case final study?) ...[
            if (study.studyDate != null) Text(shortDateLabel(study.studyDate!)),
            if (study.category != null)
              Row(
                children: [
                  Icon(
                    study.category!.icon,
                    size: 20,
                    color: CiclaColors.primary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(child: Text(study.category!.label)),
                ],
              ),
          ],
          const SizedBox(height: 8),
          Text(
            _isOtherStudy
                ? 'El PDF quedó guardado en tu cuenta.'
                : 'Todavía falta revisarlo. Va a aparecer en tu historial cuando '
                      'confirmes los resultados.',
            style: TextStyle(height: 1.6, color: CiclaColors.muted),
          ),
        ],
      ),
    ),
    const SizedBox(height: 20),
    if (!_isOtherStudy)
      FilledButton(
        key: const Key('review-uploaded-analysis'),
        onPressed: _review,
        child: const Text('Revisar resultados'),
      ),
    const SizedBox(height: 12),
    OutlinedButton(
      onPressed: () => Navigator.of(context).pop(true),
      child: const Text('Volver a estudios'),
    ),
  ];
}

/// Datos inmutables de una carga cuyo resultado todavía no se conoce.
class _OtherStudyUploadAttempt {
  const _OtherStudyUploadAttempt({
    required this.bytes,
    required this.fileName,
    required this.idempotencyKey,
    required this.studyDate,
    required this.category,
  });

  final Uint8List bytes;
  final String fileName;
  final String idempotencyKey;
  final DateTime studyDate;
  final OtherStudyCategory category;
}

class _FileCard extends StatelessWidget {
  const _FileCard({required this.file});

  final SelectedPdf file;

  @override
  Widget build(BuildContext context) {
    final size = file.sizeBytes;
    return Container(
      key: const Key('upload-file'),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: CiclaColors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: CiclaColors.border),
      ),
      child: Row(
        children: [
          const Icon(Icons.picture_as_pdf_outlined, color: CiclaColors.primary),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(file.name, overflow: TextOverflow.ellipsis),
                if (size != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    fileSizeLabel(size),
                    style: const TextStyle(
                      fontSize: 12,
                      color: CiclaColors.muted,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
