import 'package:flutter/material.dart';

import '../../../../core/constants/colors.dart';
import '../../../../core/constants/sizes.dart';
import '../../../../core/theme/haru_typography.dart';
import '../../../../shared/widgets/app_skeleton.dart';
import '../../data/models/smart_preview_model.dart';

class TodayStudyProgressSummary extends StatelessWidget {
  final OverallProgress? progress;
  final bool isLoading;
  final String jlptLevel;
  final String category;

  const TodayStudyProgressSummary({
    super.key,
    required this.progress,
    required this.jlptLevel,
    required this.category,
    this.isLoading = false,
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
    final countStyle = rowStyle.copyWith(
      fontWeight: FontWeight.w500,
      color:
          isLight ? AppColors.redesignForeground : theme.colorScheme.onSurface,
    );
    final data = progress;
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
          if (isLoading)
            Semantics(
              label: '학습 현황을 불러오는 중',
              child: const AppSkeletonBlock(width: 52, height: 12),
            )
          else
            Text(
              data != null && data.total > 0
                  ? '${data.studied} / ${data.total}개'
                  : '—',
              style: countStyle,
            ),
        ],
      ),
    );
  }
}
