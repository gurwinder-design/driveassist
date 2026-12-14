import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// User settings, kept in shared preferences.
class AppSettings extends ChangeNotifier {
  AppSettings._(this._prefs);

  static late final AppSettings instance;

  static Future<void> load() async {
    instance = AppSettings._(await SharedPreferences.getInstance());
  }

  final SharedPreferences _prefs;

  /// Set when building, e.g. `--dart-define=REVIEW_SERVER=https://api.example.com`.
  static const _builtInServer = String.fromEnvironment('REVIEW_SERVER');

  /// The built-in server if one was set; otherwise, in a browser, the site
  /// that served the app, and on Android the host machine as seen from the
  /// emulator (10.0.2.2).
  static String get defaultBackendUrl => _builtInServer.isNotEmpty
      ? _builtInServer
      : kIsWeb
      ? Uri.base.origin
      : 'http://10.0.2.2:8000';

  String get backendUrl => _prefs.getString('backend_url') ?? defaultBackendUrl;
  set backendUrl(String v) => _set(() => _prefs.setString('backend_url', v.trim()));

  /// Optional shared secret sent as X-App-Token to the backend.
  String get appToken => _prefs.getString('app_token') ?? '';
  set appToken(String v) => _set(() => _prefs.setString('app_token', v.trim()));

  /// Null until the user has answered the consent question.
  bool? get cloudReviewConsent => _prefs.getBool('cloud_review');
  bool get cloudReview => cloudReviewConsent ?? false;
  set cloudReview(bool v) => _set(() => _prefs.setBool('cloud_review', v));

  /// Seconds between sampled video segments sent for vision review.
  int get scanIntervalSec => _prefs.getInt('scan_interval') ?? 30;
  set scanIntervalSec(int v) => _set(() => _prefs.setInt('scan_interval', v));

  void _set(Future<bool> Function() write) {
    write();
    notifyListeners();
  }
}
