import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../api/cicla_api_client.dart';
import '../calendar/cicla_date_picker.dart';
import '../theme/cicla_app_bar.dart';
import '../theme/cicla_banner.dart';
import '../theme/cicla_field_label.dart';
import '../theme/cicla_theme.dart';
import 'blood_analysis_review_screen.dart';
import 'file_size_label.dart';
import 'idempotency_key.dart';
import 'selected_pdf.dart';
import 'study_form_fields.dart';
import 'study_style.dart';

/// Type code of a blood analysis in the study type grid; other studies use
/// their category code.
const bloodAnalysisType = 'BLOOD_ANALYSIS';

/// Carga PDFs de análisis de sangre u otros estudios desde el dispositivo.
///
/// Devuelve `true` al cerrar desde la confirmación de una carga.
class BloodAnalysisUploadScreen extends StatefulWidget {
  const BloodAnalysisUploadScreen({
    super.key,
    required this.apiClient,
    this.pickPdf = pickPdfFromDevice,
    this.newKey = newIdempotencyKey,
  });

  final CiclaApiClient apiClient;
  final PdfPicker pickPdf;
  final String Function() newKey;

  @override
  State<BloodAnalysisUploadScreen> createState() =>
      _BloodAnalysisUploadScreenState();
}

class _BloodAnalysisUploadScreenState extends State<BloodAnalysisUploadScreen> {
  /// [bloodAnalysisType] or an [OtherStudyCategory] code.
  String? _type;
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
  final _name = TextEditingController();
  bool _nameEdited = false;
  bool _renameFailed = false;
  DateTime? _studyDate;
  bool _showMetadataErrors = false;
  _OtherStudyUploadAttempt? _pendingOtherUpload;

  bool get _isOtherStudy => _type != null && _type != bloodAnalysisType;

  OtherStudyCategory? get _category => _isOtherStudy
      ? OtherStudyCategory.values.firstWhere((value) => value.code == _type)
      : null;

  bool get _hasUnresolvedUpload => _pendingOtherUpload != null;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _metadataChanged() {
    _error = null;
    _canRetry = false;
    // Antes de enviar se pueden corregir los datos sin cambiar la operación.
    // Un intento enviado se conserva hasta conocer su resultado.
  }

  String? get _nameError {
    final name = _name.text.trim();
    if (name.isEmpty) return 'Ingresá un nombre para el estudio.';
    if (name.length > 255) {
      return 'El nombre no puede superar los 255 caracteres.';
    }
    return null;
  }

  void _chooseType(String type) {
    if (type == _type) return;
    setState(() {
      _type = type;
      _metadataChanged();
    });
  }

  Future<void> _chooseStudyDate() async {
    if (_hasUnresolvedUpload || _uploading) return;
    final now = DateUtils.dateOnly(DateTime.now());
    final selected = await showCiclaDatePicker(
      context,
      initialDate: _studyDate ?? now,
      firstDate: DateTime(1900),
      lastDate: now,
      title: 'Fecha del estudio',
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
          // The file name is a starting point until the patient types one.
          if (!_nameEdited) {
            _name.text = file.name.replaceFirst(
              RegExp(r'\.pdf$', caseSensitive: false),
              '',
            );
          }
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
    if (_type == null ||
        (_isOtherStudy && (_studyDate == null || _nameError != null))) {
      setState(() {
        _showMetadataErrors = true;
        _error = null;
      });
      return;
    }
    FocusScope.of(context).unfocus();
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
        var study = await widget.apiClient.uploadOtherStudy(
          bytes: attempt.bytes,
          fileName: attempt.fileName,
          idempotencyKey: attempt.idempotencyKey,
          studyDate: attempt.studyDate,
          category: attempt.category,
        );
        if (mounted) setState(() => _pendingOtherUpload = null);
        // The upload names the study after its file; apply the chosen name.
        final name = _name.text.trim();
        var renameFailed = false;
        if (name != study.name) {
          try {
            study = await widget.apiClient.updateOtherStudy(
              studyId: study.id,
              name: name,
              studyDate: attempt.studyDate,
              category: attempt.category,
            );
          } on SessionExpiredException {
            rethrow;
          } catch (_) {
            renameFailed = true;
          }
        }
        if (mounted) {
          setState(() {
            _otherUploaded = study;
            _renameFailed = renameFailed;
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
  Widget build(BuildContext context) {
    final done = _uploaded != null || _otherUploaded != null;
    return PopScope(
      canPop: !_uploading,
      child: Scaffold(
        appBar: ciclaAppBar(context, 'Cargar estudio', canGoBack: !_uploading),
        bottomNavigationBar: SafeArea(
          minimum: const EdgeInsets.fromLTRB(20, 8, 20, 16),
          child: done ? _successActions() : _submitButton(),
        ),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: SingleChildScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: done ? [_success()] : _selection(),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _submitButton() => FilledButton(
    key: const Key('upload-submit'),
    onPressed: _file == null || _picking || _uploading ? null : _upload,
    style: FilledButton.styleFrom(minimumSize: const Size(0, 56)),
    child: Text(
      _uploading
          ? 'Cargando estudio…'
          : _canRetry
          ? 'Reintentar'
          : 'Cargar estudio',
    ),
  );

  List<Widget> _selection() {
    final file = _file;
    final fieldsLocked = _picking || _uploading || _hasUnresolvedUpload;
    final showErrors = _showMetadataErrors;
    return [
      const CiclaSectionLabel('¿Qué tipo de estudio es?'),
      const SizedBox(height: CiclaSpace.sm),
      StudyTypeGrid<String>(
        options: [
          (bloodAnalysisType, StudyStyle.bloodAnalysis),
          for (final category in OtherStudyCategory.values)
            (category.code, category.style),
        ],
        selected: _type,
        keyOf: (type) => type,
        errorText: showErrors && _type == null
            ? 'Elegí el tipo de estudio.'
            : null,
        onSelect: fieldsLocked ? null : _chooseType,
      ),
      if (_type != null) ...[
        const SizedBox(height: CiclaSpace.sm),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Text(
            _isOtherStudy
                ? 'Guardamos el PDF tal como está, sin extraer ni interpretar su contenido.'
                : 'Leemos los resultados del PDF y después los revisás antes de guardarlos.',
            style: CiclaText.secondary,
          ),
        ),
      ],
      const SizedBox(height: CiclaSpace.lg),
      const CiclaSectionLabel('Documento'),
      const SizedBox(height: CiclaSpace.sm),
      if (file == null)
        _ChooseCard(onTap: fieldsLocked ? null : _choose)
      else
        _FileCard(file: file, onChange: fieldsLocked ? null : _choose),
      if (_isOtherStudy) ...[
        const SizedBox(height: CiclaSpace.lg),
        CiclaFieldLabel(
          label: 'Nombre',
          child: TextField(
            key: const Key('other-study-name'),
            controller: _name,
            enabled: !fieldsLocked,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(
              errorText: showErrors ? _nameError : null,
            ),
            onChanged: (_) => setState(() {
              _nameEdited = true;
              _metadataChanged();
            }),
          ),
        ),
        const SizedBox(height: CiclaSpace.md),
        CiclaFieldLabel(
          label: 'Fecha del estudio',
          child: StudyDateField(
            key: const Key('other-study-date'),
            date: _studyDate,
            errorText: showErrors && _studyDate == null
                ? 'Elegí la fecha del estudio.'
                : null,
            onTap: fieldsLocked ? null : _chooseStudyDate,
          ),
        ),
      ],
      if (_hasUnresolvedUpload && !_uploading) ...[
        const SizedBox(height: CiclaSpace.md),
        const CiclaBanner(
          key: Key('upload-unresolved'),
          message: 'No pudimos confirmar si el estudio se guardó. Reintentá con estos mismos datos para verificar la carga sin duplicarla.',
        ),
      ],
      if (_error != null) ...[
        const SizedBox(height: CiclaSpace.md),
        CiclaBanner(
          key: const Key('upload-error'),
          message: _error!,
          tone: CiclaBannerTone.error,
        ),
      ],
    ];
  }

  Widget _success() {
    final other = _otherUploaded;
    final style = other?.style ?? StudyStyle.bloodAnalysis;
    return Container(
      key: const Key('upload-success'),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: CiclaColors.surface,
        borderRadius: BorderRadius.circular(CiclaRadius.lg),
        boxShadow: CiclaShadows.card,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              StudyIcon(style, size: 52),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Guardamos tu estudio',
                      style: Theme.of(context).textTheme.titleLarge
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    Text(
                      other?.name ?? _uploaded!.document.fileName,
                      style: CiclaText.secondary,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: CiclaSpace.md),
          Text(
            other != null ? 'El PDF quedó guardado en tu cuenta.' : 'Todavía falta revisarlo. Va a aparecer en tus estudios cuando confirmes los resultados.',
            style: CiclaText.body,
          ),
          if (_renameFailed) ...[
            const SizedBox(height: CiclaSpace.sm),
            const CiclaBanner(
              key: Key('upload-rename-failed'),
              message: 'No pudimos guardar el nombre que elegiste. Podés cambiarlo desde el detalle del estudio.',
            ),
          ],
        ],
      ),
    );
  }

  Widget _successActions() => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (_uploaded != null) ...[
        FilledButton(
          key: const Key('review-uploaded-analysis'),
          onPressed: _review,
          style: FilledButton.styleFrom(minimumSize: const Size(0, 56)),
          child: const Text('Revisar resultados'),
        ),
        const SizedBox(height: CiclaSpace.xs),
        TextButton(
          onPressed: () => Navigator.of(context).pop(true),
          style: TextButton.styleFrom(
            foregroundColor: CiclaColors.primaryStrong,
            minimumSize: const Size(0, 48),
          ),
          child: const Text('Volver a estudios'),
        ),
      ] else
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          style: FilledButton.styleFrom(minimumSize: const Size(0, 56)),
          child: const Text('Volver a estudios'),
        ),
    ],
  );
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

class _ChooseCard extends StatelessWidget {
  const _ChooseCard({required this.onTap});

  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: CiclaColors.surfaceSoft,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(CiclaRadius.md),
      side: const BorderSide(color: CiclaColors.borderStrong, width: 1.5),
    ),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      key: const Key('upload-choose'),
      onTap: onTap,
      child: const Padding(
        padding: EdgeInsets.symmetric(horizontal: 16, vertical: 22),
        child: Column(
          children: [
            Icon(
              Icons.upload_file_rounded,
              color: CiclaColors.primaryStrong,
              size: 28,
            ),
            SizedBox(height: CiclaSpace.xs),
            Text(
              'Elegir PDF',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: CiclaColors.primaryStrong,
              ),
            ),
            SizedBox(height: 2),
            Text('Hasta 10 MB', style: CiclaText.secondary),
          ],
        ),
      ),
    ),
  );
}

class _FileCard extends StatelessWidget {
  const _FileCard({required this.file, required this.onChange});

  final SelectedPdf file;
  final VoidCallback? onChange;

  @override
  Widget build(BuildContext context) {
    final size = file.sizeBytes;
    return Container(
      key: const Key('upload-file'),
      padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
      decoration: BoxDecoration(
        color: CiclaColors.surface,
        borderRadius: BorderRadius.circular(CiclaRadius.md),
        boxShadow: CiclaShadows.card,
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: CiclaColors.surfaceSoft,
              borderRadius: BorderRadius.circular(CiclaRadius.sm),
            ),
            child: const Icon(
              Icons.picture_as_pdf_outlined,
              size: 20,
              color: CiclaColors.primaryStrong,
            ),
          ),
          const SizedBox(width: CiclaSpace.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  file.name,
                  overflow: TextOverflow.ellipsis,
                  style: CiclaText.label.copyWith(fontWeight: FontWeight.w700),
                ),
                if (size != null)
                  Text(
                    fileSizeLabel(size),
                    style: CiclaText.secondary.copyWith(fontSize: 12),
                  ),
              ],
            ),
          ),
          TextButton(
            key: const Key('upload-change'),
            onPressed: onChange,
            style: TextButton.styleFrom(
              foregroundColor: CiclaColors.primaryStrong,
            ),
            child: const Text('Cambiar'),
          ),
        ],
      ),
    );
  }
}
