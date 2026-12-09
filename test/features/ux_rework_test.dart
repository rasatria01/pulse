import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pulse/features/capture/capture_sheet.dart';
import 'package:pulse/features/capture/capture_strings.dart';
import 'package:pulse/features/finance/categories.dart';
import 'package:pulse/features/finance/finance_screen.dart';
import 'package:pulse/features/finance/finance_strings.dart';
import 'package:pulse/features/finance/summary_entry.dart';
import 'package:pulse/features/finance/summary_screen.dart';
import 'package:pulse/features/notes/markdown_editing.dart';
import 'package:pulse/features/today/today_screen.dart';
import 'package:pulse/ui/widgets/widgets.dart';

import 'support.dart';

Finder _button(String label) => find.byWidgetPredicate(
  (w) => w is PButton && (w.semanticLabel ?? w.label) == label,
);

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Back on a tab goes to Today, after any page inside it', (
    tester,
  ) async {
    await pumpApp(tester);
    await _tap(tester, find.byKey(const ValueKey('tab-finance')));
    await _tap(tester, find.byType(SummaryEntry));
    expect(find.byType(SummaryScreen), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(FinanceScreen), findsOneWidget);
    expect(find.byType(SummaryScreen), findsNothing);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(TodayScreen), findsOneWidget);
  });

  testWidgets('Finance adds a transaction, and says why Transfer cannot', (
    tester,
  ) async {
    await pumpApp(tester);
    await _tap(tester, find.byKey(const ValueKey('tab-finance')));
    await _tap(tester, _button(FinanceStrings.transfer));
    expect(find.text(FinanceStrings.transferNeedsWallets), findsOneWidget);
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      _button(FinanceStrings.addTransaction),
      150,
      scrollable: find
          .descendant(
            of: find.byType(CustomScrollView),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await _tap(tester, _button(FinanceStrings.addTransaction));
    expect(find.byType(CaptureSheet), findsOneWidget);
    expect(find.text(CaptureStrings.transactionExample), findsOneWidget);
    await tester.enterText(
      find.descendant(
        of: find.byType(CaptureSheet),
        matching: find.byType(EditableText),
      ),
      '25rb kopi',
    );
    await tester.pumpAndSettle();
    // No sign needed here: it is a transaction, not a bill.
    expect(
      find.byWidgetPredicate((w) => w is PChip && w.label == 'Expense'),
      findsOneWidget,
    );
  });

  testWidgets('Settings opens Categories', (tester) async {
    await pumpApp(tester);
    await _tap(tester, _button('Settings'));
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('settings-categories')),
      150,
      scrollable: find.byType(Scrollable).last,
    );
    await _tap(tester, find.byKey(const ValueKey('settings-categories')));
    expect(find.byType(CategoriesScreen), findsOneWidget);
    expect(_button(FinanceStrings.addCategory), findsOneWidget);
  });

  test('money fields group digits and leave other text alone', () {
    String typed(String text, {String old = '', int? cursor}) =>
        MoneyFormatter()
            .formatEditUpdate(
              TextEditingValue(text: old),
              TextEditingValue(
                text: text,
                selection: TextSelection.collapsed(
                  offset: cursor ?? text.length,
                ),
              ),
            )
            .text;
    expect(typed('1500000'), '1.500.000');
    expect(typed('-50000'), '-50.000');
    expect(typed('1.5000', old: '1.500'), '15.000');
    expect(typed('25rb'), '25rb');
    expect(typed('-'), '-');
    // A decimal is not silently made a hundred times bigger.
    expect(typed('50000.00'), '50000.00');
    expect(typed('1.', old: '1'), '1.');
    expect(typed('1.5', old: '1.'), '1.5');
    // Backspace just after a separator takes the digit before it.
    expect(typed('1500', old: '1.500', cursor: 1), '500');
  });

  test('highlighting keeps the task link in the text', () {
    const text = '- [ ] beli susu ^tx3x3mn';
    const hidden = TextStyle(fontSize: 0.01);
    final spans = highlightMarkdown(text, (
      heading: const TextStyle(),
      marker: const TextStyle(),
      code: const TextStyle(),
      token: hidden,
    ));
    expect(spans.map((s) => s.text).join(), text);
    expect(spans.singleWhere((s) => s.style == hidden).text, '^tx3x3mn');
  });
}
