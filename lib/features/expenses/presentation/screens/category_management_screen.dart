import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/supabase_expense_repository.dart';
import '../../domain/category.dart';
import '../utils/category_visuals.dart';
import '../widgets/category_in_use_dialog.dart';
import '../widgets/new_category_dialog.dart';

/// Schermata "Gestione categorie": elenca le categorie del budget (le predefinite
/// vengono copiate al suo interno alla creazione, vedi 0014_budget_owned_categories.sql)
/// e permette di modificarne icona, nome, colore e sottocategorie, di crearne di
/// nuove o di eliminarle. Le spese già salvate puntano alla categoria via id e si
/// adeguano automaticamente; una categoria con spese assegnate non è eliminabile
/// (popup "categoria in uso", protetto a monte dalla FK di expenses).
class CategoryManagementScreen extends ConsumerWidget {
  const CategoryManagementScreen({super.key, required this.budgetId});

  final String budgetId;

  Future<void> _edit(BuildContext context, ExpenseCategory category) {
    return showDialog(
      context: context,
      builder: (_) => NewCategoryDialog(budgetId: budgetId, category: category),
    );
  }

  Future<void> _create(BuildContext context) {
    return showDialog(
      context: context,
      builder: (_) => NewCategoryDialog(budgetId: budgetId),
    );
  }

  Future<void> _delete(
    BuildContext context,
    WidgetRef ref,
    ExpenseCategory category, {
    required bool isLast,
  }) async {
    // Ogni spesa richiede una categoria: il budget deve conservarne almeno una.
    if (isLast) {
      await showDialog(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Impossibile eliminare'),
          content: const Text(
            'Questa è l\'ultima categoria del budget: ogni spesa deve averne una, '
            'quindi deve esisterne almeno una.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('OK'),
            ),
          ],
        ),
      );
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Eliminare "${category.name}"?'),
        content: Text(
          category.subcategories.isEmpty
              ? 'La categoria verrà eliminata definitivamente.'
              : 'Verranno eliminate definitivamente anche le sue sottocategorie.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Annulla'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Elimina'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    try {
      await ref.read(expenseRepositoryProvider).deleteCategory(category.id);
      ref.invalidate(expenseCategoriesProvider(budgetId));
    } on CategoryInUseException {
      if (context.mounted) await showCategoryInUseDialog(context);
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Si è verificato un errore. Riprova.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final categoriesAsync = ref.watch(expenseCategoriesProvider(budgetId));

    return Scaffold(
      appBar: AppBar(title: const Text('Gestione categorie')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _create(context),
        icon: const Icon(Icons.add),
        label: const Text('Nuova'),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: categoriesAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (error, _) =>
                  Center(child: Text('Errore nel caricamento delle categorie: $error')),
              data: (categories) => ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
                itemCount: categories.length,
                separatorBuilder: (_, __) => const SizedBox(height: 8),
                itemBuilder: (context, index) {
                  final category = categories[index];
                  return _CategoryTile(
                    category: category,
                    onTap: () => _edit(context, category),
                    onDelete: () => _delete(
                      context,
                      ref,
                      category,
                      isLast: categories.length == 1,
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CategoryTile extends StatelessWidget {
  const _CategoryTile({required this.category, required this.onTap, required this.onDelete});

  final ExpenseCategory category;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final color = categoryColor(category.color);
    final subtitle = switch (category.subcategories.length) {
      0 => 'Nessuna sottocategoria',
      1 => '1 sottocategoria',
      final n => '$n sottocategorie',
    };

    return Card(
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        onTap: onTap,
        leading: CircleAvatar(
          backgroundColor: color.withValues(alpha: 0.18),
          child: Icon(categoryIcon(category.icon), color: color),
        ),
        title: Text(category.name),
        subtitle: Text(subtitle),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.edit_outlined),
            IconButton(
              icon: const Icon(Icons.delete_outline),
              tooltip: 'Elimina categoria',
              onPressed: onDelete,
            ),
          ],
        ),
      ),
    );
  }
}
