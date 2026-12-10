import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../home/providers/home_provider.dart';
import 'study_provider.dart';
import 'saved_quiz_provider.dart';

final quizProgressRefreshProvider = Provider<QuizProgressRefresh>((ref) {
  return QuizProgressRefresh(ref);
});

/// Reload saved answers and the next quiz preview when progress may change.
class QuizProgressRefresh {
  const QuizProgressRefresh(this._ref);

  final Ref _ref;

  void refresh() {
    _refreshQuizLists();
    if (_ref.mounted) _ref.invalidate(dashboardProvider);
  }

  /// Answer acknowledgments have already refreshed the dashboard.
  void afterSavingAnswers() => _refreshQuizLists(restartActiveRefresh: true);

  void afterUnconfirmedStart() => _refreshSavedList(restartActiveRefresh: true);

  /// The completion service refreshes activity as part of the same receipt.
  void afterCompletion() {
    _refreshQuizLists();
    if (_ref.mounted) _ref.invalidate(reviewSummaryProvider);
  }

  void _refreshQuizLists({bool restartActiveRefresh = false}) {
    if (!_ref.mounted) return;
    _ref.invalidate(incompleteQuizProvider);
    _refreshSavedList(restartActiveRefresh: restartActiveRefresh);
    _ref.invalidate(smartPreviewProvider);
  }

  void _refreshSavedList({required bool restartActiveRefresh}) {
    if (!_ref.mounted || !_ref.exists(savedQuizListProvider)) return;
    unawaited(_ref
        .read(savedQuizListProvider.notifier)
        .refresh(restartActiveRefresh: restartActiveRefresh));
  }
}
