import 'dart:math' as math;

import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../models/driving_event.dart';
import '../models/trip.dart';
import '../ui/kit.dart';
import '../ui/theme.dart';

/// Severity as a square badge in the fixed semantic colours (never brand).
Widget severityBadge(DrivingEvent e) {
  if (!e.counts) return const DBadge.neutral('Dismissed');
  return switch (e.severity) {
    Severity.high => const DBadge.error('High'),
    Severity.medium => const DBadge.warning('Medium'),
    Severity.low => const DBadge.neutral('Low'),
  };
}

/// Icon well for a moment, tinted by severity.
Widget severityWell(DrivingEvent e) {
  final (fg, bg) = !e.counts
      ? (DColors.neutral, DColors.neutralBg)
      : switch (e.severity) {
          Severity.high => (DColors.error, DColors.errorBg),
          Severity.medium => (DColors.warning, DColors.warningBg),
          Severity.low => (DColors.neutral, DColors.neutralBg),
        };
  return DWell(icon: eventIcon(e.type), color: fg, background: bg);
}

IconData eventIcon(EventType type) => switch (type) {
  EventType.harshBraking => LucideIcons.octagonAlert,
  EventType.harshAcceleration => LucideIcons.trendingUp,
  EventType.sharpCornering => LucideIcons.cornerUpRight,
  EventType.harshMotion => LucideIcons.gauge,
  EventType.tailgating => LucideIcons.carFront,
  EventType.laneDrift || EventType.unsafeLaneChange => LucideIcons.arrowLeftRight,
  EventType.lateReaction => LucideIcons.timer,
  EventType.pedestrianYield => LucideIcons.footprints,
  EventType.redLight => LucideIcons.trafficCone,
  EventType.stopSign => LucideIcons.circleOff,
  EventType.speeding => LucideIcons.gauge,
  EventType.other => LucideIcons.info,
};

/// Short source name for titles: Phone, Camera, Dashcam.
String sourceName(TripSource s) => switch (s) {
  TripSource.phone => 'Phone',
  TripSource.camera => 'Camera',
  TripSource.dashcam => 'Dashcam',
};

IconData sourceIcon(TripSource s) => switch (s) {
  TripSource.phone => LucideIcons.smartphone,
  TripSource.camera => LucideIcons.camera,
  TripSource.dashcam => LucideIcons.cctv,
};

/// Position in a trip: m:ss or h:mm:ss.
String formatTripTime(int ms) {
  final s = ms ~/ 1000;
  final h = s ~/ 3600, m = (s % 3600) ~/ 60, sec = s % 60;
  final mm = m.toString().padLeft(h > 0 ? 2 : 1, '0');
  final ss = sec.toString().padLeft(2, '0');
  return h > 0 ? '$h:$mm:$ss' : '$mm:$ss';
}

/// Length of a drive in words: "40 s", "14 min", "1 h 05 min".
String formatLength(int ms) {
  final s = ms ~/ 1000;
  if (s < 60) return '$s s';
  final m = s ~/ 60;
  if (m < 60) return '$m min';
  return '${m ~/ 60} h ${(m % 60).toString().padLeft(2, '0')} min';
}

String _two(int n) => n.toString().padLeft(2, '0');

/// DD-MM-YYYY.
String formatDate(DateTime d) => '${_two(d.day)}-${_two(d.month)}-${d.year}';

/// HH:mm.
String formatClock(DateTime d) => '${_two(d.hour)}:${_two(d.minute)}';

/// Score ring in brand colours. The ring stays round: it is a measure, not a surface.
class ScoreRing extends StatelessWidget {
  const ScoreRing({super.key, required this.score, this.size = 84});

  final int score;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Score $score out of 100',
      child: SizedBox(
        width: size,
        height: size,
        child: CustomPaint(
          painter: _RingPainter(score / 100, size / 10.5),
          child: Center(
            child: Text(
              '$score',
              style: dText(size * .29, weight: FontWeight.w600, color: DColors.sfd),
            ),
          ),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.value, this.stroke);
  final double value;
  final double stroke;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(stroke / 2);
    final track = Paint()
      ..color = DColors.track
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;
    final arc = Paint()
      ..color = DColors.sf
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;
    canvas.drawArc(rect, 0, math.pi * 2, false, track);
    canvas.drawArc(rect, -math.pi / 2, math.pi * 2 * value.clamp(0, 1), false, arc);
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.value != value || old.stroke != stroke;
}
