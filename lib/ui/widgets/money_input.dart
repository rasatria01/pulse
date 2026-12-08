import 'package:flutter/services.dart';

import 'amount_text.dart';

const moneyKeyboard = TextInputType.numberWithOptions(signed: true);

final _plain = RegExp(r'^-?[\d.]+$');

/// Groups digits as they are typed: 1500000 -> 1.500.000. Anything else, such
/// as a pasted "25rb", is left alone.
class MoneyFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final text = newValue.text;
    if (!_plain.hasMatch(text)) return newValue;
    final digits = text.replaceAll(RegExp(r'[^\d]'), '');
    // Past 15 digits a double on the way to the formatter would round.
    if (digits.isEmpty || digits.length > 15) return newValue;
    final sign = text.startsWith('-') ? '-' : '';
    final out = '$sign${groupDigits(int.parse(digits))}';
    // Keep the cursor the same distance from the end.
    final fromEnd = text.length - newValue.selection.end;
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
