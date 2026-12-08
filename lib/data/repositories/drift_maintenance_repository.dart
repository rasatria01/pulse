import 'package:drift/drift.dart';

import '../../core/clock.dart';
import '../../core/failures.dart';
import '../../core/ids.dart';
import '../../domain/entities/vehicle.dart';
import '../../domain/repositories/maintenance_repository.dart';
import '../db/app_database.dart';
import '../db/db_errors.dart';
import '../mappers/vehicle_mapper.dart';
import 'drift_vehicle_repository.dart' show maxKm;
import 'input_checks.dart';

final class DriftMaintenanceRepository implements MaintenanceRepository {
  DriftMaintenanceRepository(this._db, this._clock, this._ids);

  final AppDatabase _db;
  final Clock _clock;
  final IdGenerator _ids;

  int get _now => _clock.nowUtc().millisecondsSinceEpoch;

  SimpleSelectStatement<MaintenanceItems, MaintenanceItemRow> _items(
    Expression<bool> Function(MaintenanceItems) filter,
  ) =>
      _db.select(_db.maintenanceItems)
        ..where((i) => filter(i) & i.isDeleted.equals(0))
        ..orderBy([
          (i) => OrderingTerm(expression: i.sortOrder),
          (i) => OrderingTerm(expression: i.id),
        ]);

  @override
  Stream<List<MaintenanceItem>> watchItems(String vehicleId) =>
      _items((i) => i.vehicleId.equals(vehicleId))
          .watch()
          .map((rows) => [for (final row in rows) row.toEntity()])
          .guarded();

  @override
  Future<List<MaintenanceItem>> items(String vehicleId) => guard(() async {
    final rows = await _items((i) => i.vehicleId.equals(vehicleId)).get();
    return [for (final row in rows) row.toEntity()];
  });

  @override
  Future<List<MaintenanceItem>> allEnabled() => guard(() async {
    final items = _db.maintenanceItems;
    final vehicles = _db.vehicles;
    final rows =
        await (_db.select(items).join([
                innerJoin(vehicles, vehicles.id.equalsExp(items.vehicleId)),
              ])
              ..where(
                items.isDeleted.equals(0) &
                    items.isEnabled.equals(1) &
                    vehicles.isDeleted.equals(0),
              ))
            .get();
    return [for (final row in rows) row.readTable(items).toEntity()];
  });

  @override
  Future<MaintenanceItem?> findItem(String id) => guard(() async {
    final row = await _items((i) => i.id.equals(id)).getSingleOrNull();
    return row?.toEntity();
  });

  @override
  Future<MaintenanceItem> addItem(MaintenanceItem item) => guard(() async {
    final id = _ids.newId();
    final now = _now;
    await _db
        .into(_db.maintenanceItems)
        .insert(
          MaintenanceItemsCompanion.insert(
            id: id,
            vehicleId: item.vehicleId,
            key: item.key,
            label: requireName(item.label),
            action: item.action.name,
            intervalKm: Value(item.intervalKm),
            intervalMonths: Value(item.intervalMonths),
            firstKm: Value(item.firstKm),
            firstMonths: Value(item.firstMonths),
            note: Value(item.note),
            isEnabled: Value(item.isEnabled ? 1 : 0),
            sortOrder: Value(item.sortOrder),
            createdAt: now,
            updatedAt: now,
          ),
        );
    return (await findItem(id))!;
  });

  @override
  Future<MaintenanceItem> updateItem(String id, MaintenanceItemPatch patch) =>
      guard(() async {
        final km = patch.intervalKm, months = patch.intervalMonths;
        final enabled = patch.isEnabled, notifId = patch.notifId;
        final changed = await _writeItem(
          id,
          MaintenanceItemsCompanion(
            intervalKm: km == null ? const Value.absent() : Value(km.value),
            intervalMonths: months == null
                ? const Value.absent()
                : Value(months.value),
            isEnabled: enabled == null
                ? const Value.absent()
                : Value(enabled ? 1 : 0),
            notifId: Value.absentIfNull(notifId),
            updatedAt: Value(_now),
          ),
        );
        if (changed == 0) throw NotFoundFailure('maintenance item $id');
        return (await findItem(id))!;
      });

  @override
  Future<MaintenanceItem> refreshLastDone(String itemId) => guard(() async {
    final latest = await _db
        .customSelect(
          'SELECT l.km, l.done_on FROM service_log_items li '
          'JOIN service_logs l ON l.id = li.log_id AND l.is_deleted = 0 '
          'WHERE li.maintenance_item_id = ? AND li.is_deleted = 0 '
          'ORDER BY l.km DESC, l.done_on DESC LIMIT 1',
          variables: [Variable<String>(itemId)],
          readsFrom: {_db.serviceLogs, _db.serviceLogItems},
        )
        .getSingleOrNull();
    final changed = await _writeItem(
      itemId,
      MaintenanceItemsCompanion(
        lastDoneKm: Value(latest?.read<int>('km')),
        lastDoneOn: Value(latest?.read<String>('done_on')),
        updatedAt: Value(_now),
      ),
    );
    if (changed == 0) throw NotFoundFailure('maintenance item $itemId');
    return (await findItem(itemId))!;
  });

  @override
  Stream<List<ServiceLog>> watchLogs(String vehicleId) {
    final query = _db.select(_db.serviceLogs)
      ..where((l) => l.vehicleId.equals(vehicleId) & l.isDeleted.equals(0))
      ..orderBy([
        (l) => OrderingTerm.desc(l.doneOn),
        (l) => OrderingTerm.desc(l.km),
        (l) => OrderingTerm.desc(l.createdAt),
      ]);
    // The item links change with the logs, in the same transaction.
    return query.watch().asyncMap(_withItems).guarded();
  }

  @override
  Future<ServiceLog?> findLog(String id) => guard(() async {
    final row =
        await (_db.select(_db.serviceLogs)
              ..where((l) => l.id.equals(id) & l.isDeleted.equals(0)))
            .getSingleOrNull();
    return row == null ? null : (await _withItems([row])).single;
  });

  Future<List<ServiceLog>> _withItems(List<ServiceLogRow> rows) async {
    if (rows.isEmpty) return const [];
    final links =
        await (_db.select(_db.serviceLogItems)..where(
              (li) =>
                  li.logId.isIn([for (final r in rows) r.id]) &
                  li.isDeleted.equals(0),
            ))
            .get();
    return [
      for (final row in rows)
        row.toEntity([
          for (final l in links)
            if (l.logId == row.id) l.maintenanceItemId,
        ]),
    ];
  }

  @override
  Future<ServiceLog> createLog(ServiceLogInput input) => guard(
    () => _db.transaction(() async {
      if (input.km < 0 || input.km > maxKm) {
        throw const ValidationFailure('km out of range', field: 'km');
      }
      final ids = input.itemIds.toSet();
      final owned = await (_db.select(_db.maintenanceItems)..where(
            (i) =>
                i.id.isIn(ids) &
                i.vehicleId.equals(input.vehicleId) &
                i.isDeleted.equals(0),
          ))
          .get();
      if (owned.length != ids.length) {
        throw const ValidationFailure(
          'an item is not of this vehicle',
          field: 'items',
        );
      }
      final id = _ids.newId();
      final now = _now;
      await _db
          .into(_db.serviceLogs)
          .insert(
            ServiceLogsCompanion.insert(
              id: id,
              vehicleId: input.vehicleId,
              doneOn: input.doneOn.toIso(),
              km: input.km,
              bengkel: Value(input.bengkel.trim()),
              note: Value(input.note.trim()),
              cost: Value(input.cost?.value),
              transactionId: Value(input.transactionId),
              createdAt: now,
              updatedAt: now,
            ),
          );
      for (final itemId in ids) {
        await _db
            .into(_db.serviceLogItems)
            .insert(
              ServiceLogItemsCompanion.insert(
                logId: id,
                maintenanceItemId: itemId,
                createdAt: now,
                updatedAt: now,
              ),
            );
      }
      return (await findLog(id))!;
    }),
  );

  @override
  Future<void> softDeleteLog(String id) => guard(() async {
    final changed =
        await (_db.update(
          _db.serviceLogs,
        )..where((l) => l.id.equals(id) & l.isDeleted.equals(0))).write(
          ServiceLogsCompanion(
            isDeleted: const Value(1),
            updatedAt: Value(_now),
          ),
        );
    if (changed == 0) throw NotFoundFailure('service log $id');
  });

  Future<int> _writeItem(String id, MaintenanceItemsCompanion values) =>
      (_db.update(_db.maintenanceItems)
            ..where((i) => i.id.equals(id) & i.isDeleted.equals(0)))
          .write(values);
}
