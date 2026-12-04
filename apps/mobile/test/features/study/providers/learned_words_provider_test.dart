import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:harukoto_mobile/core/auth/current_account_provider.dart';
import 'package:harukoto_mobile/features/study/data/models/word_entry_model.dart';
import 'package:harukoto_mobile/features/study/domain/study_repository.dart';
import 'package:harukoto_mobile/features/study/providers/learned_words_provider.dart';
import 'package:harukoto_mobile/features/study/providers/study_provider.dart';

void main() {
  group('LearnedWordsController', () {
    test('refresh loads entries and summary from the repository', () async {
      final repository = _FakeStudyRepository();
      final container = _buildContainer(repository);
      final sub = container.listen(learnedWordsProvider, (_, __) {});
      addTearDown(sub.close);
      addTearDown(container.dispose);

      await container.read(learnedWordsProvider.notifier).refresh();

      final state = container.read(learnedWordsProvider);
      expect(repository.fetchCalls, 1);
      expect(repository.lastPage, 1);
      expect(repository.lastSort, 'recent');
      expect(repository.lastSearch, '');
      expect(repository.lastFilter, 'ALL');
      expect(state.loading, isFalse);
      expect(state.entries, repository.entries);
      expect(state.summary, repository.summary);
      expect(state.totalPages, 3);
    });

    test('search sort and filter changes reset pagination and expansion',
        () async {
      final repository = _FakeStudyRepository();
      final container = _buildContainer(repository);
      final sub = container.listen(learnedWordsProvider, (_, __) {});
      addTearDown(sub.close);
      addTearDown(container.dispose);

      final notifier = container.read(learnedWordsProvider.notifier);
      await notifier.refresh();
      await notifier.nextPage();
      notifier.toggleExpanded('learned-1');
      await notifier.changeSearch('食べる');
      await notifier.changeSort('alphabetical');
      await notifier.changeFilter('MASTERED');

      final state = container.read(learnedWordsProvider);
      expect(repository.fetchCalls, 5);
      expect(state.page, 1);
      expect(state.search, '食べる');
      expect(state.sort, 'alphabetical');
      expect(state.filter, 'MASTERED');
      expect(state.expandedId, isNull);
      expect(repository.lastPage, 1);
      expect(repository.lastSearch, '食べる');
      expect(repository.lastSort, 'alphabetical');
      expect(repository.lastFilter, 'MASTERED');
    });

    test('pagination loads previous and next pages within bounds', () async {
      final repository = _FakeStudyRepository();
      final container = _buildContainer(repository);
      final sub = container.listen(learnedWordsProvider, (_, __) {});
      addTearDown(sub.close);
      addTearDown(container.dispose);

      final notifier = container.read(learnedWordsProvider.notifier);
      await notifier.refresh();
      await notifier.previousPage();
      expect(container.read(learnedWordsProvider).page, 1);
      expect(repository.fetchCalls, 1);

      await notifier.nextPage();
      expect(container.read(learnedWordsProvider).page, 2);
      expect(repository.lastPage, 2);

      await notifier.nextPage();
      await notifier.nextPage();
      expect(container.read(learnedWordsProvider).page, 3);
      expect(repository.fetchCalls, 3);
    });

    test('toggleExpanded opens and closes the selected word card', () {
      final repository = _FakeStudyRepository();
      final container = _buildContainer(repository);
      final sub = container.listen(learnedWordsProvider, (_, __) {});
      addTearDown(sub.close);
      addTearDown(container.dispose);

      final notifier = container.read(learnedWordsProvider.notifier);
      notifier.toggleExpanded('learned-1');
      expect(container.read(learnedWordsProvider).expandedId, 'learned-1');

      notifier.toggleExpanded('learned-1');
      expect(container.read(learnedWordsProvider).expandedId, isNull);
    });

    test('refresh retains only the completed page for the same conditions',
        () async {
      final repository = _DeferredStudyRepository();
      final container = _buildContainer(repository);
      addTearDown(container.dispose);
      final sub = container.listen(learnedWordsProvider, (_, __) {});
      addTearDown(sub.close);
      final notifier = container.read(learnedWordsProvider.notifier);

      final initial = notifier.refresh();
      repository.requests.single.complete(repository.result());
      await initial;
      notifier.toggleExpanded('learned-1');

      final failedRefresh = notifier.refresh();
      expect(sub.read().loading, isTrue);
      expect(sub.read().hasResult, isTrue);
      expect(sub.read().entries, repository.entries);
      expect(sub.read().expandedId, 'learned-1');
      repository.requests.last.completeError(StateError('refresh failed'));
      await failedRefresh;
      expect(sub.read().error, isNotNull);
      expect(sub.read().entries, repository.entries);

      final pagination = notifier.nextPage();
      expect(sub.read().page, 2);
      expect(sub.read().hasResult, isFalse);
      expect(sub.read().entries, isEmpty);
      expect(sub.read().expandedId, isNull);
      expect(sub.read().summary, repository.summary);
      repository.requests.last.complete(repository.result());
      await pagination;
      expect(sub.read().hasResult, isTrue);

      final pageRefresh = notifier.refresh();
      expect(sub.read().entries, repository.entries);
      expect(repository.lastPage, 2);
      repository.requests.last.complete(repository.result(empty: true));
      await Future<void>.delayed(Duration.zero);
      expect(repository.lastPage, 1);
      repository.requests.last.complete(repository.result(empty: true));
      await pageRefresh;
      expect(sub.read().page, 1);
      expect(sub.read().hasResult, isTrue);
      expect(sub.read().entries, isEmpty);

      final emptyRefresh = notifier.refresh();
      expect(sub.read().hasResult, isTrue);
      repository.requests.last
          .completeError(StateError('empty refresh failed'));
      await emptyRefresh;
      expect(sub.read().hasResult, isTrue);
      expect(sub.read().error, isNotNull);
    });

    test('overlapping search, sort and filter discard older results', () async {
      final repository = _DeferredStudyRepository();
      final container = _buildContainer(repository);
      addTearDown(container.dispose);
      final sub = container.listen(learnedWordsProvider, (_, __) {});
      addTearDown(sub.close);
      final notifier = container.read(learnedWordsProvider.notifier);

      final initial = notifier.refresh();
      repository.requests.last.complete(repository.result());
      await initial;
      final obsoleteRefresh = notifier.refresh();
      final search = notifier.changeSearch('찾을 단어');
      expect(sub.read().loading, isTrue);
      expect(sub.read().entries, isEmpty);
      expect(sub.read().hasResult, isFalse);
      expect(sub.read().search, '찾을 단어');
      final sort = notifier.changeSort('alphabetical');
      expect(repository.lastSearch, '찾을 단어');
      final filter = notifier.changeFilter('MASTERED');
      expect(repository.lastSort, 'alphabetical');
      expect(repository.lastFilter, 'MASTERED');
      repository.requests[2].complete(repository.result());
      repository.requests[1].completeError(StateError('old request failed'));
      await Future.wait([sort, obsoleteRefresh]);
      expect(sub.read().entries, isEmpty);
      expect(sub.read().error, isNull);
      repository.requests.last.complete(repository.result(empty: true));
      await Future.wait([search, filter]);
      expect(repository.requests, hasLength(4));
      expect(sub.read().entries, isEmpty);
      expect(sub.read().hasResult, isTrue);
      expect(sub.read().filter, 'MASTERED');
    });

    test('late rows and a pending search never transfer to a new account',
        () async {
      final repository = _DeferredStudyRepository();
      var account = 'first';
      final container = _buildContainer(repository, () => account);
      addTearDown(container.dispose);
      final sub = container.listen(learnedWordsProvider, (_, __) {});
      addTearDown(sub.close);
      final notifier = container.read(learnedWordsProvider.notifier);

      final initial = notifier.refresh();
      repository.requests.last.complete(repository.result());
      await initial;
      final previousAccountRefresh = notifier.refresh();
      final previousAccountSearch = notifier.changeSearch('old query');
      account = 'second';
      container.invalidate(currentAccountIdProvider);
      await container.pump();
      expect(sub.read().search, isEmpty);
      expect(sub.read().summary, isNull);
      expect(sub.read().entries, isEmpty);

      final nextAccountRefresh =
          container.read(learnedWordsProvider.notifier).refresh();
      repository.requests[1].complete(repository.result());
      await previousAccountRefresh;
      expect(sub.read().entries, isEmpty);
      expect(sub.read().summary, isNull);
      repository.requests.last.complete(repository.result(empty: true));
      await Future.wait([nextAccountRefresh, previousAccountSearch]);
      expect(repository.requests, hasLength(3));
      expect(sub.read().hasResult, isTrue);
      expect(sub.read().entries, isEmpty);
    });
  });
}

ProviderContainer _buildContainer(
  StudyRepository repository, [
  String Function()? readAccount,
]) {
  final account = readAccount ?? () => 'learner';
  return ProviderContainer(
    overrides: [
      currentAccountIdProvider.overrideWith((_) => account()),
      currentAccountReaderProvider.overrideWithValue(account),
      studyRepositoryProvider.overrideWith((ref) => repository),
    ],
  );
}

typedef _LearnedWordsResult = ({
  List<LearnedWordModel> entries,
  int total,
  int totalPages,
  LearnedWordsSummary summary,
});

class _FakeStudyRepository extends Fake implements StudyRepository {
  final entries = const [
    LearnedWordModel(
      id: 'learned-1',
      vocabularyId: 'vocab-1',
      word: '食べる',
      reading: 'たべる',
      meaningKo: '먹다',
      jlptLevel: 'N5',
      correctCount: 3,
      incorrectCount: 1,
      streak: 2,
      mastered: false,
    ),
  ];
  final summary = const LearnedWordsSummary(
    totalLearned: 12,
    mastered: 4,
    learning: 8,
  );

  int fetchCalls = 0;
  int? lastPage;
  String? lastSort;
  String? lastSearch;
  String? lastFilter;

  @override
  Future<_LearnedWordsResult> fetchLearnedWords({
    int page = 1,
    String sort = 'recent',
    String search = '',
    String filter = 'ALL',
    int limit = 20,
  }) async {
    fetchCalls++;
    lastPage = page;
    lastSort = sort;
    lastSearch = search;
    lastFilter = filter;
    return result();
  }

  _LearnedWordsResult result({bool empty = false}) => (
        entries: empty ? const [] : entries,
        total: empty ? 0 : entries.length,
        totalPages: empty ? 0 : 3,
        summary: summary,
      );
}

class _DeferredStudyRepository extends _FakeStudyRepository {
  final requests = <Completer<_LearnedWordsResult>>[];

  @override
  Future<_LearnedWordsResult> fetchLearnedWords({
    int page = 1,
    String sort = 'recent',
    String search = '',
    String filter = 'ALL',
    int limit = 20,
  }) {
    lastPage = page;
    lastSort = sort;
    lastSearch = search;
    lastFilter = filter;
    final request = Completer<_LearnedWordsResult>();
    requests.add(request);
    return request.future;
  }
}
