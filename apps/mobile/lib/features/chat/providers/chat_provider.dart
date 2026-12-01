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
  // The hub and category view show a retry action on the first failed load.
  retry: (_, __) => null,
);

final chatHistoryProvider =
    AsyncNotifierProvider.autoDispose<ChatHistory, ChatHistoryState>(
  ChatHistory.new,
  retry: (_, __) => null,
);

class ChatHistoryState {
  const ChatHistoryState(
    this.page, {
    this.ownerAccountId,
    this.isLoadingMore = false,
    this.hasLoadMoreError = false,
  });

  final HistoryPage page;
  final String? ownerAccountId;
  final bool isLoadingMore;
  final bool hasLoadMoreError;
}

class ChatHistory extends AsyncNotifier<ChatHistoryState> {
  int _generation = 0;
  ChatHistoryState? _latestHistory;

  @override
  Future<ChatHistoryState> build() async {
    ref.onDispose(() => _generation++);
    final owner = ref.watch(currentAccountIdProvider);
    if (_latestHistory?.ownerAccountId != owner) {
      _latestHistory = null;
    }
    if (owner == null) {
      return const ChatHistoryState(HistoryPage(history: []));
    }
    final generation = _generation;
    final previousLength = _latestHistory?.page.history.length ?? 0;
    final repository = ref.watch(chatRepositoryProvider);
    var page = await repository.fetchHistory();
    final items = {for (final item in page.history) item.id: item};
    final requestedCursors = <String>{};

    // Refresh the whole visible span from the new cursor chain so deleted and
    // updated server rows are reflected, while a failed page keeps the old view.
    while (items.length < previousLength && _isCurrent(generation, owner)) {
      final cursor = page.nextCursor;
      if (cursor == null) break;
      if (!requestedCursors.add(cursor)) {
        throw StateError('Repeated conversation history cursor');
      }
      page = await repository.fetchHistory(cursor: cursor);
      final count = items.length;
      for (final item in page.history) {
        items.putIfAbsent(item.id, () => item);
      }
      if (page.nextCursor != null && items.length == count) {
        throw StateError('Conversation history cursor returned no older rows');
      }
    }
    final refreshed = ChatHistoryState(
      HistoryPage(
        history: List.unmodifiable(items.values),
        nextCursor: page.nextCursor,
      ),
      ownerAccountId: owner,
    );
    if (_isCurrent(generation, owner)) _latestHistory = refreshed;
    return refreshed;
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
    if (owner == null ||
        readOwner() != owner ||
        (history.ownerAccountId != null && history.ownerAccountId != owner)) {
      return;
    }
    final generation = _generation;
    final repository = ref.read(chatRepositoryProvider);
    state = AsyncData(ChatHistoryState(history.page,
        ownerAccountId: owner, isLoadingMore: true));

    try {
      final older = await repository.fetchHistory(cursor: cursor);
      if (!_isCurrent(generation, owner)) return;
      if (older.nextCursor == cursor) {
        state = AsyncData(ChatHistoryState(history.page,
            ownerAccountId: owner, hasLoadMoreError: true));
        return;
      }

      final items = <String, ConversationModel>{
        for (final item in history.page.history) item.id: item,
        for (final item in older.history) item.id: item,
      };
      final updated = ChatHistoryState(
        HistoryPage(
          history: List.unmodifiable(items.values),
          nextCursor: older.nextCursor,
        ),
        ownerAccountId: owner,
      );
      _latestHistory = updated;
      state = AsyncData(updated);
    } catch (_) {
      if (_isCurrent(generation, owner)) {
        state = AsyncData(ChatHistoryState(history.page,
            ownerAccountId: owner, hasLoadMoreError: true));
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

final characterFavoritesProvider = FutureProvider.autoDispose<Set<String>>(
  (ref) {
    if (ref.watch(currentAccountIdProvider) == null) return const {};
    return ref.watch(chatRepositoryProvider).fetchCharacterFavorites();
  },
  // Contacts can use the catalog order immediately after a failed first load.
  retry: (_, __) => null,
);
