import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'screens/home_screen.dart';
import 'services/blob_store.dart';
import 'services/settings.dart';
import 'services/trip_store.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await BlobStore.init();
  await AppSettings.load();
  await TripStore.load();
  runApp(const DriveAssistApp());
}

bool get _desktopWeb =>
    kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.macOS ||
        defaultTargetPlatform == TargetPlatform.windows ||
        defaultTargetPlatform == TargetPlatform.linux);

class DriveAssistApp extends StatelessWidget {
  const DriveAssistApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'DriveAssist',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      themeMode: ThemeMode.light,
      home: const HomeScreen(),
      // In a wide desktop browser window, keep the phone layout in a centred
      // column. Phones, including phone browsers in landscape, use the full width.
      builder: (context, child) => LayoutBuilder(
        builder: (context, box) => !_desktopWeb || box.maxWidth <= 720
            ? child!
            : ColoredBox(
                color: DColors.track,
                child: Center(
                  child: Container(
                    width: 560,
                    decoration: const BoxDecoration(
                      color: DColors.surface,
                      border: Border.symmetric(vertical: BorderSide(color: DColors.border)),
                    ),
                    child: child,
                  ),
                ),
              ),
      ),
    );
  }
}
