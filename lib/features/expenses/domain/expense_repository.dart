import 'category.dart';
import 'expense.dart';
import 'tag.dart';

/// Dati di una nuova voce da inserire in blocco (usato dall'import da screenshot).
typedef NewExpense = ({
  String title,
  double amount,
  DateTime date,
  String categoryId,
  String? subcategoryId,
  ExpenseType type,
  bool isExceptional,
  List<String> tagNames,
});

/// Astrazione su categorie e spese di un budget (vedi ARCHITECTURE.md - flow 4).
abstract class ExpenseRepository {
  /// Le categorie del budget (le predefinite vengono copiate al suo interno
  /// alla creazione), ciascuna con le proprie sottocategorie.
  Future<List<ExpenseCategory>> getCategories(String budgetId);

  /// Le tag definite nel budget (dizionario per autocomplete e filtri).
  Future<List<Tag>> getTags(String budgetId);

  /// Tutte le spese del budget, ordinate per data decrescente.
  Future<List<Expense>> getRecentExpenses(String budgetId);

  /// Crea una singola voce (uscita o entrata) in data [date].
  Future<void> addExpense({
    required String budgetId,
    required String title,
    required double amount,
    required DateTime date,
    required String categoryId,
    String? subcategoryId,
    ExpenseType type = ExpenseType.expense,
    bool isExceptional = false,
    List<String> tagNames = const [],
  });

  /// Inserisce in blocco N voci nel budget [budgetId] con la `source` indicata
  /// (default `screenshot`), in un solo round-trip. Usato dalla review dell'import.
  Future<void> addExpenses({
    required String budgetId,
    required List<NewExpense> items,
    String source = 'screenshot',
  });

  /// Crea N voci (una per ogni mese tra [startMonth] e [endMonth] inclusi),
  /// con titoli "Titolo i/N" e lo stesso `spread_group_id`.
  Future<void> addSpreadExpenses({
    required String budgetId,
    required String title,
    required double amount,
    required DateTime startMonth,
    required DateTime endMonth,
    required String categoryId,
    String? subcategoryId,
    ExpenseType type = ExpenseType.expense,
    bool isExceptional = false,
    List<String> tagNames = const [],
  });

  /// Crea una nuova categoria specifica del budget [budgetId].
  Future<ExpenseCategory> createCategory({
    required String budgetId,
    required String name,
    required String icon,
    required String color,
  });

  /// Aggiorna nome, icona e colore di una categoria esistente. Le spese restano
  /// collegate (via id), quindi la modifica si riflette su tutte automaticamente.
  Future<void> updateCategory({
    required String categoryId,
    required String name,
    required String icon,
    required String color,
  });

  /// Crea una nuova sottocategoria sotto [categoryId].
  Future<Subcategory> createSubcategory({
    required String categoryId,
    required String name,
  });

  /// Rinomina una sottocategoria esistente. Le spese restano collegate (via id),
  /// quindi la modifica si riflette su tutte automaticamente.
  Future<void> updateSubcategory({
    required String subcategoryId,
    required String name,
  });

  /// Elimina una categoria del budget (le sue sottocategorie cadono in cascata).
  /// Lancia [CategoryInUseException] se qualche spesa è ancora assegnata alla
  /// categoria o a una sua sottocategoria.
  Future<void> deleteCategory(String categoryId);

  /// Elimina una sottocategoria. Lancia [CategoryInUseException] se qualche
  /// spesa è ancora assegnata.
  Future<void> deleteSubcategory(String subcategoryId);

  /// Aggiorna tutti i campi di una spesa esistente (gli stessi della creazione).
  /// Le tag passate sostituiscono integralmente quelle precedenti.
  Future<void> updateExpense({
    required String id,
    required String budgetId,
    required String title,
    required double amount,
    required DateTime date,
    required String categoryId,
    String? subcategoryId,
    required ExpenseType type,
    bool isExceptional = false,
    List<String> tagNames = const [],
  });

  /// Applica a tutte le rate della spesa spalmata [spreadGroupId] i campi comuni:
  /// titolo base (ogni rata mantiene il proprio suffisso "i/N"), categoria,
  /// sottocategoria, tipo, flag straordinaria e tag (sostituite integralmente).
  /// Importo e data restano quelli di ciascuna rata.
  Future<void> updateSpreadGroup({
    required String spreadGroupId,
    required String budgetId,
    required String baseTitle,
    required String categoryId,
    String? subcategoryId,
    required ExpenseType type,
    bool isExceptional = false,
    List<String> tagNames = const [],
  });

  /// Elimina una singola spesa.
  Future<void> deleteExpense(String id);

  /// Elimina tutte le spese con lo stesso [spreadGroupId] (spesa spalmata).
  Future<void> deleteSpreadGroup(String spreadGroupId);
}
