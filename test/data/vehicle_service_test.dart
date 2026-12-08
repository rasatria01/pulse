import 'package:flutter_test/flutter_test.dart';
import 'package:pulse/core/failures.dart';
import 'package:pulse/core/local_date.dart';
import 'package:pulse/core/rupiah.dart';
import 'package:pulse/data/platform/alarm_platform.dart';
import 'package:pulse/data/platform/local_notifications_scheduler.dart';
import 'package:pulse/data/platform/reminder_plan.dart';
import 'package:pulse/domain/entities/category.dart';
import 'package:pulse/domain/entities/vehicle.dart';
import 'package:pulse/domain/maintenance/catalog.dart';
import 'package:pulse/domain/maintenance/due_calculator.dart';
import 'package:pulse/domain/entities/search.dart';
import 'package:pulse/domain/entities/tag.dart';
import 'package:pulse/domain/parser/capture_parser.dart';
import 'package:pulse/domain/parser/parse_result.dart';
import 'package:pulse/domain/services/default_capture_service.dart';
import 'package:pulse/domain/services/vehicle_service.dart';

import 'support.dart';

class _Platform implements AlarmPlatform {
  final alarms = <int, ({DateTime at, String title, String body})>{};

  @override
  Future<void> schedule({
    required int id,
    required DateTime atUtc,
    required String title,
    required String body,
  }) async => alarms[id] = (at: atUtc, title: title, body: body);

  @override
  Future<void> cancel(int id) async => alarms.remove(id);

  @override
  Future<List<int>> pendingIds() async => alarms.keys.toList();
}

void main() {
  late Harness h;
  late _Platform platform;
  late VehicleService service;
  late LocalNotificationsScheduler scheduler;

  setUp(() {
    h = Harness();
    platform = _Platform();
    scheduler = LocalNotificationsScheduler(
      platform: platform,
      items: h.items,
      rules: h.recurring,
      vehicles: h.vehicles,
      maintenance: h.maintenance,
      settings: h.settings,
      unitOfWork: h.unitOfWork,
      clock: const FixedClock(),
      copy: (
        startsAt: (time) => 'at $time',
        dueToday: 'due',
        recurringDue: 'recurring',
        maintenanceDue: (item) => 'due $item',
        updateKm: 'update km',
      ),
    );
    service = VehicleService(
      vehicles: h.vehicles,
      maintenance: h.maintenance,
      transactions: h.transactions,
      categories: h.categories,
      wallets: h.wallets,
      reminders: scheduler,
      unitOfWork: h.unitOfWork,
      clock: const FixedClock(),
    );
  });
  tearDown(() => h.db.close());

  Future<Vehicle> revo() => service.create(
    const VehicleInput(
      name: 'Revo',
      alias: 'revo',
      modelKey: 'honda_revo_fi_2015',
    ),
    currentKm: 25000,
    lastOil: (km: 24000, on: today.addDays(-20)),
    baselineNote: 'Data awal',
  );

  test('a new vehicle gets its catalog items and starting points', () async {
    final v = await revo();
    final items = await h.maintenance.items(v.id);
    expect(items, hasLength(catalogModel('honda_revo_fi_2015').items.length));
    final oil = items.firstWhere((i) => i.key == ItemKeys.oli);
    expect(oil.intervalKm, 1500); // the motor rule
    expect(oil.lastDoneKm, 24000);
    final busi = items.firstWhere((i) => i.key == ItemKeys.busi);
    expect(busi.lastDoneKm, 25000);
    expect(busi.lastDoneOn, today);
    expect((await h.vehicles.readings(v.id)).single.km, 25000);
    // Two starting points: the oil change, and now for the rest.
    expect(await h.maintenance.watchLogs(v.id).first, hasLength(2));

    final kijang = await service.create(
      const VehicleInput(
        name: 'Kijang',
        alias: 'kijang',
        modelKey: 'toyota_kijang_lgx_1_8_2002',
        type: VehicleType.mobil,
      ),
      currentKm: 254000,
      baselineNote: 'Data awal',
    );
    final car = await h.maintenance.items(kijang.id);
    expect(car.firstWhere((i) => i.key == ItemKeys.oli).intervalKm, 5000);
    expect(car.map((i) => i.key), isNot(contains(ItemKeys.rantai)));
  });

  test('a cost is a Transport expense, and deleting asks about it', () async {
    final v = await revo();
    final oil = (await h.maintenance.items(v.id))
        .firstWhere((i) => i.key == ItemKeys.oli);
    final log = await service.logService(
      ServiceLogInput(
        vehicleId: v.id,
        doneOn: today,
        km: 25500,
        cost: const Rupiah(85000),
        itemIds: [oil.id],
      ),
      expenseDescription: 'Servis Revo',
    );
    final tx = await h.transactions.find(log.transactionId!);
    final transport = await h.category('transport', CategoryKind.outcome);
    expect(tx!.amount, const Rupiah(85000));
    expect(tx.categoryId, transport.id);
    expect(tx.walletId, (await h.cash()).id);
    expect((await h.maintenance.findItem(oil.id))!.lastDoneKm, 25500);
    expect((await h.vehicles.readings(v.id)).first.km, 25500);

    await service.deleteLog(log.id, withExpense: false);
    expect(await h.transactions.find(tx.id), isNotNull);
    // Back to the starting point.
    expect((await h.maintenance.findItem(oil.id))!.lastDoneKm, 24000);

    final again = await service.logService(
      ServiceLogInput(
        vehicleId: v.id,
        doneOn: today,
        km: 25600,
        cost: const Rupiah(50000),
        itemIds: [oil.id],
      ),
      expenseDescription: 'Servis Revo',
    );
    await service.deleteLog(again.id, withExpense: true);
    expect(await h.transactions.find(again.transactionId!), isNull);
  });

  test('km may not go down, except as a correction', () async {
    final v = await revo();
    await expectLater(
      service.updateKm(v.id, 24000),
      throwsA(isA<ValidationFailure>()),
    );
    await service.updateKm(v.id, 100, correction: true);
    // After the correction, the new scale is what counts.
    await service.updateKm(v.id, 200);
    expect((await h.vehicles.readings(v.id)).first.km, 200);
    await service.updateKm(v.id, 2600000); // car odometers run high
  });

  test('reminders: due items and the km nudge get alarms', () async {
    final v = await revo();
    final items = await h.maintenance.items(v.id);
    final oil = items.firstWhere((i) => i.key == ItemKeys.oli);
    // Oil was changed 20 days ago at 24000: due 2027-03-05 by time.
    expect(oil.notifId, isNotNull);
    expect(platform.alarms[oil.notifId]!.body, 'due Oli mesin');
    expect(platform.alarms[oil.notifId]!.at, DateTime(2027, 3, 5, 8).toUtc());
    final vehicle = (await h.vehicles.find(v.id))!;
    expect(platform.alarms[vehicle.notifId]!.body, 'update km');
    expect(
      platform.alarms[vehicle.notifId]!.at,
      DateTime(2026, 12, 9, 8).toUtc(),
    );

    await service.setInterval(oil.id, km: 1500, months: 4, enabled: false);
    expect(platform.alarms.containsKey(oil.notifId), isFalse);

    await service.delete(v.id);
    expect(platform.alarms, isEmpty);
  });

  test('reminder plan', () {
    const eight = (hour: 8, minute: 0);
    final now = DateTime.utc(2026, 11, 25, 3);
    final due = MaintenanceDue(
      status: DueStatus.aman,
      timeDueOn: today.addDays(5),
      predictedOn: today.addDays(3),
    );
    expect(
      maintenanceReminderAt(due, enabled: true, nowUtc: now, dueTime: eight),
      DateTime(2026, 11, 28, 8).toUtc(),
    );
    expect(
      maintenanceReminderAt(due, enabled: false, nowUtc: now, dueTime: eight),
      isNull,
    );
    expect(
      maintenanceReminderAt(
        const MaintenanceDue(status: DueStatus.aman),
        enabled: true,
        nowUtc: now,
        dueTime: eight,
      ),
      isNull,
    );
    // Read 30 days ago: day 14 passed, so the weekly repeat after today.
    expect(
      kmNudgeAt(today.addDays(-30), today: today, nowUtc: now, dueTime: eight),
      DateTime(2026, 11, 30, 8).toUtc(),
    );
  });

  test('capture saves a service and a km, and Undo takes them back', () async {
    final v = await revo();
    final capture = DefaultCaptureService(
      unitOfWork: h.unitOfWork,
      transactions: h.transactions,
      actionItems: h.items,
      notes: h.notes,
      tags: h.tags,
      search: h.search,
      settings: h.settings,
      reminders: scheduler,
      vehicles: service,
      maintenance: h.maintenance,
    );
    Future<ParseResult> parse(String text) async => parseCapture(
      text,
      ParseContext(
        const FixedClock().nowLocal(),
        await h.wallets.refs(),
        await h.categories.refs(),
        vehicles: await h.vehicles.refs(),
      ),
    );

    final saved = await capture.commit(
      await parse('servis revo ganti oli kampas rem 25500 85rb'),
    );
    expect(saved.type, EntityType.serviceLog);
    final log = (await h.maintenance.findLog(saved.entityId))!;
    expect(log.km, 25500);
    expect(log.itemIds, hasLength(2));
    final tx = (await h.transactions.find(log.transactionId!))!;
    expect(tx.description, 'Servis Revo');
    expect(tx.amount, const Rupiah(85000));

    await capture.undo(saved);
    expect(await h.maintenance.findLog(log.id), isNull);
    expect(await h.transactions.find(tx.id), isNull);

    final km = await capture.commit(await parse('km revo 26000'));
    expect(km.type, EntityType.odometerReading);
    expect((await h.vehicles.readings(v.id)).first.km, 26000);
    await capture.undo(km);
    expect((await h.vehicles.readings(v.id)).first.km, 25000);

    // A car has no periodic item: plain "servis" logs its oil.
    final kijang = await service.create(
      const VehicleInput(
        name: 'Kijang',
        alias: 'kijang',
        modelKey: 'toyota_kijang_lgx_1_8_2002',
        type: VehicleType.mobil,
      ),
      currentKm: 254000,
      baselineNote: 'Data awal',
    );
    final car = await capture.commit(await parse('servis kijang 255000'));
    final carLog = (await h.maintenance.findLog(car.entityId))!;
    final oil = (await h.maintenance.items(kijang.id))
        .firstWhere((i) => i.key == ItemKeys.oli);
    expect(carLog.itemIds, [oil.id]);
  });

  test('a log takes back only its own km; km must fit the dates', () async {
    final v = await revo();
    final oil = (await h.maintenance.items(v.id))
        .firstWhere((i) => i.key == ItemKeys.oli);
    ServiceLogInput input(int km, LocalDate on) =>
        ServiceLogInput(vehicleId: v.id, doneOn: on, km: km, itemIds: [oil.id]);
    // Higher than a later reading, or lower than an earlier one.
    await service.updateKm(v.id, 25200);
    await expectLater(
      service.logService(
        input(25300, today.addDays(-1)),
        expenseDescription: 'x',
      ),
      throwsA(isA<ValidationFailure>()),
    );
    await expectLater(
      service.logService(input(24900, today), expenseDescription: 'x'),
      throwsA(isA<ValidationFailure>()),
    );

    // A log at the same km as the user's reading adds none, so deleting it
    // leaves the user's reading alone.
    final same = await service.logService(
      input(25200, today),
      expenseDescription: 'x',
    );
    await service.deleteLog(same.id, withExpense: false);
    expect((await h.vehicles.readings(v.id)).first.km, 25200);

    final log = await service.logService(
      input(25400, today),
      expenseDescription: 'x',
    );
    expect((await h.vehicles.readings(v.id)).first.sourceLogId, log.id);
    await service.deleteLog(log.id, withExpense: false);
    expect((await h.vehicles.readings(v.id)).first.km, 25200);
  });

  test('deleting a vehicle takes its logs out of search', () async {
    final v = await revo();
    expect(
      await h.search.search(const SearchQuery(text: 'data awal')),
      isNotEmpty,
    );
    await service.delete(v.id);
    expect(
      await h.search.search(const SearchQuery(text: 'data awal')),
      isEmpty,
    );
    expect(await h.maintenance.items(v.id), isEmpty);
    expect(await h.vehicles.readings(v.id), isEmpty);
  });
}
