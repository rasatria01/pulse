import '../../core/local_date.dart';
import '../../core/rupiah.dart';
import '../../domain/entities/vehicle.dart';
import '../../domain/maintenance/catalog.dart';
import '../db/app_database.dart';
import 'column_values.dart';

extension VehicleRowMapper on VehicleRow {
  Vehicle toEntity() => Vehicle(
    id: id,
    name: name,
    alias: alias,
    modelKey: modelKey,
    type: VehicleType.values.byName(vehicleType),
    plate: plate,
    year: year,
    notes: notes,
    notifId: notifId,
    createdAt: instant(createdAt),
    updatedAt: instant(updatedAt),
  );
}

extension OdometerReadingRowMapper on OdometerReadingRow {
  OdometerReading toEntity() => OdometerReading(
    id: id,
    vehicleId: vehicleId,
    km: km,
    readOn: LocalDate.parse(readOn),
    isCorrection: isCorrection == 1,
    sourceLogId: sourceLogId,
    createdAt: instant(createdAt),
  );
}

extension MaintenanceItemRowMapper on MaintenanceItemRow {
  MaintenanceItem toEntity() {
    final on = lastDoneOn;
    return MaintenanceItem(
      id: id,
      vehicleId: vehicleId,
      key: key,
      label: label,
      action: MaintenanceAction.values.byName(action),
      intervalKm: intervalKm,
      intervalMonths: intervalMonths,
      firstKm: firstKm,
      firstMonths: firstMonths,
      note: note,
      lastDoneKm: lastDoneKm,
      lastDoneOn: on == null ? null : LocalDate.parse(on),
      notifId: notifId,
      isEnabled: isEnabled == 1,
      sortOrder: sortOrder,
    );
  }
}

extension ServiceLogRowMapper on ServiceLogRow {
  ServiceLog toEntity(List<String> itemIds) {
    final c = cost;
    return ServiceLog(
      id: id,
      vehicleId: vehicleId,
      doneOn: LocalDate.parse(doneOn),
      km: km,
      bengkel: bengkel,
      note: note,
      cost: c == null ? null : Rupiah(c),
      transactionId: transactionId,
      itemIds: itemIds,
      createdAt: instant(createdAt),
    );
  }
}
