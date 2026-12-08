import 'package:freezed_annotation/freezed_annotation.dart';

import '../../core/local_date.dart';
import '../../core/rupiah.dart';
import '../maintenance/catalog.dart';

part 'vehicle.freezed.dart';

@freezed
abstract class Vehicle with _$Vehicle {
  const factory Vehicle({
    required String id,
    required String name,
    required String alias, // the capture word, lowercase
    String? modelKey, // null = Lainnya
    @Default(VehicleType.motor) VehicleType type,
    @Default('') String plate,
    int? year,
    @Default('') String notes,
    int? notifId,
    required DateTime createdAt,
    required DateTime updatedAt,
  }) = _Vehicle;
}

/// Parser snapshot.
typedef VehicleRef = ({String id, String alias});

@freezed
abstract class VehicleInput with _$VehicleInput {
  const factory VehicleInput({
    required String name,
    required String alias,
    String? modelKey,
    @Default(VehicleType.motor) VehicleType type,
    @Default('') String plate,
    int? year,
    @Default('') String notes,
  }) = _VehicleInput;
}

@freezed
abstract class OdometerReading with _$OdometerReading {
  const factory OdometerReading({
    required String id,
    required String vehicleId,
    required int km,
    required LocalDate readOn,
    @Default(false) bool isCorrection,
    String? sourceLogId, // set when a service log added it
    required DateTime createdAt,
  }) = _OdometerReading;
}

@freezed
abstract class MaintenanceItem with _$MaintenanceItem {
  const factory MaintenanceItem({
    required String id,
    required String vehicleId,
    required String key,
    required String label,
    required MaintenanceAction action,
    int? intervalKm,
    int? intervalMonths,
    int? firstKm, // KPB: used while the item was last done at 0 km
    int? firstMonths,
    @Default('') String note,
    int? lastDoneKm,
    LocalDate? lastDoneOn,
    int? notifId,
    @Default(true) bool isEnabled,
    @Default(0) int sortOrder,
  }) = _MaintenanceItem;
}

/// Null field = unchanged; `(value: null)` clears a limit.
@freezed
abstract class MaintenanceItemPatch with _$MaintenanceItemPatch {
  const factory MaintenanceItemPatch({
    ({int? value})? intervalKm,
    ({int? value})? intervalMonths,
    bool? isEnabled,
    int? notifId,
  }) = _MaintenanceItemPatch;
}

@freezed
abstract class ServiceLog with _$ServiceLog {
  const factory ServiceLog({
    required String id,
    required String vehicleId,
    required LocalDate doneOn,
    required int km,
    @Default('') String bengkel,
    @Default('') String note,
    Rupiah? cost,
    String? transactionId,
    @Default(<String>[]) List<String> itemIds,
    required DateTime createdAt,
  }) = _ServiceLog;
}

@freezed
abstract class ServiceLogInput with _$ServiceLogInput {
  const factory ServiceLogInput({
    required String vehicleId,
    required LocalDate doneOn,
    required int km,
    @Default('') String bengkel,
    @Default('') String note,
    Rupiah? cost,
    String? transactionId,
    required List<String> itemIds,
  }) = _ServiceLogInput;
}
