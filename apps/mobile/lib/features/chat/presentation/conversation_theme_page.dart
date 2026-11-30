import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../../core/constants/colors.dart';
import '../../../core/constants/sizes.dart';
import '../../../core/theme/haru_typography.dart';
import '../data/models/conversation_journey_episode.dart';
import 'widgets/conversation_journey_elements.dart';

class ConversationThemePage extends StatelessWidget {
  const ConversationThemePage({
    super.key,
    required this.practicedCount,
    required this.totalCount,
    required this.onOpenTheme,
  });

  final int practicedCount;
  final int totalCount;
  final VoidCallback? onOpenTheme;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final light = colors.brightness == Brightness.light;
    final foreground = light ? AppColors.redesignForeground : colors.onSurface;
    final surface = light ? Colors.white : colors.surface;
    final outline = light ? AppColors.redesignOutline : colors.outlineVariant;
    final badge =
        light ? AppColors.redesignVocabulary : AppColors.sakuraContainer;
    final titleStyle = HaruTypography.krTitle2.copyWith(color: foreground);
    final openTheme = onOpenTheme;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: light ? SystemUiOverlayStyle.dark : SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: surface,
        body: SafeArea(
          minimum: const EdgeInsets.only(top: 50),
          child: Column(
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 56),
                child: Padding(
                  padding: const EdgeInsetsDirectional.only(
                    end: AppSizes.pageHorizontal,
                  ),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 52,
                        child: IconButton(
                          key: const ValueKey('conversation-theme-back'),
                          tooltip: MaterialLocalizations.of(context)
                              .backButtonTooltip,
                          alignment: AlignmentDirectional.centerEnd,
                          padding: const EdgeInsetsDirectional.only(
                            end: AppSizes.sm,
                          ),
                          onPressed: () => Navigator.maybePop(context),
                          icon: Icon(
                            LucideIcons.arrowLeft,
                            size: AppSizes.iconLg,
                            color: foreground,
                          ),
                        ),
                      ),
                      Expanded(
                        child: Semantics(
                          header: true,
                          namesRoute: true,
                          child: Text('회화 테마', style: titleStyle),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(
                    AppSizes.pageHorizontal,
                    AppSizes.xs,
                    AppSizes.pageHorizontal,
                    AppSizes.lg,
                  ),
                  children: [
                    Text(
                      openTheme == null ? '0개' : '1개',
                      style: HaruTypography.krBody3.copyWith(color: foreground),
                    ),
                    if (openTheme != null) ...[
                      const SizedBox(height: AppSizes.sm),
                      OutlinedButton(
                        key: const ValueKey(
                            'conversation-theme-tokyo-first-day'),
                        onPressed: openTheme,
                        style: OutlinedButton.styleFrom(
                          backgroundColor: surface,
                          foregroundColor: foreground,
                          side: BorderSide(color: outline),
                          padding: const EdgeInsets.all(AppSizes.md + 1),
                          shape: const RoundedRectangleBorder(
                            borderRadius: BorderRadius.all(
                              Radius.circular(AppSizes.gap),
                            ),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          spacing: AppSizes.sm,
                          children: [
                            Align(
                              alignment: AlignmentDirectional.centerStart,
                              child: DecoratedBox(
                                decoration: ShapeDecoration(
                                  color: badge,
                                  shape: const StadiumBorder(),
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: AppSizes.sm,
                                    vertical: 2,
                                  ),
                                  child: Text(
                                    '첫 말하기 연습',
                                    style: HaruTypography.krPillTab.copyWith(
                                      fontSize: 12,
                                      letterSpacing: -0.3,
                                      color: light
                                          ? Colors.white
                                          : AppColors.sakuraOn,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            Text(tokyoFirstDayTitle, style: titleStyle),
                            ConversationJourneyProgressSummary(
                              practicedCount: practicedCount,
                              totalCount: totalCount,
                              filled: true,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
