import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:harukoto_mobile/core/auth/current_account_provider.dart';
import 'package:harukoto_mobile/core/providers/shared_preferences_provider.dart';
import 'package:harukoto_mobile/core/theme/app_theme.dart';
import 'package:harukoto_mobile/features/study/data/models/quiz_question_model.dart';
import 'package:harukoto_mobile/features/study/data/models/word_entry_model.dart';
import 'package:harukoto_mobile/features/study/domain/study_repository.dart';
import 'package:harukoto_mobile/features/study/presentation/wrong_answers_page.dart';
import 'package:harukoto_mobile/features/study/presentation/wrong_word_practice_page.dart';
import 'package:harukoto_mobile/features/study/providers/study_provider.dart';
import 'package:harukoto_mobile/features/study/providers/wrong_answers_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('the loading header reserves review, filter and sort positions',
      (tester) async {
    tester.view.physicalSize = const Size(375, 812);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final gate = Completer<void>();
    await _pumpPage(tester, _WrongAnswersRepository(readGate: gate));

    final search = find.byType(TextField);
    final sort = find.text('많이 틀린 순');
    final review = find.widgetWithText(FilledButton, '오답 복습 퀴즈 시작');
    final positions = [search, sort, review].map(tester.getTopLeft).toList();
    expect(tester.widget<TextField>(search).enabled, isFalse);
    expect(tester.widget<FilledButton>(review).onPressed, isNull);
    expect(find.text('食べる'), findsNothing);
    gate.complete();
    await tester.pumpAndSettle();

    expect(tester.widget<TextField>(search).enabled, isTrue);
    expect(tester.widget<FilledButton>(review).onPressed, isNotNull);
    expect([search, sort, review].map(tester.getTopLeft), positions);
    expect(find.text('食べる'), findsOneWidget);
  });

  testWidgets('same-query refresh retains rows and changed filters hide them',
      (tester) async {
    final repository = _WrongAnswersRepository();
    await _pumpPage(tester, repository);
    final row = find.text('食べる');
    final initialPosition = tester.getTopLeft(row);

    final gate = repository.readGate = Completer<void>();
    final refresh = tester
        .state<RefreshIndicatorState>(find.byType(RefreshIndicator))
        .show();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();
    expect(repository.sorts, ['most-wrong', 'most-wrong']);
    expect(tester.getTopLeft(row), initialPosition);
    gate.completeError(StateError('offline'));
    await tester.pumpAndSettle();
    await refresh;
    expect(tester.getTopLeft(row), initialPosition);
    expect(find.text('오답노트를 갱신하지 못했어요.'), findsOneWidget);

    final filterGate = repository.readGate = Completer<void>();
    await tester.tap(find.widgetWithText(ChoiceChip, '학습중'));
    await tester.pump();
    expect(row, findsNothing);
    expect(repository.filters.last.$2, WrongAnswerStatus.learning);
    filterGate.complete();
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(row), initialPosition);
  });

  testWidgets('an account switch clears current results and ignores late reads',
      (tester) async {
    var owner = 'first';
    final first = _WrongAnswersRepository();
    final secondGate = Completer<void>();
    final second =
        _WrongAnswersRepository(entries: const [], readGate: secondGate);
    final container = ProviderContainer(
      overrides: [
        currentAccountIdProvider.overrideWith((ref) => owner),
        currentAccountReaderProvider.overrideWithValue(() => owner),
        studyRepositoryProvider.overrideWith(
          (ref) =>
              ref.watch(currentAccountIdProvider) == 'first' ? first : second,
        ),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp(theme: AppTheme.light, home: const WrongAnswersPage()),
    ));
    await tester.pumpAndSettle();
    final row = find.text('食べる');
    expect(row, findsOneWidget);
    final gate = first.readGate = Completer<void>();
    final firstRefresh =
        container.read(wrongAnswersProvider.notifier).refresh();
    owner = 'second';
    container.invalidate(currentAccountIdProvider);
    await tester.pump();
    expect(row, findsNothing);

    gate.complete();
    await firstRefresh;
    await tester.pump();
    expect(row, findsNothing);
    expect(second.sorts, ['most-wrong']);
    secondGate.complete();
    await tester.pumpAndSettle();
    expect(find.text('오답노트 내역이 없어요.'), findsOneWidget);
  });

  testWidgets('wrong answer list sorts, expands and saves through real actions',
      (tester) async {
    final repository = _WrongAnswersRepository();
    await _pumpPage(tester, repository);

    expect(find.text('오답노트'), findsOneWidget);
    expect(find.text('전체 통계'), findsOneWidget);
    expect(find.text('오답 복습 퀴즈 시작'), findsOneWidget);
    expect(find.text('食べる'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);
    expect(find.text('食べ物を食べる。'), findsNothing);

    await tester.tap(find.text('많이 틀린 순'));
    await tester.pumpAndSettle();
    expect(find.text('가나다 순'), findsOneWidget);
    await tester.tap(find.text('최근 순'));
    await tester.pumpAndSettle();
    expect(repository.sorts, ['most-wrong', 'recent']);

    await tester.tap(find.text('食べる'));
    await tester.pumpAndSettle();
    expect(find.text('食べ物を食べる。'), findsOneWidget);
    expect(find.text('음식을 먹다.'), findsOneWidget);
    expect(find.text('정답률'), findsOneWidget);
    expect(find.text('3'), findsNothing);

    final save = find.widgetWithText(OutlinedButton, '단어장에 추가');
    await tester.scrollUntilVisible(
      save.hitTestable(),
      80,
      scrollable: _listScroll,
    );
    await tester.tap(save);
    await tester.pump();
    expect(
      tester
          .widget<OutlinedButton>(
            find.widgetWithText(OutlinedButton, '저장 중'),
          )
          .onPressed,
      isNull,
    );
    repository.saveGate.complete();
    await tester.pumpAndSettle();
    expect(repository.saved, [('食べる', 'QUIZ')]);
    expect(find.text('단어장에 추가됨'), findsOneWidget);

    await tester.ensureVisible(find.text('食べる'));
    await tester.tap(find.text('食べる'));
    await tester.pumpAndSettle();
    expect(find.text('食べ物を食べる。'), findsNothing);
  });

  testWidgets('an initial failure has a real retry and recovers',
      (tester) async {
    final repository = _WrongAnswersRepository(failFirst: true);
    await _pumpPage(tester, repository);

    expect(find.text('오답노트를 불러올 수 없습니다.'), findsOneWidget);
    expect(find.text('오답노트 내역이 없어요.'), findsNothing);
    expect(find.text('다시 시도하기'), findsOneWidget);
    await tester.tap(find.text('다시 시도하기'));
    await tester.pumpAndSettle();
    expect(repository.sorts, ['most-wrong', 'most-wrong']);
    expect(find.text('食べる'), findsOneWidget);
  });

  testWidgets('filters keep the overview and can be reset from empty results',
      (tester) async {
    final repository = _WrongAnswersRepository();
    await _pumpPage(tester, repository);

    final search = find.byType(TextField);
    final all = find.widgetWithText(ChoiceChip, '전체');
    final learning = find.widgetWithText(ChoiceChip, '학습중');
    expect(tester.widget<ChoiceChip>(all).selected, isTrue);
    await tester.tap(learning);
    await tester.pumpAndSettle();
    expect(tester.widget<ChoiceChip>(learning).selected, isTrue);

    await tester.enterText(search, '사과');
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(repository.filters.last, ('사과', WrongAnswerStatus.learning));
    expect(find.text('전체 통계'), findsOneWidget);
    expect(find.text('오답 복습 퀴즈 시작'), findsOneWidget);
    expect(find.text('조건에 맞는 오답이 없어요.'), findsOneWidget);
    expect(find.text('0개'), findsNWidgets(2));
    expect(find.text('오답노트 내역이 없어요.'), findsNothing);

    final reset = find.text('검색·필터 초기화');
    await tester.scrollUntilVisible(
      reset.hitTestable(),
      80,
      scrollable: _listScroll,
    );
    await tester.tap(reset);
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(search).controller?.text, isEmpty);
    expect(tester.widget<ChoiceChip>(all).selected, isTrue);
    expect(repository.filters.last, ('', WrongAnswerStatus.all));
    expect(find.text('食べる'), findsOneWidget);
  });

  testWidgets('the earlier API still supports the list and review actions',
      (tester) async {
    await _pumpPage(tester, _WrongAnswersRepository(supportsFilters: false));

    expect(find.text('食べる'), findsOneWidget);
    expect(find.text('오답 복습 퀴즈 시작'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    expect(find.byType(ChoiceChip), findsNothing);
  });

  testWidgets('empty action opens the Study route', (tester) async {
    final router = GoRouter(
      initialLocation: '/study/wrong-answers',
      routes: [
        GoRoute(
          path: '/study',
          builder: (_, __) => const Scaffold(body: Text('학습 탭 도착')),
          routes: [
            GoRoute(
              path: 'wrong-answers',
              builder: (_, __) => const WrongAnswersPage(),
            ),
          ],
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        currentAccountIdProvider.overrideWithValue('owner'),
        currentAccountReaderProvider.overrideWithValue(() => 'owner'),
        studyRepositoryProvider.overrideWithValue(
          _WrongAnswersRepository(entries: const []),
        ),
      ],
      child: MaterialApp.router(routerConfig: router),
    ));
    await tester.pumpAndSettle();

    expect(find.text('오답노트 내역이 없어요.'), findsOneWidget);
    expect(find.text('학습을 시작해 보세요!'), findsOneWidget);
    expect(find.text('전체 통계'), findsNothing);
    await tester.tap(find.text('학습 시작'));
    await tester.pumpAndSettle();
    expect(find.text('학습 탭 도착'), findsOneWidget);
  });

  testWidgets(
      'practice reads the expanded word and returns to the same filters',
      (tester) async {
    final gate = Completer<QuizQuestionModel>();
    final repository = _WrongAnswersRepository(readPractice: () => gate.future);
    await _pumpPage(tester, repository);

    final action = find.text('이 단어 복습하기');
    final learning = find.widgetWithText(ChoiceChip, '학습중');
    expect(action, findsNothing);
    await tester.tap(learning);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), _entry.word);
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(
      of: find.byKey(const ValueKey('wrong-one')),
      matching: find.text(_entry.word),
    ));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(action.hitTestable(), 80,
        scrollable: _listScroll);
    final readsBeforePractice = repository.filters.length;
    final open = tester.widget<OutlinedButton>(
      find.widgetWithText(OutlinedButton, '이 단어 복습하기'),
    );
    open.onPressed!.call();
    open.onPressed!.call();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(repository.practiced, [_entry.vocabularyId]);
    expect(find.text('복습 문제를 불러오는 중이에요.'), findsOneWidget);
    gate.complete(_practiceQuestion);
    await tester.pumpAndSettle();

    const notice = '이 연습은 학습 기록과 XP에 반영되지 않아요.';
    final confirm = find.widgetWithText(FilledButton, '정답 확인');
    expect(find.text(notice), findsOneWidget);
    expect(tester.widget<FilledButton>(confirm).onPressed, isNull);
    await tester.tap(find.text('보다'));
    await tester.tap(find.text('먹다'));
    await tester.pumpAndSettle();
    expect(find.text('정답이에요!'), findsNothing);
    await tester.tap(confirm);
    await tester.pumpAndSettle();
    expect(find.text('정답이에요!'), findsOneWidget);
    final done = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, '오답노트로 돌아가기'),
    );
    done.onPressed!.call();
    done.onPressed!.call();
    await tester.pumpAndSettle();

    expect(find.byType(WrongWordPracticePage), findsNothing);
    expect(action, findsOneWidget);
    expect(tester.widget<ChoiceChip>(learning).selected, isTrue);
    expect(tester.widget<TextField>(find.byType(TextField)).controller?.text,
        _entry.word);
    expect(
      tester.widget<EditableText>(find.byType(EditableText)).focusNode.hasFocus,
      isFalse,
    );
    expect(repository.filters.length, readsBeforePractice);
    expect(repository.practiced, [_entry.vocabularyId]);
  });

  testWidgets('practice retries the same word and scrolls at large text',
      (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    var shouldFail = true;
    final repository = _WrongAnswersRepository(readPractice: () async {
      if (shouldFail) throw StateError('offline');
      return _practiceQuestion;
    });
    await _pumpPage(tester, repository, textScale: 2);
    await tester.scrollUntilVisible(
      find.text(_entry.word).hitTestable(),
      80,
      scrollable: _listScroll,
    );
    await tester.tap(find.text(_entry.word));
    await tester.pumpAndSettle();
    final action = find.text('이 단어 복습하기');
    await tester.scrollUntilVisible(action.hitTestable(), 80,
        scrollable: _listScroll);
    await tester.tap(action);
    await tester.pumpAndSettle();
    expect(find.text('복습 문제를 불러오지 못했어요.'), findsOneWidget);
    shouldFail = false;
    await tester.tap(find.text('다시 시도하기'));
    await tester.pumpAndSettle();
    expect(repository.practiced, [_entry.vocabularyId, _entry.vocabularyId]);

    final choice = find.text('보다');
    await tester.scrollUntilVisible(choice.hitTestable(), 90,
        scrollable: _listScroll);
    await tester.tap(choice);
    await tester.pumpAndSettle();
    final confirm = find.text('정답 확인');
    await tester.scrollUntilVisible(confirm.hitTestable(), 90,
        scrollable: _listScroll);
    await tester.tap(confirm);
    await tester.pumpAndSettle();
    expect(find.text('아쉬워요!'), findsOneWidget);
    expect(find.text('정답: 먹다'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final (providerOwner, liveOwner) in [
    ('first', 'second'),
    ('second', 'first')
  ]) {
    testWidgets(
        'practice with owner $providerOwner/$liveOwner skips the initial request',
        (tester) async {
      final repository = _WrongAnswersRepository();
      await tester.pumpWidget(ProviderScope(
        overrides: [
          currentAccountIdProvider.overrideWithValue(providerOwner),
          currentAccountReaderProvider.overrideWithValue(() => liveOwner),
          studyRepositoryProvider.overrideWithValue(repository),
        ],
        child: const MaterialApp(
          home: WrongWordPracticePage(
            accountId: 'first',
            vocabularyId: 'vocab-one',
          ),
        ),
      ));
      await tester.pumpAndSettle();

      expect(repository.practiced, isEmpty);
      expect(find.text('계정이 바뀌어 복습을 종료했어요.'), findsOneWidget);
      expect(find.text('정답 확인'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  for (final deliverAuthEvent in [true, false]) {
    testWidgets(
        'practice hides a late answer set with account event delivery $deliverAuthEvent',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      final preferences = await SharedPreferences.getInstance();
      final gate = Completer<QuizQuestionModel>();
      final repository =
          _WrongAnswersRepository(readPractice: () => gate.future);
      var owner = 'first';
      final container = ProviderContainer(
        overrides: [
          currentAccountIdProvider.overrideWith((ref) => owner),
          currentAccountReaderProvider.overrideWithValue(() => owner),
          sharedPreferencesProvider.overrideWithValue(preferences),
          studyRepositoryProvider.overrideWithValue(repository),
        ],
      );
      addTearDown(container.dispose);
      await tester.pumpWidget(UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: WrongWordPracticePage(
            accountId: 'first',
            vocabularyId: 'vocab-one',
          ),
        ),
      ));
      await tester.pump();
      expect(repository.practiced, ['vocab-one']);
      owner = 'second';
      if (deliverAuthEvent) container.invalidate(currentAccountIdProvider);
      gate.complete(_practiceQuestion);
      await tester.pumpAndSettle();
      expect(find.text('계정이 바뀌어 복습을 종료했어요.'), findsOneWidget);
      expect(find.text(_practiceQuestion.questionText), findsNothing);
      expect(find.text('정답 확인'), findsNothing);
    });
  }

  testWidgets('loading and expanded cards fit narrow dark mode and large type',
      (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final gate = Completer<void>();
    await _pumpPage(
      tester,
      _WrongAnswersRepository(readGate: gate),
      textScale: 2,
    );
    expect(find.text('전체 통계'), findsOneWidget);
    expect(find.text('食べる'), findsNothing);
    expect(
      find.byWidgetPredicate((widget) =>
          widget is Semantics && widget.properties.label == '오답 목록을 불러오는 중'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);

    gate.complete();
    await tester.pumpAndSettle();
    final word = find.text('食べる');
    await tester.scrollUntilVisible(
      word.hitTestable(),
      80,
      scrollable: _listScroll,
    );
    await tester.tap(word);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('단어장에 추가').hitTestable(),
      80,
      scrollable: _listScroll,
    );
    expect(find.text('단어장에 추가'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

final _listScroll = find
    .descendant(
      of: find.byType(CustomScrollView),
      matching: find.byType(Scrollable),
    )
    .first;

Future<void> _pumpPage(
  WidgetTester tester,
  _WrongAnswersRepository repository, {
  double textScale = 1,
}) async {
  SharedPreferences.setMockInitialValues({});
  final preferences = await SharedPreferences.getInstance();
  await tester.pumpWidget(ProviderScope(
    overrides: [
      currentAccountIdProvider.overrideWithValue('owner'),
      currentAccountReaderProvider.overrideWithValue(() => 'owner'),
      sharedPreferencesProvider.overrideWithValue(preferences),
      studyRepositoryProvider.overrideWithValue(repository),
    ],
    child: MaterialApp(
      theme: textScale == 1 ? AppTheme.light : AppTheme.dark,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(textScale),
        ),
        child: child!,
      ),
      home: const WrongAnswersPage(),
    ),
  ));
  await tester.pumpAndSettle();
}

class _WrongAnswersRepository extends Fake implements StudyRepository {
  _WrongAnswersRepository({
    this.entries = const [_entry],
    this.failFirst = false,
    this.readGate,
    this.supportsFilters = true,
    this.readPractice,
  });

  final List<WrongEntryModel> entries;
  final bool failFirst;
  Completer<void>? readGate;
  final bool supportsFilters;
  final Future<QuizQuestionModel> Function()? readPractice;
  final saveGate = Completer<void>();
  final sorts = <String>[];
  final filters = <(String, WrongAnswerStatus)>[];
  final saved = <(String, String)>[];
  final practiced = <String>[];

  @override
  Future<QuizQuestionModel> fetchWrongWordPractice(String vocabularyId) {
    practiced.add(vocabularyId);
    return readPractice?.call() ?? Future.value(_practiceQuestion);
  }

  @override
  Future<
      ({
        List<WrongEntryModel> entries,
        int total,
        int totalPages,
        WrongAnswersSummary summary,
        bool supportsSearchAndStatus,
      })> fetchWrongAnswers({
    int page = 1,
    String sort = 'most-wrong',
    int limit = 20,
    String search = '',
    WrongAnswerStatus status = WrongAnswerStatus.all,
  }) async {
    sorts.add(sort);
    filters.add((search, status));
    if (failFirst && sorts.length == 1) throw StateError('offline');
    if (readGate case final gate?) await gate.future;
    final matches =
        entries.where((entry) => entry.word.contains(search)).toList();
    return (
      entries: matches,
      total: matches.length,
      totalPages: 1,
      supportsSearchAndStatus: supportsFilters,
      summary: WrongAnswersSummary(
        totalWrong: entries.length,
        mastered: 0,
        remaining: entries.length,
      ),
    );
  }

  @override
  Future<void> addWord({
    required String word,
    required String reading,
    required String meaningKo,
    String source = 'MANUAL',
    bool preserveExisting = false,
    String? note,
  }) async {
    saved.add((word, source));
    await saveGate.future;
  }
}

const _entry = WrongEntryModel(
  id: 'wrong-one',
  vocabularyId: 'vocab-one',
  word: '食べる',
  reading: 'たべる',
  meaningKo: '먹다',
  jlptLevel: 'N5',
  exampleSentence: '食べ物を食べる。',
  exampleTranslation: '음식을 먹다.',
  correctCount: 2,
  incorrectCount: 3,
  mastered: false,
);

const _practiceQuestion = QuizQuestionModel(
  questionId: 'vocab-one',
  questionText: '食べる',
  questionSubText: 'たべる',
  correctOptionId: 'correct',
  options: [
    QuizOption(id: 'correct', text: '먹다'),
    QuizOption(id: 'other', text: '보다'),
    QuizOption(id: 'another', text: '걷다'),
  ],
);
