import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../../core/constants/colors.dart';
import '../../../core/constants/sizes.dart';
import '../../../core/theme/haru_typography.dart';
import '../../../shared/widgets/app_card.dart';
import '../data/models/conversation_journey_episode.dart';
import '../data/models/scenario_model.dart';
import 'widgets/conversation_journey_elements.dart';

class ConversationJourneyPage extends StatelessWidget {
  const ConversationJourneyPage({
    super.key,
    required this.episodes,
    required this.scenarios,
    required this.practicedIds,
    required this.recommendedId,
  });

  final List<ConversationJourneyEpisode> episodes;
  final Map<String, ScenarioModel> scenarios;
  final Set<String> practicedIds;
  final String recommendedId;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final light = theme.brightness == Brightness.light;
    final foreground = light ? AppColors.redesignForeground : colors.onSurface;
    final practicedCount = episodes
        .where((episode) => practicedIds.contains(episode.scenarioId))
        .length;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: light ? SystemUiOverlayStyle.dark : SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: light ? AppColors.lightBackground : colors.surface,
        body: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 10, 20, 0),
                child: Row(
                  children: [
                    IconButton(
                      tooltip: '뒤로',
                      onPressed: () => Navigator.maybePop(context),
                      icon: const Icon(LucideIcons.arrowLeft, size: 24),
                      style: IconButton.styleFrom(
                        foregroundColor: foreground,
                        minimumSize:
                            const Size.square(kMinInteractiveDimension),
                        visualDensity: VisualDensity.standard,
                        padding: const EdgeInsets.only(left: 8),
                      ),
                    ),
                    Expanded(
                      child: Semantics(
                        header: true,
                        child: Text(
                          tokyoFirstDayTitle,
                          style: HaruTypography.krTitle2.copyWith(
                            color: foreground,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(
                    AppSizes.pageHorizontal,
                    AppSizes.sm,
                    AppSizes.pageHorizontal,
                    AppSizes.lg,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ConversationJourneyProgressSummary(
                        practicedCount: practicedCount,
                        totalCount: episodes.length,
                      ),
                      for (final episode in episodes) ...[
                        const SizedBox(height: AppSizes.gap),
                        _JourneyEpisodeCard(
                          key: ValueKey('journey-card-${episode.scenarioId}'),
                          episode: episode,
                          scenario: scenarios[episode.scenarioId],
                          isPracticed:
                              practicedIds.contains(episode.scenarioId),
                          isRecommended: episode.scenarioId == recommendedId,
                          onSelect: () => Navigator.of(context).pop(episode),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _JourneyEpisodeCard extends StatelessWidget {
  const _JourneyEpisodeCard({
    super.key,
    required this.episode,
    required this.scenario,
    required this.isPracticed,
    required this.isRecommended,
    required this.onSelect,
  });

  static const _startButtonHeight = 28.0;
  static const _startButtonHitInset =
      (kMinInteractiveDimension - _startButtonHeight) / 2;

  final ConversationJourneyEpisode episode;
  final ScenarioModel? scenario;
  final bool isPracticed;
  final bool isRecommended;
  final VoidCallback onSelect;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final light = theme.brightness == Brightness.light;
    final foreground = light ? AppColors.redesignForeground : colors.onSurface;
    final muted = light ? const Color(0xFF505050) : colors.onSurfaceVariant;
    final outline = light ? AppColors.redesignOutline : colors.outlineVariant;
    final description = episode.descriptionWithFallback(scenario?.description);
    final titleStyle = HaruTypography.krTitle3.copyWith(color: foreground);
    final descriptionStyle = HaruTypography.krBody3.copyWith(
      color: muted,
      fontSize: 14,
      letterSpacing: -0.35,
    );

    return AppCard.compactSurface(
      padding: const EdgeInsets.fromLTRB(
        AppSizes.md,
        AppSizes.md,
        AppSizes.md,
        AppSizes.md - _startButtonHitInset,
      ),
      darkSurface: colors.surfaceContainerHigh,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ExcludeSemantics(
                child: ConversationJourneyEpisodeNumber(
                  number: episode.number,
                  isPracticed: isPracticed,
                ),
              ),
              const SizedBox(width: AppSizes.gap),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: ConversationJourneyEpisodeMeta(
                    episode: episode,
                    scenario: scenario,
                    isPracticed: isPracticed,
                    highlightPracticed: true,
                    showRecommendation: isRecommended && !isPracticed,
                    alignment: WrapAlignment.end,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSizes.sm),
          Semantics(
            header: true,
            child: Text(episode.title, style: titleStyle),
          ),
          if (description.isNotEmpty) ...[
            const SizedBox(height: AppSizes.xs),
            Text(description, style: descriptionStyle),
          ],
          const SizedBox(height: AppSizes.md - _startButtonHitInset),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: OutlinedButton(
              key: ValueKey('journey-start-${episode.scenarioId}'),
              onPressed: onSelect,
              style: OutlinedButton.styleFrom(
                foregroundColor: foreground,
                backgroundColor:
                    light ? Colors.white : colors.surfaceContainerLowest,
                side: BorderSide(color: outline),
                minimumSize: const Size(106, _startButtonHeight),
                tapTargetSize: MaterialTapTargetSize.padded,
                visualDensity: VisualDensity.standard,
                textStyle: HaruTypography.krPillTab,
                padding: const EdgeInsets.fromLTRB(12, 4, 12, 6),
                shape: const StadiumBorder(),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Text(
                      '연습 시작',
                      textAlign: TextAlign.center,
                      semanticsLabel: '${episode.title} 연습 시작',
                    ),
                  ),
                  const SizedBox(width: AppSizes.sm),
                  Icon(
                    LucideIcons.chevronRight,
                    size: AppSizes.iconSm,
                    color: light ? AppColors.redesignStrong : foreground,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
