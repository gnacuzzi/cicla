import 'package:flutter/material.dart';

import '../api/cicla_api_client.dart';
import '../calendar/cicla_date_picker.dart';
import '../calendar/calendar_dates.dart';
import '../theme/cicla_action_dialog.dart';
import '../theme/cicla_app_bar.dart';
import '../theme/cicla_banner.dart';
import '../theme/cicla_theme.dart';
import '../validation/form_limits.dart';
import 'analysis_form_validator.dart';
import 'blood_analysis_detail_screen.dart';
import 'blood_analysis_document_screen.dart';
import 'file_size_label.dart';
import 'study_style.dart';

/// Revisión editable del borrador extraído. Confirmarlo corresponde a SCRUM-44.
class BloodAnalysisReviewScreen extends StatefulWidget {
  const BloodAnalysisReviewScreen({
    super.key,
    required this.apiClient,
    required this.analysis,
    this.startEditing = false,
  });

  final CiclaApiClient apiClient;
  final BloodAnalysis analysis;
  final bool startEditing;

  @override
  State<BloodAnalysisReviewScreen> createState() =>
      _BloodAnalysisReviewScreenState();
}

class _BloodAnalysisReviewScreenState extends State<BloodAnalysisReviewScreen> {
  late BloodAnalysis _analysis;
  late DateTime? _analysisDate;
  late List<_EditableResult> _results;
  GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  int _nextNewResultId = 0;
  late bool _editing;
  bool _saving = false;
  String? _error;
  Map<String, String> _serverFieldErrors = {};

  @override
  void initState() {
    super.initState();
    _replaceAnalysis(widget.analysis);
    _editing = widget.startEditing;
  }

  bool get _isConfirmed => _analysis.status == 'CONFIRMED';

  bool get _isConfirmedEditRoute => widget.startEditing && _isConfirmed;

  void _replaceAnalysis(BloodAnalysis analysis) {
    _analysis = analysis;
    _analysisDate = analysis.date;
    _results = analysis.results.map(_EditableResult.fromResult).toList();
  }

  void _openDocument() {
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => BloodAnalysisDocumentScreen(
          apiClient: widget.apiClient,
          analysisId: _analysis.id,
          fileName: _analysis.document.fileName,
        ),
      ),
    );
  }

  Future<void> _chooseDate() async {
    final today = DateUtils.dateOnly(DateTime.now());
    final selected = await showCiclaDatePicker(
      context,
      initialDate: _analysisDate == null || _analysisDate!.isAfter(today)
          ? today
          : _analysisDate!,
      firstDate: DateTime(1900),
      lastDate: today,
      title: 'Fecha del análisis',
    );
    if (selected != null && mounted) {
      setState(() {
        _analysisDate = selected;
        _serverFieldErrors.remove('analysisDate');
      });
    }
  }

  void _addResult() {
    setState(() {
      _serverFieldErrors = {};
      _results.add(_EditableResult.empty(_nextNewResultId++));
    });
  }

  void _removeResult(_EditableResult result) {
    setState(() {
      _serverFieldErrors = {};
      _results.remove(result);
    });
  }

  Future<void> _confirmRemoveResult(_EditableResult result) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => _DecisionDialog(
        title: '¿Eliminar resultado?',
        message: _isConfirmed
            ? 'Este resultado dejará de formar parte del estudio cuando guardes los cambios.'
            : 'Este resultado dejará de formar parte del borrador cuando guardes los cambios.',
        actionLabel: 'Eliminar',
        icon: Icons.delete_outline_rounded,
        destructive: true,
        closeKey: const Key('cancel-remove-analysis-result'),
        actionKey: const Key('confirm-remove-analysis-result'),
        onClose: () => Navigator.of(dialogContext).pop(false),
        onAction: () => Navigator.of(dialogContext).pop(true),
      ),
    );
    if (confirmed == true && mounted) _removeResult(result);
  }

  void _startEditing() {
    setState(() {
      _formKey = GlobalKey<FormState>();
      _replaceAnalysis(_analysis);
      _editing = true;
      _error = null;
      _serverFieldErrors = {};
    });
  }

  void _cancelEditing() {
    if (_isConfirmedEditRoute) {
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      _replaceAnalysis(_analysis);
      _editing = false;
      _error = null;
      _serverFieldErrors = {};
    });
  }

  Future<void> _save() async {
    if (_saving) return;
    if (!(_formKey.currentState?.validate() ?? false)) {
      setState(
        () => _error = 'No pudimos guardar porque hay campos incompletos o con un formato inválido.',
      );
      return;
    }
    if (_isConfirmed) {
      final validationError = _confirmedEditError();
      if (validationError != null) {
        setState(() => _error = validationError);
        return;
      }
    }
    setState(() {
      _saving = true;
      _error = null;
      _serverFieldErrors = {};
    });
    try {
      final results = _results.map((result) => result.toUpdate()).toList();
      final updated = _isConfirmed
          ? await widget.apiClient.updateConfirmedBloodAnalysis(
              analysisId: _analysis.id,
              analysisDate: _analysisDate!,
              results: results,
            )
          : await widget.apiClient.updatePendingBloodAnalysis(
              analysisId: _analysis.id,
              analysisDate: _analysisDate,
              results: results,
            );
      if (!mounted) return;
      if (_isConfirmedEditRoute) {
        Navigator.of(context).pop(updated);
        return;
      }
      setState(() {
        _replaceAnalysis(updated);
        _editing = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Guardamos tus correcciones.')),
      );
    } on BloodAnalysisApiException catch (error) {
      if (mounted) {
        setState(() {
          _serverFieldErrors = error.fieldErrors;
          _error = error.message;
        });
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _formKey.currentState?.validate();
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = 'No pudimos guardar los cambios. Intentá de nuevo.';
        });
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  String? _confirmedEditError() {
    if (_analysisDate == null) {
      return 'Ingresá la fecha del análisis antes de guardar.';
    }
    if (_results.isEmpty) {
      return 'Agregá al menos un resultado antes de guardar.';
    }
    return null;
  }

  String? _confirmationError() {
    if (_analysisDate == null) {
      return 'Agregá la fecha del análisis antes de confirmar.';
    }
    if (_results.isEmpty) {
      return 'Agregá al menos un resultado antes de confirmar.';
    }
    if (_results.any(
      (result) =>
          !_hasText(result.name) &&
          !_hasText(result.value) &&
          !_hasText(result.unit) &&
          !_hasText(result.rangeText),
    )) {
      return 'Hay un resultado vacío. Completalo o eliminalo antes de confirmar.';
    }
    if (_results.any(
      (result) => !_hasText(result.name) || !_hasText(result.value),
    )) {
      return 'Completá la denominación y el valor de todos los resultados antes de confirmar.';
    }
    return null;
  }

  Future<void> _requestConfirmation() async {
    if (_saving) return;
    final validationError = _confirmationError();
    if (validationError != null) {
      setState(() => _error = validationError);
      return;
    }
    final accepted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => _DecisionDialog(
        title: '¿Confirmar análisis?',
        message: 'El estudio se agregará a tu historial. Podrás corregir sus datos más adelante desde el detalle.',
        actionLabel: 'Confirmar',
        icon: Icons.fact_check_outlined,
        closeKey: const Key('cancel-analysis-confirmation'),
        actionKey: const Key('confirm-analysis'),
        onClose: () => Navigator.of(dialogContext).pop(false),
        onAction: () => Navigator.of(dialogContext).pop(true),
      ),
    );
    if (accepted == true && mounted) await _confirm();
  }

  Future<void> _confirm() async {
    setState(() {
      _saving = true;
      _error = null;
      _serverFieldErrors = {};
    });
    try {
      final confirmed = await widget.apiClient.confirmBloodAnalysis(
        analysisId: _analysis.id,
        analysisDate: _analysisDate!,
        results: _results.map((result) => result.toUpdate()).toList(),
      );
      if (!mounted) return;
      Navigator.of(context).pushReplacement<void, void>(
        MaterialPageRoute(
          builder: (_) => BloodAnalysisDetailScreen(
            apiClient: widget.apiClient,
            analysisId: confirmed.id,
          ),
        ),
      );
    } on BloodAnalysisApiException catch (error) {
      if (mounted) {
        setState(() {
          _formKey = GlobalKey<FormState>();
          _editing = true;
          _serverFieldErrors = error.fieldErrors;
          _error = error.message;
        });
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _formKey.currentState?.validate();
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = 'No pudimos confirmar el estudio. Intentá de nuevo.';
        });
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_saving && (!_editing || _isConfirmedEditRoute),
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop && _editing && !_saving) _cancelEditing();
    },
    child: Scaffold(
      appBar: ciclaAppBar(
        context,
        _editing ? 'Editar análisis' : 'Revisar análisis',
        canGoBack: !_saving,
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Form(
              key: _formKey,
              child: ListView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
                children: [
                  _ReviewSummary(analysis: _analysis),
                  const SizedBox(height: CiclaSpace.sm),
                  _DocumentAndDate(
                    analysis: _analysis,
                    date: _analysisDate,
                    issues: _analysis.extractionIssues
                        .where((issue) => issue.field == 'analysisDate')
                        .toList(),
                    onOpenDocument: _openDocument,
                    onChooseDate: _editing && !_saving ? _chooseDate : null,
                    onClearDate:
                        _editing && _analysisDate != null && !_isConfirmed
                        ? () => setState(() => _analysisDate = null)
                        : null,
                  ),
                  const SizedBox(height: 18),
                  StudySectionTitle('Resultados · ${_results.length}'),
                  const SizedBox(height: 10),
                  if (_results.isEmpty)
                    const _NoResults()
                  else
                    for (var index = 0; index < _results.length; index++) ...[
                      if (_editing)
                        _EditableResultCard(
                          key: ValueKey(
                            'edit-result-${_results[index].editorKey}',
                          ),
                          result: _results[index],
                          index: index,
                          issues: _issuesFor(_results[index]),
                          serverFieldErrors: _serverFieldErrors,
                          onFieldChanged: (field) {
                            final path = 'results[$index].$field';
                            if (_serverFieldErrors.containsKey(path)) {
                              setState(() => _serverFieldErrors.remove(path));
                            }
                          },
                          onRemove: () => _confirmRemoveResult(_results[index]),
                        )
                      else
                        _ResultCard(
                          key: ValueKey(
                            'review-result-${_results[index].editorKey}',
                          ),
                          result: _results[index],
                          issues: _issuesFor(_results[index]),
                        ),
                      const SizedBox(height: 12),
                    ],
                  if (_editing)
                    OutlinedButton.icon(
                      key: const Key('add-analysis-result'),
                      onPressed: _saving ? null : _addResult,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: CiclaColors.primaryStrong,
                        minimumSize: const Size(0, 48),
                        side: const BorderSide(
                          color: CiclaColors.borderStrong,
                          width: 1.5,
                        ),
                        shape: const StadiumBorder(),
                      ),
                      icon: const Icon(Icons.add_rounded),
                      label: const Text('Agregar resultado'),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
      bottomNavigationBar: _ReviewActions(
        editing: _editing,
        saving: _saving,
        error: _error,
        onEdit: _startEditing,
        onCancel: _cancelEditing,
        onSave: _save,
        onConfirm: _requestConfirmation,
        canConfirm: !_isConfirmed,
      ),
    ),
  );

  List<BloodAnalysisExtractionIssue> _issuesFor(_EditableResult result) =>
      _analysis.extractionIssues
          .where((issue) => issue.resultId == result.id)
          .toList();
}

class _EditableResult {
  _EditableResult({
    required this.id,
    required this.name,
    required this.value,
    required this.unit,
    required this.rangeText,
    required this.editorKey,
    required this.valueType,
  });

  factory _EditableResult.fromResult(BloodAnalysisResult result) =>
      _EditableResult(
        id: result.id,
        name: result.originalName ?? '',
        value: result.value ?? '',
        unit: result.unit ?? '',
        rangeText: _referenceRangeText(result.referenceRange),
        editorKey: '${result.id}',
        valueType: result.valueType,
      );

  factory _EditableResult.empty(int localId) => _EditableResult(
    id: null,
    name: '',
    value: '',
    unit: '',
    rangeText: '',
    editorKey: 'new-$localId',
    valueType: null,
  );

  final int? id;
  String name;
  String value;
  String unit;
  String rangeText;
  final String editorKey;
  final String? valueType;

  BloodAnalysisResultUpdate toUpdate() {
    final range = _hasText(rangeText)
        ? BloodAnalysisReferenceRange(
            minimum: null,
            maximum: null,
            originalText: _textOrNull(rangeText),
          )
        : null;
    return BloodAnalysisResultUpdate(
      id: id,
      originalName: _textOrNull(name),
      value: _textOrNull(value),
      valueType: valueType,
      unit: _textOrNull(unit),
      referenceRange: range,
      classification: 'UNCLASSIFIED',
    );
  }
}

class _ReviewSummary extends StatelessWidget {
  const _ReviewSummary({required this.analysis});

  final BloodAnalysis analysis;

  @override
  Widget build(BuildContext context) {
    final confirmed = analysis.status == 'CONFIRMED';
    final failed = analysis.extractionStatus == 'FAILED';
    final hasIssues = analysis.extractionIssues.isNotEmpty;
    return Container(
      key: const Key('analysis-review-summary'),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: CiclaColors.surfaceSoft,
        borderRadius: BorderRadius.circular(CiclaRadius.md),
        border: Border.all(color: CiclaColors.borderStrong),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            failed ? Icons.document_scanner_outlined : Icons.info_outline,
            size: 20,
            color: CiclaColors.primaryStrong,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  confirmed
                      ? 'Corregí los datos del estudio'
                      : 'Corregí la extracción',
                  style: CiclaText.label.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 2),
                Text(
                  confirmed
                      ? 'Los cambios se aplicarán a los datos estructurados. El documento original se conservará sin modificaciones.'
                      : failed
                      ? 'No pudimos extraer resultados automáticamente. Podés registrarlos usando el documento original.'
                      : hasIssues
                      ? 'Algunos datos necesitan que los revises en el documento.'
                      : 'Compará los datos con el documento y corregí lo que necesites.',
                  style: CiclaText.secondary,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// White card with the original PDF and the analysis date.
class _DocumentAndDate extends StatelessWidget {
  const _DocumentAndDate({
    required this.analysis,
    required this.date,
    required this.issues,
    required this.onOpenDocument,
    required this.onChooseDate,
    required this.onClearDate,
  });

  final BloodAnalysis analysis;
  final DateTime? date;
  final List<BloodAnalysisExtractionIssue> issues;
  final VoidCallback onOpenDocument;

  /// `null` outside of editing.
  final VoidCallback? onChooseDate;
  final VoidCallback? onClearDate;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: CiclaColors.surface,
      borderRadius: BorderRadius.circular(24),
      boxShadow: CiclaShadows.card,
    ),
    clipBehavior: Clip.antiAlias,
    child: Material(
      type: MaterialType.transparency,
      child: Column(
        children: [
          InkWell(
            key: const Key('open-review-document'),
            onTap: onOpenDocument,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
              child: Row(
                children: [
                  const _RowIcon(Icons.picture_as_pdf_outlined),
                  const SizedBox(width: CiclaSpace.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          analysis.document.fileName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: CiclaText.label.copyWith(fontSize: 14),
                        ),
                        Text(
                          fileSizeLabel(analysis.document.sizeBytes),
                          style: CiclaText.secondary.copyWith(fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    'Ver PDF',
                    style: CiclaText.label.copyWith(
                      fontWeight: FontWeight.w700,
                      color: CiclaColors.primaryStrong,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const Divider(
            height: 1,
            indent: 14,
            endIndent: 14,
            color: CiclaColors.border,
          ),
          InkWell(
            key: const Key('review-analysis-date'),
            onTap: onChooseDate,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const _RowIcon(Icons.calendar_today_outlined),
                      const SizedBox(width: CiclaSpace.sm),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Fecha del análisis',
                              style: CiclaText.secondary.copyWith(fontSize: 12),
                            ),
                            Text(
                              date == null ? 'No informada' : dateLabel(date!),
                              style: CiclaText.label.copyWith(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (onClearDate != null)
                        IconButton(
                          tooltip: 'Quitar fecha',
                          onPressed: onClearDate,
                          icon: const Icon(Icons.close_rounded, size: 20),
                        ),
                      if (onChooseDate != null)
                        IconButton(
                          key: const Key('edit-analysis-date'),
                          tooltip: 'Editar fecha',
                          onPressed: onChooseDate,
                          icon: const Icon(
                            Icons.edit_calendar_outlined,
                            size: 20,
                            color: CiclaColors.primaryStrong,
                          ),
                        ),
                    ],
                  ),
                  for (final issue in issues) ...[
                    const SizedBox(height: 7),
                    _IssueMessage(issue.message),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class _RowIcon extends StatelessWidget {
  const _RowIcon(this.icon);

  final IconData icon;

  @override
  Widget build(BuildContext context) => Container(
    width: 36,
    height: 36,
    decoration: BoxDecoration(
      color: CiclaColors.surfaceSoft,
      borderRadius: BorderRadius.circular(10),
    ),
    child: Icon(icon, size: 18, color: CiclaColors.primaryStrong),
  );
}

class _ResultCard extends StatelessWidget {
  const _ResultCard({super.key, required this.result, required this.issues});

  final _EditableResult result;
  final List<BloodAnalysisExtractionIssue> issues;

  @override
  Widget build(BuildContext context) {
    final unit = _textOrNull(result.unit);
    final rangeText = _textOrNull(result.rangeText);
    return Container(
      padding: const EdgeInsets.all(CiclaSpace.md),
      decoration: _resultDecoration(issues),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _textOrNull(result.name) ?? 'Sin denominación',
            style: CiclaText.body.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          Text(
            unit == null
                ? (_textOrNull(result.value) ?? 'Sin valor')
                : '${_textOrNull(result.value) ?? 'Sin valor'} $unit',
            style: CiclaText.body.copyWith(
              fontSize: 20,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            rangeText == null
                ? 'Rango de referencia no informado'
                : 'Rango de referencia: $rangeText',
            style: CiclaText.secondary,
          ),
          for (final issue in issues) ...[
            const SizedBox(height: 10),
            _IssueMessage(issue.message),
          ],
        ],
      ),
    );
  }
}

class _EditableResultCard extends StatelessWidget {
  const _EditableResultCard({
    super.key,
    required this.result,
    required this.index,
    required this.issues,
    required this.serverFieldErrors,
    required this.onFieldChanged,
    required this.onRemove,
  });

  final _EditableResult result;
  final int index;
  final List<BloodAnalysisExtractionIssue> issues;
  final Map<String, String> serverFieldErrors;
  final ValueChanged<String> onFieldChanged;
  final VoidCallback onRemove;

  String? serverError(String field) =>
      serverFieldErrors['results[$index].$field'];

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(14, 6, 6, 14),
    decoration: _resultDecoration(issues),
    child: Column(
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                result.id == null ? 'Nuevo resultado' : 'Resultado extraído',
                style: CiclaText.secondary.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            IconButton(
              key: Key('remove-analysis-result-${result.editorKey}'),
              tooltip: 'Eliminar resultado',
              onPressed: onRemove,
              icon: const Icon(
                Icons.delete_outline_rounded,
                color: CiclaColors.muted,
              ),
            ),
          ],
        ),
        _Field(
          key: Key('result-name-${result.editorKey}'),
          initialValue: result.name,
          label: 'Denominación original',
          onChanged: (value) {
            result.name = value;
            onFieldChanged('originalName');
          },
          validator: (value) =>
              serverError('originalName') ??
              AnalysisFormValidator.requiredText(
                value,
                maximum: FormLimits.analysisResultName,
                emptyMessage: 'Ingresá la denominación.',
              ),
        ),
        const SizedBox(height: 12),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              flex: 2,
              child: _Field(
                key: Key('result-value-${result.editorKey}'),
                initialValue: result.value,
                label: 'Valor',
                onChanged: (value) {
                  result.value = value;
                  onFieldChanged('value');
                },
                validator: (value) =>
                    serverError('value') ??
                    AnalysisFormValidator.requiredText(
                      value,
                      maximum: FormLimits.analysisResultValue,
                      emptyMessage: 'Ingresá el valor.',
                    ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _Field(
                key: Key('result-unit-${result.editorKey}'),
                initialValue: result.unit,
                label: 'Unidad',
                onChanged: (value) {
                  result.unit = value;
                  onFieldChanged('unit');
                },
                validator: (value) =>
                    serverError('unit') ??
                    AnalysisFormValidator.maximumLength(
                      value,
                      FormLimits.analysisUnit,
                    ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        _Field(
          key: Key('result-range-text-${result.editorKey}'),
          initialValue: result.rangeText,
          label: 'Rango de referencia informado por el laboratorio',
          maxLines: 5,
          onChanged: (value) {
            result.rangeText = value;
            onFieldChanged('referenceRange.originalText');
          },
          validator: (value) =>
              serverError('referenceRange.originalText') ??
              AnalysisFormValidator.maximumLength(
                value,
                FormLimits.analysisRangeText,
              ),
        ),
        for (final issue in issues) ...[
          const SizedBox(height: 10),
          _IssueMessage(issue.message),
        ],
      ],
    ),
  );
}

class _Field extends StatelessWidget {
  const _Field({
    super.key,
    required this.initialValue,
    required this.label,
    required this.onChanged,
    this.validator,
    this.maxLines = 1,
  });

  final String initialValue;
  final String label;
  final ValueChanged<String> onChanged;
  final FormFieldValidator<String>? validator;
  final int? maxLines;

  @override
  Widget build(BuildContext context) => TextFormField(
    initialValue: initialValue,
    onChanged: onChanged,
    validator: validator,
    minLines: maxLines == 1 ? null : 1,
    maxLines: maxLines,
    keyboardType: maxLines == 1 ? null : TextInputType.multiline,
    decoration: InputDecoration(labelText: label),
  );
}

class _ReviewActions extends StatelessWidget {
  const _ReviewActions({
    required this.editing,
    required this.saving,
    required this.error,
    required this.onEdit,
    required this.onCancel,
    required this.onSave,
    required this.onConfirm,
    required this.canConfirm,
  });

  final bool editing;
  final bool saving;
  final String? error;
  final VoidCallback onEdit;
  final VoidCallback onCancel;
  final VoidCallback onSave;
  final VoidCallback onConfirm;
  final bool canConfirm;

  @override
  Widget build(BuildContext context) {
    Widget secondary(Key key, String label, VoidCallback onPressed) =>
        TextButton(
          key: key,
          onPressed: saving ? null : onPressed,
          style: TextButton.styleFrom(
            foregroundColor: CiclaColors.primaryStrong,
            minimumSize: const Size(0, 56),
          ),
          child: Text(label),
        );
    Widget primary(Key key, String label, VoidCallback onPressed) =>
        FilledButton(
          key: key,
          onPressed: saving ? null : onPressed,
          style: FilledButton.styleFrom(minimumSize: const Size(0, 56)),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(label, maxLines: 1, textAlign: TextAlign.center),
          ),
        );
    return SafeArea(
      minimum: const EdgeInsets.fromLTRB(20, 8, 20, 16),
      child: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (error != null) ...[
                CiclaBanner(
                  key: const Key('analysis-update-error'),
                  message: error!,
                  tone: CiclaBannerTone.error,
                ),
                const SizedBox(height: CiclaSpace.xs),
              ],
              if (editing)
                Row(
                  children: [
                    Expanded(
                      child: secondary(
                        const Key('cancel-analysis-edit'),
                        'Cancelar',
                        onCancel,
                      ),
                    ),
                    const SizedBox(width: CiclaSpace.xs),
                    Expanded(
                      flex: 2,
                      child: primary(
                        const Key('save-analysis-corrections'),
                        saving ? 'Guardando…' : 'Guardar cambios',
                        onSave,
                      ),
                    ),
                  ],
                )
              else if (canConfirm)
                Row(
                  children: [
                    Expanded(
                      child: secondary(
                        const Key('edit-analysis-data'),
                        'Editar datos',
                        onEdit,
                      ),
                    ),
                    const SizedBox(width: CiclaSpace.xs),
                    Expanded(
                      flex: 2,
                      child: primary(
                        const Key('request-analysis-confirmation'),
                        saving ? 'Confirmando…' : 'Confirmar análisis',
                        onConfirm,
                      ),
                    ),
                  ],
                )
              else
                primary(
                  const Key('edit-analysis-data'),
                  'Editar datos',
                  onEdit,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DecisionDialog extends StatelessWidget {
  const _DecisionDialog({
    required this.title,
    required this.message,
    required this.actionLabel,
    required this.closeKey,
    required this.actionKey,
    required this.onClose,
    required this.onAction,
    required this.icon,
    this.destructive = false,
  });

  final String title;
  final String message;
  final String actionLabel;
  final Key closeKey;
  final Key actionKey;
  final VoidCallback onClose;
  final VoidCallback onAction;
  final IconData icon;
  final bool destructive;

  @override
  Widget build(BuildContext context) => CiclaActionDialog(
    title: title,
    icon: icon,
    destructive: destructive,
    content: Text(message),
    confirmLabel: actionLabel,
    cancelKey: closeKey,
    confirmKey: actionKey,
    onCancel: onClose,
    onConfirm: onAction,
  );
}

class _IssueMessage extends StatelessWidget {
  const _IssueMessage(this.message);

  final String message;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Icon(
        Icons.warning_amber_rounded,
        size: 17,
        color: CiclaColors.error,
      ),
      const SizedBox(width: 7),
      Expanded(
        child: Text(
          message,
          style: const TextStyle(
            fontSize: 12,
            height: 1.4,
            color: CiclaColors.error,
          ),
        ),
      ),
    ],
  );
}

class _NoResults extends StatelessWidget {
  const _NoResults();

  @override
  Widget build(BuildContext context) => Container(
    key: const Key('review-no-results'),
    padding: const EdgeInsets.all(18),
    decoration: BoxDecoration(
      color: CiclaColors.surface,
      borderRadius: BorderRadius.circular(24),
      boxShadow: CiclaShadows.card,
    ),
    child: const Text(
      'No se detectaron resultados. Agregalos manualmente usando el documento original.',
      style: CiclaText.secondary,
    ),
  );
}

BoxDecoration _resultDecoration(List<BloodAnalysisExtractionIssue> issues) =>
    BoxDecoration(
      color: CiclaColors.surface,
      borderRadius: BorderRadius.circular(24),
      border: issues.isEmpty ? null : Border.all(color: CiclaColors.rose),
      boxShadow: CiclaShadows.card,
    );

bool _hasText(String value) => value.trim().isNotEmpty;

String _referenceRangeText(BloodAnalysisReferenceRange? range) {
  if (range == null) return '';
  final original = range.originalText?.trim();
  if (original != null && original.isNotEmpty) return original;
  final minimum = range.minimum?.trim();
  final maximum = range.maximum?.trim();
  if (minimum != null && minimum.isNotEmpty) {
    if (maximum != null && maximum.isNotEmpty) return '$minimum - $maximum';
    return 'Desde $minimum';
  }
  if (maximum != null && maximum.isNotEmpty) return 'Hasta $maximum';
  return '';
}

String? _textOrNull(String value) {
  final trimmed = value.trim();
  return trimmed.isEmpty ? null : trimmed;
}
