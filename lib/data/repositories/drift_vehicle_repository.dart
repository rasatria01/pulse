import 'package:drift/drift.dart';

import '../../core/clock.dart';
import '../../core/failures.dart';
import '../../core/ids.dart';
import '../../core/local_date.dart';
import '../../domain/entities/vehicle.dart';
import '../../domain/repositories/vehicle_repository.dart';
import '../db/app_database.dart';
import '../db/db_errors.dart';
import '../mappers/vehicle_mapper.dart';
import 'input_checks.dart';

/// Car odometers pass 200 000 km; this only stops typos of extra digits.
const maxKm = 9999999;

final class DriftVehicleRepository implements VehicleRepository {
  DriftVehicleRepository(this._db, this._clock, this._ids);

  final AppDatabase _db;
  final Clock _clock;
  final IdGenerator _ids;

  int get _now => _clock.nowUtc().millisecondsSinceEpoch;

  @override
  Stream<List<Vehicle>> watchAll() =>
      (_db.select(_db.vehicles)
            ..where((v) => v.isDeleted.equals(0))
            ..orderBy([
              (v) => OrderingTerm(expression: v.name),
              (v) => OrderingTerm(expression: v.id),
            ]))
          .watch()
          .map((rows) => [for (final row in rows) row.toEntity()])
          .guarded();

  @override
  Future<Vehicle?> find(String id) => guard(() async {
    final row = await (_db.select(
      _db.vehicles,
    )..where((v) => v.id.equals(id) & v.isDeleted.equals(0))).getSingleOrNull();
    return row?.toEntity();
  });

  @override
  Future<List<VehicleRef>> refs() => guard(() async {
    final rows = await (_db.select(
      _db.vehicles,
    )..where((v) => v.isDeleted.equals(0))).get();
    return [for (final row in rows) (id: row.id, alias: row.alias)];
  });

  @override
  Future<Vehicle> create(VehicleInput input) => guard(() async {
    final id = _ids.newId();
    final now = _now;
    await _db
        .into(_db.vehicles)
        .insert(
          _values(input).copyWith(
            id: Value(id),
            createdAt: Value(now),
            updatedAt: Value(now),
          ),
        );
    return (await find(id))!;
  });

  @override
  Future<Vehicle> update(String id, VehicleInput input) => guard(() async {
    final changed = await _write(
      id,
      _values(input).copyWith(updatedAt: Value(_now)),
    );
    if (changed == 0) throw NotFoundFailure('vehicle $id');
    return (await find(id))!;
  });

  @override
  Future<void> setNotifId(String id, int notifId) => guard(
    () => _write(
      id,
      VehiclesCompanion(notifId: Value(notifId), updatedAt: Value(_now)),
    ),
  );

  @override
  Future<void> softDelete(String id) => guard(
    () => _db.transaction(() async {
      final now = _now;
      final changed = await _write(
        id,
        VehiclesCompanion(isDeleted: const Value(1), updatedAt: Value(now)),
      );
      if (changed == 0) throw NotFoundFailure('vehicle $id');
      // Its logs leave search, and an export blanks their text.
      for (final table in const [
        'odometer_readings',
        'maintenance_items',
        'service_logs',
      ]) {
        await _db.customUpdate(
          'UPDATE $table SET is_deleted = 1, updated_at = ? '
          'WHERE vehicle_id = ? AND is_deleted = 0',
          variables: [Variable<int>(now), Variable<String>(id)],
          updates: {
            _db.odometerReadings,
            _db.maintenanceItems,
            _db.serviceLogs,
          },
        );
      }
    }),
  );

  @override
  Stream<List<OdometerReading>> watchReadings(String vehicleId) =>
      _readings(vehicleId).watch().map(_entities).guarded();

  @override
  Future<List<OdometerReading>> readings(String vehicleId) =>
      guard(() async => _entities(await _readings(vehicleId).get()));

  @override
  Future<OdometerReading> addReading(
    String vehicleId,
    int km,
    LocalDate on, {
    bool correction = false,
    String? sourceLogId,
  }) => guard(
    () => _db.transaction(() async {
      if (km < 0 || km > maxKm) {
        throw const ValidationFailure('km out of range', field: 'km');
      }
      if (await find(vehicleId) == null) {
        throw NotFoundFailure('vehicle $vehicleId');
      }
      if (!correction) {
        // Readings on or before [on] may not be higher; later ones not lower.
        // Those before the latest correction are on the old scale.
        for (final r in await readings(vehicleId)) {
          final before = !r.readOn.isAfter(on);
          if ((before && r.km > km) || (!before && r.km < km)) {
            throw const ValidationFailure(
              'km is lower than an earlier reading',
              field: 'km',
            );
          }
          if (r.isCorrection) break;
        }
      }
      final id = _ids.newId();
      final now = _now;
      await _db
          .into(_db.odometerReadings)
          .insert(
            OdometerReadingsCompanion.insert(
              id: id,
              vehicleId: vehicleId,
              km: km,
              readOn: on.toIso(),
              isCorrection: Value(correction ? 1 : 0),
              sourceLogId: Value(sourceLogId),
              createdAt: now,
              updatedAt: now,
            ),
          );
      return (await readings(vehicleId)).firstWhere((r) => r.id == id);
    }),
  );

  @override
  Future<void> deleteReading(String id) => guard(() async {
    await (_db.update(
      _db.odometerReadings,
    )..where((r) => r.id.equals(id))).write(
      OdometerReadingsCompanion(
        isDeleted: const Value(1),
        updatedAt: Value(_now),
      ),
    );
  });

  SimpleSelectStatement<OdometerReadings, OdometerReadingRow> _readings(
    String vehicleId,
  ) => _db.select(_db.odometerReadings)
    ..where((r) => r.vehicleId.equals(vehicleId) & r.isDeleted.equals(0))
    ..orderBy([
      (r) => OrderingTerm.desc(r.readOn),
      (r) => OrderingTerm.desc(r.createdAt),
      (r) => OrderingTerm.desc(r.id),
    ]);

  List<OdometerReading> _entities(List<OdometerReadingRow> rows) => [
    for (final row in rows) row.toEntity(),
  ];

  Future<int> _write(String id, VehiclesCompanion values) => (_db.update(
    _db.vehicles,
  )..where((v) => v.id.equals(id) & v.isDeleted.equals(0))).write(values);

  VehiclesCompanion _values(VehicleInput input) {
    final year = input.year;
    if (year != null && (year < 1900 || year > 2200)) {
      throw const ValidationFailure('year out of range', field: 'year');
    }
    return VehiclesCompanion(
      name: Value(requireName(input.name)),
      alias: Value(requireSlug(input.alias, field: 'alias')),
      modelKey: Value(input.modelKey),
      vehicleType: Value(input.type.name),
      plate: Value(input.plate.trim()),
      year: Value(year),
      notes: Value(input.notes.trim()),
    );
  }
}
