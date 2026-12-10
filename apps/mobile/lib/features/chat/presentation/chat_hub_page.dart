import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons/lucide_icons.dart';
import '../../../core/auth/current_account_provider.dart';
import '../../../core/constants/colors.dart';
import '../../../core/constants/sizes.dart';
import '../../../core/providers/user_preferences_provider.dart';
import '../../../core/settings/call_settings.dart';
import '../../../core/theme/haru_typography.dart';
import '../../../shared/widgets/app_segmented_tabs.dart';
import '../../../shared/widgets/call_settings_sheet.dart';
import '../../my/providers/settings_sync_provider.dart';
import '../data/models/conversation_journey_episode.dart';
import '../data/models/scenario_model.dart';
import '../providers/chat_provider.dart';
import '../providers/chat_mode_provider.dart';
import '../providers/conversation_journey_progress_provider.dart';
import 'chat_entry_mode.dart';
import 'conversation_journey_page.dart';
import 'conversation_launch.dart';
import 'conversation_theme_page.dart';
import 'voice_call_launch.dart';
import 'widgets/chat_loading_overlay.dart';
import 'widgets/conversation_journey_card.dart';
import 'widgets/conversation_journey_scene.dart';
import 'widgets/conversation_journey_skeleton.dart';
import 'widgets/scenario_list_view.dart';
import 'widgets/scenario_preparation_sheet.dart';
import 'widgets/voice_tab.dart';
import 'widgets/text_tab.dart';

class ChatHubPage extends ConsumerStatefulWidget {
  const ChatHubPage({super.key});

  @override
  ConsumerState<ChatHubPage> createState() => _ChatHubPageState();
}

class _ChatHubPageState extends ConsumerState<ChatHubPage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  String? _selectedCategory;
  ChatEntryMode _entryMode = ChatEntryMode.text;
  bool _starting = false;
  bool _openingJourney = false;
  bool _openingThemes = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: 2,
      vsync: this,
      initialIndex: ref.read(chatModeProvider),
    );
    _tabController.addListener(_rememberMode);
  }

  void _rememberMode() {
    if (!_tabController.indexIsChanging) {
      unawaited(
          ref.read(chatModeProvider.notifier).select(_tabController.index));
    }
  }

  @override
  void dispose() {
    _tabController.removeListener(_rememberMode);
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _handleStartConversation(
    ScenarioModel scenario, {
    String? expectedAccountId,
  }) async {
    setState(() {
      _starting = true;
      _error = null;
    });
    try {
      final repo = ref.read(chatRepositoryProvider);
      final result = await repo.startConversation(scenario.id);
      if (!mounted) return;
      setState(() => _starting = false);
      if (expectedAccountId != null &&
          ref.read(currentAccountReaderProvider)() != expectedAccountId) {
        return;
      }
      openConversationPage(
        context,
        conversationId: result.conversationId,
        initialScenario: scenario,
        firstMessage: result.firstMessage,
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = '대화를 시작할 수 없습니다.';
        _starting = false;
      });
    }
  }

  Future<void> _handleFreeChat() async {
    setState(() {
      _starting = true;
      _error = null;
    });
    try {
      final repo = ref.read(chatRepositoryProvider);
      final scenarios = await repo.fetchScenarios(category: 'FREE');
      if (!mounted) return;
      if (scenarios.isNotEmpty) {
        await _handleStartConversation(scenarios.first);
      } else {
        setState(() {
          _error = '자유 대화 시나리오가 없습니다.';
          _starting = false;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = '대화를 시작할 수 없습니다.';
        _starting = false;
      });
    }
  }

  Future<void> _openJourney(
    String accountId,
    Map<String, ScenarioModel> available,
    Set<String> practicedIds,
    ConversationJourneyEpisode recommended, {
    bool showAll = false,
    ModalRoute<void>? themeRoute,
  }) async {
    if (!mounted ||
        _openingJourney ||
        _starting ||
        ref.read(currentAccountReaderProvider)() != accountId) {
      return;
    }
    _openingJourney = true;
    try {
      final episode = showAll
          ? await Navigator.of(context, rootNavigator: true)
              .push<ConversationJourneyEpisode>(
              MaterialPageRoute(
                builder: (_) => ConversationJourneyPage(
                  episodes: tokyoFirstDayEpisodes,
                  scenarios: available,
                  practicedIds: practicedIds,
                  recommendedId: recommended.scenarioId,
                ),
              ),
            )
          : recommended;
      if (!mounted ||
          episode == null ||
          ref.read(currentAccountReaderProvider)() != accountId) {
        return;
      }
      final scenario = available[episode.scenarioId];
      if (scenario == null) return;
      final mode = await showModalBottomSheet<ChatEntryMode>(
        context: context,
        useRootNavigator: true,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (_) => ScenarioPreparationSheet(
          scenario: scenario,
          journeyEpisode: episode,
        ),
      );
      if (!mounted ||
          mode == null ||
          ref.read(currentAccountReaderProvider)() != accountId) {
        return;
      }
      if (mode == ChatEntryMode.voice) {
        openVoiceCallPage(context, scenarioId: scenario.id, scenario: scenario);
      } else {
        if (themeRoute != null) {
          final navigator = themeRoute.navigator;
          if (!themeRoute.isCurrent || navigator == null) return;
          navigator.pop();
        }
        await _handleStartConversation(scenario, expectedAccountId: accountId);
      }
    } finally {
      _openingJourney = false;
    }
  }

  Future<void> _showJourneyThemes(String accountId) async {
    if (!mounted ||
        _openingThemes ||
        _openingJourney ||
        _starting ||
        ref.read(currentAccountReaderProvider)() != accountId) {
      return;
    }
    _openingThemes = true;
    try {
      await Navigator.of(context, rootNavigator: true).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => Consumer(
            builder: (context, ref, _) {
              if (ref.watch(currentAccountIdProvider) != accountId ||
                  ref.read(currentAccountReaderProvider)() != accountId) {
                return const ConversationThemePage.accountChanged();
              }
              final catalogProvider = scenarioCatalogProvider('TRAVEL');
              final progressProvider = conversationJourneyProgressProvider(
                accountId,
              );
              final catalog = ref.watch(catalogProvider);
              final progress = ref.watch(progressProvider);
              final snapshot = visibleScenarioCatalog(
                catalog,
                accountId,
                ref.read(currentAccountReaderProvider)(),
              );
              final available = _availableJourneyScenarios(snapshot);
              final catalogFailed = catalog.hasError && !catalog.isLoading;
              final progressFailed = progress.hasError && !progress.isLoading;
              void retry() {
                if (ref.read(currentAccountReaderProvider)() != accountId) {
                  return;
                }
                if (catalogFailed) ref.invalidate(scenariosProvider('TRAVEL'));
                if (progressFailed) ref.invalidate(progressProvider);
              }

              if (available == null) {
                if (snapshot != null) {
                  return ConversationThemePage.empty(
                    onRetryRefresh: catalogFailed ? retry : null,
                  );
                }
                if (catalog.isLoading) {
                  return const ConversationThemePage.loading();
                }
                if (catalogFailed) {
                  return ConversationThemePage.error(onRetry: retry);
                }
                return catalog.hasValue
                    ? const ConversationThemePage.empty()
                    : const ConversationThemePage.loading();
              }

              final practicedIds = retainedChatRead(progress);
              if (practicedIds == null) {
                return progressFailed
                    ? ConversationThemePage.error(onRetry: retry)
                    : const ConversationThemePage.loading();
              }
              return ConversationThemePage(
                practicedCount: practicedIds.length,
                totalCount: tokyoFirstDayEpisodes.length,
                onOpenTheme: () => _openJourney(
                  accountId,
                  available,
                  practicedIds,
                  _recommendEpisode(practicedIds),
                  showAll: true,
                  themeRoute: ModalRoute.of<void>(context),
                ),
                onRetryRefresh: catalogFailed || progressFailed ? retry : null,
              );
            },
          ),
        ),
      );
    } finally {
      _openingThemes = false;
    }
  }

  ConversationJourneyEpisode _recommendEpisode(Set<String> practicedIds) =>
      tokyoFirstDayEpisodes.firstWhere(
        (episode) => !practicedIds.contains(episode.scenarioId),
        orElse: () => tokyoFirstDayEpisodes.first,
      );

  Map<String, ScenarioModel>? _availableJourneyScenarios(
    ScenarioCatalog? catalog,
  ) {
    final scenarios = catalog?.scenarios;
    if (scenarios == null) return null;
    final available = {
      for (final scenario in scenarios) scenario.id: scenario,
    };
    if (!tokyoFirstDayEpisodes
        .every((episode) => available.containsKey(episode.scenarioId))) {
      return null;
    }
    return available;
  }

  Widget _buildJourneyCard(BuildContext context, WidgetRef ref, Widget? child) {
    final accountId = ref.watch(currentAccountIdProvider);
    if (accountId == null) return const SizedBox.shrink();
    final catalogProvider = scenarioCatalogProvider('TRAVEL');
    final progressProvider = conversationJourneyProgressProvider(accountId);
    void openThemes() => _showJourneyThemes(accountId);
    final catalog = ref.watch(catalogProvider);
    final progress = ref.watch(progressProvider);
    // Read progress independently so the scene can decode while the catalog loads.
    ref.listen(progressProvider, (previous, next) {
      final practicedIds = retainedChatRead(next);
      if (practicedIds == null || identical(practicedIds, previous?.value)) {
        return;
      }
      if (ref.read(currentAccountReaderProvider)() != accountId) return;
      final image = ConversationJourneyScene.imageForEpisode(
        _recommendEpisode(practicedIds).number,
      );
      if (image != null) {
        unawaited(precacheImage(image, context, onError: (_, __) {}));
      }
    });

    final activeOwner = ref.read(currentAccountReaderProvider)();
    final snapshot = visibleScenarioCatalog(catalog, accountId, activeOwner);
    final available = _availableJourneyScenarios(snapshot);
    final catalogFailed = catalog.hasError && !catalog.isLoading;
    final progressFailed = progress.hasError && !progress.isLoading;
    void retry() {
      if (ref.read(currentAccountReaderProvider)() != accountId) return;
      if (catalogFailed) ref.invalidate(scenariosProvider('TRAVEL'));
      if (progressFailed) ref.invalidate(progressProvider);
    }

    if (snapshot != null && available == null) {
      return ConversationJourneyPlaceholder.unavailable(
        message: '지금은 추천 회화가 없어요.',
        onViewThemes: openThemes,
        onRetry: catalogFailed ? retry : null,
      );
    }
    final practicedIds =
        activeOwner == accountId ? retainedChatRead(progress) : null;
    if (available == null || practicedIds == null) {
      if (catalogFailed || progressFailed) {
        return ConversationJourneyPlaceholder.unavailable(
          message: '추천 회화를 불러오지 못했어요.',
          onViewThemes: openThemes,
          onRetry: retry,
        );
      }
      return ConversationJourneyPlaceholder.loading(onViewThemes: openThemes);
    }
    final recommended = _recommendEpisode(practicedIds);
    return ConversationJourneyCard(
      episode: recommended,
      scenario: available[recommended.scenarioId]!,
      practicedCount: practicedIds.length,
      totalCount: tokyoFirstDayEpisodes.length,
      isRecommendedPracticed: practicedIds.contains(recommended.scenarioId),
      onPrepare: () =>
          _openJourney(accountId, available, practicedIds, recommended),
      onViewThemes: openThemes,
      onViewAll: () => _openJourney(
        accountId,
        available,
        practicedIds,
        recommended,
        showAll: true,
      ),
      onRetryRefresh: catalogFailed || progressFailed ? retry : null,
    );
  }

  Future<void> _showCallSettings(BuildContext context) async {
    final callSettings = ref.read(userPreferencesProvider).callSettings;

    if (!context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final updated = await showModalBottomSheet<CallSettings>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => CallSettingsSheet(settings: callSettings),
    );

    if (updated == null || !context.mounted) return;
    try {
      await ref.read(settingsSyncServiceProvider).updateCallSettings(updated);
      if (context.mounted) {
        messenger.showSnackBar(
          const SnackBar(
            content: Text('통화 설정이 저장되었습니다'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      if (context.mounted) {
        messenger.showSnackBar(
          const SnackBar(
            content: Text('설정 저장에 실패했습니다'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    // Keep both requests alive while the user moves between the hub tabs.
    ref.listen(chatHistoryProvider, (_, __) {});
    if (ref.watch(currentAccountIdProvider) != null) {
      ref.listen(scenariosProvider('TRAVEL'), (_, __) {});
    }
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isLight = theme.brightness == Brightness.light;

    if (_selectedCategory != null) {
      return ScenarioListView(
        category: _selectedCategory!,
        entryMode: _entryMode,
        starting: _starting,
        errorMessage: _error,
        onBack: () => setState(() => _selectedCategory = null),
        onStartConversation: _handleStartConversation,
      );
    }

    return Scaffold(
      body: SafeArea(
        child: Stack(
          children: [
            CustomScrollView(
              slivers: [
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSizes.pageHorizontal,
                      10,
                      AppSizes.pageHorizontal - AppSizes.gap,
                      0,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Semantics(
                            header: true,
                            child: Text(
                              '실전회화',
                              style: HaruTypography.krTitle2.copyWith(
                                color: isLight
                                    ? AppColors.redesignForeground
                                    : colorScheme.onSurface,
                              ),
                            ),
                          ),
                        ),
                        IconButton(
                          icon: Icon(
                            LucideIcons.settings,
                            size: AppSizes.iconMd,
                            color: colorScheme.onSurfaceVariant,
                          ),
                          tooltip: '통화 설정',
                          onPressed: () => _showCallSettings(context),
                        ),
                      ],
                    ),
                  ),
                ),
                SliverToBoxAdapter(
                  child: Padding(
                    padding: AppSizes.pageHorizontalEdge,
                    child: AnimatedBuilder(
                      animation: _tabController,
                      builder: (context, child) => AppSegmentedTabs(
                        compact: true,
                        labelFontWeight: FontWeight.w500,
                        labels: const ['회화 연습', 'AI 친구 통화'],
                        selectedIndex: _tabController.index,
                        onChanged: _tabController.animateTo,
                      ),
                    ),
                  ),
                ),
                const SliverToBoxAdapter(child: SizedBox(height: 20)),
                SliverFillRemaining(
                  hasScrollBody: true,
                  child: TabBarView(
                    controller: _tabController,
                    children: [
                      TextTab(
                        journeyCard: Consumer(builder: _buildJourneyCard),
                        onFreeChat: _handleFreeChat,
                        onSelectCategory: (cat) {
                          setState(() {
                            _entryMode = ChatEntryMode.voice;
                            _selectedCategory = cat;
                          });
                        },
                      ),
                      const VoiceTab(),
                    ],
                  ),
                ),
              ],
            ),
            if (_starting) const ChatLoadingOverlay(),
            if (_error != null)
              Positioned(
                bottom: AppSizes.md,
                left: AppSizes.md,
                right: AppSizes.md,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: AppSizes.md, vertical: AppSizes.sm),
                  decoration: BoxDecoration(
                    color: AppColors.hkRedLight.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(AppSizes.radiusSm),
                  ),
                  child: Text(
                    _error!,
                    style: Theme.of(context)
                        .textTheme
                        .bodySmall
                        ?.copyWith(color: AppColors.hkRedLight),
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
