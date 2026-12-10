import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../home/providers/home_provider.dart';
import 'study_provider.dart';
import 'saved_quiz_provider.dart';

final quizProgressRefreshProvider = Provider<QuizProgressRefresh>((ref) {
  return QuizProgressRefresh(ref);
});

/// Reload saved answers and the next quiz preview after leaving a quiz or
/// returning to the app. Home stays mounted underneath the quiz route.
class QuizProgressRefresh {
  const QuizProgressRefresh(this._ref);

  final Ref _ref;

  void refresh() {
    _refreshQuizLists();
    // Saved answers contribute before the quiz is completed. Home remains
    // mounted under the quiz route, so it must reload on a saved-answer exit.
    if (_ref.mounted) _ref.invalidate(dashboardProvider);
  }

  /// The completion service refreshes activity as part of the same receipt.
  void afterCompletion() {
    _refreshQuizLists();
    if (_ref.mounted) _ref.invalidate(reviewSummaryProvider);
  }

  void _refreshQuizLists() {
    if (!_ref.mounted) return;
    _ref.invalidate(incompleteQuizProvider);
    if (_ref.exists(savedQuizListProvider)) {
      unawaited(_ref.read(savedQuizListProvider.notifier).refresh());
    }
    _ref.invalidate(smartPreviewProvider);
  }
}
