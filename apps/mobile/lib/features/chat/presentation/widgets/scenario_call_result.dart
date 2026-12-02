import 'package:flutter/material.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../../../core/constants/colors.dart';
import '../../../../core/constants/sizes.dart';
import '../../../../core/theme/haru_typography.dart';
import '../../../../shared/widgets/haru_button_styles.dart';

const scenarioCallResultPadding = EdgeInsets.fromLTRB(
  AppSizes.pageHorizontal,
  AppSizes.md,
  AppSizes.pageHorizontal,
  AppSizes.lg,
);

Color scenarioCallResultBackground(BuildContext context) =>
    Theme.of(context).brightness == Brightness.light
        ? AppColors.lightBackground
        : AppColors.darkBackground;

Color _resultOutline(BuildContext context) =>
    Theme.of(context).brightness == Brightness.light
        ? AppColors.redesignOutline
        : Theme.of(context).colorScheme.outline;

AppBar scenarioCallResultAppBar(
  BuildContext context, {
  required String title,
  bool showBack = true,
}) {
  final theme = Theme.of(context);
  final ink = theme.brightness == Brightness.light
      ? AppColors.redesignForeground
      : theme.colorScheme.onSurface;
  return AppBar(
    title: Text(title),
    titleTextStyle: HaruTypography.krTitle3.copyWith(
      color: ink,
      fontSize: 16,
      letterSpacing: -0.4,
    ),
    centerTitle: true,
    toolbarHeight: 54,
    backgroundColor: scenarioCallResultBackground(context),
    foregroundColor: ink,
    scrolledUnderElevation: 0,
    automaticallyImplyLeading: false,
    leading: showBack
        ? IconButton(
            tooltip: '뒤로 가기',
            onPressed: () => Navigator.of(context).maybePop(),
            icon: const Icon(LucideIcons.arrowLeft, size: AppSizes.iconSm),
          )
        : null,
    bottom: PreferredSize(
      preferredSize: const Size.fromHeight(1),
      child: Divider(height: 1, color: _resultOutline(context)),
    ),
  );
}

ButtonStyle scenarioCallResultPrimaryStyle(BuildContext context) =>
    HaruButtonStyles.primary(context, size: HaruButtonSize.regular).copyWith(
      backgroundColor: const WidgetStatePropertyAll(AppColors.primaryButton),
      foregroundColor: const WidgetStatePropertyAll(Colors.white),
    );

ButtonStyle scenarioCallResultSecondaryStyle(BuildContext context) {
  final theme = Theme.of(context);
  return OutlinedButton.styleFrom(
    minimumSize: const Size(0, AppSizes.buttonHeight),
    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
    textStyle: HaruTypography.krRegularButton,
    shape: const StadiumBorder(),
    side: BorderSide(color: _resultOutline(context)),
    foregroundColor: theme.brightness == Brightness.light
        ? AppColors.redesignForeground
        : theme.colorScheme.onSurface,
  );
}

class ScenarioCallResultStatus extends StatelessWidget {
  const ScenarioCallResultStatus({
    super.key,
    required this.title,
    required this.detail,
    required this.icon,
    this.waiting = false,
    this.announce = true,
  });

  final String title;
  final String detail;
  final IconData icon;
  final bool waiting;
  final bool announce;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final light = theme.brightness == Brightness.light;
    final ink =
        light ? AppColors.redesignForeground : theme.colorScheme.onSurface;
    final muted = light
        ? AppColors.redesignMutedForeground
        : theme.colorScheme.onSurfaceVariant;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: light ? AppColors.redesignSurface : AppColors.darkCard,
        border: Border.all(color: _resultOutline(context)),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSizes.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              liveRegion: announce,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: light
                          ? AppColors.sakuraTrack
                          : AppColors.brandPink.withValues(alpha: 0.18),
                      shape: BoxShape.circle,
                    ),
                    child: SizedBox.square(
                      dimension: 38,
                      child: Icon(
                        icon,
                        size: AppSizes.iconSm,
                        color: light
                            ? AppColors.sakuraOn
                            : AppColors.sakuraContainer,
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSizes.gap),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: HaruTypography.krTitle3.copyWith(color: ink),
                        ),
                        if (detail.isNotEmpty) ...[
                          const SizedBox(height: AppSizes.xs),
                          Text(
                            detail,
                            style:
                                HaruTypography.krBody3.copyWith(color: muted),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
            if (waiting) ...[
              const SizedBox(height: AppSizes.md),
              ExcludeSemantics(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(AppSizes.progressRadius),
                  child: LinearProgressIndicator(
                    minHeight: 4,
                    color: AppColors.brandPink,
                    backgroundColor: light
                        ? AppColors.redesignOutline
                        : theme.colorScheme.outline,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
