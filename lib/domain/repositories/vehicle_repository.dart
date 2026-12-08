import '../../core/local_date.dart';
import '../entities/vehicle.dart';

abstract interface class VehicleRepository {
  Stream<List<Vehicle>> watchAll();
  Future<Vehicle?> find(String id);
  Future<List<VehicleRef>> refs(); // parser snapshot
  Future<Vehicle> create(VehicleInput input);
  Future<Vehicle> update(String id, VehicleInput input);
  Future<void> setNotifId(String id, int notifId);

  /// With its readings, items and service logs.
  Future<void> softDelete(String id);

  /// Newest first: by date, then by entry.
  Stream<List<OdometerReading>> watchReadings(String vehicleId);
  Future<List<OdometerReading>> readings(String vehicleId);

  /// Throws ValidationFailure when [km] is below the latest reading and the
  /// reading is not a [correction].
  Future<OdometerReading> addReading(
    String vehicleId,
    int km,
    LocalDate on, {
    bool correction = false,
    String? sourceLogId,
  });
  Future<void> deleteReading(String id);
}
