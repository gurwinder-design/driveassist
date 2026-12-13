import 'dart:async';
import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../models/trip.dart';
import '../services/sensor_recorder.dart';
import '../services/trip_store.dart';
import '../services/video_import.dart';
import '../ui/kit.dart';
import '../ui/theme.dart';
import '../widgets/common.dart';
import 'analysis_screen.dart';

/// Records a drive with the phone's back camera plus motion sensors and GPS.
///
/// Safety rules from the spec:
/// * Above walking speed the screen goes dark and ignores touches.
/// * Recording stops on its own after 3 minutes parked.
/// * No feedback is shown during the drive.
class RecordScreen extends StatefulWidget {
  const RecordScreen({super.key});

  @override
  State<RecordScreen> createState() => _RecordScreenState();
}

class _RecordScreenState extends State<RecordScreen> with WidgetsBindingObserver {
  static const _lockSpeedKmh = 8.0;
  static const _parkedSpeedKmh = 5.0;
  static const _autoStopAfter = Duration(minutes: 3);

  CameraController? _camera;
  String? _error;
  bool _gpsAvailable = false;

  String? _tripId;
  SensorRecorder? _recorder;
  bool _recording = false;
  bool _stopping = false;
  final _elapsed = Stopwatch();
  Timer? _ticker;
  StreamSubscription<double?>? _speedSub;
  double? _speedKmh;
  bool _hasMoved = false;
  DateTime? _parkedSince;

  @override
  void initState() {
    super.initState();
    // Landscape gives a windscreen mount the widest view of the road.
    SystemChrome.setPreferredOrientations([DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]);
    WidgetsBinding.instance.addObserver(this);
    _init();
  }

  Future<void> _init() async {
    try {
      final cameras = await availableCameras();
      final back = cameras.firstWhere((c) => c.lensDirection == CameraLensDirection.back, orElse: () => cameras.first);
      final controller = CameraController(back, ResolutionPreset.veryHigh, enableAudio: false, fps: 30);
      await controller.initialize();
      await controller.lockCaptureOrientation(DeviceOrientation.landscapeLeft);
      _gpsAvailable = await SensorRecorder.ensureLocationPermission();
      if (!mounted) {
        await controller.dispose();
        return;
      }
      setState(() => _camera = controller);
      unawaited(_showMountGuide());
    } on CameraException catch (e) {
      setState(() => _error = 'Camera unavailable: ${e.description ?? e.code}');
    } catch (e) {
      setState(() => _error = 'Camera unavailable: $e');
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // The OS takes the camera away in the background: save what we have.
    if (state == AppLifecycleState.paused && _recording) _stop();
  }

  Future<void> _start() async {
    final camera = _camera;
    if (camera == null || _recording) return;
    final id = const Uuid().v4();
    final dir = await TripStore.instance.createTripDir(id);
    final recorder = SensorRecorder(sensorsFile: File('${dir.path}/sensors.csv'), gpsFile: File('${dir.path}/gps.csv'));
    try {
      await camera.prepareForVideoRecording();
      await camera.startVideoRecording();
    } on CameraException catch (e) {
      _showError("Couldn't start recording: ${e.description ?? e.code}");
      return;
    }
    await recorder.start(useGps: _gpsAvailable);
    await WakelockPlus.enable();
    _speedSub = recorder.speedStream.listen(_onSpeed);
    _elapsed
      ..reset()
      ..start();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
    setState(() {
      _tripId = id;
      _recorder = recorder;
      _recording = true;
      _hasMoved = false;
      _parkedSince = null;
    });
  }

  void _onSpeed(double? mps) {
    final kmh = mps == null ? null : mps * 3.6;
    if (kmh != null && kmh > 15) _hasMoved = true;
    if (kmh != null && kmh < _parkedSpeedKmh) {
      _parkedSince ??= DateTime.now();
    } else {
      _parkedSince = null;
    }
    setState(() => _speedKmh = kmh);
  }

  void _tick() {
    if (_hasMoved && _parkedSince != null && DateTime.now().difference(_parkedSince!) >= _autoStopAfter) {
      _stop();
      return;
    }
    setState(() {});
  }

  Future<void> _stop() async {
    final camera = _camera;
    final recorder = _recorder;
    final id = _tripId;
    if (!_recording || _stopping || camera == null || recorder == null || id == null) return;
    setState(() => _stopping = true);
    _ticker?.cancel();
    await _speedSub?.cancel();
    _elapsed.stop();
    try {
      final file = await camera.stopVideoRecording();
      await recorder.stop();
      await WakelockPlus.disable();

      final dir = TripStore.instance.dirFor(id);
      final dest = '${dir.path}/video_000.mp4';
      await _move(File(file.path), dest);
      final duration = await VideoImporter.probeDurationMs(dest);
      final trip = Trip(
        id: id,
        createdAt: DateTime.now().subtract(_elapsed.elapsed),
        source: TripSource.phone,
        parts: [VideoPart(path: dest, durationMs: duration, offsetMs: 0)],
        hasSensors: recorder.sampleCount > 0,
      );
      await TripStore.instance.save(trip);
      _recording = false;
      if (!mounted) return;
      await Navigator.of(context).pushReplacement(MaterialPageRoute<void>(builder: (_) => AnalysisScreen(tripId: id)));
    } catch (e) {
      _recording = false;
      await WakelockPlus.disable();
      if (mounted) {
        setState(() => _stopping = false);
        _showError("Couldn't save the recording: $e");
      }
    }
  }

  static Future<void> _move(File from, String to) async {
    try {
      await from.rename(to);
    } on FileSystemException {
      // Different storage volume: copy, then delete.
      await from.copy(to);
      await from.delete();
    }
  }

  void _showError(String message) => toast(context, message);

  /// Shown once per app session, before the first recording.
  static bool _guideShown = false;

  Future<void> _showMountGuide() async {
    if (_guideShown || !mounted) return;
    _guideShown = true;
    await showDSheet<void>(
      context,
      builder: (context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const DSheetBody(
            icon: LucideIcons.smartphone,
            title: 'Mount the phone first',
            message:
                'Put the phone in a windscreen mount, sideways, where it does not block your view. Line the horizon up '
                'with the guide line so the road fills the lower half. The screen goes dark once you are moving.',
          ),
          const SizedBox(height: 18),
          DButton(label: 'Got it', filled: true, onPressed: () => Navigator.pop(context)),
        ],
      ),
    );
  }

  Future<void> _confirmStop() async {
    final ok = await confirmSheet(
      context,
      title: 'Stop recording?',
      message: 'The drive is saved and analysed straight away.',
      okText: 'Stop and analyse',
      cancelText: 'Keep recording',
    );
    if (ok) await _stop();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _ticker?.cancel();
    _speedSub?.cancel();
    _camera?.dispose();
    WakelockPlus.disable();
    SystemChrome.setPreferredOrientations(DeviceOrientation.values);
    super.dispose();
  }

  bool get _driving => _recording && (_speedKmh ?? 0) > _lockSpeedKmh;

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_recording,
      child: Scaffold(
        backgroundColor: Colors.black,
        body: SafeArea(child: _body()),
      ),
    );
  }

  Widget _body() {
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            _error!,
            style: const TextStyle(color: Colors.white),
            textAlign: TextAlign.center,
          ),
        ),
      );
    }
    final camera = _camera;
    if (camera == null) return const Center(child: CircularProgressIndicator());

    return Stack(
      fit: StackFit.expand,
      children: [
        Center(child: CameraPreview(camera)),
        if (!_recording) const _MountGuide(),
        Positioned(
          left: 16,
          right: 16,
          top: 8,
          child: Row(
            children: [
              if (!_recording)
                DIconBtn(icon: LucideIcons.x, tooltip: 'Close', onPressed: () => Navigator.of(context).pop()),
              if (_recording) _Tag(dot: true, text: 'REC ${formatTripTime(_elapsed.elapsedMilliseconds)}'),
              const Spacer(),
              _Tag(
                icon: LucideIcons.gauge,
                text: !_gpsAvailable
                    ? 'No GPS'
                    : _speedKmh == null
                    ? 'GPS…'
                    : '${_speedKmh!.round()} km/h',
              ),
            ],
          ),
        ),
        Positioned(
          top: 0,
          bottom: 0,
          right: 24,
          child: Center(
            child: _stopping
                ? const SizedBox(
                    width: 68,
                    height: 68,
                    child: Center(child: CircularProgressIndicator(color: Colors.white)),
                  )
                : _RecordButton(recording: _recording, onPressed: _recording ? _confirmStop : _start),
          ),
        ),
        if (_driving) _DrivingLock(elapsedMs: _elapsed.elapsedMilliseconds, speedKmh: _speedKmh ?? 0),
      ],
    );
  }
}

class _MountGuide extends StatelessWidget {
  const _MountGuide();

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: LayoutBuilder(
        builder: (context, box) => Stack(
          children: [
            Positioned(
              top: box.maxHeight * 0.45,
              left: 24,
              right: 24,
              child: Container(height: 2, color: Colors.white70),
            ),
          ],
        ),
      ),
    );
  }
}

/// White square tag over the camera: REC timer, speed.
class _Tag extends StatelessWidget {
  const _Tag({required this.text, this.icon, this.dot = false});
  final String text;
  final IconData? icon;
  final bool dot;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 36,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      color: Colors.white,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (dot) Container(width: 10, height: 10, color: DColors.error),
          if (icon != null) Icon(icon, size: 16, color: DColors.sfd),
          const SizedBox(width: 8),
          Text(text, style: dText(DFs.sm, weight: FontWeight.w500)),
        ],
      ),
    );
  }
}

class _RecordButton extends StatelessWidget {
  const _RecordButton({required this.recording, required this.onPressed});
  final bool recording;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: recording ? 'Stop recording' : 'Start recording',
      child: GestureDetector(
        onTap: onPressed,
        child: Container(
          width: 68,
          height: 68,
          color: Colors.white,
          child: Center(
            child: AnimatedContainer(
              duration: DMotion.base,
              width: recording ? 24 : 44,
              height: recording ? 24 : 44,
              color: DColors.error,
            ),
          ),
        ),
      ),
    );
  }
}

/// Full-screen dark overlay while driving. Absorbs every touch so the driver
/// is never tempted to use the phone.
class _DrivingLock extends StatelessWidget {
  const _DrivingLock({required this.elapsedMs, required this.speedKmh});
  final int elapsedMs;
  final double speedKmh;

  @override
  Widget build(BuildContext context) {
    return AbsorbPointer(
      child: Container(
        color: Colors.black.withValues(alpha: 0.92),
        alignment: Alignment.center,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(width: 12, height: 12, color: DColors.error),
            const SizedBox(height: 8),
            Text(
              'Recording · ${formatTripTime(elapsedMs)}',
              style: const TextStyle(color: Colors.white70, fontSize: 16),
            ),
            const SizedBox(height: 24),
            const Text('Eyes on the road', style: TextStyle(color: Colors.white, fontSize: 24)),
            const SizedBox(height: 8),
            const Text(
              'Recording stops on its own after 3 minutes parked.',
              style: TextStyle(color: Colors.white54, fontSize: 13),
            ),
          ],
        ),
      ),
    );
  }
}
