import 'package:flutter/material.dart';

import '../../../../core/constants/colors.dart';
import '../../../../core/constants/sizes.dart';
import '../../../../core/theme/text_theme.dart';
import '../../../../shared/widgets/app_skeleton.dart';
import '../../data/models/smart_preview_model.dart';

class TodayStudyDistributionBreakdown extends StatelessWidget {
  final SessionDistribution? distribution;
  final String? statusMessage;
  final String category;

  const TodayStudyDistributionBreakdown({
    super.key,
    required this.distribution,
    required this.category,
    this.statusMessage,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isLight = theme.brightness == Brightness.light;
    final subject = category == 'GRAMMAR' ? '문법' : '단어';

    final counts = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _DistItem(
          label: '새로운 $subject',
          count: distribution?.newCount,
          color: isLight ? AppColors.brandPink : theme.colorScheme.primary,
        ),
        const SizedBox(width: AppSizes.sm),
        _DistItem(label: '복습할 $subject', count: distribution?.review),
        const SizedBox(width: AppSizes.sm),
        _DistItem(label: '재도전 $subject', count: distribution?.retry),
      ],
    );
    final status = statusMessage;

    return Container(
      padding: const EdgeInsets.all(AppSizes.gap),
      decoration: BoxDecoration(
        color: isLight
            ? AppColors.redesignSurface
            : theme.colorScheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(AppSizes.radiusSm),
      ),
      child: status == null
          ? counts
          : Stack(
              alignment: Alignment.center,
              children: [
                ExcludeSemantics(child: Opacity(opacity: 0, child: counts)),
                Text(
                  status,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontFamily: redesignFontFamily,
                  ),
                ),
              ],
            ),
    );
  }
}

class _DistItem extends StatelessWidget {
  final String label;
  final int? count;
  final Color? color;

  const _DistItem({
    required this.label,
    required this.count,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isLight = theme.brightness == Brightness.light;

    final countStyle = theme.textTheme.titleMedium?.copyWith(
      fontFamily: redesignFontFamily,
      fontWeight: FontWeight.w700,
      color: color ?? (isLight ? AppColors.redesignForeground : null),
    );
    return Expanded(
      child: Column(
        children: [
          if (count case final value?)
            Text('$value개', textAlign: TextAlign.center, style: countStyle)
          else
            Semantics(
              label: '$label 수를 불러오는 중',
              child: Stack(
                alignment: Alignment.center,
                children: [
                  ExcludeSemantics(
                    child: Opacity(
                      opacity: 0,
                      child: Text('0개', style: countStyle),
                    ),
                  ),
                  const AppSkeletonBlock(width: 28, height: 14),
                ],
              ),
            ),
          const SizedBox(height: AppSizes.xs),
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              fontFamily: redesignFontFamily,
              color: isLight
                  ? AppColors.redesignMutedForeground
                  : theme.colorScheme.onSurfaceVariant,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}
