import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shad/shad.dart';

import '../../app/di.dart';
import '../../domain/entities/category.dart';
import '../../ui/widgets/widgets.dart';
import 'category_sheet.dart';
import 'finance_strings.dart';
import 'form_fields.dart';

/// The categories of both kinds, with adding, editing and restoring.
class CategoriesSection extends ConsumerStatefulWidget {
  const CategoriesSection({super.key});

  @override
  ConsumerState<CategoriesSection> createState() => _CategoriesSectionState();
}

class _CategoriesSectionState extends ConsumerState<CategoriesSection> {
  bool _showArchived = false;

  Future<void> _open([Category? category]) => showPSheet<void>(
    context: Navigator.of(context, rootNavigator: true).context,
    builder: (context) => CategorySheet(category: category),
  );

  @override
  Widget build(BuildContext context) {
    final all = ref.watch(categoriesProvider).value ?? const <Category>[];
    final muted = ShadTheme.of(context).colorScheme.mutedForeground;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PSectionHeader(
          FinanceStrings.categories,
          trailing: PButton.ghost(
            icon: LucideIcons.plus,
            semanticLabel: FinanceStrings.newCategoryAction,
            onPressed: _open,
          ),
        ),
        for (final (kind, label) in const [
          (CategoryKind.outcome, FinanceStrings.spendingCategories),
          (CategoryKind.income, FinanceStrings.incomeCategories),
        ])
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: MelaSpace.s4,
              vertical: MelaSpace.s2,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: MelaSpace.s2,
              children: [
                Text(
                  label,
                  style: MelaText.captionStrong.copyWith(color: muted),
                ),
                Wrap(
                  spacing: MelaSpace.s2,
                  runSpacing: MelaSpace.s2,
                  children: [
                    for (final c in all)
                      if (c.kind == kind && (_showArchived || !c.isArchived))
                        PChip(
                          key: ValueKey('category-${kind.name}-${c.slug}'),
                          field: label,
                          label: c.name,
                          icon: c.isArchived ? LucideIcons.archive : null,
                          dotColor: c.isArchived ? null : c.color,
                          onPressed: () => _open(c),
                        ),
                  ],
                ),
              ],
            ),
          ),
        if (all.any((c) => c.isArchived))
          Center(
            child: PButton.ghost(
              label: _showArchived
                  ? FinanceStrings.hideArchivedCategories
                  : FinanceStrings.showArchivedCategories,
              size: PButtonSize.sm,
              onPressed: () => setState(() => _showArchived = !_showArchived),
            ),
          ),
        AddButton(label: FinanceStrings.addCategory, onPressed: _open),
      ],
    );
  }
}

/// Categories on their own, opened from Settings.
class CategoriesScreen extends StatelessWidget {
  const CategoriesScreen({super.key});

  @override
  Widget build(BuildContext context) => PScreen(
    title: FinanceStrings.categories,
    onBack: context.pop,
    child: ListView(children: const [CategoriesSection()]),
  );
}
