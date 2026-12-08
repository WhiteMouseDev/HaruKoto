import 'package:flutter/material.dart';

import '../../../../core/constants/colors.dart';
import '../../../../core/constants/sizes.dart';
import '../../../../core/theme/haru_typography.dart';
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
          qualifier: '새로운',
          subject: subject,
          count: distribution?.newCount,
          color: isLight ? AppColors.brandPink : theme.colorScheme.primary,
        ),
        const SizedBox(width: AppSizes.sm),
        _DistItem(
          qualifier: '복습할',
          subject: subject,
          count: distribution?.review,
        ),
        const SizedBox(width: AppSizes.sm),
        _DistItem(
          qualifier: '재도전',
          subject: subject,
          count: distribution?.retry,
        ),
      ],
    );
    final status = statusMessage;

    return Container(
      constraints: const BoxConstraints(minHeight: 77),
      alignment: Alignment.center,
      padding: const EdgeInsets.all(AppSizes.gap),
      decoration: BoxDecoration(
        color: isLight
            ? AppColors.redesignSurface
            : theme.colorScheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(12),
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
  final String qualifier;
  final String subject;
  final int? count;
  final Color? color;

  const _DistItem({
    required this.qualifier,
    required this.subject,
    required this.count,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isLight = theme.brightness == Brightness.light;

    final foreground =
        isLight ? AppColors.redesignForeground : theme.colorScheme.onSurface;
    final label = '$qualifier $subject';
    final captionStyle = theme.textTheme.labelSmall?.copyWith(
      fontFamily: redesignFontFamily,
      fontSize: 12,
      fontWeight: FontWeight.w400,
      height: 1.5,
      letterSpacing: -0.3,
      color: isLight
          ? const Color(0xFF767676)
          : theme.colorScheme.onSurfaceVariant,
    );

    Widget countText(int value) => Text.rich(
          TextSpan(
            text: '$value',
            children: [
              TextSpan(
                text: '개',
                style: HaruTypography.krBody3.copyWith(color: foreground),
              ),
            ],
          ),
          textAlign: TextAlign.center,
          style: HaruTypography.krTitle3.copyWith(color: color ?? foreground),
        );
    return Expanded(
      child: Column(
        children: [
          if (count case final value?)
            countText(value)
          else
            Semantics(
              label: '$label 수를 불러오는 중',
              child: Stack(
                alignment: Alignment.center,
                children: [
                  ExcludeSemantics(
                    child: Opacity(
                      opacity: 0,
                      child: countText(0),
                    ),
                  ),
                  const AppSkeletonBlock(width: 28, height: 14),
                ],
              ),
            ),
          const SizedBox(height: 2),
          LayoutBuilder(
            builder: (context, constraints) {
              final style =
                  DefaultTextStyle.of(context).style.merge(captionStyle);
              final painter = TextPainter(
                text: TextSpan(
                  text: label,
                  style: MediaQuery.boldTextOf(context)
                      ? style.copyWith(fontWeight: FontWeight.bold)
                      : style,
                ),
                textDirection: Directionality.of(context),
                textScaler: MediaQuery.textScalerOf(context),
                locale: Localizations.maybeLocaleOf(context),
              )..layout();
              final fitsOnOneLine = painter.width <= constraints.maxWidth;
              painter.dispose();
              return Text(
                fitsOnOneLine ? label : '$qualifier\n$subject',
                semanticsLabel: label,
                style: captionStyle,
                textAlign: TextAlign.center,
              );
            },
          ),
        ],
      ),
    );
  }
}
