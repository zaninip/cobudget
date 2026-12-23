import 'package:cobudget/features/expenses/domain/category.dart';
import 'package:cobudget/features/expenses/domain/expense.dart';
import 'package:cobudget/features/expenses/domain/tag.dart';
import 'package:cobudget/features/expenses/presentation/utils/expense_export.dart';
import 'package:excel/excel.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const categories = [
    ExpenseCategory(
      id: 'c1',
      name: 'Casa',
      icon: 'home',
      color: '#0891B2',
      subcategories: [Subcategory(id: 's1', name: 'Bollette')],
    ),
  ];
  const tags = [Tag(id: 't1', name: 'vacanza'), Tag(id: 't2', name: 'lavoro')];

  group('buildExpensesXlsx', () {
    test('intestazione e una riga per voce con celle tipizzate', () {
      final bytes = buildExpensesXlsx(
        [
          Expense(
            id: 'e1',
            budgetId: 'b',
            title: 'Luce 2/6',
            amount: 42.5,
            date: DateTime(2026, 11, 3),
            categoryId: 'c1',
            subcategoryId: 's1',
            spreadGroupId: 'g',
            isExceptional: true,
            tagIds: const ['t1', 't2'],
          ),
          Expense(
            id: 'e2',
            budgetId: 'b',
            title: 'Stipendio',
            amount: 1500,
            date: DateTime(2026, 11, 27),
            categoryId: 'c1',
            type: ExpenseType.income,
          ),
        ],
        categories: categories,
        tags: tags,
      );

      final excel = Excel.decodeBytes(bytes);
      expect(excel.tables.keys, ['Movimenti']);
      final rows = excel['Movimenti'].rows;
      expect(rows, hasLength(3));
      expect(rows[0].map((c) => c?.value.toString()).toList(), [
        'Data',
        'Tipo',
        'Titolo',
        'Categoria',
        'Sottocategoria',
        'Tag',
        'Importo',
        'Straordinaria',
        'Spalmata',
      ]);

      final first = rows[1];
      expect(first[0]?.value, const DateCellValue(year: 2026, month: 11, day: 3));
      expect(first[1]?.value.toString(), 'Uscita');
      expect(first[2]?.value.toString(), 'Luce 2/6');
      expect(first[3]?.value.toString(), 'Casa');
      expect(first[4]?.value.toString(), 'Bollette');
      expect(first[5]?.value.toString(), 'vacanza, lavoro');
      expect(first[6]?.value, const DoubleCellValue(42.5));
      expect(first[7]?.value.toString(), 'Sì');
      expect(first[8]?.value.toString(), 'Sì');

      final second = rows[2];
      expect(second[1]?.value.toString(), 'Entrata');
      expect(second[4]?.value.toString() ?? '', '');
      expect(second[7]?.value.toString() ?? '', '');
    });

    test('lista vuota => solo intestazione', () {
      final bytes = buildExpensesXlsx(const [], categories: categories, tags: tags);
      expect(Excel.decodeBytes(bytes)['Movimenti'].rows, hasLength(1));
    });
  });

  group('expensesExportFileName', () {
    test('nome budget e data, caratteri non validi sostituiti', () {
      expect(
        expensesExportFileName('Casa / Mare', DateTime(2026, 1, 5)),
        'coBudget_Casa_Mare_2026-01-05.xlsx',
      );
    });

    test('nome vuoto => solo data', () {
      expect(expensesExportFileName('  ', DateTime(2026, 12, 23)), 'coBudget_2026-12-23.xlsx');
    });
  });
}
