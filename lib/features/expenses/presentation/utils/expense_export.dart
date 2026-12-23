// Esportazione della lista movimenti in un file Excel (.xlsx).
//
// Funzione pura (nessuna dipendenza da Flutter/Supabase): riceve le voci già
// filtrate dalla home e produce i byte del file, poi condiviso dalla UI.
// Testata in test/expense_export_test.dart.

import 'package:excel/excel.dart';

import '../../domain/category.dart';
import '../../domain/expense.dart';
import '../../domain/tag.dart';

const _sheetName = 'Movimenti';

const _headers = [
  'Data',
  'Tipo',
  'Titolo',
  'Categoria',
  'Sottocategoria',
  'Tag',
  'Importo',
  'Straordinaria',
  'Spalmata',
];

/// Genera il file .xlsx con una riga per voce, nell'ordine ricevuto. Data e
/// importo sono celle native (data e numero), così in Excel si possono ordinare
/// e sommare; l'importo è sempre positivo, il segno è dato dalla colonna Tipo.
List<int> buildExpensesXlsx(
  List<Expense> expenses, {
  required List<ExpenseCategory> categories,
  required List<Tag> tags,
}) {
  final categoryById = {for (final c in categories) c.id: c};
  final subcategoryNameById = {
    for (final c in categories)
      for (final s in c.subcategories) s.id: s.name,
  };
  final tagNameById = {for (final t in tags) t.id: t.name};

  final excel = Excel.createExcel();
  excel.rename(excel.getDefaultSheet()!, _sheetName);
  final sheet = excel[_sheetName];

  sheet.appendRow([for (final h in _headers) TextCellValue(h)]);
  for (var i = 0; i < _headers.length; i++) {
    sheet.cell(CellIndex.indexByColumnRow(columnIndex: i, rowIndex: 0)).cellStyle =
        CellStyle(bold: true);
  }

  for (final e in expenses) {
    final tagNames = [
      for (final id in e.tagIds)
        if (tagNameById[id] != null) tagNameById[id]!,
    ];
    sheet.appendRow([
      DateCellValue.fromDateTime(e.date),
      TextCellValue(e.isIncome ? 'Entrata' : 'Uscita'),
      TextCellValue(e.title),
      TextCellValue(categoryById[e.categoryId]?.name ?? ''),
      TextCellValue(subcategoryNameById[e.subcategoryId] ?? ''),
      TextCellValue(tagNames.join(', ')),
      DoubleCellValue(e.amount),
      TextCellValue(e.isExceptional ? 'Sì' : ''),
      TextCellValue(e.spreadGroupId != null ? 'Sì' : ''),
    ]);
  }

  sheet.setColumnWidth(0, 12);
  sheet.setColumnWidth(2, 32);
  sheet.setColumnWidth(3, 16);
  sheet.setColumnWidth(4, 16);
  sheet.setColumnWidth(5, 20);
  return excel.encode()!;
}

/// Nome del file esportato, es. `coBudget_Casa_2026-12-23.xlsx` (caratteri non
/// validi nei nomi file sostituiti da `_`).
String expensesExportFileName(String budgetName, DateTime now) {
  final safeName = budgetName.trim().replaceAll(RegExp(r'[^\w\-]+'), '_');
  final date = '${now.year.toString().padLeft(4, '0')}-'
      '${now.month.toString().padLeft(2, '0')}-'
      '${now.day.toString().padLeft(2, '0')}';
  return safeName.isEmpty ? 'coBudget_$date.xlsx' : 'coBudget_${safeName}_$date.xlsx';
}
