import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons/lucide_icons.dart';
import '../../../core/auth/current_account_provider.dart';
import '../../../core/constants/sizes.dart';
import '../providers/learned_words_provider.dart';
import 'widgets/learned_words_content.dart';
import 'widgets/learned_words_filter_chips.dart';
import 'widgets/learned_words_overview.dart';
import 'widgets/learned_words_search_field.dart';
import 'widgets/learned_words_sort_tabs.dart';

class LearnedWordsPage extends ConsumerStatefulWidget {
  const LearnedWordsPage({super.key});

  @override
  ConsumerState<LearnedWordsPage> createState() => _LearnedWordsPageState();
}

class _LearnedWordsPageState extends ConsumerState<LearnedWordsPage> {
  final _searchController = TextEditingController();
  final _messenger = GlobalKey<ScaffoldMessengerState>();

  @override
  void initState() {
    super.initState();
    final owner = ref.read(currentAccountIdProvider);
    ref.listenManual(currentAccountIdProvider, (_, nextOwner) {
      _searchController.clear();
      scheduleMicrotask(() => _refreshFor(nextOwner));
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _refreshFor(owner));
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _refreshFor(String? owner) {
    if (mounted &&
        owner != null &&
        ref.read(currentAccountReaderProvider)() == owner) {
      unawaited(ref.read(learnedWordsProvider.notifier).refresh());
    }
  }

  static const _sortOptions = [
    ('recent', '최신순'),
    ('alphabetical', '가나다순'),
    ('most-studied', '많이 푼 순'),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final owner = ref.watch(currentAccountIdProvider);
    final isCurrent =
        owner != null && ref.watch(currentAccountReaderProvider)() == owner;
    final snapshot = ref.watch(learnedWordsProvider);
    final learnedWords = isCurrent ? snapshot : const LearnedWordsState();
    final controller = ref.read(learnedWordsProvider.notifier);
    ref.listen(
      learnedWordsProvider
          .select((state) => state.hasResult ? state.error : null),
      (_, error) {
        final messenger = _messenger.currentState;
        messenger?.hideCurrentSnackBar();
        if (error == null ||
            owner == null ||
            ref.read(currentAccountReaderProvider)() != owner) {
          return;
        }
        messenger?.showSnackBar(
          SnackBar(
            content: const Text('학습한 단어를 갱신하지 못했어요.'),
            action: SnackBarAction(
              label: '다시 시도',
              onPressed: () => _refreshFor(owner),
            ),
          ),
        );
      },
    );

    return ScaffoldMessenger(
      key: _messenger,
      child: Scaffold(
        body: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(AppSizes.pageHorizontal,
                    AppSizes.md, AppSizes.pageHorizontal, 0),
                child: Row(
                  children: [
                    GestureDetector(
                      onTap: () => Navigator.of(context).pop(),
                      child: const Icon(LucideIcons.arrowLeft, size: 20),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      '내가 학습한 단어',
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              LearnedWordsOverview(
                key: const ValueKey('learned-words-overview'),
                summary: learnedWords.summary,
                loading: learnedWords.loading,
              ),
              const SizedBox(height: 12),
              LearnedWordsSearchField(
                key: const ValueKey('learned-words-search'),
                controller: _searchController,
                onChanged: (search) =>
                    unawaited(controller.changeSearch(search)),
              ),
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: LearnedWordsSortTabs(
                  key: const ValueKey('learned-words-sort'),
                  sortOptions: _sortOptions,
                  activeSort: learnedWords.sort,
                  onSortChanged: (sort) =>
                      unawaited(controller.changeSort(sort)),
                ),
              ),
              const SizedBox(height: 8),
              LearnedWordsFilterChips(
                key: const ValueKey('learned-words-filter'),
                activeFilter: learnedWords.filter,
                onFilterChanged: (filter) =>
                    unawaited(controller.changeFilter(filter)),
              ),
              const SizedBox(height: 12),
              Expanded(
                child: LearnedWordsContent(
                  loading: learnedWords.loading,
                  hasResult: learnedWords.hasResult,
                  error: learnedWords.error,
                  entries: learnedWords.entries,
                  totalPages: learnedWords.totalPages,
                  page: learnedWords.page,
                  search: learnedWords.search,
                  filter: learnedWords.filter,
                  expandedId: learnedWords.expandedId,
                  onRetry: controller.refresh,
                  onToggleExpand: controller.toggleExpanded,
                  onPagePrev: controller.previousPage,
                  onPageNext: controller.nextPage,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
