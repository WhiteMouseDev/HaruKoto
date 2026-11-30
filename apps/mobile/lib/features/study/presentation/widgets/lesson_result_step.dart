import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../../../core/constants/colors.dart';
import '../../../../core/constants/sizes.dart';
import '../../../../core/theme/haru_typography.dart';
import '../../data/models/lesson_models.dart';
import 'lesson_result_actions.dart';
import 'lesson_result_question_card.dart';
import 'lesson_result_score_summary.dart';
import 'result_score_display.dart';

class LessonResultStep extends StatefulWidget {
  final LessonSubmitResultModel result;
  final LessonDetailModel detail;
  final VoidCallback onRetry;
  final VoidCallback onDone;

  const LessonResultStep({
    super.key,
    required this.result,
    required this.detail,
    required this.onRetry,
    required this.onDone,
  });

  @override
  State<LessonResultStep> createState() => _LessonResultStepState();
}

class _LessonResultStepState extends State<LessonResultStep> {
  bool? _wrongOnly;
  bool _expanded = true;

  @override
  void didUpdateWidget(covariant LessonResultStep oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.detail.id != widget.detail.id ||
        oldWidget.result != widget.result) {
      _wrongOnly = null;
      _expanded = true;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final light = theme.brightness == Brightness.light;
    final foreground = light ? AppColors.redesignForeground : colors.onSurface;
    final muted =
        light ? AppColors.redesignMutedForeground : colors.onSurfaceVariant;
    final outline = light ? AppColors.redesignOutline : colors.outlineVariant;
    final result = widget.result;
    final score = result.scoreTotal > 0
        ? (result.scoreCorrect / result.scoreTotal * 100).round()
        : 0;
    final wrongCount = result.results.where((item) => !item.isCorrect).length;
    final wrongOnly = _wrongOnly ?? wrongCount > 0;
    final visibleResults = result.results.asMap().entries.where(
          (entry) => !wrongOnly || !entry.value.isCorrect,
        );
    final hasReviewMetadata = result.results.any(
      (item) => item.stateAfter != null || item.nextReviewAt != null,
    );
    final borderRadius = BorderRadius.circular(12);

    return SafeArea(
      top: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSizes.pageHorizontal,
          AppSizes.xs,
          AppSizes.pageHorizontal,
          20,
        ),
        children: [
          ResultScoreDisplay.lesson(
            accuracy: score,
            correct: result.scoreCorrect,
            total: result.scoreTotal,
            xpEarned: result.xpEarned,
            isReviewReward: result.isReviewReward,
          ),
          if (result.srsItemsRegistered > 0) ...[
            const SizedBox(height: 16),
            LessonResultSrsBanner(registeredCount: result.srsItemsRegistered),
          ],
          if (result.results.isNotEmpty)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                key: ValueKey(
                  wrongOnly ? 'lesson-results-all' : 'lesson-results-wrong',
                ),
                onPressed: () => setState(() {
                  _wrongOnly = !wrongOnly;
                  _expanded = true;
                }),
                style: TextButton.styleFrom(
                  foregroundColor: muted,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  minimumSize: const Size(0, 48),
                  textStyle: HaruTypography.krBody3,
                ),
                child: Text(
                  wrongOnly ? '전체 보기' : '오답만 보기',
                  textAlign: TextAlign.center,
                ),
              ),
            )
          else
            const SizedBox(height: 40),
          Material(
            color: Colors.transparent,
            shape: RoundedRectangleBorder(
              borderRadius: borderRadius,
              side: BorderSide(color: outline),
            ),
            clipBehavior: Clip.antiAlias,
            child: Padding(
              padding: const EdgeInsets.all(1),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Semantics(
                    expanded: _expanded,
                    child: InkWell(
                      key: const ValueKey('lesson-explanations-header'),
                      onTap: () => setState(() => _expanded = !_expanded),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 48),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 12,
                          ),
                          child: Row(
                            children: [
                              if (wrongOnly) ...[
                                SvgPicture.asset(
                                  'assets/icons/figma-lesson-result-wrong.svg',
                                  width: 18,
                                  height: 18,
                                  excludeFromSemantics: true,
                                ),
                                const SizedBox(width: 4),
                              ],
                              Expanded(
                                child: Text(
                                  wrongOnly ? '틀린 문제 $wrongCount개' : '문항별 해설',
                                  style: HaruTypography.krCompactButton
                                      .copyWith(height: 1.5, color: foreground),
                                ),
                              ),
                              const SizedBox(width: 12),
                              RotatedBox(
                                key: const ValueKey(
                                    'lesson-explanations-chevron'),
                                quarterTurns: _expanded ? 0 : 2,
                                child: SvgPicture.asset(
                                  'assets/icons/figma-lesson-result-chevron.svg',
                                  width: 16,
                                  height: 16,
                                  colorFilter: light
                                      ? null
                                      : ColorFilter.mode(
                                          muted, BlendMode.srcIn),
                                  excludeFromSemantics: true,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (_expanded)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (hasReviewMetadata) ...[
                            Divider(height: 1, color: outline),
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              child: Text(
                                '복습 정보는 제출 당시 기준이에요.\n'
                                '현재 복습 일정은 학습 탭에서 확인해 주세요.',
                                style: HaruTypography.krBody3.copyWith(
                                  color: muted,
                                ),
                              ),
                            ),
                          ],
                          if (visibleResults.isEmpty) ...[
                            Divider(height: 1, color: outline),
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 16),
                              child: Text(
                                wrongOnly && result.results.isNotEmpty
                                    ? '틀린 문항이 없어요. 전체 보기에서 정답을 다시 확인해 보세요.'
                                    : '문항별 결과가 없어 정답을 표시할 수 없어요.',
                                style: HaruTypography.krBody3.copyWith(
                                  color: muted,
                                ),
                              ),
                            ),
                          ],
                          for (final entry in visibleResults) ...[
                            Divider(height: 1, color: outline),
                            _questionCard(entry, result.results),
                          ],
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 40),
          LessonResultActions(onDone: widget.onDone, onRetry: widget.onRetry),
        ],
      ),
    );
  }

  Widget _questionCard(
    MapEntry<int, QuestionResultModel> entry,
    List<QuestionResultModel> results,
  ) {
    final lessonResult = entry.value;
    final matchingQuestions = widget.detail.content.questions
        .where((candidate) => candidate.order == lessonResult.order)
        .toList(growable: false);
    final uniqueResultOrder = results
            .where((candidate) => candidate.order == lessonResult.order)
            .length ==
        1;
    final question = matchingQuestions.length == 1 && uniqueResultOrder
        ? matchingQuestions.single
        : null;
    return LessonResultQuestionCard(
      key: ValueKey('lesson-result-${entry.key}-${lessonResult.order}'),
      result: lessonResult,
      question: question,
    );
  }
}
