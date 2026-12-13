/// A single moment in a trip worth giving feedback on.
///
/// Moments come from two places:
/// * [MomentSource.sensor]: found on the phone from accelerometer, gyroscope
///   and GPS data (harsh braking, acceleration, cornering).
/// * [MomentSource.vision]: found by reviewing video frames (tailgating, lane
///   drift, red lights and so on). In this MVP the frames are reviewed in the
///   cloud; the on-device detectors from the spec replace this step later.
library;

enum MomentSource { sensor, vision }

enum EventType {
  harshBraking('harsh_braking', 'Harsh braking', Category.smoothness),
  harshAcceleration('harsh_acceleration', 'Harsh acceleration', Category.smoothness),
  sharpCornering('sharp_cornering', 'Sharp cornering', Category.smoothness),
  harshMotion('harsh_motion', 'Sudden speed change', Category.smoothness),
  tailgating('tailgating', 'Following too closely', Category.space),
  laneDrift('lane_drift', 'Lane drift', Category.laneControl),
  unsafeLaneChange('unsafe_lane_change', 'Unsafe lane change', Category.laneControl),
  lateReaction('late_reaction', 'Late reaction to traffic', Category.awareness),
  pedestrianYield('pedestrian_yield', 'Pedestrian or cyclist', Category.awareness),
  redLight('red_light', 'Red light', Category.rules),
  stopSign('stop_sign', 'Stop sign', Category.rules),
  speeding('speeding', 'Speeding', Category.rules),
  other('other', 'Other', Category.awareness);

  const EventType(this.wire, this.label, this.category);

  /// The name used in JSON and by the backend.
  final String wire;
  final String label;
  final Category category;

  static EventType fromWire(String value) =>
      EventType.values.firstWhere((e) => e.wire == value, orElse: () => EventType.other);
}

enum Category {
  space('Space'),
  smoothness('Smoothness'),
  laneControl('Lane control'),
  awareness('Awareness'),
  rules('Rules');

  const Category(this.label);
  final String label;
}

enum Severity {
  low(1),
  medium(3),
  high(8);

  const Severity(this.penalty);

  /// Score points this severity costs before normalising by distance.
  final int penalty;

  static Severity fromName(String? value) =>
      Severity.values.firstWhere((s) => s.name == value, orElse: () => Severity.medium);
}

enum Verdict {
  /// Detected on the device and not reviewed yet.
  unreviewed,
  confirmed,
  falseAlarm,
  uncertain;

  static Verdict fromWire(String? value) => switch (value) {
    'confirmed' => Verdict.confirmed,
    'false_alarm' => Verdict.falseAlarm,
    'uncertain' => Verdict.uncertain,
    _ => Verdict.unreviewed,
  };

  String get wire => switch (this) {
    Verdict.confirmed => 'confirmed',
    Verdict.falseAlarm => 'false_alarm',
    Verdict.uncertain => 'uncertain',
    Verdict.unreviewed => 'unreviewed',
  };
}

class Keyframe {
  Keyframe({required this.tMs, required this.path});

  /// Time in the trip, in milliseconds from the start of the first video part.
  final int tMs;

  /// JPEG file on the device.
  final String path;

  Map<String, dynamic> toJson() => {'t_ms': tMs, 'path': path};

  factory Keyframe.fromJson(Map<String, dynamic> json) =>
      Keyframe(tMs: json['t_ms'] as int, path: json['path'] as String);
}

class DrivingEvent {
  DrivingEvent({
    required this.id,
    required this.type,
    required this.source,
    required this.tMs,
    this.durationMs = 0,
    this.severity = Severity.medium,
    this.verdict = Verdict.unreviewed,
    Map<String, double>? metrics,
    List<Keyframe>? keyframes,
    this.whatHappened,
    this.whyItMatters,
    this.tip,
    this.reviewedByCloud = false,
    this.userRating,
  }) : metrics = metrics ?? {},
       keyframes = keyframes ?? [];

  final String id;
  final EventType type;
  final MomentSource source;

  /// Start of the moment, in milliseconds of trip time.
  final int tMs;
  final int durationMs;

  Severity severity;
  Verdict verdict;

  /// Measured values, for example `peak_g` or `speed_kmh`.
  final Map<String, double> metrics;
  final List<Keyframe> keyframes;

  String? whatHappened;
  String? whyItMatters;
  String? tip;
  bool reviewedByCloud;

  /// The driver's thumbs up (1) or down (-1) on this feedback.
  int? userRating;

  /// Whether the moment counts against the score.
  bool get counts => verdict != Verdict.falseAlarm;

  Map<String, dynamic> toJson() => {
    'id': id,
    'type': type.wire,
    'source': source.name,
    't_ms': tMs,
    'duration_ms': durationMs,
    'severity': severity.name,
    'verdict': verdict.wire,
    'metrics': metrics,
    'keyframes': keyframes.map((k) => k.toJson()).toList(),
    'what_happened': whatHappened,
    'why_it_matters': whyItMatters,
    'tip': tip,
    'reviewed_by_cloud': reviewedByCloud,
    'user_rating': userRating,
  };

  factory DrivingEvent.fromJson(Map<String, dynamic> json) => DrivingEvent(
    id: json['id'] as String,
    type: EventType.fromWire(json['type'] as String),
    source: MomentSource.values.byName(json['source'] as String),
    tMs: json['t_ms'] as int,
    durationMs: (json['duration_ms'] as int?) ?? 0,
    severity: Severity.fromName(json['severity'] as String?),
    verdict: Verdict.fromWire(json['verdict'] as String?),
    metrics: (json['metrics'] as Map<String, dynamic>? ?? {}).map((k, v) => MapEntry(k, (v as num).toDouble())),
    keyframes: (json['keyframes'] as List<dynamic>? ?? [])
        .map((k) => Keyframe.fromJson(k as Map<String, dynamic>))
        .toList(),
    whatHappened: json['what_happened'] as String?,
    whyItMatters: json['why_it_matters'] as String?,
    tip: json['tip'] as String?,
    reviewedByCloud: (json['reviewed_by_cloud'] as bool?) ?? false,
    userRating: json['user_rating'] as int?,
  );
}
