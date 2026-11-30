import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:harukoto_mobile/features/study/data/models/lesson_models.dart';
import 'package:harukoto_mobile/features/study/presentation/widgets/lesson_result_step.dart';

void main() {
  group('LessonResultStep', () {
    testWidgets('shows the XP from the submitted result when earned',
        (tester) async {
      final semantics = tester.ensureSemantics();
      await _pumpLessonResultStep(
        tester,
        result: const LessonSubmitResultModel(
          scoreCorrect: 4,
          scoreTotal: 5,
          results: [],
          status: 'COMPLETED',
          xpEarned: 120,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.bySemanticsLabel('획득 XP +120'), findsOneWidget);
      expect(find.text('+120'), findsOneWidget);
      expect(tester.getTopLeft(find.text('+120')).dy,
          lessThan(tester.getTopLeft(find.text('획득 XP')).dy));
      expect(find.byType(LinearProgressIndicator), findsNothing);
      semantics.dispose();
    });

    testWidgets('shows SRS registration banner on completed result',
        (tester) async {
      final semantics = tester.ensureSemantics();
      var doneCalled = false;
      var retryCalled = false;

      await _pumpLessonResultStep(
        tester,
        result: const LessonSubmitResultModel(
          scoreCorrect: 5,
          scoreTotal: 5,
          results: [],
          status: 'COMPLETED',
          srsItemsRegistered: 6,
        ),
        onDone: () {
          doneCalled = true;
        },
        onRetry: () {
          retryCalled = true;
        },
      );
      await tester.pumpAndSettle();

      expect(find.text('100%'), findsOneWidget);
      expect(find.bySemanticsLabel('정답 5개'), findsOneWidget);
      expect(find.bySemanticsLabel('오답 0개'), findsOneWidget);
      semantics.dispose();
      expect(find.textContaining('XP'), findsNothing);
      expect(find.textContaining('복습 보상'), findsNothing);
      expect(find.text('이 레슨에서 새로 배운 6개를 복습 일정에 넣었어요'), findsOneWidget);
      expect(find.text('학습으로 돌아가기'), findsOneWidget);
      expect(find.text('다시 풀기'), findsOneWidget);

      await tester.ensureVisible(find.text('학습으로 돌아가기'));
      await tester.tap(find.text('학습으로 돌아가기'));
      await tester.pump();

      expect(doneCalled, isTrue);

      await tester.ensureVisible(find.text('다시 풀기'));
      await tester.tap(find.text('다시 풀기'));
      await tester.pump();

      expect(retryCalled, isTrue);
    });

    testWidgets('labels the XP awarded for a lesson review', (tester) async {
      final semantics = tester.ensureSemantics();
      await _pumpLessonResultStep(
        tester,
        result: const LessonSubmitResultModel(
          scoreCorrect: 4,
          scoreTotal: 5,
          results: [],
          status: 'COMPLETED',
          xpEarned: 20,
          isReviewReward: true,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.bySemanticsLabel('복습 보상 XP +20'), findsOneWidget);
      expect(find.text('+20'), findsOneWidget);
      expect(find.text('복습 보상 XP'), findsOneWidget);
      expect(find.text('+20 XP'), findsNothing);
      expect(tester.getTopLeft(find.text('+20')).dy,
          lessThan(tester.getTopLeft(find.text('복습 보상 XP')).dy));
      expect(find.text('획득 XP'), findsNothing);
      semantics.dispose();
    });

    testWidgets('hides SRS registration banner when no item is registered',
        (tester) async {
      final semantics = tester.ensureSemantics();
      await _pumpLessonResultStep(
        tester,
        result: const LessonSubmitResultModel(
          scoreCorrect: 5,
          scoreTotal: 5,
          results: [],
          status: 'COMPLETED',
        ),
      );
      await tester.pumpAndSettle();

      expect(find.bySemanticsLabel('정답 5개'), findsOneWidget);
      semantics.dispose();
      expect(find.textContaining('복습 예약되었습니다'), findsNothing);
    });

    testWidgets(
        'shows learner-facing SRS state label instead of raw transition',
        (tester) async {
      await _pumpLessonResultStep(
        tester,
        result: const LessonSubmitResultModel(
          scoreCorrect: 1,
          scoreTotal: 1,
          results: [
            QuestionResultModel(
              order: 1,
              isCorrect: true,
              stateBefore: 'LEARNING',
              stateAfter: 'LEARNING',
            ),
          ],
          status: 'COMPLETED',
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('제출 당시 상태: 학습 중'), findsOneWidget);
      expect(find.text('LEARNING → LEARNING'), findsNothing);
    });
  });
}

Future<void> _pumpLessonResultStep(
  WidgetTester tester, {
  required LessonSubmitResultModel result,
  VoidCallback? onDone,
  VoidCallback? onRetry,
}) {
  return tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: LessonResultStep(
          result: result,
          detail: _detail,
          onDone: onDone ?? () {},
          onRetry: onRetry ?? () {},
        ),
      ),
    ),
  );
}

const _detail = LessonDetailModel(
  id: 'lesson-3',
  lessonNo: 3,
  chapterLessonNo: 3,
  title: '이야기 주제 세우기',
  topic: 'topic',
  estimatedMinutes: 10,
  content: LessonContentModel(
    reading: ReadingModel(script: []),
    questions: [
      LessonQuestionModel(
        order: 1,
        type: 'VOCAB_MCQ',
        prompt: '「学生」の 의미는?',
      ),
    ],
  ),
  vocabItems: [],
  grammarItems: [],
);
