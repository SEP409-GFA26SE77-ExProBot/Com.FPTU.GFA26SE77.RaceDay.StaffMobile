import 'package:flutter/material.dart';

class AppColors {
  static const Color primary = Color(0xFFFF5A1F);
  static const Color primaryLight = Color(0xFFFFF0E8);

  /// Orange for buttons and links: at least 4.5:1 with white, [background] and
  /// [primaryLight].
  static const Color primaryDark = Color(0xFFC2410C);

  static const Color background = Color(0xFFF3F3F3);
  static const Color surface = Colors.white;
  static const Color surfaceMuted = Color(0xFFFAFAFA);

  static const Color textPrimary = Color(0xFF1F2F2F);
  static const Color textSecondary = Color(0xFF4A5656);
  static const Color textMuted = Color(0xFF626C6C);
  static const Color textHint = Color(0xFF9AA3A3);

  static const Color border = Color(0xFFE4E4E4);

  /// Outline of inputs and outlined buttons: at least 3:1 with white and
  /// [background], so the control is visible outdoors.
  static const Color controlBorder = Color(0xFF7F8A8A);

  static const Color error = Color(0xFFB91C1C);
  static const Color errorBg = Color(0xFFFEF2F2);
  static const Color errorBorder = Color(0xFFFCA5A5);

  static const Color success = Color(0xFF166534);
  static const Color successBg = Color(0xFFE9F7E6);

  static const Color warning = Color(0xFF855600);
  static const Color warningBg = Color(0xFFFFF6DD);

  static const Color neutralBg = Color(0xFFF0F2F2);

  /// Category dots only; too light for text.
  static const Color dataAmber = Color(0xFFF7B428);
  static const Color dataBlue = Color(0xFF48B1FF);
  static const Color dataPink = Color(0xFFF03785);
  static const Color dataPurple = Color(0xFF7D4FCC);

  /// Opaque background for a status color, the same on a card and on the page.
  static Color tint(Color color) => switch (color) {
    success => successBg,
    warning => warningBg,
    error => errorBg,
    _ => neutralBg,
  };
}
