import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shad/shad.dart';

import '../../../app/di.dart';
import '../../../core/routes.dart';
import '../../../ui/strings.dart';
import '../../../ui/theme.dart';
import '../../../ui/widgets/widgets.dart';

const _loadError = 'Couldn’t load your balances. Reopen MelaTime.';

/// Financial pulse. Returns a sliver.
class PulseSection extends ConsumerWidget {
  const PulseSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pulse = ref.watch(todayPulseProvider);
    final value = pulse.value;
    return SliverToBoxAdapter(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const PSectionHeader(MelaStrings.financialPulse),
          if (value != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: MelaSpace.s4),
              child: PulseCard(
                liquid: value.liquid,
                todaySpend: value.todaySpend,
                safeToSpend: value.safeToSpend?.perDay,
                showBudgetHint: true,
                wallets: [
                  for (final w in value.wallets)
                    PWalletPill(
                      name: w.wallet.name,
                      color: w.wallet.color,
                      icon: w.wallet.icon,
                      balance: w.balance,
                      onPressed: () => context.go(Routes.finance),
                    ),
                ],
              ),
            )
          else if (pulse.hasError)
            const EmptyState(icon: LucideIcons.circleAlert, title: _loadError),
          const _VehicleCard(),
        ],
      ),
    );
  }
}

/// Shown only while a vehicle has maintenance segera or lewat.
class _VehicleCard extends ConsumerWidget {
  const _VehicleCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final due = ref.watch(vehicleAttentionProvider).value ?? const [];
    if (due.isEmpty) return const SizedBox.shrink();
    final colors = ShadTheme.of(context).colorScheme;
    final count = due.fold(0, (n, v) => n + v.attention.length);
    final late = due.any(
      (v) => v.attention.any((d) => d.due.status == DueStatus.lewat),
    );
    final lines = [
      for (final v in due)
        '${v.vehicle.name}: '
            '${v.attention.map((d) => d.item.label).join(', ')}',
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        MelaSpace.s4,
        MelaSpace.s3,
        MelaSpace.s4,
        0,
      ),
      child: Semantics(
        button: true,
        child: GestureDetector(
          key: const ValueKey('vehicle-card'),
          behavior: HitTestBehavior.opaque,
          onTap: () => context.push(
            due.length == 1
                ? Routes.vehiclePath(due.single.vehicle.id)
                : Routes.vehicles,
          ),
          child: ShadCard(
            padding: const EdgeInsets.all(MelaSpace.s3),
            child: Row(
              spacing: MelaSpace.s3,
              children: [
                PIconTile(
                  icon: LucideIcons.wrench,
                  color: late ? colors.destructive : colors.warning,
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '$_vehicles · $count $_attention',
                        style: MelaText.bodyStrong,
                      ),
                      for (final line in lines)
                        Text(
                          line,
                          style: MelaText.caption.copyWith(
                            color: colors.mutedForeground,
                          ),
                        ),
                    ],
                  ),
                ),
                Icon(LucideIcons.chevronRight, color: colors.mutedForeground),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// Here: features/today may not import features/vehicles.
const _vehicles = 'Kendaraan';
const _attention = 'perlu perhatian';
