import 'dart:io';

import '../models/driving_event.dart';
import '../models/trip.dart';
import '../services/review_client.dart';
import '../services/settings.dart';
import '../services/trip_store.dart';
import 'frame_sampler.dart';
import 'local_feedback.dart';
import 'scoring.dart';
import 'sensor_event_detector.dart';

class AnalysisProgress {
  const AnalysisProgress(this.stage, this.fraction);
  final String stage;

  /// 0 to 1 for the whole analysis.
  final double fraction;
}

/// Runs the full pipeline for one trip:
/// 1. detect sensor events on the phone,
/// 2. extract keyframes for each event, plus sampled scan segments,
/// 3. send them for cloud review when the user has opted in,
/// 4. fill in on-device feedback for anything not reviewed,
/// 5. score the trip and save the report.
class TripAnalyzer {
  TripAnalyzer({TripStore? store, AppSettings? settings, this.detector, this.scorer = const TripScorer()})
    : store = store ?? TripStore.instance,
      settings = settings ?? AppSettings.instance;

  final TripStore store;
  final AppSettings settings;
  final SensorEventDetector? detector;
  final TripScorer scorer;

  Future<Trip> analyze(Trip trip, void Function(AnalysisProgress) onProgress) async {
    trip
      ..status = TripStatus.analysing
      ..events = []
      ..summary = null
      ..analysisNote = null
      ..cloudReviewed = false;
    await store.save(trip);
    try {
      return await _run(trip, onProgress);
    } catch (e) {
      trip
        ..status = TripStatus.failed
        ..analysisNote = 'Analysis failed: $e';
      await store.save(trip);
      rethrow;
    }
  }

  Future<Trip> _run(Trip trip, void Function(AnalysisProgress) onProgress) async {
    final dir = store.dirFor(trip.id);
    final framesDir = Directory('${dir.path}/frames');
    if (await framesDir.exists()) await framesDir.delete(recursive: true);
    await framesDir.create(recursive: true);

    // 1. Sensor events.
    var events = <DrivingEvent>[];
    if (trip.hasSensors) {
      onProgress(const AnalysisProgress('Reading motion sensors…', 0.05));
      final samples = await store.readSensors(trip.id);
      final fixes = await store.readGps(trip.id);
      trip.distanceKm = fixes.isEmpty ? null : distanceKm(fixes);
      events = (detector ?? SensorEventDetector()).detect(samples, fixes);
    }

    // 2. Keyframes.
    final sampler = FrameSampler(trip, framesDir);
    for (var i = 0; i < events.length; i++) {
      onProgress(
        AnalysisProgress('Extracting keyframes for ${events.length} moments…', 0.1 + 0.15 * i / events.length),
      );
      events[i].keyframes.addAll(await sampler.framesForEvent(events[i]));
    }

    final useCloud = settings.cloudReview;
    var segments = <ScanSegment>[];
    // 0 means scanning is off: only the flagged moments are reviewed.
    if (useCloud && settings.scanIntervalSec > 0) {
      segments = await sampler.scanSegments(
        settings.scanIntervalSec,
        onProgress: (f) {
          onProgress(AnalysisProgress('Sampling the video for review…', 0.25 + 0.2 * f));
        },
      );
    }

    // 3. Cloud review.
    if (useCloud && (events.isNotEmpty || segments.isNotEmpty)) {
      onProgress(
        AnalysisProgress('Reviewing ${events.length} moments and ${segments.length} video samples with Claude…', 0.5),
      );
      try {
        final client = ReviewClient(baseUrl: settings.backendUrl, appToken: settings.appToken);
        final response = await client.review(trip: trip, events: events, segments: segments);
        _applyReview(events, response);
        events.addAll(_findingsToEvents(response.findings, segments, events));
        trip
          ..summary = response.summary
          ..cloudReviewed = true;
      } on ReviewException catch (e) {
        trip.analysisNote = '${e.message} Showing on-device feedback instead.';
      }
    } else if (!useCloud) {
      trip.analysisNote = trip.hasSensors
          ? 'Cloud review is off, so feedback comes from motion sensors only. Turn it on in Settings to check following distance, lanes and traffic lights.'
          : 'Cloud review is off. Imported videos have no motion data, so turn on cloud review in Settings to analyse them.';
    }

    // 4. On-device feedback for anything not reviewed.
    onProgress(const AnalysisProgress('Writing your report…', 0.95));
    for (final e in events) {
      applyLocalFeedback(e);
    }
    events.sort((a, b) => a.tMs.compareTo(b.tMs));

    // 5. Score.
    final km = scorer.effectiveDistanceKm(trip.distanceKm, trip.durationMs);
    trip
      ..events = events
      ..score = scorer.score(events, km)
      ..categoryScores = scorer.categoryScores(events, km)
      ..status = TripStatus.ready;
    trip.summary ??= localSummary(events, trip.score!);
    await store.save(trip);
    onProgress(const AnalysisProgress('Done', 1));
    return trip;
  }

  static void _applyReview(List<DrivingEvent> events, ReviewResponse response) {
    final byId = {for (final r in response.events) r.id: r.json};
    for (final e in events) {
      final r = byId[e.id];
      if (r == null) continue;
      e
        ..verdict = Verdict.fromWire(r['verdict'] as String?)
        ..severity = Severity.fromName(r['severity'] as String?)
        ..whatHappened = r['what_happened'] as String?
        ..whyItMatters = r['why_it_matters'] as String?
        ..tip = r['tip'] as String?
        ..reviewedByCloud = true;
    }
  }

  /// Turns vision findings into moments. A finding of the same type within
  /// 15 s of an existing moment is treated as the same moment.
  static List<DrivingEvent> _findingsToEvents(
    List<Finding> findings,
    List<ScanSegment> segments,
    List<DrivingEvent> existing,
  ) {
    final segById = {for (final s in segments) s.id: s};
    final out = <DrivingEvent>[];
    for (final f in findings) {
      final seg = segById[f.segmentId];
      if (seg == null || seg.frames.isEmpty) continue;
      final frame = seg.frames[f.frameIndex.clamp(0, seg.frames.length - 1)];
      final duplicate = [...existing, ...out].any((e) => e.type == f.type && (e.tMs - frame.tMs).abs() < 15000);
      if (duplicate) continue;
      out.add(
        DrivingEvent(
          id: 'v${out.length + 1}_${frame.tMs}',
          type: f.type,
          source: MomentSource.vision,
          tMs: frame.tMs,
          durationMs: seg.frames.last.tMs - seg.frames.first.tMs,
          severity: Severity.fromName(f.json['severity'] as String?),
          verdict: Verdict.confirmed,
          keyframes: seg.frames,
          whatHappened: f.json['what_happened'] as String?,
          whyItMatters: f.json['why_it_matters'] as String?,
          tip: f.json['tip'] as String?,
          reviewedByCloud: true,
        ),
      );
    }
    return out;
  }
}
