import 'package:flutter/material.dart';
import 'package:lucide_icons/lucide_icons.dart';
import '../../../../core/constants/colors.dart';
import '../../../../core/theme/haru_typography.dart';
import '../../../../shared/widgets/tts_play_button.dart';
import '../../../../shared/widgets/learning_text.dart';
import '../../data/models/quiz_result_model.dart';
import 'quiz_result_wrong_icon.dart';

class WrongAnswerList extends StatefulWidget {
  final List<WrongAnswerModel> wrongAnswers;
  final String quizType;
  final void Function(WrongAnswerModel item)? onSaveToWordbook;
  final void Function()? onSaveAll;
  final Set<String> savedWords;
  final bool redesigned;
  final bool showItemActions;

  const WrongAnswerList({
    super.key,
    required this.wrongAnswers,
    required this.quizType,
    this.onSaveToWordbook,
    this.onSaveAll,
    this.savedWords = const {},
    this.redesigned = false,
    this.showItemActions = true,
  });

  @override
  State<WrongAnswerList> createState() => _WrongAnswerListState();
}

class _WrongAnswerListState extends State<WrongAnswerList> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (widget.wrongAnswers.isEmpty) return const SizedBox.shrink();
    final light = theme.brightness == Brightness.light;
    final redesigned = widget.redesigned;
    final foreground = redesigned && light
        ? AppColors.redesignForeground
        : theme.colorScheme.onSurface;
    final muted = redesigned && light
        ? AppColors.redesignMutedForeground
        : theme.colorScheme.onSurfaceVariant;
    final outline = redesigned && light
        ? AppColors.redesignOutline
        : theme.colorScheme.outline;
    final audioColor = redesigned
        ? (light ? AppColors.brandPink : theme.colorScheme.primary)
        : null;
    final corners = BorderRadius.circular(redesigned ? 12 : 24);
    final answerLabel =
        redesigned ? '문제' : (widget.quizType == 'GRAMMAR' ? '문법' : '단어');
    final canSaveWords =
        widget.showItemActions && widget.quizType == 'VOCABULARY';

    final allSaved = widget.wrongAnswers
        .every((w) => widget.savedWords.contains(w.questionId));

    return Container(
      decoration: BoxDecoration(
        color: redesigned && light ? Colors.white : theme.colorScheme.surface,
        border: Border.all(color: outline),
        borderRadius: corners,
      ),
      child: Column(
        children: [
          // Header
          Material(
            type: MaterialType.transparency,
            child: Semantics(
              expanded: _expanded,
              child: InkWell(
                borderRadius: corners,
                onTap: () => setState(() => _expanded = !_expanded),
                child: Padding(
                  padding: redesigned
                      ? const EdgeInsets.fromLTRB(16, 14, 16, 14)
                      : const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      if (redesigned)
                        const QuizResultWrongIcon(size: 16)
                      else
                        Icon(LucideIcons.trophy,
                            size: 16, color: AppColors.error(theme.brightness)),
                      SizedBox(width: redesigned ? 6 : 8),
                      Expanded(
                        child: Text(
                          '틀린 $answerLabel ${widget.wrongAnswers.length}개',
                          style: redesigned
                              ? HaruTypography.krCompactButton.copyWith(
                                  color: foreground,
                                )
                              : theme.textTheme.bodyMedium?.copyWith(
                                  color: foreground,
                                  fontWeight: FontWeight.w600,
                                ),
                        ),
                      ),
                      AnimatedRotation(
                        turns: _expanded ? 0.5 : 0,
                        duration: MediaQuery.disableAnimationsOf(context)
                            ? Duration.zero
                            : const Duration(milliseconds: 200),
                        child: Icon(LucideIcons.chevronDown,
                            size: 16, color: muted),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),

          // List
          if (_expanded) ...[
            ...widget.wrongAnswers.map((item) {
              final isSaved = widget.savedWords.contains(item.questionId);
              final saveButton = canSaveWords
                  ? IconButton(
                      tooltip: isSaved ? '단어장에 저장됨' : '단어장에 저장',
                      icon: Icon(
                        isSaved ? LucideIcons.check : LucideIcons.bookmarkPlus,
                        size: 16,
                        color: isSaved
                            ? theme.colorScheme.primary
                            : theme.colorScheme.onSurface
                                .withValues(alpha: 0.5),
                      ),
                      constraints: redesigned ? null : const BoxConstraints(),
                      padding: const EdgeInsets.all(4),
                      onPressed: isSaved
                          ? null
                          : () => widget.onSaveToWordbook?.call(item),
                    )
                  : null;
              final heading = Wrap(
                spacing: redesigned ? 6 : 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  LearningText(
                    item.word,
                    style: redesigned
                        ? HaruTypography.jpBody3.copyWith(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            letterSpacing: -0.4,
                            color: foreground,
                          )
                        : theme.textTheme.bodyLarge?.copyWith(
                            color: foreground,
                            fontWeight: FontWeight.w600,
                          ),
                  ),
                  if (item.reading case final reading?)
                    LearningText(
                      reading,
                      style: redesigned
                          ? HaruTypography.jpBody3.copyWith(
                              fontSize: 12,
                              letterSpacing: -0.3,
                              color: muted,
                            )
                          : theme.textTheme.bodySmall?.copyWith(color: muted),
                    ),
                ],
              );
              final meaning = item.meaningKo.isEmpty
                  ? null
                  : LearningText(
                      item.meaningKo,
                      style: redesigned
                          ? HaruTypography.krBody3.copyWith(
                              color: light ? const Color(0xFF505050) : muted,
                            )
                          : theme.textTheme.bodySmall?.copyWith(color: muted),
                    );
              return Padding(
                padding: EdgeInsets.symmetric(
                    horizontal: 16, vertical: redesigned ? 0 : 4),
                child: Container(
                  padding: redesigned
                      ? const EdgeInsets.only(bottom: 8)
                      : const EdgeInsets.all(12),
                  decoration: redesigned
                      ? BoxDecoration(
                          border: Border(top: BorderSide(color: outline)),
                        )
                      : BoxDecoration(
                          color: theme.colorScheme.surfaceContainerHigh,
                          borderRadius: BorderRadius.circular(12),
                        ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: redesigned
                                ? heading
                                : Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      heading,
                                      if (meaning != null) ...[
                                        const SizedBox(height: 4),
                                        meaning,
                                      ],
                                    ],
                                  ),
                          ),
                          if (redesigned && saveButton != null) saveButton,
                          if (widget.showItemActions)
                            TtsPlayButton(
                              vocabId: item.questionId,
                              iconSize: redesigned ? 24 : 16,
                              iconColor: audioColor,
                              idleIconAsset: redesigned
                                  ? 'assets/icons/figma-quiz-speaker.png'
                                  : null,
                            ),
                          if (!redesigned && saveButton != null) saveButton,
                        ],
                      ),
                      if (redesigned && meaning != null) meaning,
                      if (item.exampleSentence != null) ...[
                        const SizedBox(height: 8),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.surface,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              LearningText(item.exampleSentence!,
                                  style: theme.textTheme.bodySmall),
                              if (item.exampleTranslation != null) ...[
                                const SizedBox(height: 4),
                                LearningText(
                                  item.exampleTranslation!,
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: theme.colorScheme.onSurface
                                        .withValues(alpha: 0.5),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              );
            }),

            // Save all button
            if (canSaveWords)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                child: SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: allSaved ? null : widget.onSaveAll,
                    icon: Icon(
                      allSaved ? LucideIcons.check : LucideIcons.bookmarkPlus,
                      size: 14,
                    ),
                    label: Text(allSaved ? '모두 저장됨' : '모두 단어장에 저장'),
                  ),
                ),
              )
            else
              const SizedBox(height: 16),
          ],
        ],
      ),
    );
  }
}
