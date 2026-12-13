import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../analysis/trip_analyzer.dart';
import '../models/trip.dart';
import '../services/trip_store.dart';
import '../ui/kit.dart';
import '../ui/theme.dart';
import '../widgets/common.dart';
import 'report_screen.dart';

/// One analysis per trip, kept alive when the screen closes so reopening the
/// trip shows the same run instead of starting another.
class _Job {
  _Job(Trip trip) {
    future = TripAnalyzer().analyze(trip, (p) => progress.value = p);
    future
        .then<void>(
          (_) {},
          onError: (Object e) {
            error = '$e';
          },
        )
        .whenComplete(() => _jobs.remove(trip.id));
  }

  final progress = ValueNotifier(const AnalysisProgress('Starting…', 0));
  late final Future<Trip> future;
  String? error;

  static final _jobs = <String, _Job>{};
  static _Job start(Trip trip) => _jobs[trip.id] ??= _Job(trip);
}

/// The steps shown on the progress card, and where each ends (0–1).
const _steps = [
  ('Read sensors and GPS', 0.1),
  ('Pick keyframes for each moment', 0.25),
  ('Sample the video', 0.5),
  ('Review with Claude', 0.95),
  ('Score the drive', 1.0),
];

class AnalysisScreen extends StatefulWidget {
  const AnalysisScreen({super.key, required this.tripId});
  final String tripId;

  @override
  State<AnalysisScreen> createState() => _AnalysisScreenState();
}

class _AnalysisScreenState extends State<AnalysisScreen> {
  _Job? _job;
  String? _error;

  @override
  void initState() {
    super.initState();
    _run();
  }

  Future<void> _run() async {
    final trip = TripStore.instance.byId(widget.tripId);
    if (trip == null) {
      setState(() => _error = 'Trip not found.');
      return;
    }
    final job = _Job.start(trip);
    setState(() {
      _job = job;
      _error = null;
    });
    try {
      await job.future;
      if (!mounted) return;
      await Navigator.of(context)
          .pushReplacement(MaterialPageRoute<void>(builder: (_) => ReportScreen(tripId: trip.id)));
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final trip = TripStore.instance.byId(widget.tripId);
    final job = _job;
    return DPage(
      title: 'Analysing drive',
      children: [
        if (_error != null)
          DEmpty(
            icon: LucideIcons.circleAlert,
            title: "Couldn't analyse this drive",
            line: _error!,
            action: DButton(label: 'Try again', filled: true, expand: false, onPressed: _run),
          )
        else if (job != null && trip != null)
          ValueListenableBuilder(
            valueListenable: job.progress,
            builder: (context, p, _) => _ProgressCard(trip: trip, progress: p),
          ),
        if (_error == null) ...[
          const DSectionHead('Moments'),
          const DSkeleton(rows: 2),
          const DHelp('You can leave this screen. The drive keeps analysing while the app is open.', top: 14),
        ],
      ],
    );
  }
}

class _ProgressCard extends StatelessWidget {
  const _ProgressCard({required this.trip, required this.progress});
  final Trip trip;
  final AnalysisProgress progress;

  @override
  Widget build(BuildContext context) {
    final f = progress.fraction;
    final current = _steps.indexWhere((s) => f < s.$2).clamp(0, _steps.length - 1);
    return DCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${sourceName(trip.source)} · ${formatDate(trip.createdAt)} · ${formatClock(trip.createdAt)}',
            style: dText(DFs.title, weight: FontWeight.w600),
          ),
          const SizedBox(height: 4),
          Text(
            [
              if (trip.distanceKm != null) '${trip.distanceKm!.toStringAsFixed(1)} km',
              formatLength(trip.durationMs),
            ].join(' · '),
            style: dText(DFs.sm, color: DColors.muted2),
          ),
          const SizedBox(height: 14),
          DBar8(value: f),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: Text('Step ${current + 1} of ${_steps.length}', style: dText(DFs.sm, color: DColors.muted2)),
              ),
              Text('${(f * 100).round()}%', style: dText(DFs.sm, color: DColors.muted2)),
            ],
          ),
          const SizedBox(height: 6),
          for (var i = 0; i < _steps.length; i++)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                children: [
                  SizedBox(
                    width: 20,
                    height: 20,
                    child: i < current
                        ? const Icon(LucideIcons.circleCheck, size: 20, color: DColors.success)
                        : i == current
                        ? const Padding(
                            padding: EdgeInsets.all(2),
                            child: CircularProgressIndicator(strokeWidth: 2, color: DColors.sf),
                          )
                        : const Icon(LucideIcons.circle, size: 20, color: DColors.muted2),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      i == current ? progress.stage : _steps[i].$1,
                      style: dText(
                        DFs.body,
                        weight: i == current ? FontWeight.w500 : FontWeight.w400,
                        color: i > current ? DColors.muted2 : DColors.text,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
