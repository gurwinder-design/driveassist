import 'dart:math' as math;

import 'package:get_thumbnail_video/index.dart';
import 'package:get_thumbnail_video/video_thumbnail.dart';

import '../models/driving_event.dart';
import '../models/trip.dart';
import '../services/blob_store.dart';
import '../services/trip_store.dart';

/// A short run of frames sampled for vision review, not tied to any
/// sensor event. Stands in for the on-device detectors until they ship.
class ScanSegment {
  ScanSegment(this.id, this.frames);
  final String id;
  final List<Keyframe> frames;
}

/// Pulls JPEG keyframes out of a trip's video parts.
class FrameSampler {
  FrameSampler(this.trip, {BlobStore? store}) : store = store ?? BlobStore.instance;

  final Trip trip;
  final BlobStore store;

  String get _framesPrefix => '${TripStore.prefixFor(trip.id)}frames/';

  /// Long side of extracted frames. 768 px keeps signs and brake lights
  /// readable while keeping uploads small (about 60 KB a frame).
  static const maxWidth = 768;

  /// Saves the frame at trip time [tMs]; returns null past the end of the video.
  Future<Keyframe?> frameAt(int tMs, String name) async {
    final part = trip.partAt(tMs);
    if (part == null) return null;
    final key = '$_framesPrefix$name.jpg';
    try {
      final bytes = await VideoThumbnail.thumbnailData(
        video: await store.videoSource(part.path),
        imageFormat: ImageFormat.JPEG,
        maxWidth: maxWidth,
        timeMs: tMs - part.offsetMs,
        quality: 70,
      );
      if (bytes.isEmpty) return null;
      await store.write(key, bytes);
      return Keyframe(tMs: tMs, path: key);
    } catch (_) {
      // Unreadable frame (for example a corrupt dashcam file): skip it.
      return null;
    }
  }

  /// Five frames from 2 s before to 2 s after the start of [event].
  Future<List<Keyframe>> framesForEvent(DrivingEvent event) async {
    final frames = <Keyframe>[];
    final center = event.tMs + math.min<int>(event.durationMs ~/ 2, 1000);
    for (var i = -2; i <= 2; i++) {
      final t = center + i * 1000;
      if (t < 0 || t >= trip.durationMs) continue;
      final frame = await frameAt(t, '${event.id}_$i');
      if (frame != null) frames.add(frame);
    }
    return frames;
  }

  /// Times at which to sample scan segments: every [intervalSec] seconds,
  /// spread out further when that would exceed [maxSegments].
  static List<int> segmentTimes(int durationMs, int intervalSec, {int maxSegments = 30}) {
    const lead = 3000; // skip the first seconds: usually pulling away
    const span = 3000; // each segment covers 3 s
    final usable = durationMs - lead - span;
    if (usable <= 0) return durationMs > span ? [0] : [];
    var step = intervalSec * 1000;
    if (usable ~/ step + 1 > maxSegments) step = usable ~/ (maxSegments - 1);
    return [for (var t = lead; t <= lead + usable; t += step) t];
  }

  /// Three frames, 1.5 s apart, at each segment time.
  Future<List<ScanSegment>> scanSegments(int intervalSec, {void Function(double)? onProgress}) async {
    final times = segmentTimes(trip.durationMs, intervalSec);
    final segments = <ScanSegment>[];
    for (var i = 0; i < times.length; i++) {
      final id = 'seg${i + 1}';
      final frames = <Keyframe>[];
      for (var k = 0; k < 3; k++) {
        final frame = await frameAt(times[i] + k * 1500, '${id}_$k');
        if (frame != null) frames.add(frame);
      }
      if (frames.isNotEmpty) segments.add(ScanSegment(id, frames));
      onProgress?.call((i + 1) / times.length);
    }
    return segments;
  }
}
