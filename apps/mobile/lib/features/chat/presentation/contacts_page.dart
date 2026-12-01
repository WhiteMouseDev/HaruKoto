import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../../core/auth/current_account_provider.dart';
import '../../../core/constants/sizes.dart';
import '../../../core/network/api_exception.dart';
import '../../../shared/widgets/app_skeleton.dart';
import '../data/models/character_model.dart';
import '../providers/chat_provider.dart';
import 'voice_call_launch.dart';
import 'widgets/character_card.dart';

class ContactsPage extends ConsumerWidget {
  const ContactsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final accountId = ref.watch(currentAccountIdProvider);

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          onPressed: () => Navigator.of(context).pop(),
          icon: const Icon(LucideIcons.arrowLeft),
        ),
        title: Text(
          '연락처',
          style: theme.textTheme.headlineSmall
              ?.copyWith(fontWeight: FontWeight.bold),
        ),
      ),
      body: _ContactsBody(key: ValueKey(accountId), accountId: accountId),
    );
  }
}

class _ContactsBody extends ConsumerStatefulWidget {
  const _ContactsBody({super.key, required this.accountId});

  final String? accountId;

  @override
  ConsumerState<_ContactsBody> createState() => _ContactsBodyState();
}

class _ContactsBodyState extends ConsumerState<_ContactsBody> {
  final _displayOrder = <String, int>{};
  final _pendingFavorites = <String>{};
  Set<String>? _favoriteSnapshot;

  bool _isCurrentAccount() =>
      widget.accountId != null &&
      widget.accountId == ref.read(currentAccountReaderProvider)();

  List<CharacterListItem> _ordered(
    List<CharacterListItem> characters,
    Set<String> favorites,
  ) {
    // Rank the initial snapshot once so a late refresh cannot move a call target.
    final reuseOrder = _displayOrder.isNotEmpty;
    final sorted = [...characters]..sort((a, b) {
        final ranking = reuseOrder
            ? (_displayOrder[a.id] ?? _displayOrder.length)
                .compareTo(_displayOrder[b.id] ?? _displayOrder.length)
            : (favorites.contains(a.id) ? 0 : 1)
                .compareTo(favorites.contains(b.id) ? 0 : 1);
        return ranking == 0 ? a.order.compareTo(b.order) : ranking;
      });
    for (final character in sorted) {
      _displayOrder.putIfAbsent(character.id, () => _displayOrder.length);
    }
    return sorted;
  }

  Future<void> _toggleFavorite(String characterId) async {
    if (!_isCurrentAccount() || !_pendingFavorites.add(characterId)) return;

    try {
      final favorited =
          await ref.read(chatRepositoryProvider).toggleFavorite(characterId);
      if (!mounted || !_isCurrentAccount()) return;
      final favorites = {...?_favoriteSnapshot};
      if (favorited) {
        favorites.add(characterId);
      } else {
        favorites.remove(characterId);
      }
      setState(() => _favoriteSnapshot = favorites);
      ref.invalidate(characterFavoritesProvider);
    } on Exception catch (error) {
      if (!mounted || !_isCurrentAccount()) return;
      final apiError = switch (error) {
        final ApiException exception => exception,
        final DioException exception =>
          ApiException.fromDioException(exception),
        _ => const ApiException(message: '즐겨찾기를 변경하지 못했어요.'),
      };
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(apiError.userMessage)),
      );
    } finally {
      _pendingFavorites.remove(characterId);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final charactersAsync = ref.watch(charactersProvider);
    final statsAsync = ref.watch(characterStatsProvider);
    final favoritesAsync = ref.watch(characterFavoritesProvider);

    return charactersAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (err, _) => Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '캐릭터를 불러올 수 없습니다.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurface.withValues(alpha: 0.6),
              ),
            ),
            const SizedBox(height: AppSizes.sm),
            OutlinedButton.icon(
              onPressed: () => ref.invalidate(charactersProvider),
              icon: const Icon(LucideIcons.refreshCw, size: 14),
              label: const Text('다시 시도'),
            ),
          ],
        ),
      ),
      data: (characters) {
        final stats = statsAsync.asData?.value;
        final freshFavorites =
            favoritesAsync.isLoading ? null : favoritesAsync.asData?.value;
        if (freshFavorites != null) _favoriteSnapshot = freshFavorites;
        final favorites = _favoriteSnapshot;
        final waitingForOrder = _displayOrder.isEmpty &&
            favorites == null &&
            favoritesAsync.isLoading;

        return ListView(
          padding: const EdgeInsets.all(AppSizes.md),
          children: [
            if (waitingForOrder)
              for (var index = 0; index < characters.length; index++)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSizes.sm),
                  child: AppSkeletonBlock(
                    key: ValueKey('contact-placeholder-$index'),
                    height: CharacterCardWidget.minimumHeight,
                    radius: AppSizes.cardRadius,
                  ),
                )
            else
              for (final character in _ordered(characters, favorites ?? {}))
                Padding(
                  key: ValueKey(character.id),
                  padding: const EdgeInsets.only(bottom: AppSizes.sm),
                  child: CharacterCardWidget(
                    character: character,
                    callCount: stats?[character.id] ?? 0,
                    isFavorite: favorites?.contains(character.id) ?? false,
                    onTap: () {
                      if (!_isCurrentAccount()) return;
                      openVoiceCallPage(
                        context,
                        characterId: character.id,
                        characterName: character.name,
                        avatarUrl: character.avatarUrl,
                      );
                    },
                    onToggleFavorite: () => _toggleFavorite(character.id),
                  ),
                ),
            const SizedBox(height: AppSizes.md),
            Text(
              '레벨이 올라가면 새로운 캐릭터가 해금됩니다',
              style: theme.textTheme.labelSmall?.copyWith(
                color: colorScheme.onSurface.withValues(alpha: 0.5),
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: AppSizes.lg),
          ],
        );
      },
    );
  }
}
