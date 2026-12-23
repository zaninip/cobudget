/// Tipo di movimento: uscita (spesa) o entrata.
enum ExpenseType {
  expense,
  income;

  static ExpenseType fromName(String? value) =>
      value == 'income' ? ExpenseType.income : ExpenseType.expense;
}

/// Una voce salvata nel budget: uscita o entrata (vedi DATABASE_SCHEMA.md).
class Expense {
  const Expense({
    required this.id,
    required this.budgetId,
    required this.title,
    required this.amount,
    required this.date,
    required this.categoryId,
    this.subcategoryId,
    this.spreadGroupId,
    this.type = ExpenseType.expense,
    this.isExceptional = false,
    this.tagIds = const [],
  });

  factory Expense.fromMap(Map<String, dynamic> map) {
    return Expense(
      id: map['id'] as String,
      budgetId: map['budget_id'] as String,
      title: map['title'] as String,
      amount: (map['amount'] as num).toDouble(),
      date: DateTime.parse(map['date'] as String),
      categoryId: map['category_id'] as String,
      subcategoryId: map['subcategory_id'] as String?,
      spreadGroupId: map['spread_group_id'] as String?,
      type: ExpenseType.fromName(map['type'] as String?),
      isExceptional: (map['is_exceptional'] as bool?) ?? false,
      // Embedding PostgREST: `expense_tags(tag_id)` -> lista di id tag.
      tagIds: [
        for (final row in (map['expense_tags'] as List?) ?? const [])
          (row as Map)['tag_id'] as String,
      ],
    );
  }

  final String id;
  final String budgetId;
  final String title;
  final double amount;
  final DateTime date;
  final String categoryId;
  final String? subcategoryId;
  final String? spreadGroupId;
  final ExpenseType type;

  /// Spesa straordinaria/eccezionale: escludibile dai grafici e dalla lista
  /// tramite il filtro dedicato.
  final bool isExceptional;

  /// Id delle tag applicate (relazione N-a-N via `expense_tags`).
  final List<String> tagIds;

  bool get isIncome => type == ExpenseType.income;
}

// Suffisso "i/N" che identifica la rata di una spesa spalmata.
final _spreadSuffixRe = RegExp(r'\s+\d+/\d+$');

/// Titolo base di una rata, senza il suffisso "i/N" ("Netflix 3/12" -> "Netflix").
String spreadBaseTitle(String title) => title.replaceFirst(_spreadSuffixRe, '').trim();

/// Nuovo titolo di una rata: [baseTitle] seguito dal suffisso "i/N" del titolo
/// attuale [currentTitle] (se non ce l'ha, resta solo il titolo base).
String spreadTitle(String baseTitle, String currentTitle) {
  final suffix = _spreadSuffixRe.firstMatch(currentTitle)?.group(0)?.trim();
  final base = spreadBaseTitle(baseTitle);
  return suffix == null ? base : '$base $suffix';
}
