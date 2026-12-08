// Providers for vehicle maintenance. Exported by di.dart.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/repositories/drift_maintenance_repository.dart';
import '../data/repositories/drift_vehicle_repository.dart';
import '../domain/entities/vehicle.dart';
import '../domain/repositories/maintenance_repository.dart';
import '../domain/repositories/vehicle_repository.dart';
import 'di.dart';

export '../domain/maintenance/due_calculator.dart';
export '../domain/services/vehicle_service.dart';

final vehicleRepositoryProvider = Provider<VehicleRepository>(
  (ref) => DriftVehicleRepository(
    ref.watch(appDatabaseProvider),
    ref.watch(clockProvider),
    ref.watch(idGeneratorProvider),
  ),
);

final maintenanceRepositoryProvider = Provider<MaintenanceRepository>(
  (ref) => DriftMaintenanceRepository(
    ref.watch(appDatabaseProvider),
    ref.watch(clockProvider),
    ref.watch(idGeneratorProvider),
  ),
);

final vehicleServiceProvider = Provider<VehicleService>(
  (ref) => VehicleService(
    vehicles: ref.watch(vehicleRepositoryProvider),
    maintenance: ref.watch(maintenanceRepositoryProvider),
    transactions: ref.watch(transactionRepositoryProvider),
    categories: ref.watch(categoryRepositoryProvider),
    wallets: ref.watch(walletRepositoryProvider),
    reminders: ref.watch(reminderSchedulerProvider),
    unitOfWork: ref.watch(unitOfWorkProvider),
    clock: ref.watch(clockProvider),
  ),
);

final vehiclesProvider = StreamProvider<List<Vehicle>>(
  (ref) => ref.watch(vehicleRepositoryProvider).watchAll(),
);

final _itemsProvider = StreamProvider.autoDispose
    .family<List<MaintenanceItem>, String>(
      (ref, id) => ref.watch(maintenanceRepositoryProvider).watchItems(id),
    );

final _readingsProvider = StreamProvider.autoDispose
    .family<List<OdometerReading>, String>(
      (ref, id) => ref.watch(vehicleRepositoryProvider).watchReadings(id),
    );

final serviceLogsProvider = StreamProvider.autoDispose
    .family<List<ServiceLog>, String>(
      (ref, id) => ref.watch(maintenanceRepositoryProvider).watchLogs(id),
    );

typedef ItemDue = ({MaintenanceItem item, MaintenanceDue due});

final class VehicleOverview {
  const VehicleOverview(this.vehicle, this.readings, this.items, this.rate);

  final Vehicle vehicle;

  /// Newest first.
  final List<OdometerReading> readings;
  final List<ItemDue> items;
  final KmRate? rate;

  /// Enabled items that are segera or lewat, the latest first.
  List<ItemDue> get attention => [
    for (final d in items)
      if (d.item.isEnabled && d.due.status == DueStatus.lewat) d,
    for (final d in items)
      if (d.item.isEnabled && d.due.status == DueStatus.segera) d,
  ];
}

/// Null data: the vehicle is gone.
final vehicleOverviewProvider = Provider.autoDispose
    .family<AsyncValue<VehicleOverview?>, String>((ref, id) {
      ref.watch(todayProvider); // statuses move on at midnight
      final vehicles = ref.watch(vehiclesProvider);
      final items = ref.watch(_itemsProvider(id));
      final readings = ref.watch(_readingsProvider(id));
      for (final part in <AsyncValue<Object?>>[vehicles, items, readings]) {
        if (part.hasError) return AsyncError(part.error!, part.stackTrace!);
        if (!part.hasValue) return const AsyncLoading();
      }
      final vehicle = vehicles.requireValue
          .where((v) => v.id == id)
          .firstOrNull;
      if (vehicle == null) return const AsyncData(null);
      final calculator = MaintenanceDueCalculator(ref.watch(clockProvider));
      final read = readings.requireValue;
      return AsyncData(
        VehicleOverview(vehicle, read, [
          for (final item in items.requireValue)
            (item: item, due: calculator.due(item, read)),
        ], MaintenanceDueCalculator.kmRate(read)),
      );
    });

/// Every vehicle with something segera or lewat.
final vehicleAttentionProvider =
    Provider.autoDispose<AsyncValue<List<VehicleOverview>>>((ref) {
      final vehicles = ref.watch(vehiclesProvider);
      if (vehicles.hasError) {
        return AsyncError(vehicles.error!, vehicles.stackTrace!);
      }
      if (!vehicles.hasValue) return const AsyncLoading();
      final found = <VehicleOverview>[];
      for (final v in vehicles.requireValue) {
        final overview = ref.watch(vehicleOverviewProvider(v.id));
        if (overview.hasError) {
          return AsyncError(overview.error!, overview.stackTrace!);
        }
        if (!overview.hasValue) return const AsyncLoading();
        final value = overview.requireValue;
        if (value != null && value.attention.isNotEmpty) found.add(value);
      }
      return AsyncData(found);
    });
