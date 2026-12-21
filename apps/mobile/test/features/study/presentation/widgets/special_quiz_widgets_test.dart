import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:harukoto_mobile/core/providers/learning_text_size_provider.dart';
import 'package:harukoto_mobile/features/study/data/models/quiz_question_model.dart';
import 'package:harukoto_mobile/features/study/presentation/widgets/sentence_arrange_quiz.dart';
import 'package:harukoto_mobile/features/study/presentation/widgets/typing_quiz.dart';
import 'package:harukoto_mobile/shared/widgets/learning_text.dart';

void main() {
  testWidgets(
      'sentence content follows the preference and actions follow the system',
      (tester) async {
    const bank = ValueKey('sentence-arrange-bank-0');
    const answer = ValueKey('sentence-arrange-answer-0');
    const action = ValueKey('sentence-arrange-action');

    Future<void> pumpQuiz(LearningTextSize size) async {
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(2)),
            child: LearningTextSizeScope(
              size: size,
              child: Scaffold(
                body: SentenceArrangeQuiz(
                  questions: const [
                    QuizQuestionModel(
                      questionId: 'arrange',
                      questionText: '사과를 먹어요.',
                      tokens: ['りんごを', '食べます'],
                      options: [],
                      correctOptionId: '',
                    ),
                  ],
                  onAnswer: (_, __) {},
                  onComplete: () {},
                ),
              ),
            ),
          ),
        ),
      );
    }

    RichText renderedText(Key key) => tester.widget(
          find.descendant(
            of: find.byKey(key),
            matching: find.byType(RichText),
          ),
        );

    for (final (size, expected) in [
      (LearningTextSize.system, 28.0),
      (LearningTextSize.normal, 14.0),
      (LearningTextSize.large, 16.8),
      (LearningTextSize.extraLarge, 19.6),
    ]) {
      await pumpQuiz(size);
      expect(renderedText(bank).textScaler.scale(14), closeTo(expected, 0.01));
      expect(renderedText(action).textScaler.scale(14), 28);
    }

    await tester.tap(find.byKey(bank));
    await tester.pump();
    expect(renderedText(answer).textScaler.scale(14), closeTo(19.6, 0.01));
    expect(renderedText(action).textScaler.scale(14), 28);
  });

  group('TypingQuiz', () {
    testWidgets('enables submit after input and reports the answer',
        (tester) async {
      String? answeredQuestionId;
      bool? answeredCorrectly;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TypingQuiz(
              questions: const [_typingQuestion],
              onAnswer: (questionId, isCorrect) {
                answeredQuestionId = questionId;
                answeredCorrectly = isCorrect;
              },
              onComplete: () {},
            ),
          ),
        ),
      );

      FilledButton submitButton() {
        return tester.widget<FilledButton>(
          find.widgetWithText(FilledButton, '확인'),
        );
      }

      expect(submitButton().onPressed, isNull);

      await tester.enterText(find.byType(TextField), '  TABERU ');
      await tester.pump();

      expect(submitButton().onPressed, isNotNull);

      await tester.tap(find.widgetWithText(FilledButton, '확인'));
      await tester.pump();

      expect(answeredQuestionId, 'q-typing');
      expect(answeredCorrectly, isTrue);
      expect(find.text('정답이에요!'), findsOneWidget);
    });
  });
}

const _typingQuestion = QuizQuestionModel(
  questionId: 'q-typing',
  questionText: 'Type this',
  prompt: '食べる',
  answer: 'taberu',
  options: [],
  correctOptionId: '',
);
