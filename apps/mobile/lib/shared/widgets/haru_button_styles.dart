import 'package:flutter/material.dart';

import '../../core/constants/colors.dart';
import '../../core/constants/sizes.dart';
import '../../core/theme/haru_typography.dart';

enum HaruButtonSize { compact, regular }

abstract final class HaruButtonStyles {
  static const _compactHeight = 42.0;
  static const compactHitInset =
      (kMinInteractiveDimension - _compactHeight) / 2;

  static WidgetStateProperty<Color?> pressOverlay(Color ink) =>
      WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.disabled)) return Colors.transparent;
        if (states.contains(WidgetState.pressed)) {
          return ink.withValues(alpha: 0.10);
        }
        if (states.contains(WidgetState.focused)) {
          return ink.withValues(alpha: 0.14);
        }
        if (states.contains(WidgetState.hovered)) {
          return ink.withValues(alpha: 0.05);
        }
        return Colors.transparent;
      });

  static ButtonStyle primary(
    BuildContext context, {
    HaruButtonSize size = HaruButtonSize.compact,
  }) {
    final theme = Theme.of(context);
    final light = theme.brightness == Brightness.light;
    final compact = size == HaruButtonSize.compact;
    final verticalPadding = compact ? AppSizes.sm : AppSizes.gap;

    return FilledButton.styleFrom(
      backgroundColor: light ? AppColors.brandPink : null,
      foregroundColor: light ? Colors.white : null,
      disabledBackgroundColor: light ? AppColors.redesignControl : null,
      disabledForegroundColor: light ? const Color(0xFF999999) : null,
      minimumSize: Size(0, compact ? _compactHeight : AppSizes.buttonHeight),
      tapTargetSize: MaterialTapTargetSize.padded,
      visualDensity: VisualDensity.standard,
      // Align the visible Pretendard glyphs with the Figma capsule center.
      padding: EdgeInsets.fromLTRB(
        20,
        verticalPadding - 1,
        20,
        verticalPadding + 1,
      ),
      shape: const StadiumBorder(),
      textStyle: compact
          ? HaruTypography.krCompactButton
          : HaruTypography.krRegularButton,
    ).copyWith(
      splashFactory: NoSplash.splashFactory,
      overlayColor: pressOverlay(
        light ? AppColors.sakuraOn : theme.colorScheme.onPrimary,
      ),
    );
  }

  static ButtonStyle pillTab(
    BuildContext context, {
    required bool selected,
    required double minimumWidth,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final light = theme.brightness == Brightness.light;
    final selectedSurface = light ? AppColors.redesignStrong : colors.onSurface;
    final unselectedSurface =
        light ? AppColors.redesignControl : colors.surfaceContainerHigh;
    final selectedLabel = light ? Colors.white : colors.surface;
    final unselectedLabel =
        light ? AppColors.redesignForeground : colors.onSurfaceVariant;

    return TextButton.styleFrom(
      backgroundColor: selected ? selectedSurface : unselectedSurface,
      foregroundColor: selected ? selectedLabel : unselectedLabel,
      minimumSize: Size(minimumWidth, AppSizes.chipHeight),
      tapTargetSize: MaterialTapTargetSize.padded,
      visualDensity: VisualDensity.standard,
      // Align Pretendard glyphs to the capsule's optical center.
      padding: const EdgeInsets.fromLTRB(12, 5, 12, 7),
      textStyle: HaruTypography.krPillTab,
      shape: const StadiumBorder(),
    ).copyWith(
      splashFactory: NoSplash.splashFactory,
      overlayColor: pressOverlay(selected ? selectedLabel : unselectedLabel),
    );
  }
}
