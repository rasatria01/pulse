import 'package:flutter_test/flutter_test.dart';
import 'package:pulse/core/local_date.dart';
import 'package:pulse/domain/entities/vehicle.dart';
import 'package:pulse/domain/maintenance/catalog.dart';
import 'package:pulse/domain/maintenance/due_calculator.dart';

import '../../data/support.dart';

const _calc = MaintenanceDueCalculator(FixedClock()); // today 2026-11-25

OdometerReading _r(int km, LocalDate on, {bool correction = false}) =>
    OdometerReading(
      id: '$km',
      vehicleId: 'v',
      km: km,
      readOn: on,
      isCorrection: correction,
      createdAt: DateTime.utc(2026),
    );

MaintenanceItem _item({
  int? km,
  int? months,
  int? doneKm,
  LocalDate? doneOn,
  int? firstKm,
  int? firstMonths,
}) => MaintenanceItem(
  id: 'i',
  vehicleId: 'v',
  key: ItemKeys.oli,
  label: 'Oli mesin',
  action: MaintenanceAction.ganti,
  intervalKm: km,
  intervalMonths: months,
  firstKm: firstKm,
  firstMonths: firstMonths,
  lastDoneKm: doneKm,
  lastDoneOn: doneOn,
);

void main() {
  test('km comes first: due at the km, lewat once past it', () {
    final item = _item(
      km: 1500,
      months: 4,
      doneKm: 20000,
      doneOn: const LocalDate(2026, 11, 1),
    );
    final due = _calc.due(item, [_r(21600, today)]);
    expect(due.dueKm, 21500);
    expect(due.remainingKm, -100);
    expect(due.timeDueOn, const LocalDate(2027, 3, 1));
    expect(due.status, DueStatus.lewat);
  });

  test('time comes first: lewat after the months even with km left', () {
    final item = _item(
      km: 4000,
      months: 4,
      doneKm: 20000,
      doneOn: const LocalDate(2026, 7, 20),
    );
    final due = _calc.due(item, [_r(20500, today)]);
    expect(due.remainingKm, 3500);
    expect(due.timeDueOn, const LocalDate(2026, 11, 20));
    expect(due.status, DueStatus.lewat);
  });

  test('segera inside 10% of the interval, at most 300 km', () {
    final item = _item(km: 4000, doneKm: 0 + 10000, doneOn: today);
    expect(_calc.due(item, [_r(13650, today)]).status, DueStatus.aman);
    expect(_calc.due(item, [_r(13700, today)]).status, DueStatus.segera);
    final chain = _item(km: 500, doneKm: 10000, doneOn: today);
    expect(_calc.due(chain, [_r(10440, today)]).status, DueStatus.aman);
    expect(_calc.due(chain, [_r(10450, today)]).status, DueStatus.segera);
  });

  test('no history counts from the first reading', () {
    final item = _item(km: 8000);
    final due = _calc.due(item, [
      _r(30000, today),
      _r(25000, const LocalDate(2026, 10, 1)),
    ]);
    expect(due.dueKm, 33000);
    expect(due.remainingKm, 3000);
    expect(due.status, DueStatus.aman);
    expect(_calc.due(item, const []).status, DueStatus.aman);
    expect(_calc.due(item, const []).dueKm, isNull);
  });

  test('a new vehicle uses the KPB interval until its first service', () {
    final item = _item(
      km: 1500,
      months: 4,
      firstKm: 1000,
      firstMonths: 2,
      doneKm: 0,
      doneOn: const LocalDate(2026, 11, 1),
    );
    final due = _calc.due(item, [_r(400, today)]);
    expect(due.dueKm, 1000);
    expect(due.timeDueOn, const LocalDate(2027, 1, 1));
    expect(due.intervalKm, 1000);
    final later = item.copyWith(lastDoneKm: 1000);
    expect(_calc.due(later, [_r(1100, today)]).dueKm, 2500);
  });

  test(
    'km per day needs two readings and ignores those before a correction',
    () {
      expect(MaintenanceDueCalculator.kmRate([_r(100, today)]), isNull);
      final many = [
        _r(13000, today),
        _r(12000, today.addDays(-10)),
        _r(10000, today.addDays(-30)),
      ];
      expect(MaintenanceDueCalculator.kmRate(many), (km: 3000, days: 30));

      final corrected = [
        _r(600, today),
        _r(100, today.addDays(-10), correction: true),
        _r(90000, today.addDays(-20)),
      ];
      expect(MaintenanceDueCalculator.kmRate(corrected), (km: 500, days: 10));

      // 100 km/day, 1000 km to go: ten days after the last reading.
      final item = _item(km: 4000, doneKm: 10000, doneOn: today.addDays(-30));
      final due = _calc.due(item, many);
      expect(due.predictedOn, today.addDays(10));
      expect(due.dueOn, today.addDays(10));
    },
  );

  test('a correction after the last service moves it onto the new scale', () {
    final item = _item(
      km: 1500,
      doneKm: 30000,
      doneOn: const LocalDate(2026, 11, 1),
    );
    // Meter replaced at 30500: it now reads 0, then 1200.
    final due = _calc.due(item, [
      _r(1200, today),
      _r(0, const LocalDate(2026, 11, 10), correction: true),
      _r(30500, const LocalDate(2026, 11, 9)),
    ]);
    expect(due.dueKm, 1000);
    expect(due.remainingKm, -200);
    expect(due.status, DueStatus.lewat);
  });
}
