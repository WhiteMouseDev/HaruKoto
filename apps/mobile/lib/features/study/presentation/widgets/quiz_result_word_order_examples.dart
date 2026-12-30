import 'package:flutter/material.dart';

import '../../../../core/constants/colors.dart';
import '../../../../core/theme/haru_typography.dart';
import '../../../../shared/widgets/learning_text.dart';
import '../../data/models/quiz_question_model.dart';

class QuizResultWordOrderExamples extends StatelessWidget {
  const QuizResultWordOrderExamples._(this._examples);

  final List<(QuizQuestionModel, List<String>, String)> _examples;

  static QuizResultWordOrderExamples? fromQuestions(
    List<QuizQuestionModel> questions,
  ) {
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
    if (examples.isEmpty) return null;
    return QuizResultWordOrderExamples._(examples);
  }

  @override
  Widget build(BuildContext context) {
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
    final sentenceScaler = LearningTextSizeScope.scalerOf(context);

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
          for (final (question, tokens, note) in _examples) ...[
            const SizedBox(height: 8),
            ExpansionTile(
              key: ValueKey<String>('word-order-note:${question.questionId}'),
              minTileHeight: 48,
              tilePadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 4,
              ),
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
                _japaneseExample(
                  tokens,
                  sentenceScaler,
                  sentenceStyle,
                ),
                const SizedBox(height: 12),
                Text('이렇게도 말해요', style: labelStyle),
                for (final order in question.alternateTokenOrders) ...[
                  const SizedBox(height: 4),
                  _japaneseExample(
                    order,
                    sentenceScaler,
                    sentenceStyle,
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

Widget _japaneseExample(
    List<String> tokens, TextScaler scaler, TextStyle style) {
  const locale = Locale('ja');
  return LayoutBuilder(
    builder: (context, constraints) {
      final effectiveStyle = DefaultTextStyle.of(context).style.merge(style);
      final painter = TextPainter(
        locale: locale,
        textDirection: Directionality.of(context),
        textScaler: scaler,
      );
      // Keep each quiz token together when it fits on a line. Longer tokens
      // keep their normal line breaks so the example stays inside the card.
      final wrappedSentence = tokens.map((token) {
        final joinedToken = token.characters.join('\u2060');
        if (joinedToken == token) return token;
        painter.text = TextSpan(text: joinedToken, style: effectiveStyle);
        painter.layout();
        return painter.width <= constraints.maxWidth ? joinedToken : token;
      }).join();
      painter.dispose();
      return Text(
        wrappedSentence,
        semanticsLabel: tokens.join(),
        locale: locale,
        textScaler: scaler,
        style: style,
      );
    },
  );
}
