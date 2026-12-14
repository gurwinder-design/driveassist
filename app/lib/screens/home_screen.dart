import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../models/trip.dart';
import '../services/settings.dart';
import '../services/trip_store.dart';
import '../ui/kit.dart';
import '../ui/theme.dart';
import '../widgets/common.dart';
import 'analysis_screen.dart';
import 'import_screen.dart';
import 'record_screen.dart';
import 'report_screen.dart';
import 'settings_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  @override
  void initState() {
    super.initState();
    if (AppSettings.instance.cloudReviewConsent == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => askCloudConsent(context));
    }
  }

  void _push(Widget screen) => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));

  void _open(Trip trip) =>
      _push(trip.status == TripStatus.ready ? ReportScreen(tripId: trip.id) : AnalysisScreen(tripId: trip.id));

  Future<void> _confirmDelete(Trip trip) async {
    final ok = await confirmSheet(
      context,
      title: 'Delete this drive?',
      message: 'The video, sensor data and report are removed from this device.',
      okText: 'Delete drive',
      icon: LucideIcons.trash2,
      danger: true,
    );
    if (!ok) return;
    await TripStore.instance.delete(trip.id);
    if (mounted) toast(context, 'Drive deleted');
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: TripStore.instance,
      builder: (context, _) {
        final trips = TripStore.instance.trips;
        final last = trips.where((t) => t.score != null).firstOrNull;
        return DPage(
          title: 'DriveAssist',
          back: false,
          actions: [
            DIconBtn(icon: LucideIcons.settings, tooltip: 'Settings', onPressed: () => _push(const SettingsScreen())),
          ],
          children: [
            if (last != null) ...[_LastDriveCard(trip: last, onOpen: () => _open(last)), const SizedBox(height: 14)],
            DButton(
              label: 'Record a drive',
              icon: LucideIcons.video,
              filled: true,
              onPressed: () => _push(const RecordScreen()),
            ),
            const SizedBox(height: 10),
            DButton(label: 'Import a video', icon: LucideIcons.upload, onPressed: () => _push(const ImportScreen())),
            DSectionHead('Trips', count: trips.isEmpty ? null : trips.length),
            if (trips.isEmpty)
              const DEmpty(
                icon: LucideIcons.car,
                title: 'No drives yet',
                line:
                    'Record a drive with your phone on a windscreen mount, or import a video from a camera or dashcam.',
              ),
            for (final trip in trips) ...[
              DRow(
                leading: DWell(icon: sourceIcon(trip.source)),
                title: '${sourceName(trip.source)} drive',
                sub: _sub(trip),
                trailing: _status(trip),
                onTap: () => _open(trip),
                onLongPress: () => _confirmDelete(trip),
              ),
              const SizedBox(height: 10),
            ],
            if (trips.isNotEmpty) const DHelp('Press and hold a drive to delete it.', top: 2),
          ],
        );
      },
    );
  }

  static String _sub(Trip t) => [
    formatDate(t.createdAt),
    if (t.distanceKm != null) '${t.distanceKm!.toStringAsFixed(1)} km',
    formatLength(t.durationMs),
  ].join(' · ');

  static Widget _status(Trip t) => switch (t.status) {
    TripStatus.ready => DBadge('${t.score ?? '–'}'),
    TripStatus.analysing => const DBadge.neutral('Analysing'),
    TripStatus.recorded => const DBadge.neutral('Not analysed'),
    TripStatus.failed => const DBadge.error('Retry'),
  };
}

class _LastDriveCard extends StatelessWidget {
  const _LastDriveCard({required this.trip, required this.onOpen});
  final Trip trip;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final n = trip.events.where((e) => e.counts).length;
    return DCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              ScoreRing(score: trip.score!),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Last drive', style: dText(DFs.title, weight: FontWeight.w600)),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        const Icon(LucideIcons.calendar, size: 13, color: DColors.muted2),
                        const SizedBox(width: 5),
                        Text(
                          '${formatDate(trip.createdAt)} · ${formatClock(trip.createdAt)}',
                          style: dText(DFs.sm, color: DColors.muted2),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    if (n == 0)
                      const DBadge.success('Nothing to review')
                    else
                      DBadge.warning('$n moment${n == 1 ? '' : 's'} to review'),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          DButton(label: 'See report', onPressed: onOpen),
        ],
      ),
    );
  }
}

/// Asks once whether frames may be sent for cloud review.
Future<void> askCloudConsent(BuildContext context) async {
  final answer = await showDSheet<bool>(
    context,
    dismissible: false,
    builder: (context) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const DSheetBody(
          icon: LucideIcons.cloudUpload,
          title: 'Review drives with Claude?',
          message:
              'DriveAssist can send still frames from the moments it flags, plus speed and g-force numbers, to our '
              'server, where Claude checks each moment and writes your feedback. Your full video stays on this device, '
              'and frames are not stored after the review.\n\n'
              'This early version does not blur faces or number plates yet. Without cloud review you still get '
              'on-device feedback on braking, acceleration and cornering.',
        ),
        DSheetFooter(
          primary: 'Allow cloud review',
          secondary: 'Not now',
          onPrimary: () => Navigator.pop(context, true),
          onSecondary: () => Navigator.pop(context, false),
        ),
      ],
    ),
  );
  AppSettings.instance.cloudReview = answer ?? false;
}
