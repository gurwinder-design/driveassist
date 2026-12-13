import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import '../models/sensor_data.dart';
import '../models/trip.dart';

/// Stores each trip in its own folder in the app's documents directory:
///
///     trips/<id>/trip.json     metadata, events, report
///     trips/<id>/sensors.csv   phone recordings only
///     trips/<id>/gps.csv       phone recordings only
///     trips/<id>/video_*.mp4   the video parts
///     trips/<id>/frames/       keyframes
///
/// Everything stays on the device; only keyframes are uploaded for review.
class TripStore extends ChangeNotifier {
  TripStore._(this._root);

  static late final TripStore instance;

  static Future<void> load() async {
    final docs = await getApplicationDocumentsDirectory();
    final root = Directory('${docs.path}/trips');
    await root.create(recursive: true);
    instance = TripStore._(root);
    await instance._loadAll();
  }

  final Directory _root;
  final List<Trip> _trips = [];

  /// Newest first.
  List<Trip> get trips => List.unmodifiable(_trips);

  Directory dirFor(String tripId) => Directory('${_root.path}/$tripId');

  Future<Directory> createTripDir(String tripId) async {
    final dir = dirFor(tripId);
    await Directory('${dir.path}/frames').create(recursive: true);
    return dir;
  }

  Future<void> _loadAll() async {
    _trips.clear();
    await for (final entity in _root.list()) {
      if (entity is! Directory) continue;
      final file = File('${entity.path}/trip.json');
      if (!await file.exists()) continue;
      try {
        final trip = Trip.fromJson(jsonDecode(await file.readAsString()) as Map<String, dynamic>);
        // An analysis interrupted by the app closing is shown as failed so it
        // can be run again.
        if (trip.status == TripStatus.analysing) trip.status = TripStatus.failed;
        _trips.add(trip);
      } catch (e) {
        debugPrint('Skipping unreadable trip ${entity.path}: $e');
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
    final dir = await createTripDir(trip.id);
    final file = File('${dir.path}/trip.json');
    final tmp = File('${file.path}.tmp');
    await tmp.writeAsString(jsonEncode(trip.toJson()));
    await tmp.rename(file.path);
    final i = _trips.indexWhere((t) => t.id == trip.id);
    if (i >= 0) {
      _trips[i] = trip;
    } else {
      _trips.insert(0, trip);
    }
    notifyListeners();
  }

  Future<void> delete(String tripId) async {
    final dir = dirFor(tripId);
    if (await dir.exists()) await dir.delete(recursive: true);
    _trips.removeWhere((t) => t.id == tripId);
    notifyListeners();
  }

  Future<List<SensorSample>> readSensors(String tripId) async {
    final file = File('${dirFor(tripId).path}/sensors.csv');
    if (!await file.exists()) return [];
    return (await file.readAsLines()).map(SensorSample.fromCsv).whereType<SensorSample>().toList();
  }

  Future<List<GpsFix>> readGps(String tripId) async {
    final file = File('${dirFor(tripId).path}/gps.csv');
    if (!await file.exists()) return [];
    return (await file.readAsLines()).map(GpsFix.fromCsv).whereType<GpsFix>().toList();
  }
}
