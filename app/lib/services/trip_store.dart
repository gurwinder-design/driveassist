import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../models/sensor_data.dart';
import '../models/trip.dart';
import 'blob_store.dart';

/// Keeps each trip under its own key prefix in the [BlobStore]:
///
///     trips/<id>/trip.json     metadata, events, report
///     trips/<id>/sensors.csv   phone recordings only
///     trips/<id>/gps.csv       phone recordings only
///     trips/<id>/video_*.mp4   the video parts
///     trips/<id>/frames/       keyframes
///
/// Everything stays on the device (or in the browser); only keyframes are
/// uploaded for review.
class TripStore extends ChangeNotifier {
  TripStore._(this._blobs);

  static late final TripStore instance;

  static Future<void> load() async {
    instance = TripStore._(BlobStore.instance);
    await instance._loadAll();
  }

  final BlobStore _blobs;
  final List<Trip> _trips = [];

  /// Newest first.
  List<Trip> get trips => List.unmodifiable(_trips);

  /// Key prefix for a trip's files, ending in a slash.
  static String prefixFor(String tripId) => 'trips/$tripId/';

  Future<void> _loadAll() async {
    _trips.clear();
    for (final key in await _blobs.keys('trips/')) {
      if (!key.endsWith('/trip.json')) continue;
      try {
        final trip = Trip.fromJson(jsonDecode((await _blobs.readString(key))!) as Map<String, dynamic>);
        // An analysis interrupted by the app closing is shown as failed so it
        // can be run again.
        if (trip.status == TripStatus.analysing) trip.status = TripStatus.failed;
        _trips.add(trip);
      } catch (e) {
        debugPrint('Skipping unreadable trip $key: $e');
      }
    }
    _trips.sort((a, b) => b.createdAt.compareTo(a.createdAt));
  }

  Trip? byId(String id) {
    for (final t in _trips) {
      if (t.id == id) return t;
    }
    return null;
  }

  Future<void> save(Trip trip) async {
    await _blobs.writeString('${prefixFor(trip.id)}trip.json', jsonEncode(trip.toJson()));
    final i = _trips.indexWhere((t) => t.id == trip.id);
    if (i >= 0) {
      _trips[i] = trip;
    } else {
      _trips.insert(0, trip);
    }
    notifyListeners();
  }

  Future<void> delete(String tripId) async {
    await _blobs.deletePrefix(prefixFor(tripId));
    _trips.removeWhere((t) => t.id == tripId);
    notifyListeners();
  }

  Future<List<String>> _lines(String key) async => const LineSplitter().convert(await _blobs.readString(key) ?? '');

  Future<List<SensorSample>> readSensors(String tripId) async =>
      (await _lines('${prefixFor(tripId)}sensors.csv')).map(SensorSample.fromCsv).whereType<SensorSample>().toList();

  Future<List<GpsFix>> readGps(String tripId) async =>
      (await _lines('${prefixFor(tripId)}gps.csv')).map(GpsFix.fromCsv).whereType<GpsFix>().toList();
}
