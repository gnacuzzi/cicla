import 'package:flutter/material.dart';

import '../theme/cicla_theme.dart';

class SymptomFields extends StatelessWidget {
  const SymptomFields({
    super.key,
    required this.options,
    required this.selected,
    required this.controller,
    required this.onChanged,
    this.initialSelection,
    this.enabled = true,
    this.keyPrefix = 'symptom',
    this.validateSymptom,
  });

  final List<String> options;
  final String? selected;
  final String? initialSelection;
  final TextEditingController controller;
  final ValueChanged<String?> onChanged;
  final bool enabled;
  final String keyPrefix;
  final String? Function(String)? validateSymptom;

  @override
  Widget build(BuildContext context) {
    // Keep an unfinished selection even if its last saved occurrence was removed.
    final choices = [
      for (final option in options)
        if (option != 'Otro') option,
      if (selected != null && selected != 'Otro' && !options.contains(selected))
        selected!,
      'Otro',
    ];
    return Column(
      children: [
        DropdownButtonFormField<String>(
          key: Key('$keyPrefix-selection'),
          initialValue: initialSelection,
          isExpanded: true,
          menuMaxHeight: 360,
          borderRadius: BorderRadius.circular(20),
          dropdownColor: CiclaColors.surface,
          decoration: _decoration('Síntoma'),
          hint: const Text('Elegí un síntoma'),
          items: [
            for (final symptom in choices)
              DropdownMenuItem(value: symptom, child: Text(symptom)),
          ],
          onChanged: enabled ? onChanged : null,
          validator: (value) => value == null
              ? 'Elegí el síntoma que querés registrar.'
              : value == 'Otro'
              ? null
              : validateSymptom?.call(value),
        ),
        if (selected == 'Otro') ...[
          const SizedBox(height: 16),
          TextFormField(
            key: Key('$keyPrefix-input'),
            controller: controller,
            enabled: enabled,
            maxLength: 100,
            textCapitalization: TextCapitalization.sentences,
            decoration: _decoration('Otro síntoma')
                .copyWith(hintText: 'Escribí cómo te sentís'),
            validator: (value) {
              final text = value?.trim() ?? '';
              if (text.isEmpty) {
                return 'Escribí el síntoma que querés registrar.';
              }
              if (text.length > 100) {
                return 'El síntoma debe tener hasta 100 caracteres.';
              }
              return validateSymptom?.call(text);
            },
          ),
        ],
      ],
    );
  }

  InputDecoration _decoration(String label) => InputDecoration(
    labelText: label,
    filled: true,
    fillColor: CiclaColors.surface,
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(18)),
  );
}
