import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pulse/app/di.dart';
import 'package:pulse/domain/entities/vehicle.dart';
import 'package:pulse/features/vehicles/vehicles_strings.dart';
import 'package:pulse/ui/widgets/widgets.dart';

import '../data/support.dart';
import 'support.dart';

Future<T> _db<T>(WidgetTester tester, Future<T> work) async {
  var done = false;
  final result = work.whenComplete(() => done = true);
  for (var i = 0; !done && i < 200; i++) {
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump(const Duration(milliseconds: 1));
  }
  expect(done, isTrue, reason: 'database work did not finish');
  return result;
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();
  }
}

void main() {
  testWidgets('a late oil change shows on Today and in the vehicle', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 2400);
    addTearDown(tester.view.reset);
    await pumpApp(tester);
    expect(find.byKey(const ValueKey('vehicle-card')), findsNothing);

    final c = ProviderScope.containerOf(
      tester.element(find.byType(PCaptureBar)),
    );
    await _db(
      tester,
      c
          .read(vehicleServiceProvider)
          .create(
            const VehicleInput(
              name: 'Revo merah',
              alias: 'revo',
              modelKey: 'honda_revo_fi_2015',
            ),
            currentKm: 25000,
            // 2000 km since the oil change: past its 1500 km.
            lastOil: (km: 23000, on: today.addDays(-30)),
            baselineNote: VehiclesStrings.baseline,
          ),
    );
    await _settle(tester);

    final card = find.byKey(const ValueKey('vehicle-card'));
    expect(card, findsOneWidget);
    expect(find.textContaining('Revo merah: Oli mesin'), findsOneWidget);

    await tester.tap(card);
    await _settle(tester);
    expect(find.text('Revo merah'), findsWidgets);
    expect(find.text('25.000 km'), findsOneWidget);
    expect(find.text('Oli mesin'), findsWidgets);
    expect(find.text(VehiclesStrings.lewat), findsOneWidget);
    expect(find.text(VehiclesStrings.history), findsOneWidget);
    expect(find.text(VehiclesStrings.logService), findsOneWidget);
  });
}
