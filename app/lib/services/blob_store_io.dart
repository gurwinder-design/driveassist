import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cross_file/cross_file.dart';
import 'package:path_provider/path_provider.dart';
import 'package:video_player/video_player.dart';

import 'blob_store.dart';

Future<BlobStore> openBlobStore() async {
  final docs = await getApplicationDocumentsDirectory();
  return _IoBlobStore(docs.path);
}

/// Files under the app's documents folder.
class _IoBlobStore extends BlobStore {
  _IoBlobStore(this._root);
  final String _root;

  /// Trips saved before keys existed stored absolute paths: use them as is.
  String _path(String key) => key.startsWith('/') ? key : '$_root/$key';

  @override
  Future<void> write(String key, Uint8List bytes) async {
    final file = File(_path(key));
    await file.parent.create(recursive: true);
    // Write then rename, so a crash never leaves half a file behind.
    final tmp = File('${file.path}.tmp');
    await tmp.writeAsBytes(bytes, flush: true);
    await tmp.rename(file.path);
  }

  @override
  Future<void> writeString(String key, String text) => write(key, Uint8List.fromList(utf8.encode(text)));

  @override
  Future<Uint8List?> read(String key) async {
    final file = File(_path(key));
    return await file.exists() ? file.readAsBytes() : null;
  }

  @override
  Future<String?> readString(String key) async {
    final bytes = await read(key);
    return bytes == null ? null : utf8.decode(bytes);
  }

  @override
  Future<bool> exists(String key) => File(_path(key)).exists();

  @override
  Future<List<String>> keys(String prefix) async {
    final dir = Directory(_path(prefix.endsWith('/') ? prefix.substring(0, prefix.length - 1) : prefix));
    if (!await dir.exists()) return [];
    return [
      await for (final e in dir.list(recursive: true))
        if (e is File && !e.path.endsWith('.tmp')) e.path.substring(_root.length + 1),
    ];
  }

  @override
  Future<void> deletePrefix(String prefix) async {
    final path = _path(prefix.endsWith('/') ? prefix.substring(0, prefix.length - 1) : prefix);
    final dir = Directory(path);
    if (await dir.exists()) {
      await dir.delete(recursive: true);
    } else if (await File(path).exists()) {
      await File(path).delete();
    }
  }

  @override
  Future<void> putXFile(String key, XFile file, {bool move = false}) async {
    final dest = File(_path(key));
    await dest.parent.create(recursive: true);
    if (move) {
      try {
        await File(file.path).rename(dest.path);
        return;
      } on FileSystemException {
        // Different storage volume: fall back to copy, then delete.
      }
    }
    // Stream through XFile so content:// URIs from Android pickers work.
    final sink = dest.openWrite();
    await sink.addStream(file.openRead());
    await sink.close();
    if (move) {
      try {
        await File(file.path).delete();
      } on FileSystemException {
        // Not ours to delete: leave it.
      }
    }
  }

  @override
  Future<VideoPlayerController> videoController(String key) async => VideoPlayerController.file(File(_path(key)));

  @override
  Future<String> videoSource(String key) async => _path(key);

  @override
  LineWriter openLines(String key) {
    final file = File(_path(key));
    file.parent.createSync(recursive: true);
    return _IoLines(file.openWrite());
  }
}

class _IoLines implements LineWriter {
  _IoLines(this._sink);
  final IOSink _sink;

  @override
  void writeln(String line) => _sink.writeln(line);

  @override
  Future<void> close() async {
    await _sink.flush();
    await _sink.close();
  }
}
