import 'package:flutter_test/flutter_test.dart';
import 'package:pulse/core/local_date.dart';
import 'package:pulse/domain/maintenance/catalog.dart';
import 'package:pulse/domain/parser/capture_parser.dart';
import 'package:pulse/domain/parser/parse_result.dart';

import 'fixture.dart';

final _ctx = ParseContext(
  now,
  wallets,
  categories,
  vehicles: const [
    (id: 'v-revo', alias: 'revo'),
    (id: 'v-supra', alias: 'supra'),
    (id: 'v-kijang', alias: 'kijang'),
  ],
);

ParseResult _p(String input) => parseCapture(input, _ctx);

void main() {
  test('servis: km, items, cost', () {
    final d = _p(
      'servis revo ganti oli kampas rem 25000 85rb',
    ) as VehicleServiceDraft;
    expect(d.vehicleId, 'v-revo');
    expect(d.km, 25000);
    expect(d.itemKeys, [ItemKeys.oli, ItemKeys.rem]);
    expect(d.cost, 85000);
    expect(d.doneOn, const LocalDate(2026, 11, 25));
    expect(d.note, '');
    expect(d.canSave, isTrue);
  });

  test('servis: defaults, dates, a dotted km and a note', () {
    final plain = _p('servis revo 25000') as VehicleServiceDraft;
    expect(plain.itemKeys, [ItemKeys.servis]);
    expect(plain.cost, isNull);

    final d = _p(
      'Servis Supra busi saringan udara 31.500 kemarin '
      'bengkel ahass',
    ) as VehicleServiceDraft;
    expect(d.km, 31500);
    expect(d.itemKeys, [ItemKeys.busi, ItemKeys.saringanUdara]);
    expect(d.doneOn, const LocalDate(2026, 11, 24));
    expect(d.note, 'bengkel ahass');
  });

  test('km: an odometer reading, high car values too', () {
    final d = _p('km supra 31200') as OdometerDraft;
    expect(d.vehicleId, 'v-supra');
    expect(d.km, 31200);
    expect((_p('km kijang 254000') as OdometerDraft).km, 254000);
    expect((_p('km kijang 254.000') as OdometerDraft).km, 254000);
  });

  test('missing km blocks; unknown aliases are not vehicles', () {
    final d = _p('km revo');
    expect(d, isA<OdometerDraft>());
    expect(d.canSave, isFalse);
    expect(d.issues.map((i) => i.code), contains(IssueCode.missingKm));
    expect((_p('servis revo oli') as VehicleServiceDraft).canSave, isFalse);
    expect(_p('servis vario 25000'), isA<ActionItemDraft>());
    expect(_p('km 5 lari pagi'), isA<ActionItemDraft>());
    expect(_p('-35k servis revo'), isA<TransactionDraft>());
  });
}
