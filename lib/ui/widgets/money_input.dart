import 'package:flutter/services.dart';

import 'amount_text.dart';

const moneyKeyboard = TextInputType.numberWithOptions(signed: true);

final _plain = RegExp(r'^-?[\d.]+$');
// What the formatter itself writes, or digits not yet grouped.
final _ours = RegExp(r'^-?(\d*|\d{1,3}(\.\d{3})*)$');

/// Groups digits as they are typed: 1500000 -> 1.500.000. Anything else, such
/// as a pasted "25rb" or "50000.00", is left alone for validation to judge.
class MoneyFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final old = oldValue.text;
    var text = newValue.text;
    if (!_plain.hasMatch(text) || !_ours.hasMatch(old)) return newValue;
    // A dot that was just typed or pasted may mean a decimal: keep it.
    var head = 0;
    while (head < old.length && head < text.length && old[head] == text[head]) {
      head++;
    }
    var tail = 0;
    while (tail < old.length - head &&
        tail < text.length - head &&
        old[old.length - 1 - tail] == text[text.length - 1 - tail]) {
      tail++;
    }
    if (text.substring(head, text.length - tail).contains('.')) return newValue;
    var cursor = newValue.selection.end;
    // Deleting only a separator would be undone at once: take the digit too.
    if (text.length == old.length - 1 &&
        cursor > 0 &&
        cursor < old.length &&
        old[cursor] == '.' &&
        text.replaceAll('.', '') == old.replaceAll('.', '')) {
      text = text.substring(0, cursor - 1) + text.substring(cursor);
      cursor--;
    }
    final digits = text.replaceAll(RegExp(r'[^\d]'), '');
    // Past 15 digits a double on the way to the formatter would round.
    if (digits.isEmpty || digits.length > 15) return newValue;
    final sign = text.startsWith('-') ? '-' : '';
    final out = '$sign${groupDigits(int.parse(digits))}';
    // Keep the cursor the same distance from the end.
    final fromEnd = text.length - cursor;
    return TextEditingValue(
      text: out,
      selection: TextSelection.collapsed(
        offset: (out.length - fromEnd).clamp(0, out.length),
      ),
    );
  }
}

/// The text a money field starts with.
String moneyText(int value) =>
    '${value < 0 ? '-' : ''}${groupDigits(value.abs())}';
