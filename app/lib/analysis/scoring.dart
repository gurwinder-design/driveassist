import 'dart:math' as math;

import '../models/driving_event.dart';

/// Trip score from 0 to 100.
///
/// Each counted moment costs its severity's points (low 1, medium 3, high 8).
/// Points are normalised per 10 km so short and long trips compare fairly,
/// and every point per 10 km costs [pointsPerUnit] from the score.
class TripScorer {
  const TripScorer({this.pointsPerUnit = 4, this.minDistanceKm = 5, this.assumedSpeedKmh = 30});

  final double pointsPerUnit;

  /// Short trips are scored as if they were this long, so one medium moment
  /// on a 2-minute drive scores 76, not 25.
  final double minDistanceKm;

  /// Used to estimate distance for imported videos with no GPS.
  final double assumedSpeedKmh;

  double effectiveDistanceKm(double? distanceKm, int durationMs) {
    final km = distanceKm ?? durationMs / 3600000 * assumedSpeedKmh;
    return math.max(km, minDistanceKm);
  }

  int score(Iterable<DrivingEvent> events, double km) {
    final penalty = events.where((e) => e.counts).fold<int>(0, (sum, e) => sum + e.severity.penalty);
    final per10km = penalty * 10 / km;
    return (100 - per10km * pointsPerUnit).clamp(0, 100).round();
  }

  Map<Category, int> categoryScores(Iterable<DrivingEvent> events, double km) => {
    for (final c in Category.values) c: score(events.where((e) => e.type.category == c), km),
  };
}
