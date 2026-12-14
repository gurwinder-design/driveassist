import 'dart:typed_data';

import 'package:cross_file/cross_file.dart';
import 'package:video_player/video_player.dart';

import 'blob_store_io.dart' if (dart.library.js_interop) 'blob_store_web.dart' as impl;

/// Where trips keep their files. Keys are relative paths such as
/// `trips/<id>/trip.json`.
///
/// On phones the store is the app's documents folder. In a browser it is an
/// IndexedDB database, because web pages cannot write files.
abstract class BlobStore {
  static late final BlobStore instance;

  static Future<void> init() async => instance = await impl.openBlobStore();

  Future<void> write(String key, Uint8List bytes);
  Future<void> writeString(String key, String text);
  Future<Uint8List?> read(String key);
  Future<String?> readString(String key);
  Future<bool> exists(String key);

  /// Every key that starts with [prefix].
  Future<List<String>> keys(String prefix);
  Future<void> deletePrefix(String prefix);

  /// Copies a picked or recorded file into the store. With [move], a file on
  /// disk is moved instead of copied where possible.
  Future<void> putXFile(String key, XFile file, {bool move = false});

  /// A player for a stored video. The caller initialises and disposes it.
  Future<VideoPlayerController> videoController(String key);

  /// A reference the thumbnail extractor accepts: a file path on phones, an
  /// object URL in a browser.
  Future<String> videoSource(String key);

  /// Appends lines (sensor CSV) without holding a long drive in memory where
  /// the platform allows it.
  LineWriter openLines(String key);
}

abstract class LineWriter {
  void writeln(String line);
  Future<void> close();
}

/// Mime type from a key's extension.
String mimeFor(String key) {
  final ext = key.split('.').last.toLowerCase();
  return switch (ext) {
    'mp4' || 'm4v' => 'video/mp4',
    'mov' => 'video/quicktime',
    'webm' => 'video/webm',
    'mkv' => 'video/x-matroska',
    'avi' => 'video/x-msvideo',
    'jpg' || 'jpeg' => 'image/jpeg',
    'json' => 'application/json',
    'csv' => 'text/csv',
    _ => 'application/octet-stream',
  };
}
