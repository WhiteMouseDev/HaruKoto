import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../../../core/constants/sizes.dart';
import '../../../../core/theme/haru_typography.dart';
import '../../../../shared/widgets/app_card.dart';
import '../../../../shared/widgets/app_skeleton.dart';
import '../../../../shared/widgets/haru_button_styles.dart';
import '../../data/models/conversation_journey_episode.dart';
import 'conversation_journey_card.dart';
import 'conversation_journey_elements.dart';
import 'conversation_journey_scene.dart';

/// Holds the recommendation slot while the catalog resolves or is unavailable.
class ConversationJourneyPlaceholder extends StatelessWidget {
  const ConversationJourneyPlaceholder.loading({
    super.key,
    required this.onViewThemes,
  })  : message = null,
        onRetry = null;

  const ConversationJourneyPlaceholder.unavailable({
    super.key,
    required String this.message,
    required this.onViewThemes,
    this.onRetry,
  });

  final String? message;
  final VoidCallback onViewThemes;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final message = this.message;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Stack(
          fit: StackFit.passthrough,
          children: [
            if (message == null)
              Semantics(
                container: true,
                liveRegion: true,
                label: '추천 회화 불러오는 중',
                child: const ExcludeSemantics(child: _JourneySkeleton()),
              )
            else
              _buildUnavailable(context, message),
            PositionedDirectional(
              top: 0,
              start: 0,
              end: 0,
              child: Stack(
                children: [
                  const _LayoutProbe(child: _JourneyHeaderSkeleton()),
                  PositionedDirectional(
                    end: 0,
                    bottom: 0,
                    child: ConversationThemeMenuButton(onPressed: onViewThemes),
                  ),
                ],
              ),
            ),
          ],
        ),
        const ConversationJourneyRefreshStatus()
      ],
    );
  }

  Widget _buildUnavailable(BuildContext context, String message) {
    final colors = Theme.of(context).colorScheme;
    final retry = onRetry;
    return Stack(
      fit: StackFit.passthrough,
      alignment: Alignment.center,
      children: [
        const _LayoutProbe(child: _JourneySkeleton()),
        Positioned.fill(
          child: AppCard.compactSurface(
            padding: EdgeInsets.zero,
            darkSurface: colors.surfaceContainerHigh,
            child: const SizedBox.expand(),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSizes.xl,
            vertical: AppSizes.md,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                retry == null
                    ? LucideIcons.messagesSquare
                    : LucideIcons.cloudOff,
                size: 32,
                color: colors.onSurfaceVariant,
              ),
              const SizedBox(height: AppSizes.gap),
              Semantics(
                liveRegion: true,
                child: Text(
                  message,
                  textAlign: TextAlign.center,
                  style: HaruTypography.krTitle3.copyWith(
                    color: colors.onSurface,
                  ),
                ),
              ),
              const SizedBox(height: AppSizes.xs),
              Text(
                '아래에서 상황별 회화 연습을 시작할 수 있어요.',
                textAlign: TextAlign.center,
                style: HaruTypography.krBody3.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
              if (retry != null) ...[
                const SizedBox(height: AppSizes.sm),
                TextButton(onPressed: retry, child: const Text('다시 시도')),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// Measures the matching live layout without painting it or exposing its
/// contents to accessibility.
class _LayoutProbe extends StatelessWidget {
  const _LayoutProbe({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Visibility(
        visible: false,
        maintainSize: true,
        maintainState: true,
        maintainAnimation: true,
        child: child,
      );
}

class _JourneySkeleton extends StatelessWidget {
  const _JourneySkeleton();

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final scale = MediaQuery.textScalerOf(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _JourneyHeaderSkeleton(),
        const SizedBox(height: AppSizes.sm),
        const Stack(
          children: [
            _LayoutProbe(
              child: ConversationJourneyProgressSummary(
                practicedCount: 0,
                totalCount: 3,
                filled: true,
              ),
            ),
            Positioned.fill(child: AppSkeletonBlock()),
          ],
        ),
        const SizedBox(height: AppSizes.gap),
        const AppSkeletonBlock(
          key: ValueKey('conversation-hero-placeholder'),
          height: ConversationJourneyScene.hubHeight,
          radius: AppSizes.gap,
        ),
        const SizedBox(height: 40),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: AppSkeletonBlock(
            width: 90,
            height: scale.scale(16) * 1.4,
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
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _RecommendationHeaderSkeleton(),
              const SizedBox(height: AppSizes.sm),
              LayoutBuilder(
                builder: (context, constraints) => AppSkeletonBlock(
                  width: 166,
                  height: conversationJourneyTextHeight(
                    context,
                    tokyoFirstDayEpisodes.first.title,
                    HaruTypography.krTitle3,
                    constraints.maxWidth,
                  ),
                ),
              ),
              const SizedBox(height: AppSizes.xs),
              LayoutBuilder(
                builder: (context, constraints) => AppSkeletonBlock(
                  width: 225,
                  height: conversationJourneyTextHeight(
                    context,
                    tokyoFirstDayEpisodes.first.hubDescription!,
                    conversationJourneyDescriptionStyle,
                    constraints.maxWidth,
                  ),
                ),
              ),
              const SizedBox(
                height: AppSizes.md - HaruButtonStyles.compactHitInset,
              ),
              AppSkeletonBlock(
                width: double.infinity,
                height: math.max(
                  kMinInteractiveDimension,
                  scale.scale(14) * 1.4 + AppSizes.sm * 2,
                ),
                radius: AppSizes.radiusFull,
              ),
            ],
          ),
        ),
        const SizedBox(height: 2),
        AppSkeletonBlock(
          height:
              math.max(kMinInteractiveDimension, scale.scale(13) * 1.4 + 12),
          radius: AppSizes.radiusFull,
        ),
      ],
    );
  }
}

class _JourneyHeaderSkeleton extends StatelessWidget {
  const _JourneyHeaderSkeleton();

  @override
  Widget build(BuildContext context) {
    final scale = MediaQuery.textScalerOf(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppSkeletonBlock(
          width: 84,
          height: scale.scale(12) * 1.4 + 4,
          radius: AppSizes.radiusFull,
        ),
        const SizedBox(height: AppSizes.sm),
        LayoutBuilder(
          builder: (context, constraints) => AppSkeletonBlock(
            width: 158,
            height: conversationJourneyTextHeight(
              context,
              tokyoFirstDayTitle,
              HaruTypography.krTitle2,
              math.max(0, constraints.maxWidth - 48),
            ),
          ),
        ),
      ],
    );
  }
}

class _RecommendationHeaderSkeleton extends StatelessWidget {
  const _RecommendationHeaderSkeleton();

  @override
  Widget build(BuildContext context) => const Stack(
        alignment: Alignment.topLeft,
        children: [
          _LayoutProbe(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ConversationJourneyEpisodeNumber(number: 1, isPracticed: false),
                SizedBox(width: AppSizes.gap),
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(top: 2),
                    child: ConversationJourneyEpisodeMeta.hubPlaceholder(),
                  ),
                ),
              ],
            ),
          ),
          AppSkeletonBlock(width: 48, height: 48, radius: AppSizes.radiusFull),
        ],
      );
}
