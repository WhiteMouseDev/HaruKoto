import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:harukoto_mobile/core/auth/current_account_provider.dart';
import 'package:harukoto_mobile/core/network/api_exception.dart';
import 'package:harukoto_mobile/features/chat/data/chat_repository.dart';
import 'package:harukoto_mobile/features/chat/data/models/character_model.dart';
import 'package:harukoto_mobile/features/chat/data/models/chat_message_model.dart';
import 'package:harukoto_mobile/features/chat/data/models/conversation_model.dart';
import 'package:harukoto_mobile/features/chat/data/models/feedback_model.dart';
import 'package:harukoto_mobile/features/chat/presentation/contacts_page.dart';
import 'package:harukoto_mobile/features/chat/presentation/call_analyzing_page.dart';
import 'package:harukoto_mobile/features/chat/presentation/conversation_feedback_launch.dart';
import 'package:harukoto_mobile/features/chat/presentation/conversation_feedback_page.dart';
import 'package:harukoto_mobile/features/chat/presentation/voice_call_record_page.dart';
import 'package:harukoto_mobile/features/chat/presentation/voice_call_summary_page.dart';
import 'package:harukoto_mobile/features/chat/presentation/widgets/character_card.dart';
import 'package:harukoto_mobile/features/chat/providers/chat_provider.dart';
import 'package:harukoto_mobile/features/chat/providers/conversation_feedback_provider.dart';
import 'package:harukoto_mobile/features/chat/providers/voice_call_analysis_request_factory.dart';

final _account = NotifierProvider<_Account, String>(_Account.new);

class _Account extends Notifier<String> {
  @override
  String build() => 'a';
  void select(String value) => state = value;
}

void main() {
  for (final feedback in [false, true]) {
    for (final loaded in [false, true]) {
      testWidgets(
          '${feedback ? 'feedback' : 'detail'} origin key makes zero old-ID reads after raw and emitted switches (loaded: $loaded)',
          (tester) async {
        final repository = _Repository();
        var rawOwner = 'a';
        final container = _container(repository, () => rawOwner);
        addTearDown(container.dispose);
        const key = (ownerAccountId: 'a', conversationId: 'saved');
        final provider = feedback
            ? conversationFeedbackProvider(key)
            : conversationDetailProvider(key);
        // Keep the provider attached even after the route would stop watching.
        final subscription = container.listen(provider, (_, __) {});
        addTearDown(subscription.close);
        await tester.pump();
        expect(repository.detailIds, ['saved']);
        final original = repository.details.single;
        if (loaded) {
          original.complete(_detail('private-a', feedback: _feedback));
          await tester.pump();
        }

        rawOwner = 'b';
        if (loaded) {
          container.invalidate(provider);
          await expectLater(
              container.read(provider.future), throwsA(isA<ApiException>()));
          expect(repository.detailIds, ['saved']);
          expect(subscription.read().hasError, isTrue);
        }
        container.read(_account.notifier).select('b');
        await expectLater(
            container.read(provider.future), throwsA(isA<ApiException>()));
        expect(repository.detailIds, ['saved']);
        expect(subscription.read().hasError, isTrue);
        if (!loaded) {
          original.complete(_detail('late-private-a', feedback: _feedback));
          await tester.pump();
        }
        container.invalidate(provider);
        await expectLater(
            container.read(provider.future), throwsA(isA<ApiException>()));
        await tester.pump(const Duration(seconds: 1));
        expect(repository.detailIds, ['saved']);
        expect(visibleAccountChatSnapshot(subscription.read(), 'a', rawOwner),
            isNull);

        const nextKey = (ownerAccountId: 'b', conversationId: 'b-saved');
        final nextProvider = feedback
            ? conversationFeedbackProvider(nextKey)
            : conversationDetailProvider(nextKey);
        final nextSubscription = container.listen(nextProvider, (_, __) {});
        addTearDown(nextSubscription.close);
        await tester.pump();
        expect(repository.detailIds, ['saved', 'b-saved']);
        repository.details.last
            .complete(_detail('private-b', feedback: _feedback));
        await container.read(nextProvider.future);
        expect(nextSubscription.read().value?.ownerAccountId, 'b');
      });
    }
  }

  testWidgets(
      'analysis scheduled after an owner switch never sends the stored request',
      (tester) async {
    final repository = _Repository();
    var rawOwner = 'a';
    final container = _container(repository, () => rawOwner);
    addTearDown(container.dispose);
    WidgetsBinding.instance.addPostFrameCallback((_) => rawOwner = 'b');
    await _mount(
        tester, container, const CallAnalyzingPage(request: _analysisRequest));
    expect(repository.analyses, isEmpty);
  });

  testWidgets('summary cannot restart the old owners stored analysis request',
      (tester) async {
    final repository = _Repository();
    var rawOwner = 'a';
    final container = _container(repository, () => rawOwner);
    addTearDown(container.dispose);
    await _mount(
        tester,
        container,
        const VoiceCallSummaryPage(
            ownerAccountId: 'a', request: _analysisRequest));
    rawOwner = 'b';
    await tester.tap(find.text('원할 때 피드백 보기'));
    await tester.pumpAndSettle();
    expect(repository.analyses, isEmpty);
    expect(find.byType(CallAnalyzingPage), findsNothing);
  });

  testWidgets('late analysis cannot open another owners feedback route',
      (tester) async {
    final repository = _Repository();
    var rawOwner = 'a';
    final container = _container(repository, () => rawOwner);
    addTearDown(container.dispose);
    var launches = 0;
    await _mount(
        tester,
        container,
        CallAnalyzingPage(
            request: _analysisRequest,
            feedbackLauncher: (_, __) async {
              launches++;
            }));
    expect(repository.analyses, hasLength(1));
    rawOwner = 'b';
    container.read(_account.notifier).select('b');
    await tester.pump();
    repository.analyses.single.complete(const LiveFeedbackResponse(
        conversationId: 'saved',
        feedbackSummary: _feedback,
        xpEarned: 0,
        events: []));
    await tester.pumpAndSettle();
    expect(launches, 0);
    expect(find.text('계정 A의 피드백'), findsNothing);
  });

  testWidgets(
      'detail rejects a late response even before the auth stream updates',
      (tester) async {
    final repository = _Repository();
    var rawOwner = 'a';
    final container = _container(repository, () => rawOwner);
    addTearDown(container.dispose);
    final subscription = container.listen(
        conversationDetailProvider(
            (ownerAccountId: 'a', conversationId: 'saved')),
        (_, __) {});
    addTearDown(subscription.close);
    await tester.pump();
    rawOwner = 'b';
    repository.details.single.complete(_detail('private-a'));
    await tester.pump();
    final state = subscription.read();
    expect(state.hasError, isTrue);
    expect(visibleAccountChatRead(state, 'a', rawOwner), isNull);
    await tester.pump(const Duration(seconds: 1));
    expect(repository.details, hasLength(1));
  });

  for (final feedback in [false, true]) {
    testWidgets(
        '${feedback ? 'report' : 'record'} retains a temporary read but drops auth and switched-owner data',
        (tester) async {
      final repository = _Repository();
      var rawOwner = 'a';
      final container = _container(repository, () => rawOwner);
      addTearDown(container.dispose);
      await _mount(
          tester,
          container,
          feedback
              ? const ConversationFeedbackPage(conversationId: 'saved')
              : const VoiceCallRecordPage(conversation: _record));
      repository.details.single
          .complete(_detail('private-a', feedback: _feedback));
      await tester.pumpAndSettle();
      final text = feedback ? '계정 A의 피드백' : 'private-a';
      expect(find.text(text), findsOneWidget);
      final provider = feedback
          ? conversationFeedbackProvider(
              (ownerAccountId: 'a', conversationId: 'saved'))
          : conversationDetailProvider(
              (ownerAccountId: 'a', conversationId: 'saved'));
      container.invalidate(provider);
      await tester.pump();
      expect(find.text(text), findsOneWidget);
      repository.details.last.completeError(_temporary);
      await tester.pumpAndSettle();
      expect(find.text(text), findsOneWidget);
      final retry =
          find.text(feedback ? '최신 리포트 확인 실패 · 다시 시도' : '최신 기록 확인 실패 · 다시 시도');
      await tester.ensureVisible(retry);
      await tester.tap(retry);
      await tester.pump();
      repository.details.last.completeError(
          const ApiException(message: 'forbidden', statusCode: 403));
      await tester.pumpAndSettle();
      expect(find.text(text), findsNothing);
      await tester.pump(const Duration(seconds: 1));
      expect(repository.details, hasLength(3));

      container.invalidate(provider);
      await tester.pump();
      rawOwner = 'b';
      container.read(_account.notifier).select('b');
      await tester.pump();
      repository.details.last.complete(_detail('late-a', feedback: _feedback));
      await tester.pumpAndSettle();
      expect(find.text(text), findsNothing);
      expect(find.text('late-a'), findsNothing);
      expect(find.textContaining('계정이 바뀌었어요.'), findsOneWidget);
    });
  }

  testWidgets(
      'a supplied feedback route keeps its original owner before its builder runs',
      (tester) async {
    final repository = _Repository();
    var rawOwner = 'a';
    final container = _container(repository, () => rawOwner);
    addTearDown(container.dispose);
    late BuildContext launchContext;
    await _mount(tester, container, Builder(builder: (context) {
      launchContext = context;
      return const Scaffold(body: Text('home'));
    }));
    final route = conversationFeedbackRoute(launchContext,
        conversationId: 'saved', initialFeedback: _feedback);
    rawOwner = 'b';
    container.read(_account.notifier).select('b');
    unawaited(Navigator.of(launchContext).push(route));
    await tester.pumpAndSettle();
    expect(find.text('계정 A의 피드백'), findsNothing);
    expect(find.textContaining('계정이 바뀌었어요.'), findsOneWidget);
    expect(repository.details, isEmpty);
  });

  testWidgets(
      'already displayed supplied feedback is hidden on raw-owner mismatch',
      (tester) async {
    final repository = _Repository();
    var rawOwner = 'a';
    final container = _container(repository, () => rawOwner);
    addTearDown(container.dispose);
    await _mount(
        tester,
        container,
        const ConversationFeedbackPage(
            conversationId: 'saved',
            ownerAccountId: 'a',
            initialFeedback: _feedback));
    expect(find.text('계정 A의 피드백'), findsOneWidget);
    rawOwner = 'b';
    tester.element(find.byType(ConversationFeedbackPage)).markNeedsBuild();
    await tester.pumpAndSettle();
    expect(find.text('계정 A의 피드백'), findsNothing);
    expect(repository.details, isEmpty);
  });

  testWidgets(
      'contacts retain verified counts and scroll after a temporary failure; unknown differs from zero',
      (tester) async {
    final repository = _Repository();
    final container = _container(repository, () => 'a');
    addTearDown(container.dispose);
    await _mount(tester, container, const ContactsPage());
    repository.catalogs.single
        .complete([for (var i = 0; i < 12; i++) _character('$i')]);
    repository.favorites.single.complete({});
    await tester.pumpAndSettle();
    CharacterCardWidget first() => tester
        .widgetList<CharacterCardWidget>(find.byType(CharacterCardWidget))
        .first;
    expect(first().callCount, isNull);
    repository.stats.single
        .complete({for (var i = 0; i < 12; i++) '$i': i == 0 ? 0 : 7});
    await tester.pumpAndSettle();
    expect(first().callCount, 0);
    final list = find.byType(ListView);
    await tester.drag(list, const Offset(0, -350));
    await tester.pumpAndSettle();
    final scroll = tester.state<ScrollableState>(
        find.descendant(of: list, matching: find.byType(Scrollable)));
    final offset = scroll.position.pixels;
    final anchor = find.byKey(ValueKey(first().character.id));
    final anchorTop = tester.getTopLeft(anchor).dy;
    container.invalidate(charactersProvider);
    container.invalidate(characterStatsProvider);
    await tester.pump();
    expect(scroll.position.pixels, offset);
    repository.catalogs.last.completeError(_temporary);
    repository.stats.last.completeError(_temporary);
    await tester.pumpAndSettle();
    expect(first().callCount, 7);
    expect(scroll.position.pixels, offset);
    expect(tester.getTopLeft(anchor).dy, anchorTop);
    container.invalidate(characterStatsProvider);
    await tester.pump();
    repository.stats.last.completeError(
        const ApiException(message: 'forbidden', statusCode: 403));
    await tester.pumpAndSettle();
    expect(first().callCount, isNull);
    await tester.pump(const Duration(seconds: 1));
    expect(repository.stats, hasLength(3));
  });

  testWidgets(
      'contacts catalog permission errors drop verified cards without automatic retry',
      (tester) async {
    final repository = _Repository();
    final container = _container(repository, () => 'a');
    addTearDown(container.dispose);
    await _mount(tester, container, const ContactsPage());
    repository.catalogs.single.complete([_character('0')]);
    repository.stats.single.complete({});
    repository.favorites.single.complete({});
    await tester.pumpAndSettle();
    expect(find.byType(CharacterCardWidget).hitTestable(), findsOneWidget);
    container.invalidate(charactersProvider);
    await tester.pump();
    repository.catalogs.last.completeError(
        const ApiException(message: 'forbidden', statusCode: 403));
    await tester.pumpAndSettle();
    expect(find.byType(CharacterCardWidget).hitTestable(), findsNothing);
    await tester.pump(const Duration(seconds: 1));
    expect(repository.catalogs, hasLength(2));
  });

  testWidgets('character names fit 320dp with double-size text',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 812));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(
        builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(2)),
            child: child!),
        home: Scaffold(
            body: Padding(
                padding: const EdgeInsets.all(16),
                child: CharacterCardWidget(
                    character: _character('0'),
                    callCount: null,
                    isFavorite: null,
                    onTap: () {},
                    onToggleFavorite: null)))));
    expect(find.text('하루'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

ProviderContainer _container(
        _Repository repository, String? Function() rawOwner) =>
    ProviderContainer(overrides: [
      currentAccountIdProvider.overrideWith((ref) => ref.watch(_account)),
      currentAccountReaderProvider.overrideWithValue(rawOwner),
      chatRepositoryProvider.overrideWithValue(repository),
    ]);
Future<void> _mount(
    WidgetTester tester, ProviderContainer container, Widget page) async {
  await tester.pumpWidget(UncontrolledProviderScope(
      container: container, child: MaterialApp(home: page)));
  await tester.pump();
}

const _record = ConversationModel(
    id: 'saved',
    type: 'VOICE',
    createdAt: '2026-12-10T00:00:00Z',
    messageCount: 1);
const _temporary = ApiException(message: 'unavailable', statusCode: 503);
const _analysisRequest = VoiceCallAnalysisRequest(
    conversationId: 'saved',
    recordSaved: true,
    transcript: [
      {'role': 'user', 'text': 'こんにちは'}
    ],
    durationSeconds: 20,
    analysisEnabled: false);
const _feedback = FeedbackSummary(
    overallScore: 80,
    fluency: 80,
    accuracy: 80,
    vocabularyDiversity: 80,
    naturalness: 80,
    strengths: ['계정 A의 피드백'],
    improvements: [],
    recommendedExpressions: [],
    corrections: [],
    translatedTranscript: []);
ConversationDetail _detail(String text, {FeedbackSummary? feedback}) =>
    ConversationDetail(
        endedAt: '2026-12-10T00:00:00Z',
        feedbackSummary: feedback,
        messages: [
          ChatMessageModel(
              id: text, role: 'user', messageJa: text, messageKo: '')
        ]);
CharacterListItem _character(String id) => CharacterListItem.fromJson(
    {'id': id, 'name': '하루', 'nameJa': 'はる', 'isUnlocked': true});

class _Repository extends ChatRepository {
  final detailIds = <String>[];
  final analyses = <Completer<LiveFeedbackResponse>>[];
  final details = <Completer<ConversationDetail>>[];
  final catalogs = <Completer<List<CharacterListItem>>>[];
  final stats = <Completer<Map<String, int>>>[];
  final favorites = <Completer<Set<String>>>[];
  @override
  Future<LiveFeedbackResponse> sendLiveFeedback(
      {required List<Map<String, String>> transcript,
      required int durationSeconds,
      bool analysisEnabled = true,
      String? conversationId,
      String? scenarioId,
      String? characterId}) {
    final request = Completer<LiveFeedbackResponse>();
    analyses.add(request);
    return request.future;
  }

  @override
  Future<ConversationDetail> fetchConversation(String id) {
    detailIds.add(id);
    final request = Completer<ConversationDetail>();
    details.add(request);
    return request.future;
  }

  @override
  Future<List<CharacterListItem>> fetchCharacters() {
    final request = Completer<List<CharacterListItem>>();
    catalogs.add(request);
    return request.future;
  }

  @override
  Future<Map<String, int>> fetchCharacterStats() {
    final request = Completer<Map<String, int>>();
    stats.add(request);
    return request.future;
  }

  @override
  Future<Set<String>> fetchCharacterFavorites() {
    final request = Completer<Set<String>>();
    favorites.add(request);
    return request.future;
  }
}
