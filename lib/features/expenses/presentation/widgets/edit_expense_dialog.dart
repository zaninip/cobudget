import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/loading_button.dart';
import '../../../categorization/data/supabase_category_learning_repository.dart';
import '../../../categorization/presentation/learning_feedback.dart';
import '../../data/supabase_expense_repository.dart';
import '../../domain/expense.dart';
import 'category_selector.dart';
import 'exceptional_expense_checkbox.dart';
import 'tag_selector.dart';

/// Ambito di applicazione delle modifiche a una rata di una spesa spalmata.
enum _SpreadScope { single, all }

/// Dialog per modificare una spesa esistente: tutti i campi della creazione
/// (tipo, titolo, importo, data, categoria/sottocategoria, tag, straordinaria).
/// Per una rata di una spesa spalmata chiede se applicare le modifiche solo a
/// quella rata o a tutte (importo e data restano comunque della singola rata).
class EditExpenseDialog extends ConsumerStatefulWidget {
  const EditExpenseDialog({super.key, required this.expense});

  final Expense expense;

  @override
  ConsumerState<EditExpenseDialog> createState() => _EditExpenseDialogState();
}

class _EditExpenseDialogState extends ConsumerState<EditExpenseDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _titleController = TextEditingController(text: widget.expense.title);
  late final _amountController = TextEditingController(
    text: widget.expense.amount.toStringAsFixed(2),
  );

  late String? _categoryId = widget.expense.categoryId;
  late String? _subcategoryId = widget.expense.subcategoryId;
  late DateTime _date = widget.expense.date;
  late ExpenseType _type = widget.expense.type;
  late bool _isExceptional = widget.expense.isExceptional;
  // Inizializzato (lazy) dai tagIds della spesa appena le tag sono caricate.
  List<String>? _tagNames;

  bool _isSaving = false;
  String? _errorMessage;

  @override
  void dispose() {
    _titleController.dispose();
    _amountController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;

    final spreadGroupId = widget.expense.spreadGroupId;
    var scope = _SpreadScope.single;
    if (spreadGroupId != null) {
      final chosen = await showDialog<_SpreadScope>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Spesa spalmata'),
          content: const Text(
            'Questa voce è una rata di una spesa spalmata su più mesi. Vuoi applicare '
            'le modifiche solo a questa rata o a tutte?\n\n'
            'Con "Tutte le rate" titolo, tipo, categoria, tag e "straordinaria" '
            'vengono aggiornati su ogni rata; importo e data solo su questa.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Annulla'),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(_SpreadScope.single),
              child: const Text('Solo questa'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(_SpreadScope.all),
              child: const Text('Tutte le rate'),
            ),
          ],
        ),
      );
      if (chosen == null) return;
      scope = chosen;
    }

    setState(() {
      _isSaving = true;
      _errorMessage = null;
    });

    try {
      final title = _titleController.text.trim();
      final repository = ref.read(expenseRepositoryProvider);
      final tagNames = _tagNames ?? const <String>[];
      if (scope == _SpreadScope.all) {
        await repository.updateSpreadGroup(
          spreadGroupId: spreadGroupId!,
          budgetId: widget.expense.budgetId,
          baseTitle: title,
          categoryId: _categoryId!,
          subcategoryId: _subcategoryId,
          type: _type,
          isExceptional: _isExceptional,
          tagNames: tagNames,
        );
      }
      // Importo e data sono sempre della singola rata; con "tutte le rate" il
      // titolo di questa riceve comunque il proprio suffisso "i/N".
      await repository.updateExpense(
        id: widget.expense.id,
        budgetId: widget.expense.budgetId,
        title: scope == _SpreadScope.all ? spreadTitle(title, widget.expense.title) : title,
        amount: parseAmount(_amountController.text)!,
        date: _date,
        categoryId: _categoryId!,
        subcategoryId: _subcategoryId,
        type: _type,
        isExceptional: _isExceptional,
        tagNames: tagNames,
      );
      // Alimenta la memoria di categorizzazione con la scelta dell'utente. Best-effort.
      var learningOk = true;
      try {
        await ref.read(categoryLearningRepositoryProvider).recordChoices(
          budgetId: widget.expense.budgetId,
          entries: [
            (
              title: spreadGroupId != null ? spreadBaseTitle(title) : title,
              categoryId: _categoryId!,
              subcategoryId: _subcategoryId,
            ),
          ],
        );
      } catch (_) {
        learningOk = false;
      }
      ref.invalidate(recentExpensesProvider(widget.expense.budgetId));
      ref.invalidate(tagsProvider(widget.expense.budgetId));
      if (mounted) {
        if (!learningOk) showLearningWarning(context);
        Navigator.of(context).pop();
      }
    } catch (_) {
      setState(() {
        _isSaving = false;
        _errorMessage = 'Si è verificato un errore. Riprova.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final categoriesAsync = ref.watch(expenseCategoriesProvider(widget.expense.budgetId));
    final tagsAsync = ref.watch(tagsProvider(widget.expense.budgetId));
    // Risolve i tagIds della spesa nei rispettivi nomi, una volta sole appena
    // le tag del budget sono disponibili.
    if (_tagNames == null && tagsAsync.hasValue) {
      final nameById = {for (final t in tagsAsync.value!) t.id: t.name};
      _tagNames = [
        for (final id in widget.expense.tagIds)
          if (nameById[id] != null) nameById[id]!,
      ];
    }

    return AlertDialog(
      title: const Text('Modifica spesa'),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: double.infinity,
                child: SegmentedButton<ExpenseType>(
                  segments: const [
                    ButtonSegment(
                      value: ExpenseType.expense,
                      label: Text('Uscita'),
                      icon: Icon(Icons.south_west),
                    ),
                    ButtonSegment(
                      value: ExpenseType.income,
                      label: Text('Entrata'),
                      icon: Icon(Icons.north_east),
                    ),
                  ],
                  selected: {_type},
                  onSelectionChanged: (selection) => setState(() => _type = selection.first),
                ),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _titleController,
                decoration: const InputDecoration(labelText: 'Titolo'),
                textCapitalization: TextCapitalization.sentences,
                autofocus: true,
                validator: (value) =>
                    (value == null || value.trim().isEmpty) ? 'Inserisci un titolo' : null,
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _amountController,
                decoration: const InputDecoration(labelText: 'Importo', prefixText: '€ '),
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                validator: (value) {
                  final amount = parseAmount(value ?? '');
                  if (amount == null || amount <= 0) return 'Inserisci un importo valido';
                  return null;
                },
              ),
              const SizedBox(height: 16),
              InkWell(
                onTap: () async {
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: _date,
                    firstDate: DateTime(2000),
                    lastDate: DateTime(2100),
                  );
                  if (picked != null) setState(() => _date = picked);
                },
                borderRadius: BorderRadius.circular(14),
                child: InputDecorator(
                  decoration: const InputDecoration(labelText: 'Data'),
                  child: Text(formatDate(_date)),
                ),
              ),
              const SizedBox(height: 16),
              categoriesAsync.when(
                data: (categories) => CategorySelector(
                  budgetId: widget.expense.budgetId,
                  categories: categories,
                  categoryId: _categoryId,
                  subcategoryId: _subcategoryId,
                  onCategoryChanged: (value) => setState(() {
                    _categoryId = value;
                    _subcategoryId = null;
                  }),
                  onSubcategoryChanged: (value) => setState(() => _subcategoryId = value),
                ),
                loading: () => const Center(child: Padding(
                  padding: EdgeInsets.all(8),
                  child: CircularProgressIndicator(),
                )),
                error: (error, _) => Text('Errore nel caricamento delle categorie: $error'),
              ),
              const SizedBox(height: 16),
              TagSelector(
                budgetId: widget.expense.budgetId,
                selectedNames: _tagNames ?? const [],
                onChanged: (value) => setState(() => _tagNames = value),
              ),
              const SizedBox(height: 4),
              ExceptionalExpenseCheckbox(
                value: _isExceptional,
                onChanged: (value) => setState(() => _isExceptional = value),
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
          child: const Text('Salva'),
        ),
      ],
    );
  }
}
