import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:harukoto_mobile/core/auth/current_account_provider.dart';
import 'package:harukoto_mobile/features/study/data/models/lesson_models.dart';
import 'package:harukoto_mobile/features/study/data/models/smart_preview_model.dart';
import 'package:harukoto_mobile/features/study/domain/lesson_submission.dart';
import 'package:harukoto_mobile/features/study/domain/study_repository.dart';
import 'package:harukoto_mobile/features/study/providers/lesson_session_service.dart';
import 'package:harukoto_mobile/features/study/providers/study_provider.dart';

void main() {
  group('LessonSessionService.startLesson', () {
    late _FakeStudyRepository repository;
    late ProviderContainer container;

    setUp(() {
      repository = _FakeStudyRepository();
      container = ProviderContainer(
        overrides: [
          currentAccountIdProvider.overrideWithValue('test-account'),
          currentAccountReaderProvider.overrideWithValue(() => 'test-account'),
          studyRepositoryProvider.overrideWith((ref) => repository),
        ],
      );
      for (final level in ['N5', 'N4']) {
        container.listen(chaptersProvider(level), (_, __) {});
      }
    });

    tearDown(() => container.dispose());

    test(
      'refreshes cached chapter progress after starting any level',
      () async {
        final n5Before = await container.read(chaptersProvider('N5').future);
        final n4Before = await container.read(chaptersProvider('N4').future);
        expect(_status(n4Before), 'NOT_STARTED');

        await container
            .read(lessonSessionServiceProvider)
            .startLesson('N4-lesson');

        final n5After = await container.read(chaptersProvider('N5').future);
        final n4After = await container.read(chaptersProvider('N4').future);
        expect(repository.fetchCalls, {'N5': 2, 'N4': 2});
        expect(identical(n5After, n5Before), isFalse);
        expect(_status(n5After), 'NOT_STARTED');
        expect(_status(n4After), 'IN_PROGRESS');
      },
    );

    test('preserves cached chapters when starting a lesson fails', () async {
      final n5Before = await container.read(chaptersProvider('N5').future);
      final n4Before = await container.read(chaptersProvider('N4').future);
      repository.startError = StateError('Start failed');

      await expectLater(
        container.read(lessonSessionServiceProvider).startLesson('N4-lesson'),
        throwsStateError,
      );

      final n5After = await container.read(chaptersProvider('N5').future);
      final n4After = await container.read(chaptersProvider('N4').future);
      expect(repository.fetchCalls, {'N5': 1, 'N4': 1});
      expect(identical(n5After, n5Before), isTrue);
      expect(identical(n4After, n4Before), isTrue);
      expect(_status(n4After), 'NOT_STARTED');
    });
  });

  group('LessonSessionService submission preview refresh', () {
    const previewQueries = [
      (category: 'VOCABULARY', jlptLevel: 'N5'),
      (category: 'GRAMMAR', jlptLevel: 'N4'),
    ];
    late _FakeStudyRepository repository;
    late ProviderContainer container;
    late LessonSessionService service;
    late LessonSubmissionDraft submission;
    late String account;

    Future<void> expectPreviewGenerations(int generation) async {
      for (final query in previewQueries) {
        final preview =
            await container.read(smartPreviewProvider(query).future);
        expect(preview.poolSize.reviewDue, generation);
      }
    }

    setUp(() {
      account = 'test-account';
      repository = _FakeStudyRepository();
      container = ProviderContainer(
        overrides: [
          currentAccountIdProvider.overrideWith((_) => account),
          currentAccountReaderProvider.overrideWithValue(() => account),
          studyRepositoryProvider.overrideWithValue(repository),
        ],
      );
      service = container.read(lessonSessionServiceProvider);
      submission = LessonSubmissionDraft.create(owner: account, answers: []);
      for (final query in previewQueries) {
        container.listen(smartPreviewProvider(query), (_, __) {});
      }
    });

    tearDown(() => container.dispose());

    for (final recoverReceipt in [false, true]) {
      final action = recoverReceipt ? 'receipt recovery' : 'lesson submission';
      test('refreshes mounted previews after $action', () async {
        await expectPreviewGenerations(1);

        final pending = recoverReceipt
            ? service.lookupSubmission(
                lessonId: 'N4-lesson',
                submission: submission,
                jlptLevel: 'N4',
              )
            : service.submitSubmission(
                lessonId: 'N4-lesson',
                submission: submission,
                jlptLevel: 'N4',
              );
        await expectPreviewGenerations(1);
        repository.submissionResponse.complete(_receiptFor(submission));
        await pending;

        await expectPreviewGenerations(2);
      });
    }

    test('preserves previews if submission fails or no receipt exists',
        () async {
      await expectPreviewGenerations(1);
      final pending = service.submitSubmission(
        lessonId: 'N4-lesson',
        submission: submission,
        jlptLevel: 'N4',
      );
      final failure = expectLater(pending, throwsStateError);
      repository.submissionResponse.completeError(StateError('Network failed'));
      await failure;
      await expectPreviewGenerations(1);

      repository.submissionResponse = Completer()..complete(null);
      final result = await service.lookupSubmission(
        lessonId: 'N4-lesson',
        submission: submission,
        jlptLevel: 'N4',
      );
      expect(result, isNull);
      await expectPreviewGenerations(1);
    });

    test('ignores a completed receipt for the previous account', () async {
      await expectPreviewGenerations(1);
      final pending = service.submitSubmission(
        lessonId: 'N4-lesson',
        submission: submission,
        jlptLevel: 'N4',
      );
      account = 'new-account';
      container.invalidate(currentAccountIdProvider);
      await expectPreviewGenerations(2);
      repository.submissionResponse.complete(_receiptFor(submission));
      await pending;
      await expectPreviewGenerations(2);
    });
  });
}

LessonSubmissionReceiptModel _receiptFor(LessonSubmissionDraft submission) =>
    LessonSubmissionReceiptModel(
      submissionId: submission.submissionId,
      processedAt: DateTime.utc(2026, 12, 10),
      result: const LessonSubmitResultModel(
        scoreCorrect: 1,
        scoreTotal: 1,
        results: [],
        status: 'COMPLETED',
      ),
    );

String _status(ChapterListModel chapters) =>
    chapters.chapters.single.lessons.single.status;

class _FakeStudyRepository extends Fake implements StudyRepository {
  final fetchCalls = <String, int>{};
  final previewCalls = <({String category, String jlptLevel}), int>{};
  Completer<LessonSubmissionReceiptModel?> submissionResponse = Completer();
  String? startedLessonId;
  Object? startError;

  @override
  Future<LessonSubmissionReceiptModel> submitLessonIdempotent(
      String lessonId, LessonSubmissionDraft submission) async {
    return (await submissionResponse.future)!;
  }

  @override
  Future<LessonSubmissionReceiptModel?> fetchLessonSubmission(
      String lessonId, String submissionId, String expectedUserId) {
    return submissionResponse.future;
  }

  @override
  Future<SmartPreviewModel> fetchSmartPreview(
      {String category = 'VOCABULARY', String jlptLevel = 'N5'}) async {
    final calls = previewCalls.update(
      (category: category, jlptLevel: jlptLevel),
      (previous) => previous + 1,
      ifAbsent: () => 1,
    );
    return SmartPreviewModel(
      poolSize: PoolSize(newReady: 0, reviewDue: calls, retryDue: 0),
      sessionDistribution: SessionDistribution(
          newCount: 0, review: calls, retry: 0, total: calls),
      dailyGoal: 10,
      todayCompleted: 0,
      overallProgress:
          OverallProgress(total: 10, studied: 0, mastered: 0, percentage: 0),
    );
  }

  @override
  Future<ChapterListModel> fetchChapters(String jlptLevel) async {
    fetchCalls.update(jlptLevel, (count) => count + 1, ifAbsent: () => 1);
    final lessonId = '$jlptLevel-lesson';
    return ChapterListModel(
      chapters: [
        ChapterModel(
          id: '$jlptLevel-chapter',
          jlptLevel: jlptLevel,
          partNo: 1,
          chapterNo: 1,
          title: 'Chapter',
          lessons: [
            LessonSummaryModel(
              id: lessonId,
              lessonNo: 1,
              chapterLessonNo: 1,
              title: 'Lesson',
              topic: 'Topic',
              estimatedMinutes: 10,
              status:
                  startedLessonId == lessonId ? 'IN_PROGRESS' : 'NOT_STARTED',
              scoreCorrect: 0,
              scoreTotal: 0,
            ),
          ],
          completedLessons: 0,
          totalLessons: 1,
        ),
      ],
    );
  }

  @override
  Future<LessonProgressModel> startLesson(String lessonId) async {
    if (startError != null) throw startError!;
    startedLessonId = lessonId;
    return const LessonProgressModel(
      status: 'IN_PROGRESS',
      attempts: 1,
      scoreCorrect: 0,
      scoreTotal: 0,
    );
  }
}
