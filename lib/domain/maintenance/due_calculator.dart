// When each maintenance item is due: by km or by time, whichever comes first.
// Pure; integer arithmetic only.
import '../../core/clock.dart';
import '../../core/local_date.dart';
import '../entities/vehicle.dart';

enum DueStatus { aman, segera, lewat }

/// Km per day as a ratio, so no double is needed.
typedef KmRate = ({int km, int days});

final class MaintenanceDue {
  const MaintenanceDue({
    required this.status,
    this.dueKm,
    this.remainingKm,
    this.timeDueOn,
    this.predictedOn,
    this.intervalKm,
    this.intervalMonths,
  });

  final DueStatus status;

  /// The odometer value it is due at, and how far that is from the latest one.
  final int? dueKm, remainingKm;

  /// The time limit.
  final LocalDate? timeDueOn;

  /// When the km limit is likely reached, from the riding rate.
  final LocalDate? predictedOn;

  /// The interval in force (the KPB one for a new vehicle).
  final int? intervalKm, intervalMonths;

  /// The earlier of the time limit and the predicted day.
  LocalDate? get dueOn {
    final a = timeDueOn, b = predictedOn;
    if (a == null) return b;
    if (b == null) return a;
    return a.isBefore(b) ? a : b;
  }
}

/// The largest km window for "segera"; below it, 10% of the interval.
const segeraKm = 300;

final class MaintenanceDueCalculator {
  const MaintenanceDueCalculator(this.clock);

  final Clock clock;

  /// [readings] newest first, as VehicleRepository returns them. An item never
  /// done counts from the vehicle's first reading.
  MaintenanceDue due(MaintenanceItem item, List<OdometerReading> readings) {
    final today = clock.today();
    final latest = readings.firstOrNull;
    final first = readings.lastOrNull;
    var fromKm = item.lastDoneKm ?? first?.km;
    final fromOn = item.lastDoneOn ?? first?.readOn;
    // A correction after the last service moves it onto the new scale: the
    // correction counts as no distance from the reading before it.
    if (fromKm != null && fromOn != null) {
      for (var i = 0; i < readings.length - 1; i++) {
        final r = readings[i];
        if (r.isCorrection && fromOn.isBefore(r.readOn)) {
          fromKm = fromKm! + r.km - readings[i + 1].km;
        }
      }
    }

    // KPB: a new vehicle's first service comes sooner.
    final isNew = item.lastDoneKm == 0;
    final intervalKm = isNew && item.firstKm != null
        ? item.firstKm
        : item.intervalKm;
    final months = isNew && item.firstMonths != null
        ? item.firstMonths
        : item.intervalMonths;

    final dueKm = intervalKm == null || fromKm == null
        ? null
        : fromKm + intervalKm;
    final remainingKm = dueKm == null || latest == null
        ? null
        : dueKm - latest.km;
    final timeDueOn = months == null || fromOn == null
        ? null
        : addMonths(fromOn, months);

    LocalDate? predictedOn;
    final rate = kmRate(readings);
    if (remainingKm != null && latest != null && rate != null) {
      predictedOn = remainingKm <= 0
          ? latest.readOn
          : latest.readOn.addDays(_ceilDiv(remainingKm * rate.days, rate.km));
    }

    var status = DueStatus.aman;
    if ((remainingKm != null && remainingKm <= 0) ||
        (timeDueOn != null && today.isAfter(timeDueOn))) {
      status = DueStatus.lewat;
    } else if ((remainingKm != null &&
            remainingKm <= _min(intervalKm! ~/ 10, segeraKm)) ||
        (timeDueOn != null && today.daysUntil(timeDueOn) <= months! * 3) ||
        (predictedOn != null && today.daysUntil(predictedOn) <= 7)) {
      status = DueStatus.segera;
    }

    return MaintenanceDue(
      status: status,
      dueKm: dueKm,
      remainingKm: remainingKm,
      timeDueOn: timeDueOn,
      predictedOn: predictedOn,
      intervalKm: intervalKm,
      intervalMonths: months,
    );
  }

  /// Km per day over the readings since the latest correction, at most 180
  /// days back from the newest. Null with fewer than two usable readings.
  // ponytail: one straight line from oldest to newest; weight recent riding if
  // the predictions feel late.
  static KmRate? kmRate(List<OdometerReading> readings) {
    if (readings.length < 2) return null;
    final newest = readings.first;
    if (newest.isCorrection) return null;
    var oldest = newest;
    for (final r in readings.skip(1)) {
      if (r.readOn.daysUntil(newest.readOn) > 180) break;
      oldest = r;
      if (r.isCorrection) break; // older ones are on another scale
    }
    final days = oldest.readOn.daysUntil(newest.readOn);
    final km = newest.km - oldest.km;
    if (days <= 0 || km <= 0) return null;
    return (km: km, days: days);
  }
}

/// [months] after [day], clamped to the month's length.
LocalDate addMonths(LocalDate day, int months) =>
    day.monthOf.addMonths(months).day(day.day);

int _ceilDiv(int a, int b) => (a + b - 1) ~/ b;
int _min(int a, int b) => a < b ? a : b;
