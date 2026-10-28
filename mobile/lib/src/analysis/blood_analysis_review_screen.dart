import 'package:flutter/material.dart';

import '../api/cicla_api_client.dart';
import '../calendar/cicla_date_picker.dart';
import '../calendar/calendar_dates.dart';
import '../theme/cicla_theme.dart';
import 'blood_analysis_detail_screen.dart';
import 'blood_analysis_document_screen.dart';
import 'file_size_label.dart';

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
      setState(() => _analysisDate = selected);
    }
  }

  void _addResult() {
    setState(() => _results.add(_EditableResult.empty(_nextNewResultId++)));
  }

  void _removeResult(_EditableResult result) {
    setState(() => _results.remove(result));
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
        title: '¿Confirmar estudio?',
        message: 'El estudio se agregará a tu historial. Podrás corregir sus datos más adelante desde el detalle.',
        actionLabel: 'Confirmar estudio',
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
      appBar: AppBar(
        title: Text(
          _editing ? 'Editar estudio' : 'Revisar estudio',
          style: editorialStyle.copyWith(fontSize: 24),
        ),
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
                padding: const EdgeInsets.fromLTRB(24, 12, 24, 36),
                children: [
                  _ReviewSummary(analysis: _analysis),
                  const SizedBox(height: 24),
                  Text(
                    'Documento original',
                    style: editorialStyle.copyWith(fontSize: 22),
                  ),
                  const SizedBox(height: 10),
                  _DocumentCard(analysis: _analysis, onTap: _openDocument),
                  const SizedBox(height: 28),
                  if (_editing)
                    _EditableDate(
                      date: _analysisDate,
                      issues: _analysis.extractionIssues
                          .where((issue) => issue.field == 'analysisDate')
                          .toList(),
                      onChoose: _chooseDate,
                      onClear: _analysisDate == null || _isConfirmed
                          ? null
                          : () => setState(() => _analysisDate = null),
                    )
                  else
                    _ReviewDate(
                      date: _analysisDate,
                      issues: _analysis.extractionIssues
                          .where((issue) => issue.field == 'analysisDate')
                          .toList(),
                    ),
                  const SizedBox(height: 28),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Resultados',
                          style: editorialStyle.copyWith(fontSize: 24),
                        ),
                      ),
                      Text(
                        '${_results.length}',
                        style: const TextStyle(
                          color: CiclaColors.muted,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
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
                          issues: _issuesFor(_results[index]),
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
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: CiclaColors.softRose,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            failed
                ? Icons.document_scanner_outlined
                : Icons.fact_check_outlined,
            color: CiclaColors.primary,
            size: 30,
          ),
          const SizedBox(height: 14),
          Text(
            confirmed
                ? 'Corregí los datos del estudio'
                : 'Corregí la extracción',
            style: editorialStyle.copyWith(fontSize: 24),
          ),
          const SizedBox(height: 8),
          Text(
            confirmed
                ? 'Los cambios se aplicarán a los datos estructurados. El documento original se conservará sin modificaciones.'
                : failed
                ? 'No pudimos extraer resultados automáticamente. Podés registrarlos usando el documento original.'
                : hasIssues
                ? 'Algunos datos necesitan que los revises en el documento.'
                : 'Compará los datos con el documento y corregí lo que necesites.',
            style: const TextStyle(height: 1.55, color: CiclaColors.muted),
          ),
        ],
      ),
    );
  }
}

class _DocumentCard extends StatelessWidget {
  const _DocumentCard({required this.analysis, required this.onTap});

  final BloodAnalysis analysis;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: CiclaColors.surface,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(20),
      side: const BorderSide(color: CiclaColors.border),
    ),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      key: const Key('open-review-document'),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(17),
        child: Row(
          children: [
            const Icon(
              Icons.picture_as_pdf_outlined,
              color: CiclaColors.primary,
            ),
            const SizedBox(width: 13),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    analysis.document.fileName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    fileSizeLabel(analysis.document.sizeBytes),
                    style: const TextStyle(
                      fontSize: 12,
                      color: CiclaColors.muted,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded),
          ],
        ),
      ),
    ),
  );
}

class _EditableDate extends StatelessWidget {
  const _EditableDate({
    required this.date,
    required this.issues,
    required this.onChoose,
    required this.onClear,
  });

  final DateTime? date;
  final List<BloodAnalysisExtractionIssue> issues;
  final VoidCallback onChoose;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) => Column(
    key: const Key('review-analysis-date'),
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text('Fecha del análisis', style: editorialStyle.copyWith(fontSize: 22)),
      const SizedBox(height: 8),
      Row(
        children: [
          Expanded(
            child: Text(
              date == null ? 'No informada' : dateLabel(date!),
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
          ),
          IconButton(
            key: const Key('edit-analysis-date'),
            tooltip: 'Editar fecha',
            onPressed: onChoose,
            icon: const Icon(Icons.calendar_month_outlined),
          ),
          if (onClear != null)
            IconButton(
              tooltip: 'Quitar fecha',
              onPressed: onClear,
              icon: const Icon(Icons.close_rounded),
            ),
        ],
      ),
      for (final issue in issues) ...[
        const SizedBox(height: 7),
        _IssueMessage(issue.message),
      ],
    ],
  );
}

class _ReviewDate extends StatelessWidget {
  const _ReviewDate({required this.date, required this.issues});

  final DateTime? date;
  final List<BloodAnalysisExtractionIssue> issues;

  @override
  Widget build(BuildContext context) => Column(
    key: const Key('review-analysis-date'),
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text('Fecha del análisis', style: editorialStyle.copyWith(fontSize: 22)),
      const SizedBox(height: 8),
      Text(
        date == null ? 'No informada' : dateLabel(date!),
        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
      ),
      for (final issue in issues) ...[
        const SizedBox(height: 7),
        _IssueMessage(issue.message),
      ],
    ],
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
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: CiclaColors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: issues.isEmpty ? CiclaColors.border : CiclaColors.rose,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _textOrNull(result.name) ?? 'Sin denominación',
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 10),
          Text(
            unit == null
                ? (_textOrNull(result.value) ?? 'Sin valor')
                : '${_textOrNull(result.value) ?? 'Sin valor'} $unit',
            style: editorialStyle.copyWith(fontSize: 26),
          ),
          const SizedBox(height: 8),
          Text(
            rangeText == null
                ? 'Rango de referencia no informado'
                : 'Rango de referencia: $rangeText',
            style: const TextStyle(color: CiclaColors.muted, height: 1.4),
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
    required this.issues,
    required this.onRemove,
  });

  final _EditableResult result;
  final List<BloodAnalysisExtractionIssue> issues;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(18),
    decoration: BoxDecoration(
      color: CiclaColors.surface,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(
        color: issues.isEmpty ? CiclaColors.border : CiclaColors.rose,
      ),
    ),
    child: Column(
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                result.id == null ? 'Nuevo resultado' : 'Resultado extraído',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
            IconButton(
              key: Key('remove-analysis-result-${result.editorKey}'),
              tooltip: 'Eliminar resultado',
              onPressed: onRemove,
              icon: const Icon(Icons.delete_outline_rounded),
            ),
          ],
        ),
        _Field(
          key: Key('result-name-${result.editorKey}'),
          initialValue: result.name,
          label: 'Denominación original',
          onChanged: (value) => result.name = value,
          validator: (value) =>
              _requiredText(value, 255, 'Ingresá la denominación.'),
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
                onChanged: (value) => result.value = value,
                validator: (value) => _resultValueError(result, value),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _Field(
                key: Key('result-unit-${result.editorKey}'),
                initialValue: result.unit,
                label: 'Unidad',
                onChanged: (value) => result.unit = value,
                validator: (value) => _maximumLength(value, 100),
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
          onChanged: (value) => result.rangeText = value,
          validator: (value) => _rangeTextError(result, value),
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
  Widget build(BuildContext context) => Material(
    color: CiclaColors.background,
    elevation: 12,
    child: SafeArea(
      top: false,
      child: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 12, 24, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (error != null) ...[
                  Text(
                    error!,
                    key: const Key('analysis-update-error'),
                    style: const TextStyle(
                      color: CiclaColors.error,
                      height: 1.35,
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
                if (editing)
                  Row(
                    children: [
                      Expanded(
                        child: SizedBox(
                          height: 56,
                          child: OutlinedButton(
                            key: const Key('cancel-analysis-edit'),
                            onPressed: saving ? null : onCancel,
                            child: const Text('Cancelar'),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: SizedBox(
                          height: 56,
                          child: FilledButton(
                            key: const Key('save-analysis-corrections'),
                            onPressed: saving ? null : onSave,
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                saving ? 'Guardando…' : 'Guardar cambios',
                                maxLines: 1,
                                textAlign: TextAlign.center,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  )
                else if (canConfirm)
                  Row(
                    children: [
                      Expanded(
                        child: SizedBox(
                          height: 56,
                          child: OutlinedButton(
                            key: const Key('edit-analysis-data'),
                            onPressed: saving ? null : onEdit,
                            child: const Text('Editar datos'),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: SizedBox(
                          height: 56,
                          child: FilledButton(
                            key: const Key('request-analysis-confirmation'),
                            onPressed: saving ? null : onConfirm,
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                saving ? 'Confirmando…' : 'Confirmar estudio',
                                maxLines: 1,
                                textAlign: TextAlign.center,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  )
                else
                  SizedBox(
                    height: 56,
                    child: OutlinedButton(
                      key: const Key('edit-analysis-data'),
                      onPressed: saving ? null : onEdit,
                      child: const Text('Editar datos'),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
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
  });

  final String title;
  final String message;
  final String actionLabel;
  final Key closeKey;
  final Key actionKey;
  final VoidCallback onClose;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) => Dialog(
    child: Stack(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.only(right: 32),
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
              ),
              const SizedBox(height: 18),
              Text(message, style: const TextStyle(height: 1.45)),
              const SizedBox(height: 24),
              FilledButton(
                key: actionKey,
                onPressed: onAction,
                child: Text(actionLabel),
              ),
            ],
          ),
        ),
        Positioned(
          top: 4,
          right: 4,
          child: IconButton(
            key: closeKey,
            onPressed: onClose,
            tooltip: 'Cerrar',
            icon: const Icon(Icons.close_rounded),
          ),
        ),
      ],
    ),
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
    padding: const EdgeInsets.all(20),
    decoration: BoxDecoration(
      color: CiclaColors.surface,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: CiclaColors.border),
    ),
    child: const Text(
      'No se detectaron resultados. Agregalos manualmente usando el documento original.',
      style: TextStyle(height: 1.5, color: CiclaColors.muted),
    ),
  );
}

bool _hasText(String value) => value.trim().isNotEmpty;

final RegExp _numericValue = RegExp(
  r'^(?:\d{1,3}(?:\.\d{3})+(?:,\d+)?|\d+(?:[.,]\d+)?)$',
);
final RegExp _numericBoundValue = RegExp(
  r'^(?:(?:hasta|(?:menor|mayor)(?:\s+o\s+igual)?\s+(?:a|de|que))\s*|[<>≤≥]\s*)(?:\d{1,3}(?:\.\d{3})+(?:,\d+)?|\d+(?:[.,]\d+)?)$',
  caseSensitive: false,
);
final RegExp _qualitativeRange = RegExp(
  r'(negativ|positiv|reactiv|ausente|presente|detectable|indetectable|normal|deseable|indeterminad)',
  caseSensitive: false,
);

String? _requiredText(String? value, int maximum, String emptyMessage) {
  final text = value?.trim() ?? '';
  if (text.isEmpty) return emptyMessage;
  return _maximumLength(text, maximum);
}

String? _maximumLength(String? value, int maximum) {
  if ((value?.trim().length ?? 0) > maximum) {
    return 'No puede superar los $maximum caracteres.';
  }
  return null;
}

String? _resultValueError(_EditableResult result, String? value) {
  final requiredError = _requiredText(value, 255, 'Ingresá el valor.');
  if (requiredError != null) return requiredError;
  final text = value!.trim();
  return switch (result.valueType) {
    'NUMERIC' when !_numericValue.hasMatch(text) =>
      'Este resultado requiere un valor numérico.',
    'NUMERIC_BOUND' when !_numericBoundValue.hasMatch(text) =>
      'Ingresá un límite, por ejemplo <5 o mayor a 90.',
    _ => null,
  };
}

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

String? _rangeTextError(_EditableResult result, String? value) {
  final lengthError = _maximumLength(value, 500);
  if (lengthError != null) return lengthError;
  final text = value?.trim() ?? '';
  if (text.isEmpty) return null;
  final type =
      result.valueType ??
      (_numericBoundValue.hasMatch(result.value.trim())
          ? 'NUMERIC_BOUND'
          : _numericValue.hasMatch(result.value.trim())
          ? 'NUMERIC'
          : 'QUALITATIVE');
  if ((type == 'NUMERIC' || type == 'NUMERIC_BOUND') &&
      !text.contains(RegExp(r'\d')) &&
      !_qualitativeRange.hasMatch(text)) {
    return 'Ingresá un rango válido.';
  }
  return null;
}

String? _textOrNull(String value) {
  final trimmed = value.trim();
  return trimmed.isEmpty ? null : trimmed;
}
