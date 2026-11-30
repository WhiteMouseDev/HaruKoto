import 'package:flutter/material.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../../../core/constants/colors.dart';
import '../../../../core/theme/haru_typography.dart';
import '../../../../shared/widgets/haru_button_styles.dart';

class LessonResultActions extends StatelessWidget {
  final VoidCallback onDone;
  final VoidCallback onRetry;

  const LessonResultActions({
    super.key,
    required this.onDone,
    required this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final foreground = theme.brightness == Brightness.light
        ? AppColors.redesignForeground
        : theme.colorScheme.onSurface;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FilledButton.icon(
          onPressed: onRetry,
          style: HaruButtonStyles.primary(
            context,
            size: HaruButtonSize.regular,
          ),
          icon: Image.asset(
            'assets/icons/figma-quiz-result-retry.png',
            width: 20,
            height: 20,
            excludeFromSemantics: true,
            errorBuilder: (_, __, ___) =>
                const Icon(LucideIcons.rotateCcw, size: 20),
          ),
          label: const Text('다시 풀기', textAlign: TextAlign.center),
        ),
        const SizedBox(height: 8),
        TextButton.icon(
          onPressed: onDone,
          style: TextButton.styleFrom(
            minimumSize: const Size(0, 48),
            foregroundColor: foreground,
            textStyle: HaruTypography.krRegularButton,
          ),
          icon: Image.asset(
            'assets/icons/home-nav-study.png',
            width: 16,
            height: 16,
            color: foreground,
            excludeFromSemantics: true,
            errorBuilder: (_, __, ___) =>
                const Icon(LucideIcons.bookOpen, size: 16),
          ),
          label: const Text('학습으로 돌아가기', textAlign: TextAlign.center),
        ),
      ],
    );
  }
}
