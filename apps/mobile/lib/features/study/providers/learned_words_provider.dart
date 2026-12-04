import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sentry_flutter/sentry_flutter.dart';

import '../../../core/auth/current_account_provider.dart';
import '../data/models/word_entry_model.dart';
import 'study_provider.dart';

class LearnedWordsState {
  const LearnedWordsState({
    this.loading = true,
    this.hasResult = false,
    this.entries = const [],
    this.summary,
    this.totalPages = 1,
    this.page = 1,
    this.sort = 'recent',
    this.search = '',
    this.filter = 'ALL',
    this.error,
    this.expandedId,
  });

  static const _unchanged = Object();

  final bool loading;
  final bool hasResult;
  final List<LearnedWordModel> entries;
  final LearnedWordsSummary? summary;
  final int totalPages;
  final int page;
  final String sort;
  final String search;
  final String filter;
  final String? error;
  final String? expandedId;

  LearnedWordsState copyWith({
    bool? loading,
    bool? hasResult,
    List<LearnedWordModel>? entries,
    Object? summary = _unchanged,
    int? totalPages,
    int? page,
    String? sort,
    String? search,
    String? filter,
    Object? error = _unchanged,
    Object? expandedId = _unchanged,
  }) {
    return LearnedWordsState(
      loading: loading ?? this.loading,
      hasResult: hasResult ?? this.hasResult,
      entries: entries ?? this.entries,
      summary: identical(summary, _unchanged)
          ? this.summary
          : summary as LearnedWordsSummary?,
      totalPages: totalPages ?? this.totalPages,
      page: page ?? this.page,
      sort: sort ?? this.sort,
      search: search ?? this.search,
      filter: filter ?? this.filter,
      error: identical(error, _unchanged) ? this.error : error as String?,
      expandedId: identical(expandedId, _unchanged)
          ? this.expandedId
          : expandedId as String?,
    );
  }

  LearnedWordsState withoutResults() => copyWith(
        hasResult: false,
        entries: const [],
        totalPages: 1,
        expandedId: null,
      );
}

class LearnedWordsController extends Notifier<LearnedWordsState> {
  static const _searchDebounce = Duration(milliseconds: 300);

  int _requestSerial = 0;
  String? _owner;

  @override
  LearnedWordsState build() {
    _owner = ref.watch(currentAccountIdProvider);
    ref.onDispose(() => _requestSerial++);
    return const LearnedWordsState();
  }

  Future<void> refresh() => _load(state);

  Future<void> _load(LearnedWordsState query) async {
    final owner = _owner;
    if (!_isCurrentOwner(owner)) return;
    final requestId = ++_requestSerial;
    var page = query.page;
    state = query.copyWith(loading: true, error: null);

    try {
      final repository = ref.read(studyRepositoryProvider);
      while (true) {
        final data = await repository.fetchLearnedWords(
          page: page,
          sort: query.sort,
          search: query.search,
          filter: query.filter,
        );
        if (!_isCurrent(requestId, owner)) return;
        final lastPage = math.max(1, data.totalPages);
        if (page > lastPage) {
          page = lastPage;
          continue;
        }
        final expanded = state.expandedId;
        state = state.copyWith(
          loading: false,
          hasResult: true,
          entries: data.entries,
          summary: data.summary,
          page: page,
          totalPages: lastPage,
          expandedId: data.entries.any((entry) => entry.id == expanded)
              ? expanded
              : null,
        );
        return;
      }
    } catch (error, stackTrace) {
      if (!_isCurrent(requestId, owner)) return;
      unawaited(Sentry.captureException(error, stackTrace: stackTrace));
      state = state.copyWith(
        loading: false,
        error: '데이터를 불러올 수 없습니다.',
      );
    }
  }

  bool _isCurrentOwner(String? owner) =>
      ref.mounted &&
      owner != null &&
      _owner == owner &&
      ref.read(currentAccountReaderProvider)() == owner;

  bool _isCurrent(int requestId, String? owner) =>
      requestId == _requestSerial && _isCurrentOwner(owner);

  Future<void> changeSearch(String search) async {
    final owner = _owner;
    if (!_isCurrentOwner(owner) || state.search == search) return;
    final requestId = ++_requestSerial;
    state = state.withoutResults().copyWith(
          search: search,
          page: 1,
          loading: true,
          error: null,
        );
    await Future<void>.delayed(_searchDebounce);
    if (_isCurrent(requestId, owner)) await refresh();
  }

  Future<void> changeSort(String sort) async {
    if (state.sort == sort) return;
    await _load(state.withoutResults().copyWith(sort: sort, page: 1));
  }

  Future<void> changeFilter(String filter) async {
    if (state.filter == filter) return;
    await _load(state.withoutResults().copyWith(filter: filter, page: 1));
  }

  Future<void> previousPage() async {
    if (state.loading || state.page <= 1) return;
    await _load(state.withoutResults().copyWith(page: state.page - 1));
  }

  Future<void> nextPage() async {
    if (state.loading || state.page >= state.totalPages) return;
    await _load(state.withoutResults().copyWith(page: state.page + 1));
  }

  void toggleExpanded(String id) {
    if (!_isCurrentOwner(_owner)) return;
    state = state.copyWith(
      expandedId: state.expandedId == id ? null : id,
    );
  }
}

final learnedWordsProvider =
    NotifierProvider.autoDispose<LearnedWordsController, LearnedWordsState>(
  LearnedWordsController.new,
);
