import 'package:flutter/material.dart';

import '../../../../core/constants/colors.dart';
import '../../../../core/constants/sizes.dart';
import '../../../../core/theme/haru_typography.dart';
import '../../data/models/smart_preview_model.dart';

class TodayStudyProgressSummary extends StatelessWidget {
  final OverallProgress progress;
  final String jlptLevel;
  final String category;

  const TodayStudyProgressSummary({
    super.key,
    required this.progress,
    required this.jlptLevel,
    required this.category,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isLight = theme.brightness == Brightness.light;
    final subject = category == 'GRAMMAR' ? '문법' : '단어';
    final rowStyle = HaruTypography.krBody3.copyWith(
      fontSize: 12,
      letterSpacing: -0.3,
    );
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSizes.gap,
        vertical: 6,
      ),
      decoration: BoxDecoration(
        border: Border.all(
          color:
              isLight ? AppColors.redesignOutline : theme.colorScheme.outline,
        ),
        borderRadius: BorderRadius.circular(AppSizes.radiusSm),
      ),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 20,
        runSpacing: AppSizes.xs,
        children: [
          Text(
            '$jlptLevel $subject 학습 현황',
            style: rowStyle.copyWith(
              color: isLight
                  ? const Color(0xFF505050)
                  : theme.colorScheme.onSurfaceVariant,
            ),
          ),
          Text(
            '${progress.studied} / ${progress.total}개',
            style: rowStyle.copyWith(
              fontWeight: FontWeight.w500,
              color: isLight
                  ? AppColors.redesignForeground
                  : theme.colorScheme.onSurface,
            ),
          ),
        ],
      ),
    );
  }
}
