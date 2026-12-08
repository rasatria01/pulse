import '../entities/action_item.dart';
import '../entities/recurring_rule.dart';

/// Implemented in data/platform.
abstract interface class ReminderScheduler {
  Future<void> scheduleItem(ActionItem item); // same notifId = replace
  Future<void> scheduleRule(RecurringRule rule);

  /// The vehicle's due items and its update-km nudge.
  Future<void> scheduleMaintenance(String vehicleId);
  Future<void> cancel(int notifId);
  Future<void> resyncAll(); // bootstrap, restore, timezone change
}
