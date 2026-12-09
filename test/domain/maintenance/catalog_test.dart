import 'package:flutter_test/flutter_test.dart';
import 'package:pulse/domain/maintenance/catalog.dart';

int? _airFilterKm(String key) => catalogModel(
  key,
).items.firstWhere((i) => i.key == ItemKeys.saringanUdara).intervalKm;

void main() {
  test('the Revo FI is labelled 2017 and replaces its air filter at 10,000 km',
      () {
    expect(catalogModel('honda_revo_fi_2015').label, 'Honda Revo FI 110 (2017)');
    expect(_airFilterKm('honda_revo_fi_2015'), 10000);
  });

  test('the Supra X keeps the shared bebek air filter interval', () {
    expect(_airFilterKm('honda_supra_x_125_fi_2015'), 16000);
  });
}
