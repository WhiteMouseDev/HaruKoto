import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/auth/current_account_provider.dart';
import '../../../core/network/api_exception.dart';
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
    if (ref.watch(currentAccountIdProvider) == null) return const [];
    return ref.watch(chatRepositoryProvider).fetchScenarios(category: category);
  },
  // The hub and category view show a retry action on the first failed load.
  retry: (_, __) => null,
);

/// Tags retained catalog data with its owner without changing repository models.
/// A refresh may retain this snapshot; an account change must never reuse it.
class ScenarioCatalog {
  const ScenarioCatalog(this.ownerAccountId, this.scenarios);

  final String? ownerAccountId;
  final List<ScenarioModel> scenarios;
}

final scenarioCatalogProvider =
    FutureProvider.autoDispose.family<ScenarioCatalog, String>(
  (ref, category) async {
    final owner = ref.watch(currentAccountIdProvider);
    final scenarios = await ref.watch(scenariosProvider(category).future);
    return ScenarioCatalog(owner, scenarios);
  },
  retry: (_, __) => null,
);

ScenarioCatalog? visibleScenarioCatalog(
  AsyncValue<ScenarioCatalog> catalog,
  String? owner,
  String? activeOwner,
) {
  final previous = retainedChatRead(catalog);
  return owner == activeOwner && previous?.ownerAccountId == owner
      ? previous
      : null;
}

/// Previous server data is useful only while refreshing or after a temporary
/// read failure. Auth/permission and invalid-response failures fail closed.
T? retainedChatRead<T>(AsyncValue<T> value) {
  if (value.hasError && !isTemporaryReadFailure(value.error)) return null;
  return value.value;
}

class AccountChatRead<T> {
  const AccountChatRead(this.ownerAccountId, this.value);

  final String ownerAccountId;
  final T value;
}

Future<AccountChatRead<T>> readAccountChat<T>(
  Ref ref,
  Future<T> Function(ChatRepository repository) load, {
  String? expectedOwnerAccountId,
}) async {
  final currentOwner = ref.watch(currentAccountIdProvider);
  final owner = expectedOwnerAccountId ?? currentOwner;
  void verifyOwner() {
    if (!ref.mounted ||
        owner == null ||
        ref.read(currentAccountIdProvider) != owner ||
        ref.read(currentAccountReaderProvider)() != owner) {
      throw const ApiException(
        message: '계정이 바뀌었어요. 화면을 다시 열어 주세요.',
        statusCode: 401,
        errorCode: 'AUTH_SCOPE_CHANGED',
      );
    }
  }

  verifyOwner();
  final value = await load(ref.watch(chatRepositoryProvider));
  verifyOwner();
  return AccountChatRead(owner!, value);
}

T? visibleAccountChatRead<T>(
  AsyncValue<AccountChatRead<T>> value,
  String? owner,
  String? activeOwner,
) {
  return visibleAccountChatSnapshot(value, owner, activeOwner)?.value;
}

AccountChatRead<T>? visibleAccountChatSnapshot<T>(
  AsyncValue<AccountChatRead<T>> value,
  String? owner,
  String? activeOwner,
) {
  final read = retainedChatRead(value);
  return owner != null && owner == activeOwner && read?.ownerAccountId == owner
      ? read
      : null;
}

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
    try {
      return await _refresh(repository, owner, generation, previousLength);
    } catch (error) {
      if (_isCurrent(generation, owner) && !isTemporaryReadFailure(error)) {
        _latestHistory = null;
      }
      rethrow;
    }
  }

  Future<ChatHistoryState> _refresh(
    ChatRepository repository,
    String owner,
    int generation,
    int previousLength,
  ) async {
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
    final history = retainedChatRead(current);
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
    } catch (error, stack) {
      if (_isCurrent(generation, owner)) {
        if (!isTemporaryReadFailure(error)) {
          _latestHistory = null;
          state = AsyncError(error, stack);
          return;
        }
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
    FutureProvider.autoDispose<AccountChatRead<List<CharacterListItem>>>(
  (ref) => readAccountChat(ref, (repository) => repository.fetchCharacters()),
  retry: (_, __) => null,
);

final characterStatsProvider =
    FutureProvider.autoDispose<AccountChatRead<Map<String, int>>>(
  (ref) =>
      readAccountChat(ref, (repository) => repository.fetchCharacterStats()),
  retry: (_, __) => null,
);

final characterFavoritesProvider =
    FutureProvider.autoDispose<AccountChatRead<Set<String>>>(
  (ref) => readAccountChat(
      ref, (repository) => repository.fetchCharacterFavorites()),
  // Contacts can use the catalog order immediately after a failed first load.
  retry: (_, __) => null,
);
