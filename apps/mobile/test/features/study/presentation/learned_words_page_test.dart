import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:harukoto_mobile/core/auth/current_account_provider.dart';
import 'package:harukoto_mobile/features/study/data/models/word_entry_model.dart';
import 'package:harukoto_mobile/features/study/domain/study_repository.dart';
import 'package:harukoto_mobile/features/study/presentation/learned_words_page.dart';
import 'package:harukoto_mobile/features/study/providers/study_provider.dart';

void main() {
  testWidgets('first delay, failure and empty result leave controls anchored',
      (tester) async {
    final repository = _Repository();
    await _mount(tester, repository);
    final bounds = _controlBounds(tester);
    final overview = find.byKey(const ValueKey('learned-words-overview'));
    expect(find.descendant(of: overview, matching: find.text('전체')),
        findsOneWidget);
    expect(find.descendant(of: overview, matching: find.text('마스터')),
        findsOneWidget);
    expect(find.text('0'), findsNothing);
    expect(find.text('아직 학습한 단어가 없어요'), findsNothing);

    repository.requests.single.completeError(StateError('offline'));
    await tester.pumpAndSettle();
    expect(_controlBounds(tester), bounds);
    expect(find.text('데이터를 불러올 수 없습니다.'), findsOneWidget);

    await tester.tap(find.text('다시 시도'));
    await tester.pump();
    expect(_controlBounds(tester), bounds);
    expect(repository.requests, hasLength(2));
    repository.requests.last.complete(_result([]));
    await tester.pumpAndSettle();
    expect(_controlBounds(tester), bounds);
    expect(find.text('아직 학습한 단어가 없어요'), findsOneWidget);
    expect(find.text('0'), findsNWidgets(3));
  });

  testWidgets('pull to refresh and retry retain the current search result',
      (tester) async {
    final repository = _Repository();
    await _mount(tester, repository);
    repository.requests.single.complete(_result([_word]));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), '먹');
    await tester.pump(const Duration(milliseconds: 300));
    expect(repository.searches.last, '먹');
    expect(find.text(_word.word), findsNothing);
    repository.requests.last.complete(_result([_word]));
    await tester.pumpAndSettle();
    tester.testTextInput.hide();
    await tester.pumpAndSettle();

    final row = find.text(_word.word);
    final rowBounds = tester.getRect(row);
    final list = find.byKey(const ValueKey('learned-words-list'));
    await tester.drag(list, const Offset(0, 350));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 180));
    expect(repository.requests, hasLength(3));
    expect(repository.searches.last, '먹');
    expect(tester.getRect(row), rowBounds);

    repository.requests.last.completeError(StateError('refresh failed'));
    await tester.pumpAndSettle();
    expect(find.text('학습한 단어를 갱신하지 못했어요.'), findsOneWidget);
    expect(tester.getRect(row), rowBounds);
    await tester.tap(find.text('다시 시도'));
    await tester.pump();
    expect(repository.requests, hasLength(4));
    expect(repository.searches.last, '먹');
    expect(tester.getRect(row), rowBounds);
    repository.requests.last.complete(_result([_word]));
    await tester.pumpAndSettle();
    expect(tester.getRect(row), rowBounds);
    expect(find.text('학습한 단어를 갱신하지 못했어요.'), findsNothing);
  });
}

List<Rect> _controlBounds(WidgetTester tester) => [
      for (final name in ['overview', 'search', 'sort', 'filter'])
        tester.getRect(find.byKey(ValueKey('learned-words-$name'))),
    ];

Future<void> _mount(WidgetTester tester, _Repository repository) async {
  await tester.binding.setSurfaceSize(const Size(375, 812));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        currentAccountIdProvider.overrideWithValue('owner'),
        currentAccountReaderProvider.overrideWithValue(() => 'owner'),
        studyRepositoryProvider.overrideWithValue(repository),
      ],
      child: const MaterialApp(home: LearnedWordsPage()),
    ),
  );
  await tester.pump();
}

const _word = LearnedWordModel(
  id: 'learned-1',
  vocabularyId: 'vocab-1',
  word: '食べる',
  reading: 'たべる',
  meaningKo: '먹다',
  jlptLevel: 'N5',
  correctCount: 1,
  incorrectCount: 0,
  streak: 1,
  mastered: false,
);

typedef _Result = ({
  List<LearnedWordModel> entries,
  int total,
  int totalPages,
  LearnedWordsSummary summary,
});

_Result _result(List<LearnedWordModel> words) => (
      entries: words,
      total: words.length,
      totalPages: words.isEmpty ? 0 : 1,
      summary: LearnedWordsSummary(
        totalLearned: words.length,
        mastered: 0,
        learning: words.length,
      ),
    );

class _Repository extends Fake implements StudyRepository {
  final requests = <Completer<_Result>>[];
  final searches = <String>[];

  @override
  Future<_Result> fetchLearnedWords({
    int page = 1,
    String sort = 'recent',
    String search = '',
    String filter = 'ALL',
    int limit = 20,
  }) {
    final request = Completer<_Result>();
    requests.add(request);
    searches.add(search);
    return request.future;
  }
}
