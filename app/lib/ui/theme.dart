import 'package:material_ui/material_ui.dart';

/// DriveAssist tokens: the Karwahi design language with a violet brand and a
/// sharp identity (square corners everywhere). Screens read colours from here,
/// never literal hex.
abstract final class DColors {
  /// Brand (--sf).
  static const sf = Color(0xFF6E44FF);

  /// Brand dark (--sfd): text on tint and filled buttons. White on it is 8.1:1.
  static const sfd = Color(0xFF4F2BD1);

  /// Brand tint (--sfl).
  static const sfl = Color(0xFFF1EDFF);

  /// Page background (--surface).
  static const surface = Color(0xFFF7F5FF);

  /// Card and field borders (--border): brand at 18%.
  static const border = Color(0x2E6E44FF);

  static const text = Color(0xFF151515);
  static const muted = Color(0xFF454545);
  static const muted2 = Color(0xFF666666);
  static const fieldBorder = Color(0xFFD5D5D5);
  static const track = Color(0xFFEEECF5);
  static const scrim = Color(0x731E0F5C);

  // Fixed semantic colours (not themed).
  static const error = Color(0xFFB91C1C);
  static const errorBg = Color(0xFFFEF2F2);
  static const success = Color(0xFF1B7A38);
  static const successBg = Color(0xFFEAF7EE);
  static const warning = Color(0xFFB45309);
  static const warningBg = Color(0xFFFFF7ED);
  static const neutral = Color(0xFF5F6368);
  static const neutralBg = Color(0xFFF1F3F4);
}

/// Type scale (Karwahi §2.2), Lexend 400/500/600.
abstract final class DFs {
  static const h1 = 24.0, h3 = 20.0, h4 = 18.0, title = 16.0;
  static const bodyLg = 15.0, body = 14.0, sm = 13.0, xs = 12.0, xxs = 11.0;
}

/// Motion tokens (ms): instant, fast, base, slow.
abstract final class DMotion {
  static const instant = Duration(milliseconds: 100);
  static const fast = Duration(milliseconds: 150);
  static const base = Duration(milliseconds: 220);
  static const slow = Duration(milliseconds: 320);
  static const easeOut = Curves.easeOutCubic;
}

/// Side margin for pages, lists and sheets.
const double kGutter = 16;

const _font = 'Lexend';

TextStyle dText(double size, {FontWeight weight = FontWeight.w400, Color color = DColors.text, double? height}) =>
    TextStyle(fontFamily: _font, fontSize: size, fontWeight: weight, color: color, height: height);

ThemeData buildTheme() {
  const sharp = RoundedRectangleBorder();
  final scheme = ColorScheme.fromSeed(seedColor: DColors.sf).copyWith(
    primary: DColors.sfd,
    onPrimary: Colors.white,
    surface: DColors.surface,
    onSurface: DColors.text,
    error: DColors.error,
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    fontFamily: _font,
    scaffoldBackgroundColor: DColors.surface,
    splashFactory: InkRipple.splashFactory,
    textTheme: const TextTheme().apply(fontFamily: _font, bodyColor: DColors.text, displayColor: DColors.text),
    progressIndicatorTheme: const ProgressIndicatorThemeData(color: DColors.sf, linearTrackColor: DColors.track),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: sharp,
      modalBarrierColor: DColors.scrim,
      showDragHandle: false,
    ),
    textSelectionTheme: const TextSelectionThemeData(cursorColor: DColors.sfd),
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {TargetPlatform.android: FadeForwardsPageTransitionsBuilder()},
    ),
  );
}
