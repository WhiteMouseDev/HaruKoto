import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../../../core/constants/colors.dart';
import '../../../../core/constants/sizes.dart';
import '../../../../core/theme/haru_typography.dart';
import '../../../../core/theme/text_theme.dart';
import '../../../../shared/widgets/app_card.dart';
import '../../../../shared/widgets/haru_button_styles.dart';
import '../../data/models/conversation_journey_episode.dart';
import '../../data/models/scenario_model.dart';
import 'conversation_journey_elements.dart';
import 'conversation_journey_scene.dart';

const conversationJourneyDescriptionStyle = TextStyle(
  fontFamily: redesignFontFamily,
  fontSize: 14,
  fontWeight: FontWeight.w400,
  height: 1.5,
  letterSpacing: -0.35,
);

double conversationJourneyTextHeight(
  BuildContext context,
  String text,
  TextStyle style,
  double width,
) {
  final painter = TextPainter(
    text: TextSpan(
      text: text,
      style: DefaultTextStyle.of(context).style.merge(style),
    ),
    textDirection: Directionality.of(context),
    textScaler: MediaQuery.textScalerOf(context),
    locale: Localizations.maybeLocaleOf(context),
  )..layout(maxWidth: width);
  final height = painter.height;
  painter.dispose();
  return height;
}

class ConversationJourneyCard extends StatelessWidget {
  const ConversationJourneyCard({
    super.key,
    required this.episode,
    required this.scenario,
    required this.practicedCount,
    required this.totalCount,
    required this.isRecommendedPracticed,
    required this.onPrepare,
    required this.onViewThemes,
    required this.onViewAll,
    this.onRetryRefresh,
  });

  final ConversationJourneyEpisode episode;
  final ScenarioModel scenario;
  final int practicedCount;
  final int totalCount;
  final bool isRecommendedPracticed;
  final VoidCallback onPrepare;
  final VoidCallback onViewThemes;
  final VoidCallback onViewAll;
  final VoidCallback? onRetryRefresh;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final light = theme.brightness == Brightness.light;
    final foreground = light ? AppColors.redesignForeground : colors.onSurface;
    final muted = light ? const Color(0xFF505050) : colors.onSurfaceVariant;
    final outline = light ? AppColors.redesignOutline : colors.outlineVariant;
    final accent =
        light ? AppColors.redesignVocabulary : AppColors.sakuraContainer;
    final recommendation = switch (practicedCount) {
      0 => '첫 말하기 연습',
      _ when practicedCount == totalCount => '다시 말하기',
      _ => '이어서 말하기',
    };
    final description = episode.descriptionWithFallback(scenario.description);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Stack(
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DecoratedBox(
                  decoration: ShapeDecoration(
                    color: accent,
                    shape: const StadiumBorder(),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: AppSizes.sm, vertical: 2),
                    child: Text(
                      recommendation,
                      textAlign: TextAlign.start,
                      style: HaruTypography.krPillTab.copyWith(
                        fontSize: 12,
                        letterSpacing: -0.3,
                        color: light ? Colors.white : AppColors.sakuraOn,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: AppSizes.sm),
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 48),
                  child: Semantics(
                    header: true,
                    child: Text(
                      tokyoFirstDayTitle,
                      textAlign: TextAlign.start,
                      style:
                          HaruTypography.krTitle2.copyWith(color: foreground),
                    ),
                  ),
                ),
              ],
            ),
            PositionedDirectional(
              end: 0,
              bottom: 0,
              child: ConversationThemeMenuButton(onPressed: onViewThemes),
            ),
          ],
        ),
        const SizedBox(height: AppSizes.sm),
        ConversationJourneyProgressSummary(
          practicedCount: practicedCount,
          totalCount: totalCount,
          filled: true,
        ),
        const SizedBox(height: AppSizes.gap),
        ClipRRect(
          borderRadius: BorderRadius.circular(AppSizes.gap),
          child: ConversationJourneyScene(
            episodeNumber: episode.number,
            height: ConversationJourneyScene.hubHeight,
          ),
        ),
        const SizedBox(height: 40),
        Semantics(
          header: true,
          child: Text(
            '추천 회화',
            style: HaruTypography.krTitle3.copyWith(
              fontSize: 16,
              letterSpacing: -0.4,
              color: foreground,
            ),
          ),
        ),
        const SizedBox(height: AppSizes.gap),
        AppCard.compactSurface(
          padding: const EdgeInsets.fromLTRB(
            AppSizes.md,
            AppSizes.md,
            AppSizes.md,
            AppSizes.md - HaruButtonStyles.compactHitInset,
          ),
          darkSurface: colors.surfaceContainerHigh,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ConversationJourneyEpisodeNumber(
                    number: episode.number,
                    isPracticed: isRecommendedPracticed,
                  ),
                  const SizedBox(width: AppSizes.gap),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: ConversationJourneyEpisodeMeta(
                        episode: episode,
                        scenario: scenario,
                        isPracticed: isRecommendedPracticed,
                        alignment: WrapAlignment.end,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSizes.sm),
              Semantics(
                header: true,
                child: LayoutBuilder(
                  builder: (context, constraints) => ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: conversationJourneyTextHeight(
                        context,
                        tokyoFirstDayEpisodes.first.title,
                        HaruTypography.krTitle3,
                        constraints.maxWidth,
                      ),
                    ),
                    child: Text(
                      episode.title,
                      style:
                          HaruTypography.krTitle3.copyWith(color: foreground),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: AppSizes.xs),
              LayoutBuilder(
                builder: (context, constraints) => ConstrainedBox(
                  constraints: BoxConstraints(
                    minHeight: conversationJourneyTextHeight(
                      context,
                      tokyoFirstDayEpisodes.first.hubDescription!,
                      conversationJourneyDescriptionStyle,
                      constraints.maxWidth,
                    ),
                  ),
                  child: Text(
                    description,
                    style: conversationJourneyDescriptionStyle.copyWith(
                      color: muted,
                    ),
                  ),
                ),
              ),
              const SizedBox(
                  height: AppSizes.md - HaruButtonStyles.compactHitInset),
              FilledButton(
                onPressed: onPrepare,
                style: HaruButtonStyles.primary(context),
                child: const Text('연습 시작'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 2),
        OutlinedButton(
          onPressed: onViewAll,
          style: OutlinedButton.styleFrom(
            foregroundColor: foreground,
            side: BorderSide(color: outline),
            minimumSize: const Size(0, 36),
            tapTargetSize: MaterialTapTargetSize.padded,
            visualDensity: VisualDensity.standard,
            textStyle: HaruTypography.krPillTab,
            padding: const EdgeInsets.fromLTRB(16, 5, 16, 7),
            shape: const StadiumBorder(),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Flexible(
                  child: Text('여정 전체 보기', textAlign: TextAlign.center)),
              const SizedBox(width: AppSizes.sm),
              Icon(
                LucideIcons.chevronRight,
                size: 16,
                color: light ? AppColors.redesignStrong : foreground,
              ),
            ],
          ),
        ),
        ConversationJourneyRefreshStatus(onRetry: onRetryRefresh),
      ],
    );
  }
}

/// Reserves the same footer for loading, ready and a failed background refresh.
class ConversationJourneyRefreshStatus extends StatelessWidget {
  const ConversationJourneyRefreshStatus({super.key, this.onRetry});

  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => Visibility(
        visible: onRetry != null,
        maintainSize: true,
        maintainState: true,
        maintainAnimation: true,
        child: TextButton(
          key: const ValueKey('conversation-journey-refresh-retry'),
          onPressed: onRetry,
          child: const Text(
            '최신 추천 확인 실패 · 다시 시도',
            textAlign: TextAlign.center,
          ),
        ),
      );
}

class ConversationThemeMenuButton extends StatelessWidget {
  const ConversationThemeMenuButton({super.key, required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final light = colors.brightness == Brightness.light;
    return IconButton(
      key: const ValueKey('conversation-theme-menu'),
      tooltip: '회화 테마',
      onPressed: onPressed,
      constraints: const BoxConstraints.tightFor(width: 48, height: 48),
      padding: EdgeInsets.zero,
      alignment: AlignmentDirectional.bottomEnd,
      icon: Container(
        width: 34,
        height: 28,
        alignment: Alignment.center,
        decoration: ShapeDecoration(
          color: light ? Colors.white : colors.surface,
          shape: StadiumBorder(
            side: BorderSide(
              color: light ? const Color(0xFFD5D5D8) : colors.outlineVariant,
            ),
          ),
        ),
        child: SvgPicture.asset(
          'assets/icons/figma-conversation-theme-menu.svg',
          width: 16,
          height: 16,
          colorFilter: light
              ? null
              : ColorFilter.mode(colors.onSurface, BlendMode.srcIn),
        ),
      ),
    );
  }
}
