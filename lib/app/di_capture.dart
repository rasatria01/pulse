// Providers owned by the capture + finance thread (E): CaptureService,
// wallet/category streams and todayPulseProvider. Exported by di.dart.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/rupiah.dart';
import '../domain/entities/category.dart';
import '../domain/entities/wallet.dart';
import '../domain/services/capture_service.dart';
import '../domain/services/default_capture_service.dart';
import '../domain/services/safe_to_spend_calculator.dart';
import '../domain/services/today_pulse.dart';
import '../features/vehicles/vehicles_strings.dart';
import 'di.dart';

final captureServiceProvider = Provider<CaptureService>(
  (ref) => DefaultCaptureService(
    unitOfWork: ref.watch(unitOfWorkProvider),
    transactions: ref.watch(transactionRepositoryProvider),
    actionItems: ref.watch(actionItemRepositoryProvider),
    notes: ref.watch(noteRepositoryProvider),
    tags: ref.watch(tagRepositoryProvider),
    search: ref.watch(searchRepositoryProvider),
    settings: ref.watch(settingsRepositoryProvider),
    reminders: ref.watch(reminderSchedulerProvider),
    vehicles: ref.watch(vehicleServiceProvider),
    maintenance: ref.watch(maintenanceRepositoryProvider),
    serviceExpense: VehiclesStrings.expense,
  ),
);

/// Every wallet with its balance, archived ones included.
final walletBalancesProvider = StreamProvider<List<WalletBalance>>(
  (ref) => ref.watch(walletRepositoryProvider).watchAll(includeArchived: true),
);

/// Every category, archived ones included so that old rows keep their name.
final categoriesProvider = StreamProvider<List<Category>>(
  (ref) =>
      ref.watch(categoryRepositoryProvider).watchAll(includeArchived: true),
);

final _liquidProvider = StreamProvider<Rupiah>(
  (ref) => ref.watch(walletRepositoryProvider).watchLiquidTotal(),
);

final _todaySpendProvider = StreamProvider<Rupiah>((ref) {
  final today = ref.watch(todayProvider);
  return ref
      .watch(transactionRepositoryProvider)
      .watchOutcomeTotal(today, today);
});

final todayPulseProvider = Provider<AsyncValue<TodayPulse>>((ref) {
  final wallets = ref.watch(walletBalancesProvider);
  final liquid = ref.watch(_liquidProvider);
  final spend = ref.watch(_todaySpendProvider);
  final outlook = ref.watch(budgetOutlookProvider);
  for (final part in <AsyncValue<Object?>>[wallets, liquid, spend, outlook]) {
    if (part.hasError) return AsyncError(part.error!, part.stackTrace!);
    if (!part.hasValue) return const AsyncLoading();
  }
  final budget = outlook.requireValue;
  return AsyncData(
    TodayPulse(
      safeToSpend: const DefaultSafeToSpendCalculator().compute(
        monthCaps: budget.monthCaps,
        spentBeforeToday: budget.spentBeforeToday,
        committed: budget.committed,
        daysLeft: budget.daysLeft,
        spentToday: spend.requireValue,
      ),
      liquid: liquid.requireValue,
      todaySpend: spend.requireValue,
      wallets: [
        for (final w in wallets.requireValue)
          if (!w.wallet.isArchived) w,
      ],
    ),
  );
});
