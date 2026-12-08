import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shad/shad.dart';

import '../../app/di.dart';
import '../../core/local_date.dart';
import '../../core/routes.dart';
import '../../domain/entities/vehicle.dart';
import '../../ui/day_label.dart';
import '../../ui/widgets/widgets.dart';
import 'vehicle_format.dart';
import 'vehicle_sheets.dart';
import 'vehicles_strings.dart';

/// One vehicle: its km, every item's status and the service history.
class VehicleScreen extends ConsumerWidget {
  const VehicleScreen({super.key, required this.id});

  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final overview = ref.watch(vehicleOverviewProvider(id));
    final value = overview.value;
    void back() =>
        context.canPop() ? context.pop() : context.go(Routes.vehicles);
    if (value == null) {
      return PScreen(
        title: VehiclesStrings.title,
        onBack: back,
        child: overview.hasError || overview.hasValue
            ? const EmptyState(
                icon: LucideIcons.circleAlert,
                title: VehiclesStrings.loadFailed,
              )
            : const SizedBox.shrink(),
      );
    }
    final colors = ShadTheme.of(context).colorScheme;
    final today = ref.watch(todayProvider);
    final vehicle = value.vehicle;
    final latest = value.readings.firstOrNull;
    final rate = value.rate;
    final logs = ref.watch(serviceLogsProvider(id)).value ?? const [];
    final labels = {for (final d in value.items) d.item.id: d.item.label};
    final muted = MelaText.caption.copyWith(color: colors.mutedForeground);

    Future<void> open(Widget sheet) =>
        showPSheet<void>(context: context, builder: (_) => sheet);

    return PScreen(
      title: vehicle.name,
      onBack: back,
      actions: [
        PButton.ghost(
          icon: LucideIcons.pencil,
          semanticLabel: VehiclesStrings.edit,
          onPressed: () => open(VehicleSheet(vehicle: vehicle)),
        ),
      ],
      child: ListView(
        padding: const EdgeInsets.only(bottom: MelaSpace.s8),
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: MelaSpace.s4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: MelaSpace.s1,
              children: [
                Text(
                  latest == null
                      ? VehiclesStrings.noKm
                      : VehiclesStrings.currentKm(formatKm(latest.km)),
                  style: MelaText.amountLg,
                ),
                Text(
                  [
                    modelLabel(vehicle.modelKey, vehicle.type),
                    if (vehicle.plate.isNotEmpty) vehicle.plate,
                    if (latest != null)
                      VehiclesStrings.readOn(dayLabel(latest.readOn, today)),
                    if (rate != null)
                      VehiclesStrings.kmPerDay(
                        formatKm((rate.km + rate.days ~/ 2) ~/ rate.days),
                      ),
                  ].join(' · '),
                  style: muted,
                ),
                const SizedBox(height: MelaSpace.s2),
                Wrap(
                  spacing: MelaSpace.s2,
                  runSpacing: MelaSpace.s2,
                  children: [
                    PButton.primary(
                      label: VehiclesStrings.logService,
                      icon: LucideIcons.wrench,
                      onPressed: () => open(LogServiceSheet(overview: value)),
                    ),
                    PButton.outline(
                      label: VehiclesStrings.updateKm,
                      icon: LucideIcons.gauge,
                      onPressed: () => open(UpdateKmSheet(vehicleId: id)),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const PSectionHeader(VehiclesStrings.items),
          for (final d in value.items)
            _ItemRow(
              d,
              today: today,
              onTap: () => open(IntervalSheet(item: d.item)),
            ),
          const PSectionHeader(VehiclesStrings.history),
          if (logs.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: MelaSpace.s4),
              child: Text(VehiclesStrings.noHistory, style: muted),
            ),
          for (final log in logs)
            _LogRow(
              log,
              labels: labels,
              today: today,
              onTap: () => open(DeleteLogSheet(log: log)),
            ),
        ],
      ),
    );
  }
}

class _ItemRow extends StatelessWidget {
  const _ItemRow(this.d, {required this.today, required this.onTap});

  final ItemDue d;
  final LocalDate today;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = ShadTheme.of(context).colorScheme;
    final item = d.item, due = d.due;
    final color = item.isEnabled
        ? statusColor(due.status, colors)
        : colors.mutedForeground;
    final predicted = due.predictedOn;
    return Semantics(
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: MelaSpace.s4,
            vertical: MelaSpace.s2,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: MelaSpace.s1,
            children: [
              Row(
                children: [
                  Expanded(child: Text(item.label, style: MelaText.label)),
                  Text(
                    item.isEnabled
                        ? statusLabel(due.status)
                        : VehiclesStrings.off,
                    style: MelaText.captionStrong.copyWith(color: color),
                  ),
                ],
              ),
              ShadProgress(
                value: usedFraction(due),
                minHeight: 6,
                color: color,
                backgroundColor: colors.muted,
                semanticsLabel: item.label,
              ),
              Text(
                [
                  dueLine(due, today),
                  if (predicted != null && due.status != DueStatus.lewat)
                    VehiclesStrings.dueAround(dateLabel(predicted, today)),
                  VehiclesStrings.every(
                    intervalLine(due.intervalKm, due.intervalMonths),
                  ),
                ].join(' · '),
                style: MelaText.caption.copyWith(
                  color: colors.mutedForeground,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LogRow extends StatelessWidget {
  const _LogRow(
    this.log, {
    required this.labels,
    required this.today,
    required this.onTap,
  });

  final ServiceLog log;
  final Map<String, String> labels;
  final LocalDate today;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = ShadTheme.of(context).colorScheme;
    final cost = log.cost;
    final extra = [
      if (log.bengkel.isNotEmpty) log.bengkel,
      if (log.note.isNotEmpty) log.note,
    ].join(' · ');
    return Semantics(
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: MelaSpace.s4,
            vertical: MelaSpace.s2,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      VehiclesStrings.logLine(
                        formatKm(log.km),
                        dateLabel(log.doneOn, today),
                      ),
                      style: MelaText.label,
                    ),
                  ),
                  if (cost != null)
                    AmountText(cost),
                ],
              ),
              Text(
                [for (final id in log.itemIds) ?labels[id]].join(', '),
                style: MelaText.caption,
              ),
              if (extra.isNotEmpty)
                Text(
                  extra,
                  style: MelaText.caption.copyWith(
                    color: colors.mutedForeground,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
