import 'package:file_picker/file_picker.dart';
import 'package:uuid/uuid.dart';

import '../models/trip.dart';
import 'blob_store.dart';
import 'trip_store.dart';

/// Imports video files from the gallery, Files app, a dashcam SD card, or (in
/// a browser) the computer.
class VideoImporter {
  /// Lets the user pick one or more videos. Returns an empty list on cancel.
  static Future<List<PlatformFile>> pick() => FilePicker.pickFiles(type: FileType.video);

  /// Copies the picked files into a new trip, in name order, and places them
  /// end to end on one timeline. Dashcams name their files by time, so name
  /// order is drive order.
  static Future<Trip> createTrip(
    List<PlatformFile> files,
    TripSource source, {
    void Function(int done, int total)? onProgress,
  }) async {
    final sorted = [...files]..sort((a, b) => a.name.compareTo(b.name));
    final id = const Uuid().v4();
    final store = BlobStore.instance;
    final parts = <VideoPart>[];
    var offset = 0;
    for (var i = 0; i < sorted.length; i++) {
      final file = sorted[i];
      final ext = (file.extension ?? file.name.split('.').last).toLowerCase();
      final key = '${TripStore.prefixFor(id)}video_${i.toString().padLeft(3, '0')}.$ext';
      await store.putXFile(key, file.xFile);
      final duration = await probeDurationMs(key);
      parts.add(VideoPart(path: key, durationMs: duration, offsetMs: offset));
      offset += duration;
      onProgress?.call(i + 1, sorted.length);
    }
    final trip = Trip(id: id, createdAt: DateTime.now(), source: source, parts: parts);
    await TripStore.instance.save(trip);
    return trip;
  }

  /// Length of a stored video, in milliseconds.
  static Future<int> probeDurationMs(String key) async {
    final controller = await BlobStore.instance.videoController(key);
    try {
      await controller.initialize();
      return controller.value.duration.inMilliseconds;
    } finally {
      await controller.dispose();
    }
  }
}
