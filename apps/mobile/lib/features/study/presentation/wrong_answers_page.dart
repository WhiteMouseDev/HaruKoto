import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../../core/auth/current_account_provider.dart';
import '../../../core/constants/colors.dart';
import '../../../core/providers/user_preferences_provider.dart';
import '../../../core/theme/text_theme.dart';
import '../data/models/word_entry_model.dart';
import '../providers/wrong_answers_provider.dart';
import 'quiz_launch.dart';
import 'widgets/wrong_answers_content.dart';
import 'wrong_word_practice_page.dart';

class WrongAnswersPage extends ConsumerStatefulWidget {
  const WrongAnswersPage({super.key});

  @override
  ConsumerState<WrongAnswersPage> createState() => _WrongAnswersPageState();
}

class _WrongAnswersPageState extends ConsumerState<WrongAnswersPage> {
  final _search = TextEditingController();
  final _scroll = ScrollController();
  bool _openingWordPractice = false;

  @override
  void initState() {
    super.initState();
    ref.listenManual(currentAccountIdProvider, (_, owner) {
      _search.clear();
      if (_scroll.hasClients) _scroll.jumpTo(0);
      // Account-dependent providers may still be invalidating in this callback.
      scheduleMicrotask(() => _refreshFor(owner));
    });
    final owner = ref.read(currentAccountIdProvider);
    WidgetsBinding.instance.addPostFrameCallback((_) => _refreshFor(owner));
  }

  @override
  void dispose() {
    _search.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _saveToWordbook(WrongEntryModel entry) async {
    final owner = ref.read(currentAccountReaderProvider)();
    final saved =
        await ref.read(wrongAnswersProvider.notifier).saveToWordbook(entry);
    if (!mounted ||
        saved ||
        ref.read(currentAccountReaderProvider)() != owner) {
      return;
    }

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('단어장에 저장하지 못했습니다')),
    );
  }

  void _refreshFor(String? owner) {
    if (mounted &&
        owner != null &&
        ref.read(currentAccountReaderProvider)() == owner) {
      unawaited(ref.read(wrongAnswersProvider.notifier).refresh());
    }
  }

  void _fromTop(Future<void> Function() action) {
    FocusScope.of(context).unfocus();
    if (_scroll.hasClients) _scroll.jumpTo(0);
    unawaited(action());
  }

  void _startReviewQuiz(WrongAnswersSummary summary) {
    final owner = ref.read(currentAccountIdProvider);
    if (summary.remaining <= 0 ||
        owner == null ||
        ref.read(currentAccountReaderProvider)() != owner) {
      return;
    }
    final level = ref.read(userPreferencesProvider).jlptLevel;
    openQuizPageForSession(
      context,
      quizType: 'VOCABULARY',
      jlptLevel: level,
      count: summary.remaining.clamp(1, 20),
      mode: 'review',
    );
  }

  Future<void> _practiceWord(WrongEntryModel entry) async {
    final owner = ref.read(currentAccountIdProvider);
    if (_openingWordPractice ||
        owner == null ||
        ref.read(currentAccountReaderProvider)() != owner) {
      return;
    }

    setState(() => _openingWordPractice = true);
    FocusManager.instance.primaryFocus?.unfocus();
    final route = MaterialPageRoute<void>(
      builder: (_) => WrongWordPracticePage(
        accountId: owner,
        vocabularyId: entry.vocabularyId,
      ),
    );
    try {
      await Navigator.of(context, rootNavigator: true).push(route);
      await route.completed;
    } finally {
      if (mounted) setState(() => _openingWordPractice = false);
    }
  }

  void _openStudy() {
    final router = GoRouter.maybeOf(context);
    if (router != null) {
      router.go('/study');
    } else {
      unawaited(Navigator.maybePop(context));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final foreground = theme.brightness == Brightness.light
        ? AppColors.redesignForeground
        : theme.colorScheme.onSurface;
    final owner = ref.watch(currentAccountIdProvider);
    final isCurrent =
        owner != null && ref.watch(currentAccountReaderProvider)() == owner;
    final snapshot = ref.watch(wrongAnswersProvider);
    final wrongAnswers = isCurrent ? snapshot : const WrongAnswersState();
    final controller = ref.read(wrongAnswersProvider.notifier);
    ref.listen(
      wrongAnswersProvider.select((state) => state.supportsSearchAndStatus),
      (previous, supported) {
        if (previous == true && !supported) _search.clear();
      },
    );
    ref.listen(wrongAnswersProvider, (_, state) {
      if (state.error == null || !state.hasResult) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('오답노트를 갱신하지 못했어요.'),
          action: SnackBarAction(
            label: '다시 시도',
            onPressed: () => unawaited(controller.refresh()),
          ),
        ),
      );
    });

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        centerTitle: false,
        toolbarHeight: 66,
        leadingWidth: 52,
        titleSpacing: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        backgroundColor: theme.scaffoldBackgroundColor,
        foregroundColor: foreground,
        leading: Padding(
          padding: const EdgeInsetsDirectional.only(start: 8),
          child: IconButton(
            onPressed: () => Navigator.maybePop(context),
            tooltip: MaterialLocalizations.of(context).backButtonTooltip,
            icon: const Icon(LucideIcons.arrowLeft, size: 20),
          ),
        ),
        title: const Text(
          '오답노트',
          style: TextStyle(
            fontFamily: redesignFontFamily,
            fontSize: 20,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      body: SafeArea(
        top: false,
        child: ExcludeFocus(
          excluding: _openingWordPractice,
          child: WrongAnswersContent(
            state: wrongAnswers,
            searchController: _search,
            scrollController: _scroll,
            onRetry: controller.refresh,
            onOpenStudy: _openStudy,
            onStartReview: _startReviewQuiz,
            onSearchChanged: controller.changeSearch,
            onStatusChanged: controller.changeStatus,
            onClearFilters: () {
              _search.clear();
              unawaited(controller.clearFilters());
            },
            onSortChanged: (sort) {
              if (sort != wrongAnswers.sort) {
                _fromTop(() => controller.changeSort(sort));
              }
            },
            onToggleExpand: controller.toggleExpanded,
            onSaveToWordbook: _saveToWordbook,
            onPracticeWord: (entry) => unawaited(_practiceWord(entry)),
            onPagePrev: () => _fromTop(controller.previousPage),
            onPageNext: () => _fromTop(controller.nextPage),
          ),
        ),
      ),
    );
  }
}
