import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:cross_file/cross_file.dart';
import 'package:video_player/video_player.dart';
import 'package:web/web.dart' as web;

import 'blob_store.dart';

const _dbName = 'driveassist';
const _storeName = 'files';

Future<BlobStore> openBlobStore() async {
  final request = web.window.indexedDB.open(_dbName, 1);
  request.onupgradeneeded = ((web.Event _) {
    final db = request.result as web.IDBDatabase;
    if (!db.objectStoreNames.contains(_storeName)) db.createObjectStore(_storeName);
  }).toJS;
  final db = await _done(request) as web.IDBDatabase;
  // Ask the browser not to evict the videos under storage pressure. It may say no.
  unawaited(web.window.navigator.storage.persist().toDart.then((_) {}, onError: (_) {}));
  return _WebBlobStore(db);
}

/// Completes with the request's result.
Future<JSAny?> _done(web.IDBRequest request) {
  final done = Completer<JSAny?>();
  request.onsuccess = ((web.Event _) => done.complete(request.result)).toJS;
  request.onerror = ((web.Event _) => done.completeError(request.error?.message ?? 'Browser storage error')).toJS;
  return done.future;
}

/// Files as Blobs in IndexedDB, one object store keyed by path.
class _WebBlobStore extends BlobStore {
  _WebBlobStore(this._db);
  final web.IDBDatabase _db;

  /// Object URLs handed out for playback, revoked when their file is deleted.
  final _urls = <String, String>{};

  web.IDBObjectStore _store(String mode) => _db.transaction(_storeName.toJS, mode).objectStore(_storeName);

  Future<void> _put(String key, web.Blob blob) async {
    await _done(_store('readwrite').put(blob, key.toJS));
  }

  Future<web.Blob?> _get(String key) async {
    final value = await _done(_store('readonly').get(key.toJS));
    return value.isA<web.Blob>() ? value as web.Blob : null;
  }

  @override
  Future<void> write(String key, Uint8List bytes) =>
      _put(key, web.Blob(<JSAny>[bytes.toJS].toJS, web.BlobPropertyBag(type: mimeFor(key))));

  @override
  Future<void> writeString(String key, String text) =>
      _put(key, web.Blob(<JSAny>[text.toJS].toJS, web.BlobPropertyBag(type: mimeFor(key))));

  @override
  Future<Uint8List?> read(String key) async {
    final blob = await _get(key);
    if (blob == null) return null;
    return (await blob.arrayBuffer().toDart).toDart.asUint8List();
  }

  @override
  Future<String?> readString(String key) async {
    final blob = await _get(key);
    if (blob == null) return null;
    return (await blob.text().toDart).toDart;
  }

  @override
  Future<bool> exists(String key) async {
    final count = await _done(_store('readonly').count(key.toJS));
    return (count as JSNumber).toDartInt > 0;
  }

  web.IDBKeyRange _range(String prefix) => web.IDBKeyRange.bound(prefix.toJS, '$prefix￿'.toJS);

  @override
  Future<List<String>> keys(String prefix) async {
    final result = await _done(_store('readonly').getAllKeys(_range(prefix)));
    return [for (final k in (result as JSArray<JSString>).toDart) k.toDart];
  }

  @override
  Future<void> deletePrefix(String prefix) async {
    for (final key in _urls.keys.where((k) => k.startsWith(prefix)).toList()) {
      web.URL.revokeObjectURL(_urls.remove(key)!);
    }
    await _done(_store('readwrite').delete(_range(prefix)));
  }

  @override
  Future<void> putXFile(String key, XFile file, {bool move = false}) async {
    web.Blob blob;
    if (file.path.startsWith('blob:') || file.path.startsWith('data:')) {
      // Picked and recorded files are already Blobs: store them without
      // copying the bytes through Dart.
      final response = await web.window.fetch(file.path.toJS).toDart;
      blob = await response.blob().toDart;
    } else {
      final bytes = await file.readAsBytes();
      blob = web.Blob(<JSAny>[bytes.toJS].toJS, web.BlobPropertyBag(type: mimeFor(key)));
    }
    await _put(key, blob);
  }

  @override
  Future<String> videoSource(String key) async {
    final cached = _urls[key];
    if (cached != null) return cached;
    final blob = await _get(key);
    if (blob == null) throw StateError('Video not found: $key');
    return _urls[key] = web.URL.createObjectURL(blob);
  }

  @override
  Future<VideoPlayerController> videoController(String key) async =>
      VideoPlayerController.networkUrl(Uri.parse(await videoSource(key)));

  @override
  LineWriter openLines(String key) => _WebLines(this, key);
}

/// Browsers cannot append to a stored Blob cheaply, so lines are kept in
/// memory and written once on close. A one-hour drive is about 15 MB of CSV.
class _WebLines implements LineWriter {
  _WebLines(this._store, this._key);
  final _WebBlobStore _store;
  final String _key;
  final _buffer = StringBuffer();

  @override
  void writeln(String line) => _buffer.writeln(line);

  @override
  Future<void> close() => _store.writeString(_key, _buffer.toString());
}
