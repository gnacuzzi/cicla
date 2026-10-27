import 'package:flutter/material.dart';

import '../api/cicla_api_client.dart';
import '../theme/cicla_app_bar.dart';
import '../theme/cicla_banner.dart';
import '../theme/cicla_field_label.dart';
import '../theme/cicla_theme.dart';
import '../theme/cicla_page_body.dart';
import 'contraceptive_style.dart';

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

  String? _validateName(String? value) {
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
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_saving,
    child: Scaffold(
      appBar: ciclaAppBar(
        context,
        widget.current == null ? 'Elegir método' : 'Cambiar método',
        backTooltip: 'Cancelar',
        onBack: _saving ? () {} : () => Navigator.of(context).pop(),
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(20, 8, 20, 16),
        child: Row(
          children: [
            Expanded(
              child: TextButton(
                onPressed: _saving ? null : () => Navigator.of(context).pop(),
                style: TextButton.styleFrom(
                  minimumSize: const Size(0, 56),
                  textStyle: const TextStyle(
                    fontFamily: ciclaFontFamily,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                child: const Text('Cancelar'),
              ),
            ),
            const SizedBox(width: CiclaSpace.xs),
            Expanded(
              flex: 2,
              child: FilledButton(
                onPressed: _saving || _loading || _methods.isEmpty
                    ? null
                    : _save,
                child: Text(_saving ? 'Guardando…' : 'Guardar'),
              ),
            ),
          ],
        ),
      ),
      body: CiclaPageBody(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : Form(
                key: _form,
                child: SingleChildScrollView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 4),
                        child: Text(
                          'Elegí el método que usás. Si cambiás de método o de variante, conservamos el anterior en tu historial.',
                          style: CiclaText.secondary,
                        ),
                      ),
                      const SizedBox(height: CiclaSpace.md),
                      if (_methods.isNotEmpty)
                        FormField<String>(
                          key: ValueKey('contraceptive-method-$_code'),
                          initialValue: _code,
                          validator: (_) =>
                              _fieldErrors['methodCode'] ??
                              (_code == null
                                  ? 'Elegí un método anticonceptivo.'
                                  : null),
                          builder: (field) => Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _MethodGrid(
                                methods: _methods,
                                selected: _code,
                                onSelect: _saving
                                    ? null
                                    : (code) => setState(() {
                                        _code = code;
                                        _fieldErrors.clear();
                                        field.didChange(code);
                                      }),
                              ),
                              if (field.errorText != null) ...[
                                const SizedBox(height: CiclaSpace.xs),
                                Text(
                                  field.errorText!,
                                  style: const TextStyle(
                                    color: CiclaColors.error,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      if (_code != null && _code != 'NONE') ...[
                        const SizedBox(height: CiclaSpace.md),
                        CiclaFieldLabel(
                          label: _code == 'OTHER'
                              ? 'Nombre del método *'
                              : 'Nombre o variante (opcional)',
                          child: TextFormField(
                            key: const Key('contraceptive-name'),
                            controller: _name,
                            enabled: !_saving,
                            textCapitalization: TextCapitalization.sentences,
                            textInputAction: TextInputAction.done,
                            onFieldSubmitted: (_) => _save(),
                            decoration: const InputDecoration(
                              helperText:
                                  'Por ejemplo, la marca o el tipo de DIU.',
                              helperMaxLines: 2,
                            ),
                            onChanged: (_) => _fieldErrors.remove('methodName'),
                            validator: _validateName,
                          ),
                        ),
                      ],
                      if (_error != null) ...[
                        const SizedBox(height: CiclaSpace.md),
                        CiclaBanner(
                          message: _error!,
                          tone: CiclaBannerTone.error,
                          children: [
                            if (_methods.isEmpty || _unavailable)
                              TextButton(
                                onPressed: _saving ? null : _load,
                                child: Text(
                                  _unavailable
                                      ? 'Actualizar opciones'
                                      : 'Reintentar',
                                ),
                              ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ),
      ),
    ),
  );
}

/// Single-choice grid of the backend's methods, as round icons.
class _MethodGrid extends StatelessWidget {
  const _MethodGrid({
    required this.methods,
    required this.selected,
    required this.onSelect,
  });
  final List<ContraceptiveMethod> methods;
  final String? selected;
  final ValueChanged<String>? onSelect;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(10, 18, 10, 14),
    decoration: BoxDecoration(
      color: CiclaColors.surface,
      borderRadius: BorderRadius.circular(CiclaRadius.lg),
      boxShadow: CiclaShadows.card,
    ),
    child: LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 300 ? 3 : 2;
        return Wrap(
          runSpacing: CiclaSpace.md - 2,
          children: [
            for (final method in methods)
              SizedBox(
                width: constraints.maxWidth / columns,
                child: _MethodOption(
                  method: method,
                  selected: method.code == selected,
                  onTap: onSelect == null ? null : () => onSelect!(method.code),
                ),
              ),
          ],
        );
      },
    ),
  );
}

class _MethodOption extends StatelessWidget {
  const _MethodOption({
    required this.method,
    required this.selected,
    required this.onTap,
  });
  final ContraceptiveMethod method;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    inMutuallyExclusiveGroup: true,
    label: method.displayName,
    excludeSemantics: true,
    child: InkResponse(
      key: Key('contraceptive-option-${method.code}'),
      onTap: onTap,
      radius: 44,
      child: Column(
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              Container(
                width: 60,
                height: 60,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: selected ? CiclaColors.lilac : CiclaColors.surfaceSoft,
                ),
                child: Icon(
                  contraceptiveIcon(method.code),
                  size: 26,
                  color: selected ? CiclaColors.surface : CiclaColors.muted,
                ),
              ),
              if (selected)
                Positioned(
                  right: -2,
                  top: -2,
                  child: Container(
                    width: 22,
                    height: 22,
                    decoration: BoxDecoration(
                      color: CiclaColors.text,
                      shape: BoxShape.circle,
                      border: Border.all(color: CiclaColors.surface, width: 2),
                    ),
                    child: const Icon(
                      Icons.check_rounded,
                      size: 13,
                      color: CiclaColors.surface,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Text(
              method.displayName,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                height: 1.25,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                color: selected ? CiclaColors.text : CiclaColors.muted,
              ),
            ),
          ),
        ],
      ),
    ),
  );
}
