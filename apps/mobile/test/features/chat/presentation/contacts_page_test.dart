import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'package:harukoto_mobile/core/auth/current_account_provider.dart';
import 'package:harukoto_mobile/core/network/api_exception.dart';
import 'package:harukoto_mobile/features/chat/data/chat_repository.dart';
import 'package:harukoto_mobile/features/chat/data/models/character_model.dart';
import 'package:harukoto_mobile/features/chat/presentation/contacts_page.dart';
import 'package:harukoto_mobile/features/chat/presentation/voice_call_page.dart';
import 'package:harukoto_mobile/features/chat/presentation/widgets/character_card.dart';
import 'package:harukoto_mobile/features/chat/providers/chat_provider.dart';
import 'package:harukoto_mobile/features/chat/providers/voice_call_session_provider.dart';

final _accountProvider =
    NotifierProvider<_TestAccount, String>(_TestAccount.new);

void main() {
  testWidgets('server unlock status and current account gate contact actions',
      (tester) async {
    final repository = _CharacterRepository();
    final call = _TestCallController();
    var activeAccount = 'account-a';

    await tester.pumpWidget(ProviderScope(
      overrides: [
        currentAccountReaderProvider.overrideWithValue(() => activeAccount),
        currentAccountIdProvider.overrideWith(
          (ref) => ref.watch(_accountProvider),
        ),
        chatRepositoryProvider.overrideWithValue(repository),
        voiceCallSessionProvider.overrideWith(() => call),
      ],
      child: const MaterialApp(home: ContactsPage()),
    ));
    await tester.pumpAndSettle();

    expect(find.byIcon(LucideIcons.phone), findsOneWidget);
    expect(find.byIcon(LucideIcons.heart), findsOneWidget);
    expect(find.byIcon(LucideIcons.lock), findsOneWidget);
    expect(find.text('아직 해금되지 않았어요'), findsOneWidget);
    await tester.tap(find.text('잠긴 친구'));
    await tester.pumpAndSettle();
    expect(call.request, isNull);

    // The auth stream can report a switch after the current session changed.
    activeAccount = 'account-b';
    await tester.tap(find.text('해금된 친구'));
    await tester.tap(find.byIcon(LucideIcons.heart));
    await tester.pumpAndSettle();
    expect(call.request, isNull);
    expect(repository.favoriteToggles, isEmpty);

    final container = ProviderScope.containerOf(
      tester.element(find.byType(ContactsPage)),
    );
    container.read(_accountProvider.notifier).switchTo(activeAccount);
    await tester.pump();
    expect(repository.catalogRequests, 2);
    expect(find.text('해금된 친구'), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    repository.nextCatalog.complete([
      _character('a', '해금된 친구', unlocked: false, condition: '20'),
      _character('b', '다른 계정의 기본 친구', unlocked: true),
    ]);
    await tester.pumpAndSettle();
    expect(find.text('레벨 20 이상 필요'), findsOneWidget);

    await tester.tap(find.byIcon(LucideIcons.heart));
    await tester.pumpAndSettle();
    expect(repository.favoriteToggles, ['b']);
    expect(call.request, isNull);

    await tester.tap(find.text('다른 계정의 기본 친구'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(VoiceCallPage), findsOneWidget);
    expect(call.request?.characterId, 'b');
  });
  testWidgets(
      'late favorites and same-account updates keep contact slots fixed',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(375, 812));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final repository = _DeferredFavoritesRepository();
    final call = _TestCallController();
    var activeAccount = 'account-a';
    await tester.pumpWidget(ProviderScope(
      overrides: [
        currentAccountReaderProvider.overrideWithValue(() => activeAccount),
        currentAccountIdProvider.overrideWith(
          (ref) => ref.watch(_accountProvider),
        ),
        chatRepositoryProvider.overrideWithValue(repository),
        voiceCallSessionProvider.overrideWith(() => call),
      ],
      child: const MaterialApp(home: ContactsPage()),
    ));

    const footer = '레벨이 올라가면 새로운 캐릭터가 해금됩니다';
    final firstLoading = find.byKey(const ValueKey('contact-placeholder-0'));
    final secondLoading = find.byKey(const ValueKey('contact-placeholder-1'));
    final firstContact = find.byKey(const ValueKey('b'));
    final secondContact = find.byKey(const ValueKey('a'));
    final footerFinder = find.text(footer);
    final catalog = [
      _character('a', '첫 친구', unlocked: true, order: 0),
      _character('b', '두 번째 친구', unlocked: true, order: 1),
    ];
    repository.catalogs.single.complete(catalog);
    await tester.pumpAndSettle();

    expect(find.byType(CharacterCardWidget).hitTestable(), findsNothing);
    final initialTops = [
      tester.getTopLeft(firstLoading).dy,
      tester.getTopLeft(secondLoading).dy,
      tester.getTopLeft(footerFinder).dy,
    ];
    await tester.tapAt(tester.getCenter(firstLoading));
    await tester.pump();
    expect(call.request, isNull);

    repository.favoriteReads.single.complete({'b'});
    await tester.pumpAndSettle();

    List<double> tops() => [
          tester.getTopLeft(firstContact).dy,
          tester.getTopLeft(secondContact).dy,
          tester.getTopLeft(footerFinder).dy,
        ];
    CharacterCardWidget card(Finder row) => tester.widget(
          find.descendant(
            of: row,
            matching: find.byType(CharacterCardWidget),
          ),
        );

    expect(tops(), initialTops);
    expect(card(firstContact).isFavorite, isTrue);
    expect(card(secondContact).isFavorite, isFalse);

    final container = ProviderScope.containerOf(
      tester.element(find.byType(ContactsPage)),
    );
    container.invalidate(characterFavoritesProvider);
    await tester.pump();
    expect(tops(), initialTops);
    expect(card(firstContact).isFavorite, isTrue);

    repository.favoriteReads.last.completeError(
        const ApiException(message: 'temporary failure', statusCode: 503));
    await tester.pumpAndSettle();
    expect(tops(), initialTops);
    expect(card(firstContact).isFavorite, isTrue);

    final heart = find.descendant(
      of: secondContact,
      matching: find.byIcon(LucideIcons.heart),
    );
    await tester.tap(heart);
    await tester.tap(heart);
    await tester.pump();
    expect(repository.toggledIds, ['a']);
    expect(tops(), initialTops);
    repository.toggleResults.single.complete(true);
    await tester.pump();
    expect(tops(), initialTops);
    expect(card(secondContact).isFavorite, isTrue);
    repository.favoriteReads.last.complete({'a'});
    await tester.pumpAndSettle();
    expect(tops(), initialTops);
    expect(card(firstContact).isFavorite, isFalse);
    expect(card(secondContact).isFavorite, isTrue);

    // The next account can receive its catalog before favorites. The previous
    // account's favorite snapshot must neither order nor color those cards.
    activeAccount = 'account-b';
    container.read(_accountProvider.notifier).switchTo(activeAccount);
    await tester.pump();
    expect(find.byType(CharacterCardWidget).hitTestable(), findsNothing);
    repository.catalogs.last.complete(catalog);
    await tester.pumpAndSettle();
    expect(firstLoading, findsOneWidget);
    expect(find.byType(CharacterCardWidget).hitTestable(), findsNothing);

    repository.favoriteReads.last.completeError(Exception('first read failed'));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(secondContact).dy, initialTops[0]);
    expect(tester.getTopLeft(firstContact).dy, initialTops[1]);
    expect(card(firstContact).isFavorite, isNull);
    expect(card(secondContact).isFavorite, isNull);
    await tester.tap(find.text('두 번째 친구'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(call.request?.characterId, 'b');
  });
}

CharacterListItem _character(String id, String name,
        {required bool unlocked, String? condition, int order = 0}) =>
    CharacterListItem.fromJson({
      'id': id,
      'name': name,
      'nameJa': 'ナナ',
      'unlockCondition': condition,
      'isUnlocked': unlocked,
      'order': order,
    });

class _TestAccount extends Notifier<String> {
  @override
  String build() => 'account-a';

  void switchTo(String accountId) => state = accountId;
}

class _CharacterRepository extends ChatRepository {
  final nextCatalog = Completer<List<CharacterListItem>>();
  final favoriteToggles = <String>[];
  int catalogRequests = 0;

  @override
  Future<List<CharacterListItem>> fetchCharacters() async {
    if (++catalogRequests > 1) return nextCatalog.future;
    return [
      _character('a', '해금된 친구', unlocked: true, condition: '20'),
      _character('b', '잠긴 친구', unlocked: false),
    ];
  }

  @override
  Future<Map<String, int>> fetchCharacterStats() async => {};

  @override
  Future<Set<String>> fetchCharacterFavorites() async =>
      favoriteToggles.toSet();

  @override
  Future<bool> toggleFavorite(String characterId) async {
    favoriteToggles.add(characterId);
    return true;
  }
}

class _DeferredFavoritesRepository extends ChatRepository {
  final catalogs = <Completer<List<CharacterListItem>>>[];
  final favoriteReads = <Completer<Set<String>>>[];
  final toggleResults = <Completer<bool>>[];
  final toggledIds = <String>[];

  @override
  Future<List<CharacterListItem>> fetchCharacters() {
    final request = Completer<List<CharacterListItem>>();
    catalogs.add(request);
    return request.future;
  }

  @override
  Future<Map<String, int>> fetchCharacterStats() async => {};

  @override
  Future<Set<String>> fetchCharacterFavorites() {
    final request = Completer<Set<String>>();
    favoriteReads.add(request);
    return request.future;
  }

  @override
  Future<bool> toggleFavorite(String characterId) {
    toggledIds.add(characterId);
    final request = Completer<bool>();
    toggleResults.add(request);
    return request.future;
  }
}

class _TestCallController extends VoiceCallSessionController {
  VoiceCallSessionRequest? request;

  @override
  VoiceCallSessionState build() =>
      const VoiceCallSessionState(status: VoiceCallStatus.connected);

  @override
  Future<void> initialize(VoiceCallSessionRequest request) async {
    this.request = request;
  }
}
