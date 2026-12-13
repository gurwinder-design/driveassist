import 'driving_event.dart';

enum TripSource {
  phone('Phone camera'),
  camera('Camera import'),
  dashcam('Dashcam import');

  const TripSource(this.label);
  final String label;
}

enum TripStatus { recorded, analysing, ready, failed }

/// One video file of a trip. Dashcams split a drive into 1–3 minute files;
/// they are kept as parts and placed end to end on one trip timeline.
class VideoPart {
  VideoPart({required this.path, required this.durationMs, required this.offsetMs});

  final String path;
  final int durationMs;

  /// Where this part starts on the trip timeline.
  final int offsetMs;

  int get endMs => offsetMs + durationMs;

  Map<String, dynamic> toJson() => {'path': path, 'duration_ms': durationMs, 'offset_ms': offsetMs};

  factory VideoPart.fromJson(Map<String, dynamic> json) => VideoPart(
    path: json['path'] as String,
    durationMs: json['duration_ms'] as int,
    offsetMs: json['offset_ms'] as int,
  );
}

class TripSummary {
  TripSummary({required this.headline, required this.focus, required this.wentWell});

  final String headline;
  final List<String> focus;
  final List<String> wentWell;

  Map<String, dynamic> toJson() => {'headline': headline, 'focus': focus, 'went_well': wentWell};

  factory TripSummary.fromJson(Map<String, dynamic> json) => TripSummary(
    headline: json['headline'] as String? ?? '',
    focus: List<String>.from(json['focus'] as List? ?? const []),
    wentWell: List<String>.from(json['went_well'] as List? ?? const []),
  );
}

class Trip {
  Trip({
    required this.id,
    required this.createdAt,
    required this.source,
    required this.parts,
    this.status = TripStatus.recorded,
    this.hasSensors = false,
    this.distanceKm,
    List<DrivingEvent>? events,
    this.summary,
    this.score,
    Map<Category, int>? categoryScores,
    this.cloudReviewed = false,
    this.analysisNote,
  }) : events = events ?? [],
       categoryScores = categoryScores ?? {};

  final String id;
  final DateTime createdAt;
  final TripSource source;
  final List<VideoPart> parts;
  TripStatus status;

  /// True when sensors.csv and gps.csv were recorded with the video.
  final bool hasSensors;
  double? distanceKm;

  List<DrivingEvent> events;
  TripSummary? summary;
  int? score;
  Map<Category, int> categoryScores;
  bool cloudReviewed;

  /// Shown on the report, for example when cloud review failed.
  String? analysisNote;

  int get durationMs => parts.isEmpty ? 0 : parts.last.endMs;

  /// The part that holds trip time [tMs], or null when it is past the end.
  VideoPart? partAt(int tMs) {
    for (final part in parts) {
      if (tMs >= part.offsetMs && tMs < part.endMs) return part;
    }
    return null;
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'created_at': createdAt.toIso8601String(),
    'source': source.name,
    'parts': parts.map((p) => p.toJson()).toList(),
    'status': status.name,
    'has_sensors': hasSensors,
    'distance_km': distanceKm,
    'events': events.map((e) => e.toJson()).toList(),
    'summary': summary?.toJson(),
    'score': score,
    'category_scores': categoryScores.map((k, v) => MapEntry(k.name, v)),
    'cloud_reviewed': cloudReviewed,
    'analysis_note': analysisNote,
  };

  factory Trip.fromJson(Map<String, dynamic> json) => Trip(
    id: json['id'] as String,
    createdAt: DateTime.parse(json['created_at'] as String),
    source: TripSource.values.byName(json['source'] as String),
    parts: (json['parts'] as List).map((p) => VideoPart.fromJson(p as Map<String, dynamic>)).toList(),
    status: TripStatus.values.byName(json['status'] as String),
    hasSensors: json['has_sensors'] as bool? ?? false,
    distanceKm: (json['distance_km'] as num?)?.toDouble(),
    events: (json['events'] as List? ?? []).map((e) => DrivingEvent.fromJson(e as Map<String, dynamic>)).toList(),
    summary: json['summary'] == null ? null : TripSummary.fromJson(json['summary'] as Map<String, dynamic>),
    score: json['score'] as int?,
    categoryScores: (json['category_scores'] as Map<String, dynamic>? ?? {}).map(
      (k, v) => MapEntry(Category.values.byName(k), v as int),
    ),
    cloudReviewed: json['cloud_reviewed'] as bool? ?? false,
    analysisNote: json['analysis_note'] as String?,
  );
}
