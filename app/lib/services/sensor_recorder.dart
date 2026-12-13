import 'dart:async';
import 'dart:io';

import 'package:geolocator/geolocator.dart';
import 'package:sensors_plus/sensors_plus.dart';

import '../models/sensor_data.dart';

/// Records accelerometer, gyroscope and GPS while the camera records, and
/// streams them to CSV files so a long drive never piles up in memory.
///
/// Times are measured from [start], which the caller invokes right after the
/// video recording has started, so sensor time matches video time.
class SensorRecorder {
  SensorRecorder({required this.sensorsFile, required this.gpsFile});

  final File sensorsFile;
  final File gpsFile;

  final _clock = Stopwatch();
  final _subs = <StreamSubscription<dynamic>>[];
  IOSink? _sensorSink;
  IOSink? _gpsSink;

  // Latest values from each sensor; a sample is written on every
  // user-accelerometer event.
  double _rx = 0, _ry = 0, _rz = 0; // raw accelerometer, with gravity
  double _wx = 0, _wy = 0, _wz = 0; // gyroscope
  double _gx = 0, _gy = 0, _gz = 9.8; // smoothed gravity
  bool _haveRaw = false;

  int sampleCount = 0;
  final List<GpsFix> fixes = [];

  /// Latest GPS speed in m/s, for the recording screen. Null without a fix.
  double? get currentSpeedMps => fixes.isEmpty || fixes.last.speedMps < 0 ? null : fixes.last.speedMps;

  final _speedController = StreamController<double?>.broadcast();
  Stream<double?> get speedStream => _speedController.stream;

  /// Ask for location permission. Returns false when GPS cannot be used; the
  /// trip is still recorded, without speed.
  static Future<bool> ensureLocationPermission() async {
    if (!await Geolocator.isLocationServiceEnabled()) return false;
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    return permission == LocationPermission.whileInUse || permission == LocationPermission.always;
  }

  Future<void> start({required bool useGps}) async {
    _sensorSink = sensorsFile.openWrite();
    _gpsSink = gpsFile.openWrite();
    _clock
      ..reset()
      ..start();
    const period = Duration(milliseconds: 20); // 50 Hz

    _subs.add(
      accelerometerEventStream(samplingPeriod: period).listen((e) {
        _rx = e.x;
        _ry = e.y;
        _rz = e.z;
        _haveRaw = true;
      }),
    );
    _subs.add(
      gyroscopeEventStream(samplingPeriod: period).listen((e) {
        _wx = e.x;
        _wy = e.y;
        _wz = e.z;
      }),
    );
    _subs.add(
      userAccelerometerEventStream(samplingPeriod: period).listen(
        (e) {
          if (_haveRaw) {
            // Gravity = raw - user acceleration, low-pass filtered against noise.
            const a = 0.9;
            _gx = a * _gx + (1 - a) * (_rx - e.x);
            _gy = a * _gy + (1 - a) * (_ry - e.y);
            _gz = a * _gz + (1 - a) * (_rz - e.z);
          }
          _sensorSink?.writeln(
            SensorSample(
              tMs: _clock.elapsedMilliseconds,
              ax: e.x,
              ay: e.y,
              az: e.z,
              gx: _gx,
              gy: _gy,
              gz: _gz,
              wx: _wx,
              wy: _wy,
              wz: _wz,
            ).toCsv(),
          );
          sampleCount++;
        },
        onError: (_) {
          /* device has no such sensor: video-only trip */
        },
      ),
    );

    if (useGps) {
      _subs.add(
        Geolocator.getPositionStream(
          locationSettings: const LocationSettings(accuracy: LocationAccuracy.bestForNavigation),
        ).listen((p) {
          final fix = GpsFix(
            tMs: _clock.elapsedMilliseconds,
            lat: p.latitude,
            lon: p.longitude,
            speedMps: p.speed,
            accuracyM: p.accuracy,
          );
          fixes.add(fix);
          _gpsSink?.writeln(fix.toCsv());
          _speedController.add(currentSpeedMps);
        }, onError: (_) {}),
      );
    }
  }

  Future<void> stop() async {
    _clock.stop();
    for (final s in _subs) {
      await s.cancel();
    }
    _subs.clear();
    await _sensorSink?.flush();
    await _sensorSink?.close();
    await _gpsSink?.flush();
    await _gpsSink?.close();
    _sensorSink = null;
    _gpsSink = null;
    await _speedController.close();
  }
}
