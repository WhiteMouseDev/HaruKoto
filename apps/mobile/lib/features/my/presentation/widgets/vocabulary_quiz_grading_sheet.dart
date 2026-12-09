import 'package:flutter/material.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../../../core/constants/colors.dart';
import '../../../../core/constants/sizes.dart';
import '../../../../core/services/haptic_service.dart';
import '../../../../core/settings/device_settings.dart';
import '../../../../core/theme/haru_typography.dart';
import '../../../../shared/widgets/app_sheet_handle.dart';

const vocabularyQuizGradingTitle = '단어 퀴즈 채점 방식';

String vocabularyQuizGradingModeLabel(VocabularyQuizGradingMode mode) =>
    switch (mode) {
      VocabularyQuizGradingMode.confirm => '확인 후 채점',
      VocabularyQuizGradingMode.immediate => '선택 즉시 채점',
    };

class VocabularyQuizGradingSheet extends StatelessWidget {
  const VocabularyQuizGradingSheet({super.key, required this.currentMode});

  final VocabularyQuizGradingMode currentMode;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final light = colors.brightness == Brightness.light;
    final foreground = light ? AppColors.redesignForeground : colors.onSurface;
    final muted =
        light ? AppColors.redesignMutedForeground : colors.onSurfaceVariant;
    final accent = light ? AppColors.brandPink : colors.primary;
    final outline = light ? AppColors.redesignOutline : colors.outline;
    final detailStyle = HaruTypography.krBody3.copyWith(color: muted);

    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          AppSizes.pageHorizontal,
          AppSizes.pageHorizontal,
          AppSizes.pageHorizontal,
          AppSizes.lg,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const AppSheetHandle.compact(),
            const SizedBox(height: AppSizes.pageHorizontal),
            Semantics(
              header: true,
              child: Text(
                vocabularyQuizGradingTitle,
                textAlign: TextAlign.center,
                style: HaruTypography.krTitle2.copyWith(color: foreground),
              ),
            ),
            const SizedBox(height: AppSizes.xs),
            Text(
              '퀴즈 탭의 일반 단어 4지선다에 적용돼요.',
              textAlign: TextAlign.center,
              style: detailStyle,
            ),
            const SizedBox(height: AppSizes.md),
            for (final mode in VocabularyQuizGradingMode.values) ...[
              if (mode != VocabularyQuizGradingMode.values.first)
                const SizedBox(height: AppSizes.sm),
              Semantics(
                inMutuallyExclusiveGroup: true,
                child: ListTile(
                  title: Text(
                    vocabularyQuizGradingModeLabel(mode),
                    style: HaruTypography.krRegularButton.copyWith(
                      color: foreground,
                    ),
                  ),
                  subtitle: Text(
                    switch (mode) {
                      VocabularyQuizGradingMode.confirm =>
                        '정답 확인을 누르기 전에는 답을 바꿀 수 있어요.',
                      VocabularyQuizGradingMode.immediate => '보기를 누르면 답이 확정돼요.',
                    },
                    style: detailStyle,
                  ),
                  trailing: SizedBox.square(
                    dimension: AppSizes.iconMd,
                    child: mode == currentMode
                        ? Icon(
                            LucideIcons.check,
                            color: accent,
                            size: AppSizes.iconMd,
                          )
                        : null,
                  ),
                  selected: mode == currentMode,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppSizes.gap),
                    side: BorderSide(
                      color: mode == currentMode ? accent : outline,
                    ),
                  ),
                  onTap: () {
                    if (ModalRoute.of(context)?.isCurrent ?? false) {
                      HapticService().selection();
                      Navigator.pop(context, mode);
                    }
                  },
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
