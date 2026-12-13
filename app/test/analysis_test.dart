import 'dart:convert';

import 'package:drive_coach/analysis/frame_sampler.dart';
import 'package:drive_coach/analysis/local_feedback.dart';
import 'package:drive_coach/analysis/scoring.dart';
import 'package:drive_coach/analysis/sensor_event_detector.dart';
import 'package:drive_coach/models/driving_event.dart';
import 'package:drive_coach/models/sensor_data.dart';
import 'package:drive_coach/models/trip.dart';
import 'package:flutter_test/flutter_test.dart';

const g = 9.80665;

/// 50 Hz samples for a phone mounted upright (gravity on +y, camera facing
/// forward along -z). [accel] gives the vehicle's acceleration in phone axes
/// (x sideways, z backwards) and [yaw] the turn rate about gravity.
List<SensorSample> samples(int durationMs, {(double, double) Function(int t)? accel, double Function(int t)? yaw}) {
  return [
    for (var t = 0; t < durationMs; t += 20)
      () {
        final (x, z) = accel?.call(t) ?? (0.0, 0.0);
        return SensorSample(
          tMs: t,
          ax: x,
          ay: 0.05, // a little vertical road noise
          az: z,
          gx: 0,
          gy: g,
          gz: 0,
          wx: 0,
          wy: yaw?.call(t) ?? 0,
          wz: 0,
        );
      }(),
  ];
}

List<GpsFix> gps(int durationMs, double Function(int t) speed) => [
  for (var t = 0; t < durationMs; t += 1000)
    GpsFix(tMs: t, lat: 51.5, lon: -0.12 + t * 1e-7, speedMps: speed(t), accuracyM: 5),
];

bool within(int t, int from, int to) => t >= from && t < to;

void main() {
  group('SensorEventDetector', () {
    final detector = SensorEventDetector();

    test('finds harsh braking when GPS speed drops', () {
      final s = samples(30000, accel: (t) => within(t, 10000, 11000) ? (0.0, 0.55 * g) : (0.0, 0.0));
      final f = gps(30000, (t) => t < 9000 ? 20 : (t < 12000 ? 20 - (t - 9000) / 300 : 10));
      final events = detector.detect(s, f);
      expect(events, hasLength(1));
      expect(events.single.type, EventType.harshBraking);
      expect(events.single.tMs, inInclusiveRange(10000, 10500));
      expect(events.single.metrics['peak_g'], closeTo(0.55, 0.02));
      expect(events.single.severity, Severity.medium);
    });

    test('finds harsh acceleration when GPS speed rises', () {
      final s = samples(30000, accel: (t) => within(t, 5000, 6500) ? (0.0, -0.7 * g) : (0.0, 0.0));
      final f = gps(30000, (t) => t < 4000 ? 2 : (t < 8000 ? 2 + (t - 4000) / 400 : 12));
      final events = detector.detect(s, f);
      expect(events.map((e) => e.type), [EventType.harshAcceleration]);
      expect(events.single.severity, Severity.high); // 0.7 g is 2x the 0.35 g threshold
    });

    test('finds sharp cornering from turn rate and speed, whatever the mount angle', () {
      // 15 m/s at 0.35 rad/s is 5.25 m/s² (0.54 g) of sideways force.
      final s = samples(
        20000,
        accel: (t) => within(t, 8000, 10000) ? (5.25, 0.0) : (0.0, 0.0),
        yaw: (t) => within(t, 8000, 10000) ? 0.35 : 0,
      );
      final f = gps(20000, (_) => 15);
      final events = detector.detect(s, f);
      expect(events.map((e) => e.type), [EventType.sharpCornering]);
      expect(events.single.metrics['speed_kmh'], closeTo(54, 0.5));
    });

    test('ignores turning at parking speed', () {
      final s = samples(
        20000,
        accel: (t) => within(t, 8000, 10000) ? (5.0, 0.0) : (0.0, 0.0),
        yaw: (t) => within(t, 8000, 10000) ? 1.5 : 0,
      );
      final events = detector.detect(s, gps(20000, (_) => 2));
      expect(events.where((e) => e.type == EventType.sharpCornering), isEmpty);
    });

    test('flags sudden speed change as harsh motion without GPS', () {
      final s = samples(20000, accel: (t) => within(t, 5000, 6000) ? (0.0, 0.6 * g) : (0.0, 0.0));
      final events = detector.detect(s, const []);
      expect(events.map((e) => e.type), [EventType.harshMotion]);
    });

    test('ignores short spikes such as potholes', () {
      final s = samples(20000, accel: (t) => within(t, 5000, 5150) ? (0.0, 1.2 * g) : (0.0, 0.0));
      expect(detector.detect(s, gps(20000, (_) => 15)), isEmpty);
    });

    test('ignores gentle driving', () {
      final s = samples(60000, accel: (t) => (0.0, 0.2 * g * ((t ~/ 5000).isEven ? 1 : -1)));
      expect(detector.detect(s, gps(60000, (t) => 15)), isEmpty);
    });

    test('merges two braking pulses close together into one event', () {
      final s = samples(
        30000,
        accel: (t) => within(t, 10000, 11000) || within(t, 12000, 13000) ? (0.0, 0.5 * g) : (0.0, 0.0),
      );
      final f = gps(30000, (t) => t < 9000 ? 25 : (t < 14000 ? 25 - (t - 9000) / 333 : 10));
      final events = detector.detect(s, f);
      expect(events, hasLength(1));
      expect(events.single.durationMs, greaterThan(2500));
    });

    test('distance from GPS ignores inaccurate fixes', () {
      final fixes = [
        const GpsFix(tMs: 0, lat: 51.5, lon: -0.12, speedMps: 10, accuracyM: 5),
        const GpsFix(tMs: 1000, lat: 51.509, lon: -0.12, speedMps: 10, accuracyM: 5), // ~1 km north
        const GpsFix(tMs: 2000, lat: 52.5, lon: -0.12, speedMps: 10, accuracyM: 500), // bad fix
      ];
      expect(distanceKm(fixes), closeTo(1.0, 0.01));
    });
  });

  group('TripScorer', () {
    const scorer = TripScorer();
    DrivingEvent ev(Severity s, {EventType type = EventType.harshBraking, Verdict v = Verdict.confirmed}) =>
        DrivingEvent(id: '$s$type$v', type: type, source: MomentSource.sensor, tMs: 0, severity: s, verdict: v);

    test('a clean trip scores 100', () => expect(scorer.score([], 20), 100));

    test('penalties are normalised per 10 km', () {
      final events = [
        ev(Severity.medium),
        ev(Severity.medium),
        ev(Severity.medium),
        ev(Severity.low),
        ev(Severity.low),
      ];
      // 11 points over 20 km = 5.5 per 10 km, at 4 score points each.
      expect(scorer.score(events, 20), 78);
      expect(scorer.score(events, 40), 89);
    });

    test('false alarms cost nothing', () {
      expect(scorer.score([ev(Severity.high, v: Verdict.falseAlarm)], 10), 100);
    });

    test('score never drops below 0', () {
      expect(scorer.score(List.generate(20, (_) => ev(Severity.high)), 2), 0);
    });

    test('short trips and video-only trips get a sensible distance', () {
      expect(scorer.effectiveDistanceKm(0.3, 60000), 5);
      // One medium moment on a short trip.
      expect(scorer.score([ev(Severity.medium)], scorer.effectiveDistanceKm(0.0, 40000)), 76);
      expect(scorer.effectiveDistanceKm(null, 3600000), 30);
    });

    test('category scores only count their own events', () {
      final scores = scorer.categoryScores([ev(Severity.high, type: EventType.tailgating)], 10);
      expect(scores[Category.space], 68);
      expect(scores[Category.smoothness], 100);
    });
  });

  group('FrameSampler.segmentTimes', () {
    test('samples every interval', () {
      final times = FrameSampler.segmentTimes(600000, 30);
      expect(times.first, 3000);
      expect(times[1] - times[0], 30000);
      expect(times.length, 20);
    });

    test('caps long trips at 30 segments', () {
      final times = FrameSampler.segmentTimes(2 * 3600000, 30);
      expect(times.length, lessThanOrEqualTo(30));
      expect(times.last, greaterThan(2 * 3600000 - 300000));
    });

    test('handles very short clips', () {
      expect(FrameSampler.segmentTimes(4000, 30), [0]);
      expect(FrameSampler.segmentTimes(2000, 30), isEmpty);
    });
  });

  test('a trip survives a JSON round trip', () {
    final trip = Trip(
      id: 't1',
      createdAt: DateTime(2026, 12, 13, 9, 30),
      source: TripSource.dashcam,
      parts: [
        VideoPart(path: '/a.mp4', durationMs: 60000, offsetMs: 0),
        VideoPart(path: '/b.mp4', durationMs: 60000, offsetMs: 60000),
      ],
      events: [
        DrivingEvent(
          id: 'e1',
          type: EventType.tailgating,
          source: MomentSource.vision,
          tMs: 70000,
          severity: Severity.high,
          verdict: Verdict.confirmed,
          metrics: {'gap_s': 0.9},
          keyframes: [Keyframe(tMs: 70000, path: '/f.jpg')],
          tip: 'Drop back.',
        ),
      ],
      score: 81,
      categoryScores: {Category.space: 60},
      summary: TripSummary(headline: 'Good', focus: ['Gap'], wentWell: ['Lanes']),
    );
    final copy = Trip.fromJson(jsonDecode(jsonEncode(trip.toJson())) as Map<String, dynamic>);
    expect(copy.parts[1].offsetMs, 60000);
    expect(copy.partAt(70000)!.path, '/b.mp4');
    expect(copy.events.single.type, EventType.tailgating);
    expect(copy.events.single.keyframes.single.path, '/f.jpg');
    expect(copy.categoryScores[Category.space], 60);
    expect(copy.summary!.focus, ['Gap']);
  });

  test('local feedback fills every field and keeps reviewed text', () {
    final e = DrivingEvent(
      id: 'x',
      type: EventType.harshBraking,
      source: MomentSource.sensor,
      tMs: 0,
      metrics: {'peak_g': 0.52, 'speed_kmh': 48},
      tip: 'Reviewed tip',
    );
    applyLocalFeedback(e);
    expect(e.whatHappened, contains('48 km/h'));
    expect(e.whyItMatters, isNotEmpty);
    expect(e.tip, 'Reviewed tip');
  });
}
