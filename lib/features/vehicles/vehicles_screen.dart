import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shad/shad.dart';

import '../../app/di.dart';
import '../../core/routes.dart';
import '../../ui/day_label.dart';
import '../../ui/widgets/widgets.dart';
import 'vehicle_format.dart';
import 'vehicle_sheets.dart';
import 'vehicles_strings.dart';

/// Every vehicle with its km and what needs attention.
class VehiclesScreen extends ConsumerWidget {
  const VehiclesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final vehicles = ref.watch(vehiclesProvider);
    void add() => showPSheet<void>(
      context: context,
      builder: (_) => const VehicleSheet(),
    );
    return PScreen(
      title: VehiclesStrings.title,
      onBack: () => context.canPop() ? context.pop() : context.go(Routes.today),
      actions: [
        PButton.ghost(
          icon: LucideIcons.plus,
          semanticLabel: VehiclesStrings.add,
          onPressed: add,
        ),
      ],
      child: switch (vehicles) {
        AsyncValue(hasError: true) => const EmptyState(
          icon: LucideIcons.circleAlert,
          title: VehiclesStrings.loadFailed,
        ),
        AsyncValue(:final value?) when value.isEmpty => EmptyState(
          icon: LucideIcons.bike,
          title: VehiclesStrings.empty,
          body: VehiclesStrings.emptyBody,
          actionLabel: VehiclesStrings.add,
          actionIcon: LucideIcons.plus,
          onAction: add,
        ),
        AsyncValue(:final value?) => ListView(
          children: [for (final v in value) _VehicleRow(v.id)],
        ),
        _ => const SizedBox.shrink(),
      },
    );
  }
}

class _VehicleRow extends ConsumerWidget {
  const _VehicleRow(this.id);

  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final overview = ref.watch(vehicleOverviewProvider(id)).value;
    if (overview == null) return const SizedBox.shrink();
    final colors = ShadTheme.of(context).colorScheme;
    final vehicle = overview.vehicle;
    final latest = overview.readings.firstOrNull;
    final attention = overview.attention;
    final worst = attention.firstOrNull?.due.status ?? DueStatus.aman;
    final today = ref.watch(todayProvider);
    return Semantics(
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => context.push(Routes.vehiclePath(id)),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: MelaSpace.s4,
            vertical: MelaSpace.s3,
          ),
          child: Row(
            spacing: MelaSpace.s3,
            children: [
              PIconTile(
                icon: vehicleIcon(vehicle.type),
                color: statusColor(worst, colors),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(vehicle.name, style: MelaText.bodyStrong),
                    Text(
                      [
                        modelLabel(vehicle.modelKey, vehicle.type),
                        if (latest != null)
                          '${VehiclesStrings.currentKm(formatKm(latest.km))} · '
                              '${dayLabel(latest.readOn, today)}',
                      ].join(' · '),
                      style: MelaText.caption.copyWith(
                        color: colors.mutedForeground,
                      ),
                    ),
                    Text(
                      attention.isEmpty
                          ? VehiclesStrings.allGood(overview.items.length)
                          : VehiclesStrings.needsAttention(attention.length),
                      style: MelaText.captionStrong.copyWith(
                        color: statusColor(worst, colors),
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
    );
  }
}
