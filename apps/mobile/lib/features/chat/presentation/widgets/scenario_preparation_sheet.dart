import 'package:flutter/material.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../../../core/constants/colors.dart';
import '../../../../core/constants/sizes.dart';
import '../../../../core/theme/haru_typography.dart';
import '../../../../shared/widgets/haru_button_styles.dart';
import '../../data/models/conversation_journey_episode.dart';
import '../../data/models/scenario_model.dart';
import '../chat_entry_mode.dart';
import 'conversation_journey_scene.dart';

/// Returns the chosen input mode; the parent starts the conversation afterward.
class ScenarioPreparationSheet extends StatelessWidget {
  const ScenarioPreparationSheet({
    super.key,
    required this.scenario,
    this.journeyEpisode,
  });

  final ScenarioModel scenario;
  final ConversationJourneyEpisode? journeyEpisode;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final episode = journeyEpisode;
    final colors = theme.colorScheme;
    final light = theme.brightness == Brightness.light;
    final foreground = light ? AppColors.redesignForeground : colors.onSurface;
    final muted =
        light ? AppColors.redesignMutedForeground : colors.onSurfaceVariant;
    final outline = light ? AppColors.redesignOutline : colors.outline;
    final surface =
        light ? AppColors.redesignSurface : colors.surfaceContainerHigh;
    final titleStyle = HaruTypography.krTitle2.copyWith(color: foreground);
    final bodyStyle = HaruTypography.krBody3.copyWith(color: muted);

    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding:
                const EdgeInsets.fromLTRB(8, 4, AppSizes.pageHorizontal, 4),
            child: Row(
              children: [
                IconButton(
                  tooltip: '준비 닫기',
                  onPressed: () => Navigator.of(context).pop(),
                  icon: Icon(LucideIcons.arrowLeft, color: foreground),
                ),
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text('미션 준비', style: titleStyle),
                  ),
                ),
              ],
            ),
          ),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(
                AppSizes.pageHorizontal,
                AppSizes.gap,
                AppSizes.pageHorizontal,
                AppSizes.md,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (episode != null) ...[
                    ClipRRect(
                      borderRadius: BorderRadius.circular(AppSizes.radiusMd),
                      child: ConversationJourneyScene(
                        episodeNumber: episode.number,
                        height: 132,
                      ),
                    ),
                    const SizedBox(height: AppSizes.md),
                    Text(
                      '도쿄 첫날 · ${episode.number.toString().padLeft(2, '0')}'
                      ' · 약 ${episode.estimatedMinutesWithFallback(scenario.estimatedMinutes)}분',
                      style: bodyStyle,
                    ),
                  ] else
                    Text('약 ${scenario.estimatedMinutes}분', style: bodyStyle),
                  const SizedBox(height: AppSizes.xs),
                  Semantics(
                    header: true,
                    child: Text(episode?.title ?? scenario.title,
                        style: titleStyle),
                  ),
                  if (scenario.situation.isNotEmpty) ...[
                    const SizedBox(height: AppSizes.sm),
                    Text(scenario.situation, style: bodyStyle),
                  ],
                  if (scenario.yourRole.isNotEmpty ||
                      scenario.aiRole.isNotEmpty) ...[
                    const SizedBox(height: AppSizes.md),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: surface,
                        borderRadius: BorderRadius.circular(AppSizes.radiusMd),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(AppSizes.gap),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (scenario.yourRole.isNotEmpty)
                              _role('나', scenario.yourRole, foreground, muted),
                            if (scenario.yourRole.isNotEmpty &&
                                scenario.aiRole.isNotEmpty)
                              const SizedBox(height: AppSizes.xs),
                            if (scenario.aiRole.isNotEmpty)
                              _role('상대', scenario.aiRole, foreground, muted),
                          ],
                        ),
                      ),
                    ),
                  ],
                  if (episode != null) ...[
                    const SizedBox(height: AppSizes.md),
                    Text('오늘 해볼 두 가지',
                        style: HaruTypography.krTitle3
                            .copyWith(color: foreground)),
                    for (final (index, goal) in episode.goals.indexed)
                      Padding(
                        padding: const EdgeInsets.only(top: AppSizes.sm),
                        child: Text('${index + 1}. $goal',
                            style: HaruTypography.krBody3
                                .copyWith(color: foreground)),
                      ),
                  ] else if (scenario.keyExpressions.isNotEmpty) ...[
                    const SizedBox(height: AppSizes.md),
                    Text('시작 전에 볼 표현',
                        style: HaruTypography.krTitle3
                            .copyWith(color: foreground)),
                    for (final expression in scenario.keyExpressions.take(3))
                      Padding(
                        padding: const EdgeInsets.only(top: AppSizes.sm),
                        child: Text(expression,
                            style: HaruTypography.jpBody3
                                .copyWith(color: foreground)),
                      ),
                  ],
                ],
              ),
            ),
          ),
          DecoratedBox(
            decoration:
                BoxDecoration(border: Border(top: BorderSide(color: outline))),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSizes.pageHorizontal,
                AppSizes.gap,
                AppSizes.pageHorizontal,
                AppSizes.sm,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  FilledButton(
                    onPressed: () =>
                        Navigator.of(context).pop(ChatEntryMode.voice),
                    style: HaruButtonStyles.primary(context,
                        size: HaruButtonSize.regular),
                    child: const Text('말하기로 연습', textAlign: TextAlign.center),
                  ),
                  const SizedBox(height: AppSizes.sm),
                  OutlinedButton(
                    onPressed: () =>
                        Navigator.of(context).pop(ChatEntryMode.text),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: foreground,
                      side: BorderSide(color: outline),
                      minimumSize: const Size(0, AppSizes.buttonHeight),
                      visualDensity: VisualDensity.standard,
                      shape: const StadiumBorder(),
                      textStyle: HaruTypography.krRegularButton,
                    ),
                    child: const Text('글로 연습', textAlign: TextAlign.center),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _role(String label, String name, Color foreground, Color muted) {
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: '$label  ',
            style: TextStyle(color: foreground, fontWeight: FontWeight.w600),
          ),
          TextSpan(text: name),
        ],
      ),
      style: HaruTypography.krBody3.copyWith(color: muted),
    );
  }
}
