import 'package:flutter/material.dart';

class SymptomActions extends StatelessWidget {
  const SymptomActions({
    super.key,
    required this.id,
    required this.onEdit,
    required this.onDelete,
  });
  final int id;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      IconButton(
        key: Key('edit-symptom-$id'),
        tooltip: 'Editar síntoma',
        onPressed: onEdit,
        icon: const Icon(Icons.edit_outlined, size: 20),
      ),
      IconButton(
        key: Key('delete-symptom-$id'),
        tooltip: 'Eliminar síntoma',
        onPressed: onDelete,
        icon: const Icon(Icons.delete_outline, size: 20),
      ),
    ],
  );
}
