import 'package:flutter/material.dart';

import '../../../../core/utils/formatters.dart';
import '../../domain/category.dart';
import '../../domain/tag.dart';
import '../utils/expense_summary.dart';

/// Card dei filtri condivisa tra la pagina di riepilogo (grafici) e la home del
/// budget: periodo ([periodSection], di solito un [PeriodFilterSection]),
/// categorie, sottocategorie (limitate alle categorie scelte) e tag, tutti come
/// menù a tendina a selezione multipla ([MultiSelectFilterMenu], compatti anche
/// con molte voci), più il filtro "Escludi spese straordinarie" e, se
/// [onShowFutureChanged] è valorizzato, "Mostra movimenti futuri".
class ExpenseFiltersCard extends StatelessWidget {
  const ExpenseFiltersCard({
    super.key,
    required this.categories,
    required this.tags,
    required this.categoryIds,
    required this.subcategoryIds,
    required this.tagIds,
    required this.onToggleCategory,
    required this.onToggleSubcategory,
    required this.onToggleTag,
    required this.excludeExceptional,
    required this.onExcludeExceptionalChanged,
    this.periodSection,
    this.showFuture = false,
    this.onShowFutureChanged,
  });

  final List<ExpenseCategory> categories;
  final List<Tag> tags;
  final Set<String> categoryIds;
  final Set<String> subcategoryIds;
  final Set<String> tagIds;
  final ValueChanged<String> onToggleCategory;
  final ValueChanged<String> onToggleSubcategory;
  final ValueChanged<String> onToggleTag;
  final bool excludeExceptional;
  final ValueChanged<bool> onExcludeExceptionalChanged;

  /// Sezione periodo mostrata in cima alla card.
  final Widget? periodSection;

  /// Filtro "Mostra movimenti futuri" (solo home): nascosto se il callback è null.
  final bool showFuture;
  final ValueChanged<bool>? onShowFutureChanged;

  @override
  Widget build(BuildContext context) {
    final subOptions = <Subcategory>[
      for (final c in categories)
        if (categoryIds.contains(c.id)) ...c.subcategories,
    ];

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (periodSection != null) ...[
              periodSection!,
              const SizedBox(height: 14),
            ],
            MultiSelectFilterMenu(
              label: 'Categorie',
              options: [for (final c in categories) (id: c.id, name: c.name)],
              selected: categoryIds,
              onToggle: onToggleCategory,
              emptyText: 'Nessuna categoria',
            ),
            // Il menù Sottocategorie compare solo quando almeno una categoria
            // selezionata ha delle sottocategorie (come prima con le chip).
            if (subOptions.isNotEmpty) ...[
              const SizedBox(height: 12),
              MultiSelectFilterMenu(
                label: 'Sottocategorie',
                options: [for (final s in subOptions) (id: s.id, name: s.name)],
                selected: subcategoryIds,
                onToggle: onToggleSubcategory,
              ),
            ],
            const SizedBox(height: 12),
            // Il filtro Tag c'è sempre; se non ci sono ancora tag, il campo lo
            // segnala ed è disabilitato.
            MultiSelectFilterMenu(
              label: 'Tag',
              options: [for (final t in tags) (id: t.id, name: t.name)],
              selected: tagIds,
              onToggle: onToggleTag,
              emptyText: 'Nessuna tag ancora',
            ),
            const SizedBox(height: 4),
            _CheckboxRow(
              label: 'Escludi spese straordinarie',
              value: excludeExceptional,
              onChanged: onExcludeExceptionalChanged,
            ),
            if (onShowFutureChanged != null)
              _CheckboxRow(
                label: 'Mostra movimenti futuri',
                value: showFuture,
                onChanged: onShowFutureChanged!,
              ),
          ],
        ),
      ),
    );
  }
}

typedef FilterOption = ({String id, String name});

/// Filtro a menù a tendina a selezione multipla (checkbox), compatto anche con
/// molte voci: il campo mostra "Tutte" o l'elenco delle selezionate. Selezione
/// vuota = "Tutte"; semantica OR coerente tra i filtri. Il menù resta aperto
/// durante la selezione. Se non ci sono opzioni, il campo è disabilitato e
/// mostra [emptyText].
class MultiSelectFilterMenu extends StatelessWidget {
  const MultiSelectFilterMenu({
    super.key,
    required this.label,
    required this.options,
    required this.selected,
    required this.onToggle,
    this.emptyText = 'Nessuna voce',
  });

  final String label;
  final List<FilterOption> options;
  final Set<String> selected;
  final ValueChanged<String> onToggle;
  final String emptyText;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final empty = options.isEmpty;
    final selectedNames = [
      for (final o in options)
        if (selected.contains(o.id)) o.name,
    ];
    final text = empty
        ? emptyText
        : selectedNames.isEmpty
            ? 'Tutte'
            : selectedNames.join(', ');
    final muted = empty || selectedNames.isEmpty;

    Widget field(VoidCallback? onTap) => InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: InputDecorator(
            decoration: InputDecoration(labelText: label, isDense: true),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    text,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: muted ? scheme.onSurfaceVariant : scheme.onSurface,
                      fontStyle: empty ? FontStyle.italic : FontStyle.normal,
                    ),
                  ),
                ),
                Icon(Icons.arrow_drop_down, color: scheme.onSurfaceVariant),
              ],
            ),
          ),
        );

    if (empty) return field(null);

    return MenuAnchor(
      menuChildren: [
        for (final o in options)
          SizedBox(
            width: 260,
            child: CheckboxListTile(
              value: selected.contains(o.id),
              onChanged: (_) => onToggle(o.id),
              title: Text(o.name),
              dense: true,
              controlAffinity: ListTileControlAffinity.leading,
            ),
          ),
      ],
      builder: (context, controller, _) => field(
        () => controller.isOpen ? controller.close() : controller.open(),
      ),
    );
  }
}

/// Sezione Periodo della card filtri: dropdown dei preset e, se il periodo è
/// personalizzato, i due campi data Da/A (estremi inclusivi).
class PeriodFilterSection extends StatelessWidget {
  const PeriodFilterSection({
    super.key,
    required this.period,
    required this.customStart,
    required this.customEnd,
    required this.onPeriodChanged,
    required this.onCustomStartChanged,
    required this.onCustomEndChanged,
  });

  final SummaryPeriod period;
  final DateTime? customStart;
  final DateTime? customEnd;
  final ValueChanged<SummaryPeriod> onPeriodChanged;
  final ValueChanged<DateTime> onCustomStartChanged;
  final ValueChanged<DateTime> onCustomEndChanged;

  Future<void> _pickDate(
    BuildContext context,
    DateTime? current,
    ValueChanged<DateTime> onPicked,
  ) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: current ?? DateTime.now(),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked != null) onPicked(picked);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DropdownButtonFormField<SummaryPeriod>(
          initialValue: period,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Periodo', isDense: true),
          items: [
            for (final p in SummaryPeriod.values)
              DropdownMenuItem(value: p, child: Text(p.label)),
          ],
          onChanged: (value) {
            if (value != null) onPeriodChanged(value);
          },
        ),
        if (period == SummaryPeriod.custom) ...[
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _DateField(
                  label: 'Da',
                  value: customStart,
                  onTap: () => _pickDate(context, customStart, onCustomStartChanged),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _DateField(
                  label: 'A',
                  value: customEnd,
                  onTap: () => _pickDate(context, customEnd, onCustomEndChanged),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

/// Campo data tappabile (apre il date picker) usato dal periodo personalizzato.
class _DateField extends StatelessWidget {
  const _DateField({required this.label, required this.value, required this.onTap});

  final String label;
  final DateTime? value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: InputDecorator(
        decoration: InputDecoration(labelText: label, isDense: true),
        child: Text(
          value != null ? formatDate(value!) : 'gg/mm/aaaa',
          style: TextStyle(
            color: value != null
                ? Theme.of(context).colorScheme.onSurface
                : Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}

/// Riga compatta con una checkbox di filtro (es. "Escludi spese straordinarie").
class _CheckboxRow extends StatelessWidget {
  const _CheckboxRow({required this.label, required this.value, required this.onChanged});

  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => onChanged(!value),
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            Checkbox(
              value: value,
              onChanged: (v) => onChanged(v ?? false),
              visualDensity: VisualDensity.compact,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(label, style: Theme.of(context).textTheme.bodyMedium),
            ),
          ],
        ),
      ),
    );
  }
}
