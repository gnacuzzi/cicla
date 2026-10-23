import 'package:flutter/material.dart';

import '../api/cicla_api_client.dart';
import '../theme/cicla_theme.dart';
import '../theme/cicla_page_body.dart';

class ContraceptiveEditor extends StatefulWidget {
  const ContraceptiveEditor({super.key, required this.apiClient, this.current});
  final CiclaApiClient apiClient;
  final ContraceptiveSelection? current;

  @override
  State<ContraceptiveEditor> createState() => _ContraceptiveEditorState();
}

class _ContraceptiveEditorState extends State<ContraceptiveEditor> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.current?.methodName);
  late String? _code = widget.current?.methodCode;
  List<ContraceptiveMethod> _methods = [];
  final Map<String, String> _fieldErrors = {};
  bool _loading = true;
  bool _saving = false;
  bool _unavailable = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final methods = await widget.apiClient.getContraceptiveMethods();
      if (!mounted) return;
      setState(() {
        _methods = methods;
        if (!methods.any((method) => method.code == _code)) _code = null;
        _unavailable = false;
        _fieldErrors.clear();
      });
    } on SessionExpiredException {
      return;
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'No pudimos cargar las opciones. Revisá tu conexión e intentá de nuevo.',
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _save() async {
    if (_saving || _loading) return;
    _fieldErrors.clear();
    if (!_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _saving = true;
      _error = null;
      _unavailable = false;
    });
    try {
      final name = _name.text
          .replaceAll(RegExp(r'\s+', unicode: true), ' ')
          .trim();
      final selection = await widget.apiClient.selectContraceptive(
        _code!,
        _code == 'NONE' || name.isEmpty ? null : name,
      );
      if (mounted) Navigator.of(context).pop(selection);
    } on SessionExpiredException {
      return;
    } on ContraceptiveApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.message;
        _fieldErrors.addAll(error.fieldErrors);
        _unavailable =
            error.code == 'SELECTION_UNAVAILABLE' ||
            error.fieldErrors.containsKey('methodCode');
      });
      _form.currentState!.validate();
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'No pudimos guardar tu método. Revisá tu conexión e intentá de nuevo.',
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_saving,
    child: Scaffold(
      appBar: AppBar(
        title: Text(
          'Elegir método',
          style: editorialStyle.copyWith(fontSize: 27),
        ),
        leading: IconButton(
          tooltip: 'Cancelar',
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          icon: const Icon(Icons.arrow_back_ios_new_rounded),
        ),
      ),
      body: CiclaPageBody(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : Form(
                key: _form,
                child: ListView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.all(28),
                  children: [
                    Text(
                      'Tu método actual',
                      style: editorialStyle.copyWith(fontSize: 30),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Elegí el método que usás. Si cambiás de método o de variante, conservamos el anterior en tu historial.',
                      style: TextStyle(color: CiclaColors.muted, height: 1.6),
                    ),
                    const SizedBox(height: 28),
                    if (_methods.isNotEmpty) ...[
                      DropdownButtonFormField<String>(
                        key: ValueKey('contraceptive-method-$_code'),
                        initialValue: _code,
                        isExpanded: true,
                        decoration: InputDecoration(
                          labelText: 'Método anticonceptivo',
                          filled: true,
                          fillColor: CiclaColors.surface,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(18),
                          ),
                        ),
                        items: _methods
                            .map(
                              (method) => DropdownMenuItem(
                                value: method.code,
                                child: Text(
                                  method.displayName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            )
                            .toList(),
                        onChanged: _saving
                            ? null
                            : (code) => setState(() {
                                _code = code;
                                _fieldErrors.clear();
                              }),
                        validator: (code) =>
                            _fieldErrors['methodCode'] ??
                            (code == null
                                ? 'Elegí un método anticonceptivo.'
                                : null),
                      ),
                      if (_code != null && _code != 'NONE') ...[
                        const SizedBox(height: 24),
                        TextFormField(
                          key: const Key('contraceptive-name'),
                          controller: _name,
                          enabled: !_saving,
                          textCapitalization: TextCapitalization.sentences,
                          textInputAction: TextInputAction.done,
                          onFieldSubmitted: (_) => _save(),
                          decoration: InputDecoration(
                            labelText: _code == 'OTHER'
                                ? 'Nombre del método'
                                : 'Nombre o variante (opcional)',
                            helperText:
                                'Por ejemplo, la marca o el tipo de DIU.',
                            helperMaxLines: 2,
                            filled: true,
                            fillColor: CiclaColors.surface,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(18),
                            ),
                          ),
                          onChanged: (_) => _fieldErrors.remove('methodName'),
                          validator: (value) {
                            if (_fieldErrors.containsKey('methodName')) {
                              return _fieldErrors['methodName'];
                            }
                            final name = (value ?? '')
                                .replaceAll(RegExp(r'\s+', unicode: true), ' ')
                                .trim();
                            if (_code == 'OTHER' && name.isEmpty) {
                              return 'Completá el nombre del método.';
                            }
                            if (name.runes.length > 100) {
                              return 'El nombre no puede superar los 100 caracteres.';
                            }
                            return null;
                          },
                        ),
                      ],
                    ],
                    if (_error != null) ...[
                      const SizedBox(height: 24),
                      Semantics(
                        liveRegion: true,
                        child: Text(
                          _error!,
                          style: const TextStyle(
                            color: CiclaColors.error,
                            height: 1.5,
                          ),
                        ),
                      ),
                    ],
                    if (_methods.isEmpty || _unavailable)
                      TextButton(
                        onPressed: _saving ? null : _load,
                        child: Text(
                          _unavailable ? 'Actualizar opciones' : 'Reintentar',
                        ),
                      ),
                    const SizedBox(height: 32),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: _saving
                                ? null
                                : () => Navigator.of(context).pop(),
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(0, 56),
                              side: const BorderSide(
                                color: CiclaColors.primary,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(18),
                              ),
                            ),
                            child: const Text('Cancelar'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: FilledButton(
                            onPressed: _saving || _methods.isEmpty
                                ? null
                                : _save,
                            child: Text(_saving ? 'Guardando…' : 'Guardar'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
      ),
    ),
  );
}
