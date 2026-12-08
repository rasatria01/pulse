import '../../core/failures.dart';
import '../../core/local_date.dart';
import '../../core/rupiah.dart';
import '../entities/action_item.dart';
import '../entities/note.dart';
import '../entities/search.dart';
import '../entities/tag.dart';
import '../entities/transaction.dart';
import '../entities/vehicle.dart';
import '../maintenance/catalog.dart';
import '../parser/parse_result.dart';
import '../repositories/action_item_repository.dart';
import '../repositories/maintenance_repository.dart';
import '../repositories/note_repository.dart';
import '../repositories/search_repository.dart';
import '../repositories/settings_repository.dart';
import '../repositories/tag_repository.dart';
import '../repositories/transaction_repository.dart';
import 'capture_service.dart';
import 'reminder_scheduler.dart';
import 'unit_of_work.dart';
import 'vehicle_service.dart';

final class DefaultCaptureService implements CaptureService {
  DefaultCaptureService({
    required this.unitOfWork,
    required this.transactions,
    required this.actionItems,
    required this.notes,
    required this.tags,
    required this.search,
    required this.settings,
    required this.reminders,
    this.vehicles,
    this.maintenance,
    this.serviceExpense = _serviceExpense,
  });

  static String _serviceExpense(String vehicle) => 'Servis $vehicle';

  final UnitOfWork unitOfWork;
  final TransactionRepository transactions;
  final ActionItemRepository actionItems;
  final NoteRepository notes;
  final TagRepository tags;
  final SearchRepository search;
  final SettingsRepository settings;
  final ReminderScheduler reminders;

  /// Needed for vehicle drafts only.
  final VehicleService? vehicles;
  final MaintenanceRepository? maintenance;

  /// The expense description of a captured service cost.
  final String Function(String vehicleName) serviceExpense;

  @override
  Future<CaptureOutcome> commit(ParseResult draft) async {
    if (!draft.canSave) {
      throw const ValidationFailure('the draft has blocking issues');
    }
    // VehicleService runs its own unit of work and alarms.
    switch (draft) {
      case VehicleServiceDraft d:
        return CaptureOutcome(
          type: EntityType.serviceLog,
          entityId: (await _service(d)).id,
        );
      case OdometerDraft d:
        final reading = await vehicles!.updateKm(
          d.vehicleId,
          d.km!,
          on: d.readOn,
        );
        return CaptureOutcome(
          type: EntityType.odometerReading,
          entityId: reading.id,
        );
      default:
    }
    final known = {for (final tag in await tags.watchAll().first) tag.id};
    ActionItem? reminded;
    final outcome = await unitOfWork.run(() async {
      final EntityType type;
      final String id;
      final List<String> slugs;
      switch (draft) {
        case TransactionDraft d:
          type = EntityType.transaction;
          id = (await transactions.create(_transaction(d))).id;
          slugs = d.tagSlugs;
        case ActionItemDraft d:
          type = EntityType.actionItem;
          final item = await actionItems.create(await _actionItem(d));
          if (item.notifId != null) reminded = item;
          id = item.id;
          slugs = d.tagSlugs;
        case NoteDraft d:
          type = EntityType.note;
          id = (await notes.create(NoteInput(title: d.title, body: d.body))).id;
          slugs = d.tagSlugs;
        case VehicleServiceDraft() || OdometerDraft():
          throw StateError('handled above');
      }
      if (slugs.isEmpty) return CaptureOutcome(type: type, entityId: id);
      final used = await tags.ensure(slugs);
      await tags.setTags(type, id, [for (final tag in used) tag.id]);
      return CaptureOutcome(
        type: type,
        entityId: id,
        createdTagIds: [
          for (final tag in used)
            if (!known.contains(tag.id)) tag.id,
        ],
      );
    });
    // After the commit: an alarm cannot be rolled back.
    final item = reminded;
    if (item != null) await _quietly(() => reminders.scheduleItem(item));
    return outcome;
  }

  @override
  Future<void> undo(CaptureOutcome outcome) async {
    switch (outcome.type) {
      case EntityType.serviceLog:
        return vehicles!.deleteLog(outcome.entityId, withExpense: true);
      case EntityType.odometerReading:
        return vehicles!.deleteReading(outcome.entityId);
      default:
    }
    final all = await tags.watchAll().first;
    final id = outcome.entityId;
    int? notifId;
    await unitOfWork.run(() async {
      switch (outcome.type) {
        case EntityType.transaction:
          await transactions.softDelete(id);
        case EntityType.actionItem:
          notifId = (await actionItems.find(id))?.notifId;
          await actionItems.softDelete(id);
        case EntityType.note:
          await notes.softDelete(id);
        case EntityType.vehicle ||
            EntityType.serviceLog ||
            EntityType.odometerReading:
          throw StateError('handled above');
      }
      await tags.setTags(outcome.type, id, const []);
      for (final tag in all) {
        if (!outcome.createdTagIds.contains(tag.id)) continue;
        // Search lists only live entities, so no hit means orphaned.
        final hits = await search.search(
          SearchQuery(tagSlugs: [tag.slug]),
          limit: 1,
        );
        if (hits.isEmpty) await tags.softDelete(tag.id);
      }
    });
    final alarm = notifId;
    if (alarm != null) await _quietly(() => reminders.cancel(alarm));
  }

  /// The write has happened; failing here would make the user save it twice.
  /// resyncAll() on the next start repairs the alarms.
  Future<void> _quietly(Future<void> Function() body) async {
    try {
      await body();
    } on Exception catch (_) {}
  }

  Future<ServiceLog> _service(VehicleServiceDraft d) async {
    final service = vehicles!;
    final items = await maintenance!.items(d.vehicleId);
    var ids = [
      for (final key in d.itemKeys)
        ...items.where((i) => i.key == key).map((i) => i.id),
    ];
    // Plain "servis kijang ...": a car has no periodic item; its oil is the
    // usual service.
    if (ids.isEmpty &&
        d.itemKeys.length == 1 &&
        d.itemKeys.single == ItemKeys.servis) {
      ids = [...items.where((i) => i.key == ItemKeys.oli).map((i) => i.id)];
    }
    if (ids.isEmpty) {
      throw const ValidationFailure(
        'no such item on the vehicle',
        field: 'items',
      );
    }
    final vehicle = await service.find(d.vehicleId);
    final cost = d.cost;
    return service.logService(
      ServiceLogInput(
        vehicleId: d.vehicleId,
        doneOn: d.doneOn,
        km: d.km!,
        note: d.note,
        cost: cost == null ? null : Rupiah(cost),
        itemIds: ids,
      ),
      expenseDescription: serviceExpense(vehicle?.name ?? ''),
    );
  }

  TransactionInput _transaction(TransactionDraft d) => TransactionInput(
    type: d.type,
    amount: Rupiah(d.amount!),
    walletId: d.walletId!,
    toWalletId: d.toWalletId,
    categoryId: d.categoryId,
    description: d.description,
    occurredAt: d.occurredAt.toUtc(),
    occurredOn: LocalDate.fromDateTime(d.occurredAt),
    rawInput: d.raw,
  );

  Future<ActionItemInput> _actionItem(ActionItemDraft d) async {
    final amount = d.linkedAmount;
    final timed = d.scheduledStart != null || d.dueDate != null;
    return ActionItemInput(
      title: d.title,
      priority: d.priority,
      dueDate: d.dueDate,
      scheduledStart: d.scheduledStart?.toUtc(),
      scheduledEnd: d.scheduledEnd?.toUtc(),
      notifId: timed ? await settings.nextNotificationId() : null,
      linkedAmount: amount == null ? null : Rupiah(amount),
      linkedWalletId: d.linkedWalletId,
      linkedCategoryId: d.linkedCategoryId,
      rawInput: d.raw,
    );
  }
}
