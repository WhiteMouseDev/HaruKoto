import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons/lucide_icons.dart';
import '../../../../core/constants/colors.dart';
import '../../../../core/constants/sizes.dart';
import '../../../../core/services/haptic_service.dart';
import '../../../../shared/widgets/app_card.dart';
import '../../../../shared/widgets/app_progress_bar.dart';
import '../../../../shared/widgets/app_skeleton.dart';
import '../../data/models/dashboard_model.dart';

class KanaCtaCard extends StatelessWidget {
  final KanaProgressData? kanaProgress;
  final bool isLoading;

  const KanaCtaCard({
    super.key,
    required this.kanaProgress,
    this.isLoading = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final data = kanaProgress;
    final totalLearned =
        data == null ? 0 : data.hiragana.learned + data.katakana.learned;
    final totalChars =
        data == null ? 0 : data.hiragana.total + data.katakana.total;
    final captionStyle = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
    );

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSizes.pageHorizontal),
      child: AppCard(
        onTap: () {
          HapticService().selection();
          context.go('/study/kana');
        },
        child: Row(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: AppColors.sakuraContainer,
                borderRadius: BorderRadius.circular(14),
              ),
              child: const Icon(
                LucideIcons.languages,
                color: AppColors.sakuraOn,
                size: 24,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '가나 문자 학습',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 4),
                  if (isLoading)
                    Semantics(
                      label: '가나 학습 기록을 불러오는 중',
                      child: Stack(
                        alignment: AlignmentDirectional.centerStart,
                        children: [
                          ExcludeSemantics(
                            child: Opacity(
                              opacity: 0,
                              child: Text('히라가나 · 가타카나', style: captionStyle),
                            ),
                          ),
                          const AppSkeletonBlock(width: 96, height: 10),
                        ],
                      ),
                    )
                  else
                    Text(
                      totalChars > 0
                          ? '$totalLearned/$totalChars 학습 완료'
                          : '히라가나 · 가타카나',
                      style: captionStyle,
                    ),
                  const SizedBox(height: 8),
                  if (totalChars > 0)
                    AppProgressBar(
                      value: totalLearned / totalChars,
                      backgroundColor: AppColors.sakuraTrack,
                    )
                  else if (isLoading)
                    const AppSkeletonBlock(height: AppSizes.progressHeight)
                  else
                    const SizedBox(height: AppSizes.progressHeight),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Icon(
              LucideIcons.chevronRight,
              color: theme.colorScheme.onSurface.withValues(alpha: 0.4),
            ),
          ],
        ),
      ),
    );
  }
}
