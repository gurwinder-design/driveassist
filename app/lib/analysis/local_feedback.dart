import '../models/driving_event.dart';
import '../models/trip.dart';

/// Rule-based feedback used when cloud review is off or unreachable.
/// It explains what the sensors measured but cannot see the road, so it is
/// less specific than a reviewed moment.
void applyLocalFeedback(DrivingEvent e) {
  final g = e.metrics['peak_g']?.toStringAsFixed(2);
  final speed = e.metrics['speed_kmh']?.round();
  final at = speed == null ? '' : ' at about $speed km/h';
  switch (e.type) {
    case EventType.harshBraking:
      e.whatHappened ??= 'You braked hard$at, peaking at $g g.';
      e.whyItMatters ??=
          'Sudden braking gives the driver behind less time to react and is a common cause of rear-end crashes.';
      e.tip ??= 'Look further ahead (12 seconds down the road) so you can ease off early and brake gently.';
    case EventType.harshAcceleration:
      e.whatHappened ??= 'You accelerated hard$at, peaking at $g g.';
      e.whyItMatters ??= 'Fast starts use more fuel, wear the tyres and can surprise pedestrians and other drivers.';
      e.tip ??= 'Press the accelerator progressively; aim to reach traffic speed over 5–6 seconds.';
    case EventType.sharpCornering:
      e.whatHappened ??= 'You took a corner sharply$at, with $g g of sideways force.';
      e.whyItMatters ??= 'High cornering forces reduce grip, especially on wet roads, and unsettle passengers.';
      e.tip ??= 'Slow down before the bend, not in it, then accelerate gently out of it.';
    case EventType.harshMotion:
      e.whatHappened ??= 'The phone measured a sudden change in speed ($g g).';
      e.whyItMatters ??= 'Abrupt speed changes are a sign of late reactions to the road ahead.';
      e.tip ??= 'Keep a bigger gap and scan further ahead so you can adjust speed smoothly.';
    default:
      e.whatHappened ??= '${e.type.label} detected.';
      e.whyItMatters ??= 'This behaviour increases crash risk.';
      e.tip ??= 'Review the clip and think about what you could have anticipated earlier.';
  }
}

TripSummary localSummary(List<DrivingEvent> events, int score) {
  final counted = events.where((e) => e.counts).toList();
  if (counted.isEmpty) {
    return TripSummary(
      headline: 'Smooth trip: no harsh braking, acceleration or cornering detected.',
      focus: const [],
      wentWell: const ['Smooth speed changes throughout the trip.'],
    );
  }
  final byType = <EventType, int>{};
  for (final e in counted) {
    byType[e.type] = (byType[e.type] ?? 0) + e.severity.penalty;
  }
  final ranked = byType.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
  final focus = ranked.take(3).map((entry) {
    final count = counted.where((e) => e.type == entry.key).length;
    return '${entry.key.label}: $count time${count == 1 ? '' : 's'}.';
  }).toList();
  final allTypes = {EventType.harshBraking, EventType.harshAcceleration, EventType.sharpCornering};
  final clean = allTypes.difference(byType.keys.toSet()).map((t) => 'No ${t.label.toLowerCase()}.').toList();
  return TripSummary(
    headline: score >= 80
        ? 'Good trip with a few moments to work on.'
        : 'Several moments to work on: start with ${ranked.first.key.label.toLowerCase()}.',
    focus: focus,
    wentWell: clean,
  );
}
