import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/widgets/loading_button.dart';
import '../../data/supabase_expense_repository.dart';
import '../../domain/category.dart';
import '../utils/category_visuals.dart';
import 'category_in_use_dialog.dart';

/// Dialog per creare una nuova categoria oppure modificarne una esistente
/// (nome, icona, colore, sottocategorie), vedi ARCHITECTURE.md - flow 4.
///
/// Se [category] è valorizzata il dialog è in modalità modifica: i campi sono
/// precompilati e al salvataggio la categoria viene aggiornata in place (le spese
/// collegate si adeguano automaticamente, puntano alla categoria via id). In
/// modifica le sottocategorie vengono aggiunte/rinominate/eliminate subito, a
/// ogni tocco; in creazione vengono accodate e create dopo la categoria, al
/// salvataggio.
class NewCategoryDialog extends ConsumerStatefulWidget {
  const NewCategoryDialog({super.key, required this.budgetId, this.category});

  final String budgetId;
  final ExpenseCategory? category;

  @override
  ConsumerState<NewCategoryDialog> createState() => _NewCategoryDialogState();
}

class _NewCategoryDialogState extends ConsumerState<NewCategoryDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController =
      TextEditingController(text: widget.category?.name ?? '');

  late String _selectedIcon = widget.category?.icon ?? availableCategoryIcons.first;
  late String _selectedColor = widget.category?.color ?? availableCategoryColors.first;

  /// Sottocategorie esistenti (solo in modifica: hanno già un id sul DB).
  late final List<Subcategory> _subcategories =
      List.of(widget.category?.subcategories ?? const <Subcategory>[]);

  /// Nomi accodati in modalità creazione: le sottocategorie vengono create
  /// al salvataggio, dopo la categoria a cui appartengono.
  final List<String> _pendingSubcategories = [];
  final _subcategoryController = TextEditingController();

  bool _isSaving = false;
  String? _errorMessage;

  bool get _isEditing => widget.category != null;

  @override
  void dispose() {
    _nameController.dispose();
    _subcategoryController.dispose();
    super.dispose();
  }

  Future<void> _addSubcategory() async {
    final name = _subcategoryController.text.trim();
    if (name.isEmpty) return;

    if (!_isEditing) {
      setState(() {
        _pendingSubcategories.add(name);
        _subcategoryController.clear();
      });
      return;
    }

    setState(() => _errorMessage = null);
    try {
      final subcategory = await ref.read(expenseRepositoryProvider).createSubcategory(
            categoryId: widget.category!.id,
            name: name,
          );
      ref.invalidate(expenseCategoriesProvider(widget.budgetId));
      if (!mounted) return;
      setState(() {
        _subcategories.add(subcategory);
        _subcategoryController.clear();
      });
    } catch (_) {
      if (mounted) setState(() => _errorMessage = 'Si è verificato un errore. Riprova.');
    }
  }

  /// Piccolo prompt con campo nome precompilato; ritorna il nuovo nome (trim)
  /// oppure null se annullato.
  Future<String?> _promptRename(String currentName) {
    return showDialog<String>(
      context: context,
      builder: (_) => _RenameSubcategoryDialog(initialName: currentName),
    );
  }

  Future<void> _renameSubcategory(Subcategory subcategory) async {
    final name = await _promptRename(subcategory.name);
    if (name == null || name.isEmpty || name == subcategory.name) return;

    setState(() => _errorMessage = null);
    try {
      await ref.read(expenseRepositoryProvider).updateSubcategory(
            subcategoryId: subcategory.id,
            name: name,
          );
      ref.invalidate(expenseCategoriesProvider(widget.budgetId));
      if (mounted) {
        setState(() {
          final index = _subcategories.indexOf(subcategory);
          _subcategories[index] = Subcategory(id: subcategory.id, name: name);
        });
      }
    } catch (_) {
      if (mounted) setState(() => _errorMessage = 'Si è verificato un errore. Riprova.');
    }
  }

  Future<void> _renamePendingSubcategory(int index) async {
    final name = await _promptRename(_pendingSubcategories[index]);
    if (name == null || name.isEmpty) return;
    setState(() => _pendingSubcategories[index] = name);
  }

  Future<void> _removeSubcategory(Subcategory subcategory) async {
    setState(() => _errorMessage = null);
    try {
      await ref.read(expenseRepositoryProvider).deleteSubcategory(subcategory.id);
      ref.invalidate(expenseCategoriesProvider(widget.budgetId));
      if (mounted) setState(() => _subcategories.remove(subcategory));
    } on CategoryInUseException {
      if (mounted) await showCategoryInUseDialog(context, isSubcategory: true);
    } catch (_) {
      if (mounted) setState(() => _errorMessage = 'Si è verificato un errore. Riprova.');
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;

    // Testo lasciato nel campo sottocategoria: viene incluso comunque nel
    // salvataggio, senza obbligare a premere "+" (stessa logica dei tag).
    final pendingName = _subcategoryController.text.trim();

    setState(() {
      _isSaving = true;
      _errorMessage = null;
    });

    try {
      final repository = ref.read(expenseRepositoryProvider);
      Object? result;
      if (_isEditing) {
        await repository.updateCategory(
          categoryId: widget.category!.id,
          name: _nameController.text.trim(),
          icon: _selectedIcon,
          color: _selectedColor,
        );
        if (pendingName.isNotEmpty) {
          await repository.createSubcategory(
            categoryId: widget.category!.id,
            name: pendingName,
          );
        }
      } else {
        final created = await repository.createCategory(
          budgetId: widget.budgetId,
          name: _nameController.text.trim(),
          icon: _selectedIcon,
          color: _selectedColor,
        );
        // Le sottocategorie accodate durante la creazione nascono ora, sotto
        // la categoria appena creata.
        final subcategories = <Subcategory>[
          for (final name in [..._pendingSubcategories, if (pendingName.isNotEmpty) pendingName])
            await repository.createSubcategory(categoryId: created.id, name: name),
        ];
        result = ExpenseCategory(
          id: created.id,
          name: created.name,
          icon: created.icon,
          color: created.color,
          subcategories: subcategories,
        );
      }
      // refresh (e non invalidate) per attendere il ricaricamento: così la
      // categoria aggiornata è già nella lista quando lo schermo chiamante la usa.
      final _ = await ref.refresh(expenseCategoriesProvider(widget.budgetId).future);
      if (mounted) Navigator.of(context).pop(result);
    } catch (_) {
      setState(() {
        _isSaving = false;
        _errorMessage = 'Si è verificato un errore. Riprova.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(_isEditing ? 'Modifica categoria' : 'Nuova categoria'),
      content: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextFormField(
                controller: _nameController,
                decoration: const InputDecoration(labelText: 'Nome'),
                textCapitalization: TextCapitalization.sentences,
                autofocus: true,
                validator: (value) =>
                    (value == null || value.trim().isEmpty) ? 'Inserisci un nome' : null,
              ),
              const SizedBox(height: 16),
              Text('Sottocategorie', style: Theme.of(context).textTheme.labelLarge),
              const SizedBox(height: 8),
              if (_subcategories.isNotEmpty || _pendingSubcategories.isNotEmpty) ...[
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final subcategory in _subcategories)
                      InputChip(
                        label: Text(subcategory.name),
                        tooltip: 'Tocca per rinominare',
                        onPressed: _isSaving ? null : () => _renameSubcategory(subcategory),
                        onDeleted: _isSaving ? null : () => _removeSubcategory(subcategory),
                      ),
                    for (var i = 0; i < _pendingSubcategories.length; i++)
                      InputChip(
                        label: Text(_pendingSubcategories[i]),
                        tooltip: 'Tocca per rinominare',
                        onPressed: _isSaving ? null : () => _renamePendingSubcategory(i),
                        onDeleted: _isSaving
                            ? null
                            : () => setState(() => _pendingSubcategories.removeAt(i)),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
              ],
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _subcategoryController,
                      decoration: const InputDecoration(
                        labelText: 'Nuova sottocategoria',
                        isDense: true,
                      ),
                      textCapitalization: TextCapitalization.sentences,
                      onSubmitted: (_) => _addSubcategory(),
                    ),
                  ),
                  IconButton(
                    onPressed: _isSaving ? null : _addSubcategory,
                    icon: const Icon(Icons.add_circle_outline),
                    tooltip: 'Aggiungi sottocategoria',
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Text('Icona', style: Theme.of(context).textTheme.labelLarge),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final icon in availableCategoryIcons)
                    _IconChoice(
                      icon: icon,
                      selected: icon == _selectedIcon,
                      color: categoryColor(_selectedColor),
                      onTap: () => setState(() => _selectedIcon = icon),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              Text('Colore', style: Theme.of(context).textTheme.labelLarge),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final color in availableCategoryColors)
                    _ColorChoice(
                      color: color,
                      selected: color == _selectedColor,
                      onTap: () => setState(() => _selectedColor = color),
                    ),
                ],
              ),
              if (_errorMessage != null) ...[
                const SizedBox(height: 12),
                Text(_errorMessage!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isSaving ? null : () => Navigator.of(context).pop(),
          child: const Text('Annulla'),
        ),
        LoadingButton(
          loading: _isSaving,
          onPressed: _save,
          spinnerSize: 16,
          child: Text(_isEditing ? 'Salva' : 'Crea'),
        ),
      ],
    );
  }
}

/// Prompt di rinomina con campo precompilato. Widget a sé stante così il
/// controller vive quanto il dialog e viene smaltito nel suo dispose (un
/// dispose subito dopo showDialog cade durante l'animazione di chiusura,
/// quando il TextField è ancora agganciato). Ritorna il nuovo nome (trim)
/// oppure null se annullato.
class _RenameSubcategoryDialog extends StatefulWidget {
  const _RenameSubcategoryDialog({required this.initialName});

  final String initialName;

  @override
  State<_RenameSubcategoryDialog> createState() => _RenameSubcategoryDialogState();
}

class _RenameSubcategoryDialogState extends State<_RenameSubcategoryDialog> {
  late final TextEditingController _controller =
      TextEditingController(text: widget.initialName);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Rinomina sottocategoria'),
      content: TextField(
        controller: _controller,
        decoration: const InputDecoration(labelText: 'Nome'),
        textCapitalization: TextCapitalization.sentences,
        autofocus: true,
        onSubmitted: (value) => Navigator.of(context).pop(value.trim()),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Annulla'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_controller.text.trim()),
          child: const Text('Salva'),
        ),
      ],
    );
  }
}

class _IconChoice extends StatelessWidget {
  const _IconChoice({
    required this.icon,
    required this.selected,
    required this.color,
    required this.onTap,
  });

  final String icon;
  final bool selected;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(24),
      onTap: onTap,
      child: CircleAvatar(
        radius: 22,
        backgroundColor:
            selected ? color.withValues(alpha: 0.2) : Theme.of(context).colorScheme.surfaceContainerHighest,
        child: Icon(categoryIcon(icon), color: selected ? color : Theme.of(context).colorScheme.onSurfaceVariant),
      ),
    );
  }
}

class _ColorChoice extends StatelessWidget {
  const _ColorChoice({required this.color, required this.selected, required this.onTap});

  final String color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final swatchColor = categoryColor(color);
    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: onTap,
      child: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: swatchColor,
          shape: BoxShape.circle,
          border: selected ? Border.all(color: Theme.of(context).colorScheme.onSurface, width: 3) : null,
        ),
        child: selected ? const Icon(Icons.check, color: Colors.white, size: 18) : null,
      ),
    );
  }
}
