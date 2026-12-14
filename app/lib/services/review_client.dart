import 'dart:convert';

import 'package:http/http.dart' as http;

import '../analysis/frame_sampler.dart';
import '../models/driving_event.dart';
import '../models/trip.dart';
import 'blob_store.dart';

class ReviewException implements Exception {
  ReviewException(this.message);
  final String message;
  @override
  String toString() => message;
}

class EventReviewResult {
  EventReviewResult(this.json);
  final Map<String, dynamic> json;
  String get id => json['id'] as String;
}

class Finding {
  Finding(this.json);
  final Map<String, dynamic> json;
  String get segmentId => json['segment_id'] as String;
  int get frameIndex => json['frame_index'] as int? ?? 0;
  EventType get type => EventType.fromWire(json['type'] as String);
}

class ReviewResponse {
  ReviewResponse({required this.events, required this.findings, required this.summary});
  final List<EventReviewResult> events;
  final List<Finding> findings;
  final TripSummary? summary;
}

/// Talks to the DriveAssist backend, which asks Claude to review keyframes.
/// Only keyframes and measured numbers are sent, never the full video.
class ReviewClient {
  ReviewClient({required this.baseUrl, this.appToken = '', http.Client? client}) : _client = client ?? http.Client();

  final String baseUrl;
  final String appToken;
  final http.Client _client;

  Future<bool> health() async {
    try {
      final res = await _client.get(Uri.parse('$baseUrl/health')).timeout(const Duration(seconds: 5));
      return res.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  Future<ReviewResponse> review({
    required Trip trip,
    required List<DrivingEvent> events,
    required List<ScanSegment> segments,
  }) async {
    Future<List<Map<String, dynamic>>> encode(List<Keyframe> frames) async => [
      for (final f in frames)
        {'t_ms': f.tMs, 'jpeg_b64': base64Encode((await BlobStore.instance.read(f.path)) ?? const <int>[])},
    ];

    final body = {
      'trip': {
        'id': trip.id,
        'source': trip.source.name,
        'duration_ms': trip.durationMs,
        'distance_km': trip.distanceKm,
        'has_sensors': trip.hasSensors,
      },
      'events': [
        for (final e in events)
          {
            'id': e.id,
            'type': e.type.wire,
            't_ms': e.tMs,
            'duration_ms': e.durationMs,
            'metrics': e.metrics,
            'frames': await encode(e.keyframes),
          },
      ],
      'segments': [
        for (final s in segments) {'id': s.id, 'frames': await encode(s.frames)},
      ],
    };

    final http.Response res;
    try {
      res = await _client
          .post(
            Uri.parse('$baseUrl/v1/trips/review'),
            headers: {'content-type': 'application/json', if (appToken.isNotEmpty) 'x-app-token': appToken},
            body: jsonEncode(body),
          )
          .timeout(const Duration(minutes: 6));
    } on http.ClientException catch (e) {
      throw ReviewException('Cannot reach the review server at $baseUrl (${e.message}).');
    } catch (e) {
      throw ReviewException('Review request failed: $e');
    }
    if (res.statusCode != 200) {
      throw ReviewException('Review server returned ${res.statusCode}: ${_detail(res.body)}');
    }
    final json = jsonDecode(res.body) as Map<String, dynamic>;
    return ReviewResponse(
      events: (json['events'] as List? ?? []).map((e) => EventReviewResult(e as Map<String, dynamic>)).toList(),
      findings: (json['findings'] as List? ?? []).map((f) => Finding(f as Map<String, dynamic>)).toList(),
      summary: json['summary'] == null ? null : TripSummary.fromJson(json['summary'] as Map<String, dynamic>),
    );
  }

  static String _detail(String body) {
    try {
      final d = (jsonDecode(body) as Map<String, dynamic>)['detail'];
      return d is String ? d : body;
    } catch (_) {
      return body.length > 200 ? '${body.substring(0, 200)}…' : body;
    }
  }
}
