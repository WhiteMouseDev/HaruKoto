import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/auth/current_account_provider.dart';
import '../../../core/providers/dio_provider.dart';
import '../data/chat_repository.dart';
import '../data/models/scenario_model.dart';
import '../data/models/character_model.dart';
import '../data/models/conversation_model.dart';

final chatRepositoryProvider = Provider<ChatRepository>((ref) {
  return DioChatRepository(ref.watch(dioProvider));
});

final scenariosProvider =
    FutureProvider.autoDispose.family<List<ScenarioModel>, String>(
  (ref, category) {
    return ref.watch(chatRepositoryProvider).fetchScenarios(category: category);
  },
);

final chatHistoryProvider =
    AsyncNotifierProvider.autoDispose<ChatHistory, ChatHistoryState>(
  ChatHistory.new,
);

class ChatHistoryState {
  const ChatHistoryState(
    this.page, {
    this.isLoadingMore = false,
    this.hasLoadMoreError = false,
  });

  final HistoryPage page;
  final bool isLoadingMore;
  final bool hasLoadMoreError;
}

class ChatHistory extends AsyncNotifier<ChatHistoryState> {
  int _generation = 0;

  @override
  Future<ChatHistoryState> build() async {
    ref.onDispose(() => _generation++);
    if (ref.watch(currentAccountIdProvider) == null) {
      return const ChatHistoryState(HistoryPage(history: []));
    }
    final page = await ref.watch(chatRepositoryProvider).fetchHistory();
    return ChatHistoryState(page);
  }

  Future<void> loadMore() async {
    final current = state;
    final history = current.asData?.value;
    final cursor = history?.page.nextCursor;
    if (history == null ||
        history.isLoadingMore ||
        current.isLoading ||
        cursor == null) {
      return;
    }

    final owner = ref.read(currentAccountIdProvider);
    final readOwner = ref.read(currentAccountReaderProvider);
    if (owner == null || readOwner() != owner) return;
    final generation = _generation;
    final repository = ref.read(chatRepositoryProvider);
    state = AsyncData(ChatHistoryState(history.page, isLoadingMore: true));

    try {
      final older = await repository.fetchHistory(cursor: cursor);
      if (!_isCurrent(generation, owner)) return;
      if (older.nextCursor == cursor) {
        state =
            AsyncData(ChatHistoryState(history.page, hasLoadMoreError: true));
        return;
      }

      final items = <String, ConversationModel>{
        for (final item in history.page.history) item.id: item,
        for (final item in older.history) item.id: item,
      };
      state = AsyncData(ChatHistoryState(HistoryPage(
        history: List.unmodifiable(items.values),
        nextCursor: older.nextCursor,
      )));
    } catch (_) {
      if (_isCurrent(generation, owner)) {
        state =
            AsyncData(ChatHistoryState(history.page, hasLoadMoreError: true));
      }
    }
  }

  bool _isCurrent(int generation, String owner) =>
      ref.mounted &&
      _generation == generation &&
      ref.read(currentAccountReaderProvider)() == owner;
}

final charactersProvider =
    FutureProvider.autoDispose<List<CharacterListItem>>((ref) {
  if (ref.watch(currentAccountIdProvider) == null) return const [];
  return ref.watch(chatRepositoryProvider).fetchCharacters();
});

final characterStatsProvider =
    FutureProvider.autoDispose<Map<String, int>>((ref) {
  if (ref.watch(currentAccountIdProvider) == null) return const {};
  return ref.watch(chatRepositoryProvider).fetchCharacterStats();
});

final characterFavoritesProvider =
    FutureProvider.autoDispose<Set<String>>((ref) {
  if (ref.watch(currentAccountIdProvider) == null) return const {};
  return ref.watch(chatRepositoryProvider).fetchCharacterFavorites();
});
