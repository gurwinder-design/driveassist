import 'dart:math' as math;

import '../models/driving_event.dart';
import '../models/sensor_data.dart';

const double _g = 9.80665;

/// Thresholds from the spec's event catalogue. Starting values: tune them
/// against instructor-reviewed trips.
class DetectorConfig {
  const DetectorConfig({
    this.brakeG = 0.40,
    this.accelG = 0.35,
    this.cornerG = 0.40,
    this.minDurationMs = 400,
    this.mergeGapMs = 3000,
    this.smoothingMs = 500,
    this.minCorneringSpeedMps = 4,
  });

  final double brakeG;
  final double accelG;
  final double cornerG;

  /// How long a value must stay over the threshold to count.
  final int minDurationMs;

  /// Events of the same type closer than this are merged into one.
  final int mergeGapMs;

  /// Moving-average window that removes road vibration.
  final int smoothingMs;

  /// Below this speed, turning is parking, not cornering.
  final double minCorneringSpeedMps;
}

/// Finds harsh braking, acceleration and cornering in phone sensor data.
///
/// The phone can be mounted at any angle, so the detector never assumes which
/// phone axis points forward:
/// * "Down" comes from the gravity vector.
/// * Turning rate is the gyroscope's rotation about the down axis.
/// * Sideways force is speed × turning rate (from GPS speed).
/// * The rest of the horizontal acceleration is forwards or backwards; the
///   GPS speed trend says which.
/// Without GPS it still flags strong horizontal acceleration, as
/// [EventType.harshMotion].
class SensorEventDetector {
  SensorEventDetector({this.config = const DetectorConfig()});

  final DetectorConfig config;

  List<DrivingEvent> detect(List<SensorSample> samples, List<GpsFix> fixes) {
    if (samples.length < 10) return [];
    final speed = _SpeedTrack(fixes);
    final n = samples.length;

    final horizontal = List<double>.filled(n, 0);
    final yawRate = List<double>.filled(n, 0);
    for (var i = 0; i < n; i++) {
      final s = samples[i];
      final gNorm = math.sqrt(s.gx * s.gx + s.gy * s.gy + s.gz * s.gz);
      if (gNorm < 1e-3) continue;
      final ux = s.gx / gNorm, uy = s.gy / gNorm, uz = s.gz / gNorm;
      final vertical = s.ax * ux + s.ay * uy + s.az * uz;
      final hx = s.ax - vertical * ux;
      final hy = s.ay - vertical * uy;
      final hz = s.az - vertical * uz;
      horizontal[i] = math.sqrt(hx * hx + hy * hy + hz * hz);
      yawRate[i] = (s.wx * ux + s.wy * uy + s.wz * uz).abs();
    }

    final times = samples.map((s) => s.tMs).toList();
    final hSmooth = _movingAverage(times, horizontal, config.smoothingMs);
    final yawSmooth = _movingAverage(times, yawRate, config.smoothingMs);

    // Per sample: the event type it is over the threshold for, and its g-force.
    final kinds = List<EventType?>.filled(n, null);
    final forces = List<double>.filled(n, 0);
    for (var i = 0; i < n; i++) {
      final t = times[i];
      final v = speed.at(t);
      final h = hSmooth[i];
      if (v == null) {
        if (h / _g >= math.min(config.brakeG, config.accelG)) {
          kinds[i] = EventType.harshMotion;
          forces[i] = h / _g;
        }
        continue;
      }
      final lateral = v * yawSmooth[i];
      final longitudinal = math.sqrt(math.max(h * h - lateral * lateral, 0));
      final trend = speed.trend(t);
      if (v >= config.minCorneringSpeedMps && lateral / _g >= config.cornerG) {
        kinds[i] = EventType.sharpCornering;
        forces[i] = lateral / _g;
      } else if (trend < 0 && longitudinal / _g >= config.brakeG) {
        kinds[i] = EventType.harshBraking;
        forces[i] = longitudinal / _g;
      } else if (trend > 0 && longitudinal / _g >= config.accelG) {
        kinds[i] = EventType.harshAcceleration;
        forces[i] = longitudinal / _g;
      }
    }

    final events = <DrivingEvent>[];
    var i = 0;
    while (i < n) {
      final kind = kinds[i];
      if (kind == null) {
        i++;
        continue;
      }
      var j = i;
      var peak = 0.0;
      while (j < n && kinds[j] == kind) {
        peak = math.max(peak, forces[j]);
        j++;
      }
      final start = times[i];
      final end = times[j - 1];
      if (end - start >= config.minDurationMs) {
        final last = events.isEmpty ? null : events.last;
        if (last != null && last.type == kind && start - (last.tMs + last.durationMs) <= config.mergeGapMs) {
          events[events.length - 1] = _merge(last, end, peak);
        } else {
          final v = speed.at(start);
          events.add(
            DrivingEvent(
              id: 's${events.length + 1}_$start',
              type: kind,
              source: MomentSource.sensor,
              tMs: start,
              durationMs: end - start,
              severity: severityFor(kind, peak),
              metrics: {'peak_g': _round(peak), if (v != null) 'speed_kmh': _round(v * 3.6)},
            ),
          );
        }
      }
      i = j;
    }
    return events;
  }

  DrivingEvent _merge(DrivingEvent e, int endMs, double peak) {
    final newPeak = math.max(e.metrics['peak_g'] ?? 0, peak);
    return DrivingEvent(
      id: e.id,
      type: e.type,
      source: e.source,
      tMs: e.tMs,
      durationMs: endMs - e.tMs,
      severity: severityFor(e.type, newPeak),
      metrics: {...e.metrics, 'peak_g': _round(newPeak)},
    );
  }

  Severity severityFor(EventType type, double peakG) {
    final threshold = switch (type) {
      EventType.harshAcceleration => config.accelG,
      EventType.sharpCornering => config.cornerG,
      _ => config.brakeG,
    };
    if (peakG >= threshold * 1.6) return Severity.high;
    if (peakG >= threshold * 1.25) return Severity.medium;
    return Severity.low;
  }

  static double _round(double v) => (v * 100).roundToDouble() / 100;

  static List<double> _movingAverage(List<int> times, List<double> values, int windowMs) {
    final out = List<double>.filled(values.length, 0);
    var lo = 0;
    var sum = 0.0;
    for (var hi = 0; hi < values.length; hi++) {
      sum += values[hi];
      while (times[hi] - times[lo] > windowMs) {
        sum -= values[lo];
        lo++;
      }
      out[hi] = sum / (hi - lo + 1);
    }
    return out;
  }
}

/// GPS speed over time: interpolated speed and the speed trend.
class _SpeedTrack {
  _SpeedTrack(List<GpsFix> fixes)
    : _fixes = fixes.where((f) => f.speedMps >= 0 && f.accuracyM <= 50).toList()
        ..sort((a, b) => a.tMs.compareTo(b.tMs));

  final List<GpsFix> _fixes;

  /// Speed in m/s at [tMs], or null when GPS is missing or more than 3 s away.
  double? at(int tMs) {
    if (_fixes.isEmpty) return null;
    final i = _indexAfter(tMs);
    if (i == 0) return (_fixes.first.tMs - tMs) <= 3000 ? _fixes.first.speedMps : null;
    if (i == _fixes.length) return (tMs - _fixes.last.tMs) <= 3000 ? _fixes.last.speedMps : null;
    final a = _fixes[i - 1], b = _fixes[i];
    if (b.tMs - a.tMs > 6000) return null;
    final f = (tMs - a.tMs) / (b.tMs - a.tMs);
    return a.speedMps + (b.speedMps - a.speedMps) * f;
  }

  /// Change in speed (m/s) from 1.5 s before to 1.5 s after [tMs].
  double trend(int tMs) {
    final before = at(tMs - 1500), after = at(tMs + 1500);
    if (before == null || after == null) return 0;
    return after - before;
  }

  int _indexAfter(int tMs) {
    var lo = 0, hi = _fixes.length;
    while (lo < hi) {
      final mid = (lo + hi) >> 1;
      if (_fixes[mid].tMs <= tMs) {
        lo = mid + 1;
      } else {
        hi = mid;
      }
    }
    return lo;
  }
}

/// Total driven distance in km from GPS fixes, ignoring inaccurate fixes.
double distanceKm(List<GpsFix> fixes) {
  final good = fixes.where((f) => f.accuracyM <= 30).toList();
  var total = 0.0;
  for (var i = 1; i < good.length; i++) {
    total += _haversineM(good[i - 1], good[i]);
  }
  return total / 1000;
}

double _haversineM(GpsFix a, GpsFix b) {
  const r = 6371000.0;
  double rad(double d) => d * math.pi / 180;
  final dLat = rad(b.lat - a.lat), dLon = rad(b.lon - a.lon);
  final h =
      math.pow(math.sin(dLat / 2), 2) + math.cos(rad(a.lat)) * math.cos(rad(b.lat)) * math.pow(math.sin(dLon / 2), 2);
  return 2 * r * math.asin(math.sqrt(h));
}
