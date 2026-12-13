import 'package:material_ui/material_ui.dart';

import 'screens/home_screen.dart';
import 'services/settings.dart';
import 'services/trip_store.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AppSettings.load();
  await TripStore.load();
  runApp(const DriveAssistApp());
}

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
    );
  }
}
