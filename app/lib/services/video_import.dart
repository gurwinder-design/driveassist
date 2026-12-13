import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:uuid/uuid.dart';
import 'package:video_player/video_player.dart';

import '../models/trip.dart';
import 'trip_store.dart';

/// Imports video files from the gallery, Files app or a dashcam SD card.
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
    final dir = await TripStore.instance.createTripDir(id);
    final parts = <VideoPart>[];
    var offset = 0;
    for (var i = 0; i < sorted.length; i++) {
      final file = sorted[i];
      final ext = (file.extension ?? 'mp4').toLowerCase();
      final dest = File('${dir.path}/video_${i.toString().padLeft(3, '0')}.$ext');
      // Stream through XFile so content:// URIs from Android pickers work.
      final sink = dest.openWrite();
      await sink.addStream(file.xFile.openRead());
      await sink.close();
      final duration = await probeDurationMs(dest.path);
      parts.add(VideoPart(path: dest.path, durationMs: duration, offsetMs: offset));
      offset += duration;
      onProgress?.call(i + 1, sorted.length);
    }
    final trip = Trip(id: id, createdAt: DateTime.now(), source: source, parts: parts);
    await TripStore.instance.save(trip);
    return trip;
  }

  static Future<int> probeDurationMs(String path) async {
    final controller = VideoPlayerController.file(File(path));
    try {
      await controller.initialize();
      return controller.value.duration.inMilliseconds;
    } finally {
      await controller.dispose();
    }
  }
}
