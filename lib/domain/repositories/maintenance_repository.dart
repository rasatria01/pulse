import '../entities/vehicle.dart';

abstract interface class MaintenanceRepository {
  /// In catalog order. Disabled items included.
  Stream<List<MaintenanceItem>> watchItems(String vehicleId);
  Future<List<MaintenanceItem>> items(String vehicleId);

  /// Every enabled item of every vehicle, for reminders.
  Future<List<MaintenanceItem>> allEnabled();
  Future<MaintenanceItem?> findItem(String id);
  Future<MaintenanceItem> addItem(MaintenanceItem item); // id is assigned
  Future<MaintenanceItem> updateItem(String id, MaintenanceItemPatch patch);

  /// Points the cache at the latest live log holding the item, or clears it.
  Future<MaintenanceItem> refreshLastDone(String itemId);

  /// Newest first.
  Stream<List<ServiceLog>> watchLogs(String vehicleId);
  Future<ServiceLog?> findLog(String id);
  Future<ServiceLog> createLog(ServiceLogInput input);
  Future<void> softDeleteLog(String id);
}
