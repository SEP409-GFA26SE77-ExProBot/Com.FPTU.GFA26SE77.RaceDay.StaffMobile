import 'dart:math' as math;
import 'dart:ui';
import 'package:flutter_test/flutter_test.dart';
import 'package:staff_mobile/core/constants/app_colors.dart';

double contrast(Color a, Color b) {
  final (x, y) = (a.computeLuminance(), b.computeLuminance());
  return (math.max(x, y) + 0.05) / (math.min(x, y) + 0.05);
}

void main() {
  const page = [AppColors.surface, AppColors.background];
  // WCAG AA: 4.5 cho chữ, 3 cho viền của ô nhập và nút.
  for (final (name, color, backgrounds, minimum) in [
    ('textPrimary', AppColors.textPrimary, page, 4.5),
    ('textSecondary', AppColors.textSecondary, page, 4.5),
    ('textMuted', AppColors.textMuted, page, 4.5),
    ('success', AppColors.success, page, 4.5),
    ('warning', AppColors.warning, page, 4.5),
    ('error', AppColors.error, page, 4.5),
    (
      'primaryDark',
      AppColors.primaryDark,
      [
        ...page,
        AppColors.primaryLight,
        AppColors.warningBg,
        AppColors.errorBg,
      ],
      4.5,
    ),
    ('controlBorder', AppColors.controlBorder, page, 3.0),
  ]) {
    test('$name is readable', () {
      for (final background in [
        ...backgrounds,
        if (minimum == 4.5 && name != 'primaryDark') AppColors.tint(color),
      ]) {
        expect(
          contrast(color, background),
          greaterThanOrEqualTo(minimum),
          reason: '$name on $background',
        );
      }
    });
  }
}
