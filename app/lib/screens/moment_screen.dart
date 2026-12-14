import 'dart:math' as math;

import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import '../models/driving_event.dart';
import '../models/trip.dart';
import '../services/blob_store.dart';
import '../services/trip_store.dart';
import '../ui/kit.dart';
import '../ui/theme.dart';
import '../widgets/common.dart';

/// One flagged moment: the clip from 5 s before to 5 s after, the keyframes,
/// what happened, why it matters, and the tip.
class MomentScreen extends StatefulWidget {
  const MomentScreen({super.key, required this.tripId, required this.eventId});
  final String tripId;
  final String eventId;

  @override
  State<MomentScreen> createState() => _MomentScreenState();
}

class _MomentScreenState extends State<MomentScreen> {
  static const _lead = 5000;
  static const _tail = 5000;

  late final Trip _trip;
  late final DrivingEvent _event;
  VideoPlayerController? _video;
  VideoPart? _part;
  bool _missing = false;

  @override
  void initState() {
    super.initState();
    _trip = TripStore.instance.byId(widget.tripId)!;
    _event = _trip.events.firstWhere((e) => e.id == widget.eventId);
    _initVideo();
  }

  int get _clipStartMs => math.max(0, _event.tMs - _lead);
  int get _clipEndMs => math.min(_trip.durationMs, _event.tMs + _event.durationMs + _tail);

  Future<void> _initVideo() async {
    final part = _trip.partAt(_clipStartMs) ?? _trip.partAt(_event.tMs);
    final store = BlobStore.instance;
    if (part == null || !await store.exists(part.path)) {
      if (mounted) setState(() => _missing = true);
      return;
    }
    final controller = await store.videoController(part.path);
    await controller.initialize();
    controller.addListener(_loopClip);
    if (!mounted) {
      await controller.dispose();
      return;
    }
    setState(() {
      _video = controller;
      _part = part;
    });
    await _replay();
  }

  /// Stops at the end of the clip window instead of playing the whole drive.
  void _loopClip() {
    final c = _video, part = _part;
    if (c == null || part == null || !c.value.isPlaying) return;
    if (c.value.position.inMilliseconds + part.offsetMs >= _clipEndMs) c.pause();
  }

  Future<void> _replay() async {
    final c = _video, part = _part;
    if (c == null || part == null) return;
    await c.seekTo(Duration(milliseconds: math.max(0, _clipStartMs - part.offsetMs)));
    await c.play();
  }

  Future<void> _rate(int rating) async {
    final cleared = _event.userRating == rating;
    setState(() => _event.userRating = cleared ? null : rating);
    await TripStore.instance.save(_trip);
    if (mounted && !cleared) toast(context, 'Thanks. Your answer is saved with this drive.');
  }

  @override
  void dispose() {
    _video?.removeListener(_loopClip);
    _video?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final e = _event;
    final video = _video;
    final reviewBadge = switch (e.verdict) {
      _ when !e.reviewedByCloud => const DBadge.neutral('On-device'),
      Verdict.confirmed => const DBadge.success('Confirmed by Claude'),
      Verdict.falseAlarm => const DBadge.neutral('Dismissed by Claude'),
      _ => const DBadge('Reviewed by Claude'),
    };
    return DPage(
      title: e.type.label,
      children: [
        Container(
          color: Colors.black,
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.4),
          alignment: Alignment.center,
          child: AspectRatio(
            aspectRatio: video?.value.aspectRatio ?? 16 / 9,
            child: video == null
                ? Center(child: _missing ? const Icon(LucideIcons.videoOff, color: Colors.white54, size: 28) : null)
                : Stack(
                    children: [
                      VideoPlayer(video),
                      Positioned(
                        right: 8,
                        bottom: 8,
                        child: DIconBtn(icon: LucideIcons.rotateCcw, tooltip: 'Replay', onPressed: _replay),
                      ),
                    ],
                  ),
          ),
        ),
        if (e.keyframes.isNotEmpty) ...[
          const SizedBox(height: 10),
          SizedBox(
            height: 48,
            child: Row(
              children: [
                for (final (i, k) in e.keyframes.indexed) ...[
                  if (i > 0) const SizedBox(width: 6),
                  Expanded(
                    child: Container(
                      decoration: BoxDecoration(
                        border: i == e.keyframes.length ~/ 2 ? Border.all(color: DColors.sf, width: 2) : null,
                      ),
                      child: StoredImage(k.path),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
        const SizedBox(height: 12),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            severityBadge(e),
            DBadge(formatTripTime(e.tMs)),
            if (e.metrics['peak_g'] != null) DBadge('${e.metrics['peak_g']!.toStringAsFixed(2)} g'),
            if (e.metrics['speed_kmh'] != null) DBadge('${e.metrics['speed_kmh']!.round()} km/h'),
            reviewBadge,
          ],
        ),
        const SizedBox(height: 12),
        DCard(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _Section(icon: LucideIcons.eye, title: 'What happened', body: e.whatHappened),
              _Section(icon: LucideIcons.triangleAlert, title: 'Why it matters', body: e.whyItMatters),
              _Section(icon: LucideIcons.lightbulb, title: 'Try this next time', body: e.tip, last: true),
            ],
          ),
        ),
        const DLabel('Was this feedback right?', top: 18),
        Row(
          children: [
            Expanded(
              child: _RateButton(
                label: 'Yes',
                icon: LucideIcons.thumbsUp,
                on: e.userRating == 1,
                onTap: () => _rate(1),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _RateButton(
                label: 'No',
                icon: LucideIcons.thumbsDown,
                on: e.userRating == -1,
                onTap: () => _rate(-1),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _RateButton extends StatelessWidget {
  const _RateButton({required this.label, required this.icon, required this.on, required this.onTap});
  final String label;
  final IconData icon;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      selected: on,
      child: on
          ? DButton(label: label, icon: icon, filled: true, onPressed: onTap)
          : DButton(label: label, icon: icon, onPressed: onTap),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.icon, required this.title, required this.body, this.last = false});
  final IconData icon;
  final String title;
  final String? body;
  final bool last;

  @override
  Widget build(BuildContext context) {
    if (body == null || body!.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: EdgeInsets.only(bottom: last ? 0 : 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 14, color: DColors.sfd),
              const SizedBox(width: 6),
              Text(
                title,
                style: dText(DFs.sm, weight: FontWeight.w600, color: DColors.sfd),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(body!, style: dText(DFs.body, color: DColors.muted, height: 1.5)),
        ],
      ),
    );
  }
}

/// A JPEG from the [BlobStore], read once.
class StoredImage extends StatefulWidget {
  const StoredImage(this.storeKey, {super.key});
  final String storeKey;

  @override
  State<StoredImage> createState() => _StoredImageState();
}

class _StoredImageState extends State<StoredImage> {
  late final _bytes = BlobStore.instance.read(widget.storeKey);

  @override
  Widget build(BuildContext context) {
    return FutureBuilder(
      future: _bytes,
      builder: (context, snap) {
        final bytes = snap.data;
        if (bytes == null) return Container(color: DColors.track);
        return Image.memory(
          bytes,
          fit: BoxFit.cover,
          width: double.infinity,
          height: double.infinity,
          gaplessPlayback: true,
          errorBuilder: (_, _, _) => Container(color: DColors.track),
        );
      },
    );
  }
}
