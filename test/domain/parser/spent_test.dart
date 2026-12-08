import 'package:flutter_test/flutter_test.dart';
import 'package:pulse/domain/parser/capture_parser.dart';
import 'package:pulse/domain/parser/parse_result.dart';

import 'fixture.dart';

ParseResult _p(String input) =>
    parseCapture(input, ParseContext(now, wallets, categories));

void main() {
  test('money with a wallet or spending category was spent', () {
    for (final input in [
      'kopi 25rb @bca',
      'makan 20k #food',
      'parkir 5rb @bca kemarin',
    ]) {
      expect(_p(input), isA<TransactionDraft>(), reason: input);
    }
  });

  test('anything that says it is still to pay stays a task', () {
    for (final input in [
      'kopi 25rb', // no wallet or category
      'Pay rent 2jt @bca',
      'bayar listrik 350k @bca',
      'internet 350k @bca besok',
      'internet 350k @bca 09:00',
      'internet 350k @bca !high',
      'internet 350k @bca #bill',
      '- kopi 25rb @bca',
      'gaji 1jt #income', // income needs its +
      'kopi @bca',
    ]) {
      expect(_p(input), isA<ActionItemDraft>(), reason: input);
    }
  });
}
