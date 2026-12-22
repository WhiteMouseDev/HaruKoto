import 'package:flutter/material.dart';

import '../../../../core/constants/colors.dart';
import '../../../../core/theme/haru_typography.dart';
import '../../../../shared/widgets/learning_text.dart';
import '../../data/models/quiz_question_model.dart';

class QuizResultWordOrderExamples extends StatelessWidget {
  const QuizResultWordOrderExamples({super.key, required this.questions});

  final List<QuizQuestionModel> questions;

  @override
  Widget build(BuildContext context) {
    final examples = [
      for (final question in questions)
        if (question
            case QuizQuestionModel(
              tokens: final tokens?,
              wordOrderNote: final note?,
            )
            when tokens.isNotEmpty &&
                question.alternateTokenOrders.isNotEmpty &&
                note.trim().isNotEmpty)
          (question, tokens, note.trim()),
    ];
    if (examples.isEmpty) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final light = theme.brightness == Brightness.light;
    final foreground = light ? AppColors.redesignForeground : colors.onSurface;
    final muted =
        light ? AppColors.redesignMutedForeground : colors.onSurfaceVariant;
    final outline = light ? AppColors.redesignOutline : colors.outline;
    final surface = light ? Colors.white : colors.surface;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
      side: BorderSide(color: outline),
    );
    final labelStyle = HaruTypography.krCompactButton.copyWith(color: muted);
    final sentenceStyle = HaruTypography.jpBody3.copyWith(
      fontSize: 16,
      fontFamilyFallback: const ['Noto Sans JP Fallback'],
      color: foreground,
    );

    return Padding(
      padding: const EdgeInsets.only(top: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(
              '어순 해설',
              style: HaruTypography.krTitle3.copyWith(color: foreground),
            ),
          ),
          for (final (question, tokens, note) in examples) ...[
            const SizedBox(height: 8),
            ExpansionTile(
              key: ValueKey<String>('word-order-note:${question.questionId}'),
              minTileHeight: 48,
              tilePadding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
              childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              shape: shape,
              collapsedShape: shape,
              backgroundColor: surface,
              collapsedBackgroundColor: surface,
              iconColor: muted,
              collapsedIconColor: muted,
              clipBehavior: Clip.antiAlias,
              title: LearningText(
                question.questionText,
                style: HaruTypography.krRegularButton.copyWith(
                  color: foreground,
                ),
              ),
              children: [
                Divider(height: 1, color: outline),
                const SizedBox(height: 12),
                Text('대표 예문', style: labelStyle),
                const SizedBox(height: 4),
                Text(
                  tokens.join(),
                  locale: const Locale('ja'),
                  textScaler: LearningTextSizeScope.scalerOf(context),
                  style: sentenceStyle,
                ),
                const SizedBox(height: 12),
                Text('이렇게도 말해요', style: labelStyle),
                for (final order in question.alternateTokenOrders) ...[
                  const SizedBox(height: 4),
                  Text(
                    order.join(),
                    locale: const Locale('ja'),
                    textScaler: LearningTextSizeScope.scalerOf(context),
                    style: sentenceStyle,
                  ),
                ],
                const SizedBox(height: 12),
                LearningText(
                  note,
                  style: HaruTypography.krBody3.copyWith(
                    color: muted,
                    fontFamilyFallback: const ['Noto Sans JP Fallback'],
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
