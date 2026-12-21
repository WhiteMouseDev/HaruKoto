import 'package:flutter/material.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../../../core/constants/colors.dart';
import '../../../../core/constants/sizes.dart';
import '../../../../core/services/haptic_service.dart';
import '../../../../core/settings/device_settings.dart';
import '../../../../core/theme/haru_typography.dart';
import '../../../../shared/widgets/app_sheet_handle.dart';
import '../../../../shared/widgets/haru_button_styles.dart';

const learningTextSizeTitle = '학습 글자 크기';

String learningTextSizeLabel(LearningTextSize size) => switch (size) {
      LearningTextSize.system => '기기 글자 크기와 동일',
      LearningTextSize.normal => '보통',
      LearningTextSize.large => '크게',
      LearningTextSize.extraLarge => '더 크게',
    };

class LearningTextSizeSheet extends StatefulWidget {
  const LearningTextSizeSheet({super.key, required this.initialSize});

  final LearningTextSize initialSize;

  @override
  State<LearningTextSizeSheet> createState() => _LearningTextSizeSheetState();
}

class _LearningTextSizeSheetState extends State<LearningTextSizeSheet> {
  late LearningTextSize _selectedSize = widget.initialSize;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final light = colors.brightness == Brightness.light;
    final foreground = light ? AppColors.redesignForeground : colors.onSurface;
    final muted =
        light ? AppColors.redesignMutedForeground : colors.onSurfaceVariant;
    final accent = light ? AppColors.brandPink : colors.primary;
    final outline = light ? AppColors.redesignOutline : colors.outline;
    final previewScaler = _selectedSize.textScaler(
      MediaQuery.textScalerOf(context),
    );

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
                learningTextSizeTitle,
                textAlign: TextAlign.center,
                style: HaruTypography.krTitle2.copyWith(color: foreground),
              ),
            ),
            const SizedBox(height: AppSizes.xs),
            Text(
              '단어, 문제, 보기, 해설을 읽기 편한 크기로 바꿔요.',
              textAlign: TextAlign.center,
              style: HaruTypography.krBody3.copyWith(color: muted),
            ),
            const SizedBox(height: AppSizes.md),
            DecoratedBox(
              decoration: BoxDecoration(
                color: light
                    ? AppColors.redesignSurface
                    : colors.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(AppSizes.gap),
              ),
              child: Padding(
                padding: const EdgeInsets.all(AppSizes.md),
                child: Column(
                  children: [
                    Text(
                      '미리보기',
                      style: HaruTypography.krBody3.copyWith(color: muted),
                    ),
                    const SizedBox(height: AppSizes.sm),
                    Text(
                      'にほんご',
                      locale: const Locale('ja'),
                      textAlign: TextAlign.center,
                      textScaler: previewScaler,
                      style: HaruTypography.jpBody3.copyWith(color: muted),
                    ),
                    Text(
                      '日本語',
                      locale: const Locale('ja'),
                      textAlign: TextAlign.center,
                      textScaler: previewScaler,
                      style: HaruTypography.jpBody3.copyWith(
                        color: foreground,
                        fontSize: 24,
                        fontWeight: FontWeight.w600,
                        height: 1.25,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: AppSizes.md),
            for (final size in LearningTextSize.values) ...[
              if (size != LearningTextSize.values.first)
                const SizedBox(height: AppSizes.sm),
              Semantics(
                inMutuallyExclusiveGroup: true,
                child: ListTile(
                  title: Text(
                    learningTextSizeLabel(size),
                    style: HaruTypography.krRegularButton.copyWith(
                      color: foreground,
                    ),
                  ),
                  trailing: SizedBox.square(
                    dimension: AppSizes.iconMd,
                    child: _selectedSize == size
                        ? Icon(
                            LucideIcons.check,
                            color: accent,
                            size: AppSizes.iconMd,
                          )
                        : null,
                  ),
                  selected: _selectedSize == size,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppSizes.gap),
                    side: BorderSide(
                      color: _selectedSize == size ? accent : outline,
                    ),
                  ),
                  onTap: () {
                    HapticService().selection();
                    setState(() => _selectedSize = size);
                  },
                ),
              ),
            ],
            const SizedBox(height: AppSizes.md),
            FilledButton(
              style: HaruButtonStyles.primary(
                context,
                size: HaruButtonSize.regular,
              ),
              onPressed: () {
                if (ModalRoute.of(context)?.isCurrent ?? false) {
                  Navigator.pop(context, _selectedSize);
                }
              },
              child: const Text('적용'),
            ),
          ],
        ),
      ),
    );
  }
}
