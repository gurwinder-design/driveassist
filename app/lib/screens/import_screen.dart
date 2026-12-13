import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../models/trip.dart';
import '../services/video_import.dart';
import '../ui/kit.dart';
import '../ui/theme.dart';
import 'analysis_screen.dart';

class ImportScreen extends StatefulWidget {
  const ImportScreen({super.key});

  @override
  State<ImportScreen> createState() => _ImportScreenState();
}

class _ImportScreenState extends State<ImportScreen> {
  String? _progress;
  double? _fraction;

  Future<void> _import(TripSource source) async {
    final files = await VideoImporter.pick();
    if (files.isEmpty || !mounted) return;
    setState(() {
      _progress = 'Copying ${files.length} file${files.length == 1 ? '' : 's'}…';
      _fraction = 0;
    });
    try {
      final trip = await VideoImporter.createTrip(
        files,
        source,
        onProgress: (done, total) {
          if (mounted) {
            setState(() {
              _progress = 'Copying file $done of $total…';
              _fraction = done / total;
            });
          }
        },
      );
      if (!mounted) return;
      await Navigator.of(context)
          .pushReplacement(MaterialPageRoute<void>(builder: (_) => AnalysisScreen(tripId: trip.id)));
    } catch (e) {
      if (!mounted) return;
      setState(() => _progress = null);
      toast(context, "Couldn't import the video: $e");
    }
  }

  @override
  Widget build(BuildContext context) {
    final progress = _progress;
    return DPage(
      title: 'Import a drive',
      children: [
        if (progress != null)
          DCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(progress, style: dText(DFs.title, weight: FontWeight.w600)),
                const SizedBox(height: 12),
                DBar8(value: _fraction ?? 0),
                const DHelp('Keep this screen open until the copy finishes.', top: 10),
              ],
            ),
          )
        else ...[
          Text(
            'Use a forward-facing video. MP4 or MOV, 720p or higher.',
            style: dText(DFs.body, color: DColors.muted2, height: 1.45),
          ),
          const SizedBox(height: 14),
          DRow(
            leading: const DWell(icon: LucideIcons.camera),
            title: 'Camera or phone video',
            sub: 'A clip from your gallery, Files, a GoPro or another phone.',
            onTap: () => _import(TripSource.camera),
          ),
          const SizedBox(height: 10),
          DRow(
            leading: const DWell(icon: LucideIcons.cctv),
            title: 'Dashcam footage',
            sub: "Copy the files from the dashcam's card, then select every file of the drive. They are joined in name order.",
            onTap: () => _import(TripSource.dashcam),
          ),
          const DHelp(
            'Imported videos have no motion-sensor data, so the analysis relies on cloud review of video frames.',
            top: 14,
          ),
        ],
      ],
    );
  }
}
