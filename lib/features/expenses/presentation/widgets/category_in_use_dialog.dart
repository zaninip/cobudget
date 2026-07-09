import 'package:flutter/material.dart';

/// Popup mostrato quando l'eliminazione di una categoria o sottocategoria
/// fallisce perché qualche spesa vi è ancora assegnata ([CategoryInUseException]):
/// invita a ricategorizzare (o eliminare) prima quelle spese.
Future<void> showCategoryInUseDialog(
  BuildContext context, {
  bool isSubcategory = false,
}) {
  final subject = isSubcategory ? 'questa sottocategoria' : 'questa categoria o a una sua sottocategoria';
  return showDialog(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(isSubcategory ? 'Sottocategoria in uso' : 'Categoria in uso'),
      content: Text(
        'Ci sono spese assegnate a $subject. '
        'Sposta quelle spese su un\'altra categoria (o eliminale), poi riprova.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('OK'),
        ),
      ],
    ),
  );
}
