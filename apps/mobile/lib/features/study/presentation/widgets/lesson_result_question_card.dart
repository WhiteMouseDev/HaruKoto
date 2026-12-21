import 'package:flutter/material.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../../../core/constants/colors.dart';
import '../../../../core/theme/haru_typography.dart';
import '../../../../core/theme/text_theme.dart';
import '../../../../shared/widgets/learning_text.dart';
import '../../data/models/lesson_models.dart';
import 'lesson_result_feedback.dart';

class LessonResultQuestionCard extends StatelessWidget {
  final QuestionResultModel result;
  final LessonQuestionModel? question;

  const LessonResultQuestionCard({
    super.key,
    required this.result,
    required this.question,
  });

  String? _stateLabel(String? state) {
    switch (state?.trim().toUpperCase()) {
      case 'UNSEEN':
        return '새로 배우기 시작했어요';
      case 'PROVISIONAL':
        return '복습을 준비하고 있어요';
      case 'LEARNING':
        return '학습 중';
      case 'REVIEW':
        return '복습 예정';
      case 'RELEARNING':
        return '다시 익히는 중';
      case 'MASTERED':
        return '익힌 항목';
      default:
        return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final brightness = theme.brightness;
    final matchingQuestion = question?.order == result.order ? question : null;
    final answer = lessonResultAnswerText(result, matchingQuestion);
    final prompt = matchingQuestion?.prompt.trim();
    final explanation = result.explanation?.trim();
    final reviewDate = lessonResultReviewDate(result.nextReviewAt);
    final stateLabel = _stateLabel(result.stateAfter);
    final isSentence = matchingQuestion?.type == 'SENTENCE_REORDER';
    final light = brightness == Brightness.light;
    final foreground =
        light ? AppColors.redesignForeground : theme.colorScheme.onSurface;
    final muted = light
        ? AppColors.redesignMutedForeground
        : theme.colorScheme.onSurfaceVariant;
    final bodyStyle = HaruTypography.krBody3.copyWith(color: foreground);
    final detailStyle = bodyStyle.copyWith(
      color: muted,
      fontFamilyFallback: const [redesignJapaneseFontFamily],
    );
    final labelStyle = bodyStyle.copyWith(fontWeight: FontWeight.w600);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                result.isCorrect
                    ? LucideIcons.checkCircle2
                    : LucideIcons.xCircle,
                color: result.isCorrect
                    ? AppColors.success(brightness)
                    : AppColors.error(brightness),
                size: 16,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  '${result.order > 0 ? '문제 ${result.order} · ' : ''}'
                  '${result.isCorrect ? '정답이에요' : '다시 확인해요'}',
                  style: labelStyle,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          LearningText(
            prompt == null || prompt.isEmpty ? '이 문항의 원문을 확인할 수 없어요.' : prompt,
            style: bodyStyle.copyWith(
              fontFamilyFallback: const [redesignJapaneseFontFamily],
            ),
          ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 8,
            runSpacing: 2,
            children: [
              Text(isSentence ? '완성 문장' : '정답', style: labelStyle),
              LearningText(
                answer ?? '정답 정보를 확인할 수 없어요.',
                style: answer == null
                    ? detailStyle
                    : labelStyle.copyWith(
                        fontFamily:
                            isSentence ? redesignJapaneseFontFamily : null,
                        fontFamilyFallback: const [redesignJapaneseFontFamily],
                      ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text('해설', style: labelStyle),
          LearningText(
            explanation == null || explanation.isEmpty
                ? '이 문항에는 별도 해설이 없어요.'
                : explanation,
            style: detailStyle,
          ),
          if (stateLabel != null || reviewDate != null) ...[
            const SizedBox(height: 8),
            if (stateLabel != null)
              Text('제출 당시 상태: $stateLabel', style: detailStyle),
            if (reviewDate != null)
              Text('제출 당시 복습 예정: $reviewDate', style: detailStyle),
          ],
        ],
      ),
    );
  }
}
