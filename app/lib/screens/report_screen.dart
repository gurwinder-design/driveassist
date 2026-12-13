import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../models/driving_event.dart';
import '../models/trip.dart';
import '../services/trip_store.dart';
import '../ui/kit.dart';
import '../ui/theme.dart';
import '../widgets/common.dart';
import 'analysis_screen.dart';
import 'moment_screen.dart';

class ReportScreen extends StatefulWidget {
  const ReportScreen({super.key, required this.tripId});
  final String tripId;

  @override
  State<ReportScreen> createState() => _ReportScreenState();
}

class _ReportScreenState extends State<ReportScreen> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: TripStore.instance,
      builder: (context, _) {
        final trip = TripStore.instance.byId(widget.tripId);
        if (trip == null) {
          return const DPage(
            title: 'Trip report',
            children: [
              DEmpty(icon: LucideIcons.circleAlert, title: 'Drive not found', line: 'It may have been deleted.'),
            ],
          );
        }
        final moments = trip.events.where((e) => e.counts).toList();
        return DPage(
          title: 'Trip report',
          actions: [
            DIconBtn(
              icon: LucideIcons.refreshCw,
              tooltip: 'Analyse again',
              onPressed: () =>
                  Navigator.of(context)
                      .pushReplacement(MaterialPageRoute<void>(builder: (_) => AnalysisScreen(tripId: trip.id))),
            ),
          ],
          children: [
            if (_tab == 0) ...[_ScoreCard(trip: trip), const SizedBox(height: 14)],
            DTabs(
              labels: ['Overview', 'Moments · ${moments.length}'],
              index: _tab,
              onChanged: (i) => setState(() => _tab = i),
            ),
            const SizedBox(height: 14),
            ...(_tab == 0 ? _overview(trip) : _moments(context, trip, moments)),
            const DHelp('DriveAssist gives coaching, not legal or insurance judgements.', top: 24),
          ],
        );
      },
    );
  }

  List<Widget> _overview(Trip trip) {
    final summary = trip.summary;
    return [
      if (trip.analysisNote != null) ...[
        DCard(
          color: DColors.warningBg,
          borderColor: DColors.warning.withValues(alpha: .3),
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(LucideIcons.info, size: 18, color: DColors.warning),
              const SizedBox(width: 10),
              Expanded(
                child: Text(trip.analysisNote!, style: dText(DFs.sm, color: DColors.text, height: 1.4)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
      ],
      DCard(
        child: Column(
          children: [
            for (final (i, c) in Category.values.indexed) ...[
              if (i > 0) const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(child: Text(c.label, style: dText(DFs.sm))),
                  Text('${trip.categoryScores[c] ?? 100}', style: dText(DFs.sm, weight: FontWeight.w500)),
                ],
              ),
              const SizedBox(height: 5),
              DBar8(value: (trip.categoryScores[c] ?? 100) / 100),
            ],
          ],
        ),
      ),
      if (summary != null && summary.focus.isNotEmpty) ...[
        const DSectionHead('Focus next time'),
        for (final f in summary.focus) ...[
          DCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.only(top: 2),
                  child: Icon(LucideIcons.target, size: 16, color: DColors.sfd),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(f, style: dText(DFs.body, color: DColors.muted, height: 1.5)),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
        ],
      ],
    ];
  }

  List<Widget> _moments(BuildContext context, Trip trip, List<DrivingEvent> moments) {
    final dismissed = trip.events.where((e) => !e.counts).toList();
    final wentWell = trip.summary?.wentWell ?? const <String>[];
    return [
      if (moments.isEmpty)
        const DEmpty(
          icon: LucideIcons.circleCheck,
          title: 'Nothing flagged',
          line: 'No moments to review on this drive.',
        ),
      for (final e in moments) ...[_MomentRow(trip: trip, event: e), const SizedBox(height: 10)],
      if (wentWell.isNotEmpty) ...[
        const DSectionHead('Went well', top: 10),
        for (final w in wentWell) ...[
          DCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(LucideIcons.circleCheck, size: 18, color: DColors.success),
                const SizedBox(width: 10),
                Expanded(child: Text(w, style: dText(DFs.body, height: 1.45))),
              ],
            ),
          ),
          const SizedBox(height: 10),
        ],
      ],
      if (dismissed.isNotEmpty) _Dismissed(trip: trip, events: dismissed),
    ];
  }
}

class _ScoreCard extends StatelessWidget {
  const _ScoreCard({required this.trip});
  final Trip trip;

  @override
  Widget build(BuildContext context) {
    return DCard(
      child: Row(
        children: [
          ScoreRing(score: trip.score ?? 0),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(trip.summary?.headline ?? 'Your drive', style: dText(DFs.title, weight: FontWeight.w600)),
                const SizedBox(height: 4),
                Text(
                  [
                    sourceName(trip.source),
                    formatDate(trip.createdAt),
                    if (trip.distanceKm != null) '${trip.distanceKm!.toStringAsFixed(1)} km',
                    formatLength(trip.durationMs),
                  ].join(' · '),
                  style: dText(DFs.sm, color: DColors.muted2),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Icon(
                      trip.cloudReviewed ? LucideIcons.sparkles : LucideIcons.smartphone,
                      size: 13,
                      color: DColors.muted2,
                    ),
                    const SizedBox(width: 5),
                    Text(
                      trip.cloudReviewed ? 'Reviewed by Claude' : 'On-device feedback',
                      style: dText(DFs.sm, color: DColors.muted2),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MomentRow extends StatelessWidget {
  const _MomentRow({required this.trip, required this.event});
  final Trip trip;
  final DrivingEvent event;

  @override
  Widget build(BuildContext context) {
    final e = event;
    final facts = [
      formatTripTime(e.tMs),
      if (e.metrics['peak_g'] != null) '${e.metrics['peak_g']!.toStringAsFixed(2)} g',
      if (e.source == MomentSource.vision) 'from video',
    ];
    return DRow(
      leading: severityWell(e),
      title: e.type.label,
      sub: facts.join(' · '),
      trailing: severityBadge(e),
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => MomentScreen(tripId: trip.id, eventId: e.id),
        ),
      ),
    );
  }
}

/// Moments the video review dismissed, folded away.
class _Dismissed extends StatefulWidget {
  const _Dismissed({required this.trip, required this.events});
  final Trip trip;
  final List<DrivingEvent> events;

  @override
  State<_Dismissed> createState() => _DismissedState();
}

class _DismissedState extends State<_Dismissed> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InkWell(
          onTap: () => setState(() => _open = !_open),
          child: SizedBox(
            height: 44,
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Dismissed · ${widget.events.length}',
                    style: dText(DFs.body, weight: FontWeight.w500, color: DColors.muted2),
                  ),
                ),
                AnimatedRotation(
                  turns: _open ? .5 : 0,
                  duration: DMotion.fast,
                  child: const Icon(LucideIcons.chevronDown, size: 18, color: DColors.muted2),
                ),
              ],
            ),
          ),
        ),
        if (_open) ...[
          const DHelp('Flagged by the sensors, but the video showed nothing wrong.', top: 0),
          const SizedBox(height: 10),
          for (final e in widget.events) ...[_MomentRow(trip: widget.trip, event: e), const SizedBox(height: 10)],
        ],
      ],
    );
  }
}
