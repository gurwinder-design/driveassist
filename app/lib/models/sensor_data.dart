/// Motion and location data recorded alongside a phone video.
///
/// Times are milliseconds since the video recording started, so a sample at
/// `tMs = 12000` lines up with the frame 12 seconds into the video.
library;

class SensorSample {
  const SensorSample({
    required this.tMs,
    required this.ax,
    required this.ay,
    required this.az,
    required this.gx,
    required this.gy,
    required this.gz,
    required this.wx,
    required this.wy,
    required this.wz,
  });

  final int tMs;

  /// Acceleration with gravity removed, in m/s², phone axes.
  final double ax, ay, az;

  /// Gravity direction in phone axes (m/s²). Lets the detector work out which
  /// way is "down" whatever angle the phone is mounted at.
  final double gx, gy, gz;

  /// Rotation rate in rad/s, phone axes.
  final double wx, wy, wz;

  String toCsv() => [
    tMs,
    ax.toStringAsFixed(3),
    ay.toStringAsFixed(3),
    az.toStringAsFixed(3),
    gx.toStringAsFixed(3),
    gy.toStringAsFixed(3),
    gz.toStringAsFixed(3),
    wx.toStringAsFixed(4),
    wy.toStringAsFixed(4),
    wz.toStringAsFixed(4),
  ].join(',');

  static SensorSample? fromCsv(String line) {
    final p = line.split(',');
    if (p.length != 10) return null;
    final v = p.map(double.tryParse).toList();
    if (v.any((x) => x == null)) return null;
    return SensorSample(
      tMs: v[0]!.round(),
      ax: v[1]!,
      ay: v[2]!,
      az: v[3]!,
      gx: v[4]!,
      gy: v[5]!,
      gz: v[6]!,
      wx: v[7]!,
      wy: v[8]!,
      wz: v[9]!,
    );
  }
}

class GpsFix {
  const GpsFix({
    required this.tMs,
    required this.lat,
    required this.lon,
    required this.speedMps,
    required this.accuracyM,
  });

  final int tMs;
  final double lat, lon;

  /// Ground speed in metres per second (negative when unknown).
  final double speedMps;
  final double accuracyM;

  String toCsv() => [
    tMs,
    lat.toStringAsFixed(6),
    lon.toStringAsFixed(6),
    speedMps.toStringAsFixed(2),
    accuracyM.toStringAsFixed(1),
  ].join(',');

  static GpsFix? fromCsv(String line) {
    final p = line.split(',');
    if (p.length != 5) return null;
    final v = p.map(double.tryParse).toList();
    if (v.any((x) => x == null)) return null;
    return GpsFix(tMs: v[0]!.round(), lat: v[1]!, lon: v[2]!, speedMps: v[3]!, accuracyM: v[4]!);
  }
}
