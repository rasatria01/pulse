import '../../core/clock.dart';
import '../../core/failures.dart';
import '../../core/local_date.dart';
import '../entities/category.dart';
import '../entities/transaction.dart';
import '../entities/vehicle.dart';
import '../maintenance/catalog.dart';
import '../repositories/category_repository.dart';
import '../repositories/maintenance_repository.dart';
import '../repositories/transaction_repository.dart';
import '../repositories/vehicle_repository.dart';
import '../repositories/wallet_repository.dart';
import 'item_service.dart' show quietly;
import 'reminder_scheduler.dart';
import 'unit_of_work.dart';

/// A km and the day it was read; what the add-vehicle questions ask for.
typedef KmOn = ({int km, LocalDate on});

/// Vehicles, their km and their service history. Every write is one unit of
/// work; alarms follow the commit.
class VehicleService {
  const VehicleService({
    required this._vehicles,
    required this._maintenance,
    required this._transactions,
    required this._categories,
    required this._wallets,
    required this._reminders,
    required this._unitOfWork,
    required this._clock,
  });

  final VehicleRepository _vehicles;
  final MaintenanceRepository _maintenance;
  final TransactionRepository _transactions;
  final CategoryRepository _categories;
  final WalletRepository _wallets;
  final ReminderScheduler _reminders;
  final UnitOfWork _unitOfWork;
  final Clock _clock;

  /// Copies the catalog items and records where each one stands: [lastOil] and
  /// [lastService] when known, every other item counts from [currentKm] today.
  /// Those starting points are logs marked [baselineNote], so deleting a later
  /// log falls back to them.
  Future<Vehicle> create(
    VehicleInput input, {
    required int currentKm,
    KmOn? lastOil,
    KmOn? lastService,
    required String baselineNote,
  }) async {
    final today = _clock.today();
    for (final known in [?lastOil, ?lastService]) {
      if (known.km > currentKm || known.on.isAfter(today)) {
        throw const ValidationFailure('a last service is after today');
      }
    }
    final vehicle = await _unitOfWork.run(() async {
      final vehicle = await _vehicles.create(input);
      await _vehicles.addReading(vehicle.id, currentKm, today);
      final byKey = <String, String>{};
      for (final (i, c) in catalogItems(input.modelKey, input.type).indexed) {
        final item = await _maintenance.addItem(
          MaintenanceItem(
            id: '',
            vehicleId: vehicle.id,
            key: c.key,
            label: c.label,
            action: c.action,
            intervalKm: c.intervalKm,
            intervalMonths: c.intervalMonths,
            firstKm: c.firstKm,
            firstMonths: c.firstMonths,
            note: c.note ?? '',
            sortOrder: i,
          ),
        );
        byKey[c.key] = item.id;
      }
      // One log per distinct starting point.
      final groups = <KmOn, List<String>>{};
      for (final MapEntry(:key, :value) in byKey.entries) {
        final from = switch (key) {
          ItemKeys.oli => lastOil,
          ItemKeys.servis => lastService,
          _ => null,
        };
        (groups[from ?? (km: currentKm, on: today)] ??= []).add(value);
      }
      for (final MapEntry(key: at, value: ids) in groups.entries) {
        await _maintenance.createLog(
          ServiceLogInput(
            vehicleId: vehicle.id,
            doneOn: at.on,
            km: at.km,
            note: baselineNote,
            itemIds: ids,
          ),
        );
      }
      for (final id in byKey.values) {
        await _maintenance.refreshLastDone(id);
      }
      return vehicle;
    });
    await _reschedule(vehicle.id);
    return vehicle;
  }

  Future<Vehicle> edit(String id, VehicleInput input) =>
      _vehicles.update(id, input);

  Future<void> delete(String id) async {
    await _vehicles.softDelete(id);
    await quietly(_reminders.resyncAll);
  }

  /// Saves a service. A [ServiceLogInput.cost] becomes an expense in [walletId]
  /// (the default wallet when null), in Transport if there is one. A km above
  /// the latest reading is also a new reading.
  Future<ServiceLog> logService(
    ServiceLogInput input, {
    String? walletId,
    required String expenseDescription,
  }) async {
    if (input.itemIds.isEmpty) {
      throw const ValidationFailure('pick at least one item', field: 'items');
    }
    if (input.doneOn.isAfter(_clock.today())) {
      throw const ValidationFailure('a service in the future', field: 'doneOn');
    }
    final log = await _unitOfWork.run(() async {
      final readings = await _vehicles.readings(input.vehicleId);
      _checkKm(readings, input.km, input.doneOn);
      final cost = input.cost;
      String? transactionId;
      if (cost != null) {
        transactionId = (await _transactions.create(
          TransactionInput(
            type: TxnType.outcome,
            amount: cost,
            walletId: walletId ?? await _defaultWallet(),
            categoryId: await transportCategory(),
            description: expenseDescription,
            occurredAt: _noonUtc(input.doneOn),
            occurredOn: input.doneOn,
          ),
        )).id;
      }
      final log = await _maintenance.createLog(
        input.copyWith(transactionId: transactionId),
      );
      final latest = readings.firstOrNull;
      if (latest == null ||
          (input.km > latest.km && !input.doneOn.isBefore(latest.readOn))) {
        await _vehicles.addReading(
          input.vehicleId,
          input.km,
          input.doneOn,
          sourceLogId: log.id,
        );
      }
      for (final id in input.itemIds) {
        await _maintenance.refreshLastDone(id);
      }
      return log;
    });
    await _reschedule(input.vehicleId);
    return log;
  }

  /// Deletes a log, and its expense too when [withExpense]. The km reading
  /// the log added goes with it.
  Future<void> deleteLog(String logId, {required bool withExpense}) async {
    final log = await _unitOfWork.run(() async {
      final log = await _maintenance.findLog(logId);
      if (log == null) throw NotFoundFailure('service log $logId');
      await _maintenance.softDeleteLog(logId);
      for (final r in await _vehicles.readings(log.vehicleId)) {
        if (r.sourceLogId == log.id) await _vehicles.deleteReading(r.id);
      }
      final tx = log.transactionId;
      if (withExpense && tx != null) await _transactions.softDelete(tx);
      for (final id in log.itemIds) {
        await _maintenance.refreshLastDone(id);
      }
      return log;
    });
    await _reschedule(log.vehicleId);
  }

  Future<OdometerReading> updateKm(
    String vehicleId,
    int km, {
    LocalDate? on,
    bool correction = false,
  }) async {
    final reading = await _vehicles.addReading(
      vehicleId,
      km,
      on ?? _clock.today(),
      correction: correction,
    );
    await _reschedule(vehicleId);
    return reading;
  }

  Future<void> deleteReading(String readingId) async {
    await _vehicles.deleteReading(readingId);
    await quietly(_reminders.resyncAll);
  }

  Future<Vehicle?> find(String id) => _vehicles.find(id);

  /// Changes an item's limits; one of them must stay.
  Future<MaintenanceItem> setInterval(
    String itemId, {
    int? km,
    int? months,
    bool? enabled,
  }) async {
    if (km == null && months == null) {
      throw const ValidationFailure('set a km or a month limit');
    }
    if ((km != null && km <= 0) || (months != null && months <= 0)) {
      throw const ValidationFailure('a limit must be above zero');
    }
    final item = await _maintenance.updateItem(
      itemId,
      MaintenanceItemPatch(
        intervalKm: (value: km),
        intervalMonths: (value: months),
        isEnabled: enabled,
      ),
    );
    await _reschedule(item.vehicleId);
    return item;
  }

  /// A km must fit the readings around [on]: none before it higher, none
  /// after it lower. Readings before the latest correction do not count.
  static void _checkKm(List<OdometerReading> readings, int km, LocalDate on) {
    for (final r in readings) {
      final before = !r.readOn.isAfter(on);
      if ((before && r.km > km) || (!before && r.km < km)) {
        throw const ValidationFailure(
          'km does not fit the readings around that day',
          field: 'km',
        );
      }
      if (r.isCorrection) break;
    }
  }

  /// The Transport outcome category, or null for Uncategorized.
  Future<String?> transportCategory() async => (await _categories.refs())
      .where((c) => c.kind == CategoryKind.outcome && c.slug == 'transport')
      .firstOrNull
      ?.id;

  Future<String> _defaultWallet() async {
    final refs = await _wallets.refs();
    final found = refs.where((w) => w.isDefault && !w.isArchived).firstOrNull;
    if (found == null) {
      throw const ValidationFailure('no default wallet', field: 'walletId');
    }
    return found.id;
  }

  DateTime _noonUtc(LocalDate day) =>
      DateTime(day.year, day.month, day.day, 12).toUtc();

  Future<void> _reschedule(String vehicleId) =>
      quietly(() => _reminders.scheduleMaintenance(vehicleId));
}
