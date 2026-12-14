import 'package:flutter/foundation.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../services/review_client.dart';
import '../services/settings.dart';
import '../ui/kit.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  static const _intervals = [15, 30, 60, 0];

  final _settings = AppSettings.instance;
  late final _url = TextEditingController(text: _settings.backendUrl);
  late final _token = TextEditingController(text: _settings.appToken);
  bool _testing = false;

  Future<void> _test() async {
    _settings
      ..backendUrl = _url.text
      ..appToken = _token.text;
    setState(() => _testing = true);
    final ok = await ReviewClient(baseUrl: _settings.backendUrl).health();
    if (!mounted) return;
    setState(() => _testing = false);
    toast(context, ok ? 'Connected to the review server' : "Couldn't reach ${_settings.backendUrl}");
  }

  @override
  void dispose() {
    _url.dispose();
    _token.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _settings,
      builder: (context, _) {
        final interval = _settings.scanIntervalSec;
        return DPage(
          title: 'Settings',
          children: [
            DCheckCard(
              title: 'Review drives with Claude',
              sub:
                  'Sends still frames of flagged moments and sampled video to the review server. '
                  'Full videos stay on this device, and frames are not stored.',
              value: _settings.cloudReview,
              onChanged: (v) => _settings.cloudReview = v,
            ),
            const DLabel('Scan the road every'),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final s in _intervals)
                  DChip(
                    label: s == 0 ? 'Off' : '$s s',
                    selected: interval == s || (s == 30 && !_intervals.contains(interval)),
                    onTap: () => _settings.scanIntervalSec = s,
                  ),
              ],
            ),
            DHelp(
              interval == 0
                  ? 'Only the moments the sensors flag are reviewed. Imported videos have no sensor data, so they need scanning.'
                  : 'One 3-second sample every $interval seconds, at most 30 a drive. Shorter gaps catch more but take longer to review.',
            ),
            const DLabel('Server address', top: 20),
            DField(controller: _url, keyboardType: TextInputType.url, onChanged: (v) => _settings.backendUrl = v),
            DHelp(
              kIsWeb ? 'The DriveAssist review server. It must use https when this site does.' : "Android emulator: http://10.0.2.2:8000. On a phone, use your computer's address on the same Wi-Fi.",
            ),
            const DLabel('App token'),
            DField(controller: _token, obscure: true, onChanged: (v) => _settings.appToken = v),
            const DHelp('Only needed if your server asks for one (APP_TOKEN).'),
            const SizedBox(height: 18),
            Align(
              alignment: Alignment.centerLeft,
              child: DButton(
                label: _testing ? 'Checking…' : 'Test connection',
                icon: LucideIcons.plug,
                busy: _testing,
                expand: false,
                onPressed: _test,
              ),
            ),
          ],
        );
      },
    );
  }
}
