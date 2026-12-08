import 'package:flutter/widgets.dart';
import 'package:shad/shad.dart';

import '../../app/di.dart';
import '../../core/local_date.dart';
import '../../domain/maintenance/catalog.dart';
import '../../ui/day_label.dart';
import '../../ui/theme.dart';
import 'vehicles_strings.dart';

final _km = NumberFormat.decimalPattern(dateLocale);

/// 254.000
String formatKm(int km) => _km.format(km);

/// Digits, with or without dots: "25.000" and "25000" are both 25000.
int? parseKm(String text) {
  final digits = text.replaceAll(RegExp(r'[.\s,]'), '');
  if (!RegExp(r'^\d{1,7}$').hasMatch(digits)) return null;
  return int.parse(digits);
}

String statusLabel(DueStatus status) => switch (status) {
  DueStatus.aman => VehiclesStrings.aman,
  DueStatus.segera => VehiclesStrings.segera,
  DueStatus.lewat => VehiclesStrings.lewat,
};

Color statusColor(DueStatus status, ShadColorScheme colors) => switch (status) {
  DueStatus.aman => colors.mutedForeground,
  DueStatus.segera => colors.warning,
  DueStatus.lewat => colors.destructive,
};

String modelLabel(String? key, VehicleType type) {
  final model = catalogModels.where((m) => m.key == key).firstOrNull;
  if (model != null && model.key != lainnyaKey) return model.label;
  return '${VehiclesStrings.lainnya} · ${typeLabel(type)}';
}

IconData vehicleIcon(VehicleType type) => switch (type) {
  VehicleType.motor => LucideIcons.bike,
  VehicleType.mobil => LucideIcons.car,
};

String typeLabel(VehicleType type) => switch (type) {
  VehicleType.motor => VehiclesStrings.motor,
  VehicleType.mobil => VehiclesStrings.mobil,
};

/// "sisa 320 km atau 12 hari", "lewat 150 km", or the interval when nothing is
/// known yet.
String dueLine(MaintenanceDue due, LocalDate today) {
  final parts = <String>[];
  final km = due.remainingKm;
  final on = due.timeDueOn;
  final late = due.status == DueStatus.lewat;
  if (km != null && (!late || km <= 0)) {
    parts.add(VehiclesStrings.kmAmount(formatKm(km.abs())));
  }
  if (on != null) {
    final days = today.daysUntil(on);
    if (!late || days < 0) parts.add(VehiclesStrings.days(days.abs()));
  }
  if (parts.isEmpty) {
    return VehiclesStrings.every(
      intervalLine(due.intervalKm, due.intervalMonths),
    );
  }
  final text = parts.join(' ${VehiclesStrings.or} ');
  return late ? VehiclesStrings.late(text) : VehiclesStrings.left(text);
}

String intervalLine(int? km, int? months) => [
  if (km != null) VehiclesStrings.kmAmount(formatKm(km)),
  if (months != null) VehiclesStrings.months(months),
].join(' / ');

/// How much of the interval is used, 0 to 1, for drawing only.
double usedFraction(MaintenanceDue due) {
  final km = due.remainingKm, interval = due.intervalKm;
  if (km == null || interval == null) {
    return due.status == DueStatus.lewat ? 1 : 0;
  }
  return ((interval - km) / interval).clamp(0.0, 1.0);
}
