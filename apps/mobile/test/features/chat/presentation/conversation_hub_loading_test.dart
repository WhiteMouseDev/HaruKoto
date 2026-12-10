import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:harukoto_mobile/core/auth/current_account_provider.dart';
import 'package:harukoto_mobile/core/network/api_exception.dart';
import 'package:harukoto_mobile/core/providers/shared_preferences_provider.dart';
import 'package:harukoto_mobile/features/chat/data/chat_repository.dart';
import 'package:harukoto_mobile/features/chat/data/models/conversation_journey_episode.dart';
import 'package:harukoto_mobile/features/chat/data/models/conversation_model.dart';
import 'package:harukoto_mobile/features/chat/data/models/scenario_model.dart';
import 'package:harukoto_mobile/features/chat/presentation/chat_hub_page.dart';
import 'package:harukoto_mobile/features/chat/presentation/voice_call_record_page.dart';
import 'package:harukoto_mobile/features/chat/presentation/widgets/conversation_history_list.dart';
import 'package:harukoto_mobile/features/chat/presentation/widgets/conversation_journey_card.dart';
import 'package:harukoto_mobile/features/chat/presentation/widgets/conversation_journey_skeleton.dart';
import 'package:harukoto_mobile/features/chat/presentation/widgets/conversation_journey_scene.dart';
import 'package:harukoto_mobile/features/chat/providers/chat_provider.dart';
import 'package:harukoto_mobile/features/chat/providers/conversation_journey_progress_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets(
      'entry reserves the journey location and loads progress and history before the catalog resolves',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(375, 812));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final repository = _DeferredRepository();
    final progress = Completer<Set<String>>();
    var progressStarted = false;
    await tester.pumpWidget(ProviderScope(
      overrides: [
        currentAccountIdProvider.overrideWithValue('learner'),
        currentAccountReaderProvider.overrideWithValue(() => 'learner'),
        sharedPreferencesProvider.overrideWithValue(preferences),
        chatRepositoryProvider.overrideWithValue(repository),
        conversationJourneyProgressProvider('learner').overrideWith((_) {
          progressStarted = true;
          return progress.future;
        }),
      ],
      child: const MaterialApp(home: ChatHubPage()),
    ));
    expect(progressStarted, isTrue);
    expect(repository.catalogRequests, hasLength(1));
    expect(repository.historyRequests, hasLength(1));

    final placeholder =
        find.byKey(const ValueKey('conversation-hero-placeholder'));
    final categoryHeading = find.text('상황별 회화 연습');
    final initialTop = tester.getTopLeft(placeholder).dy;
    final initialCategoryTop = tester.getTopLeft(categoryHeading).dy;
    expect(
        tester.getSize(placeholder).height, ConversationJourneyScene.hubHeight);
    expect(find.text('연습 시작'), findsNothing);
    await tester.pump(const Duration(milliseconds: 750));
    expect(tester.getTopLeft(categoryHeading).dy, initialCategoryTop);

    // Tab switches while the first request is pending must not restart history.
    await tester.tap(find.text('AI 친구 통화'));
    await tester.pumpAndSettle();
    expect(repository.historyRequests, hasLength(1));
    expect(find.text('아직 회화 기록이 없어요'), findsNothing);
    await tester.tap(find.text('회화 연습'));
    await tester.pumpAndSettle();

    progress.complete({});
    await tester.pump();
    expect(placeholder, findsOneWidget);
    repository.catalogRequests.single
        .complete(tokyoFirstDayEpisodes.map(_scenario).toList());
    repository.historyRequests.single.complete(const HistoryPage(history: []));
    await tester.pumpAndSettle();
    final image = find.byType(ConversationJourneyScene);
    expect(tester.getTopLeft(image).dy, closeTo(initialTop, 2));
    expect(
        tester.getTopLeft(categoryHeading).dy, closeTo(initialCategoryTop, 2));
    expect(tester.getSize(image).height, ConversationJourneyScene.hubHeight);
    expect(find.text('연습 시작'), findsOneWidget);
  });

  for (final catalog in [
    <ScenarioModel>[],
    [_scenario(tokyoFirstDayEpisodes.first)]
  ]) {
    testWidgets(
        'an incomplete catalog with ${catalog.length} scenes keeps the category position and has no fake actions',
        (tester) async {
      final repository = _DeferredRepository();
      await _mountHub(tester, repository);
      final category = find.text('상황별 회화 연습');
      final categoryTop = tester.getTopLeft(category).dy;
      repository.catalogRequests.single.complete(catalog);
      await tester.pumpAndSettle();

      expect(tester.getTopLeft(category).dy, closeTo(categoryTop, 2));
      expect(find.text('지금은 추천 회화가 없어요.'), findsOneWidget);
      expect(find.text('연습 시작'), findsNothing);
      expect(find.text('여정 전체 보기'), findsNothing);
      expect(find.text('다시 시도'), findsNothing);
    });
  }

  testWidgets('catalog first error and retry preserve the category position',
      (tester) async {
    final repository = _DeferredRepository();
    await _mountHub(tester, repository);
    final category = find.text('상황별 회화 연습');
    final categoryTop = tester.getTopLeft(category).dy;

    repository.catalogRequests.single.completeError(StateError('catalog down'));
    await tester.pumpAndSettle();
    expect(repository.catalogRequests, hasLength(1));
    expect(find.text('추천 회화를 불러오지 못했어요.'), findsOneWidget);
    expect(find.text('연습 시작'), findsNothing);
    expect(tester.getTopLeft(category).dy, closeTo(categoryTop, 2));

    await tester.tap(find.text('다시 시도'));
    await tester.pump();
    expect(repository.catalogRequests, hasLength(2));
    expect(find.text('다시 시도'), findsNothing);
    expect(tester.getTopLeft(category).dy, closeTo(categoryTop, 2));

    repository.catalogRequests.last
        .complete(tokyoFirstDayEpisodes.map(_scenario).toList());
    await tester.pumpAndSettle();
    expect(find.text('연습 시작'), findsOneWidget);
    expect(find.text('여정 전체 보기'), findsOneWidget);
    expect(tester.getTopLeft(category).dy, closeTo(categoryTop, 2));
  });

  testWidgets('loading geometry fits a narrow viewport with double-size text',
      (tester) async {
    final repository = _DeferredRepository();
    await _mountHub(
      tester,
      repository,
      viewport: const Size(320, 812),
      textScale: 2,
    );
    final loadingHeight =
        tester.getSize(find.byType(ConversationJourneyPlaceholder)).height;
    final placeholder =
        find.byKey(const ValueKey('conversation-hero-placeholder'));
    final heroTop = tester.getTopLeft(placeholder).dy;
    repository.catalogRequests.single
        .complete(tokyoFirstDayEpisodes.map(_scenario).toList());
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.byType(ConversationJourneyScene)).dy,
        closeTo(heroTop, 2));
    expect(tester.getSize(find.byType(ConversationJourneyCard)).height,
        closeTo(loadingHeight, 2));
    expect(tester.takeException(), isNull);
  });

  testWidgets('theme menu is reachable before data and retries catalog errors',
      (tester) async {
    final repository = _DeferredRepository();
    await _mountHub(tester, repository);
    final menu = find.byKey(const ValueKey('conversation-theme-menu'));
    final initialMenuBounds = tester.getRect(menu);
    await _openThemePage(tester);

    expect(_themeState('loading'), findsOneWidget);
    expect(find.text('0개'), findsNothing);
    repository.catalogRequests.single.completeError(StateError('catalog down'));
    await tester.pumpAndSettle();
    expect(_themeState('error'), findsOneWidget);
    expect(find.text('0개'), findsNothing);

    await tester.tap(_themeState('retry'));
    await tester.pumpAndSettle();
    expect(repository.catalogRequests, hasLength(2));
    expect(_themeState('loading'), findsOneWidget);
    repository.catalogRequests.last
        .complete(tokyoFirstDayEpisodes.map(_scenario).toList());
    await tester.pumpAndSettle();
    expect(find.text('0 / 3장면'), findsOneWidget);

    await tester.tap(_themeState('back'));
    await tester.pumpAndSettle();
    final readyMenuBounds = tester.getRect(menu);
    expect(readyMenuBounds.left, initialMenuBounds.left);
    expect(readyMenuBounds.top, closeTo(initialMenuBounds.top, 2));
    expect(readyMenuBounds.size, initialMenuBounds.size);
  });

  testWidgets('settled partial catalog is empty while its refresh is loading',
      (tester) async {
    final repository = _DeferredRepository();
    final container = await _mountHub(tester, repository);
    repository.catalogRequests.single
        .complete([_scenario(tokyoFirstDayEpisodes.first)]);
    await tester.pumpAndSettle();
    await _openThemePage(tester);
    expect(_themeState('empty'), findsOneWidget);
    expect(find.text('0개'), findsOneWidget);
    expect(_themeState('retry'), findsNothing);

    container.invalidate(scenariosProvider('TRAVEL'));
    await tester.pumpAndSettle();
    expect(_themeState('empty'), findsOneWidget);
    expect(find.text('0개'), findsOneWidget);
    repository.catalogRequests.last.completeError(_temporaryFailure);
    await tester.pumpAndSettle();
    expect(_themeState('empty'), findsOneWidget);
    expect(find.text('0개'), findsOneWidget);
    expect(_themeState('retry'), findsOneWidget);
  });

  testWidgets(
      'theme progress retry leaves catalog intact and refresh keeps the card',
      (tester) async {
    final repository = _DeferredRepository();
    final progressRequests = <Completer<Set<String>>>[];
    var account = 'learner';
    final container = await _mountHub(
      tester,
      repository,
      accountReader: () => account,
      loadProgress: () {
        final request = Completer<Set<String>>();
        progressRequests.add(request);
        return request.future;
      },
    );
    repository.catalogRequests.single
        .complete(tokyoFirstDayEpisodes.map(_scenario).toList());
    progressRequests.single.completeError(StateError('progress down'));
    await tester.pumpAndSettle();
    await _openThemePage(tester);
    expect(_themeState('error'), findsOneWidget);
    expect(find.text('0개'), findsNothing);
    await tester.tap(_themeState('retry'));
    await tester.pumpAndSettle();
    expect(progressRequests, hasLength(2));
    expect(repository.catalogRequests, hasLength(1));
    expect(_themeState('loading'), findsOneWidget);

    progressRequests.last.complete({tokyoFirstDayEpisodes.first.scenarioId});
    await tester.pumpAndSettle();
    final card = _themeState('tokyo-first-day');
    final position = tester.getRect(card);
    expect(find.text('1 / 3장면'), findsOneWidget);

    container.invalidate(conversationJourneyProgressProvider('learner'));
    await tester.pumpAndSettle();
    expect(tester.getRect(card), position);
    progressRequests.last.completeError(_temporaryFailure);
    await tester.pumpAndSettle();
    expect(tester.getRect(card), position);
    expect(_themeState('refresh-error'), findsOneWidget);
    expect(find.text('1 / 3장면'), findsOneWidget);
    await tester.tap(_themeState('refresh-retry'));
    await tester.pumpAndSettle();
    expect(tester.getRect(card), position);
    expect(progressRequests, hasLength(4));
    expect(repository.catalogRequests, hasLength(1));
    progressRequests.last.complete({});
    await tester.pumpAndSettle();
    expect(tester.getRect(card), position);
    expect(find.text('0 / 3장면'), findsOneWidget);

    account = 'different-learner';
    container.invalidate(currentAccountIdProvider);
    await tester.pumpAndSettle();
    expect(_themeState('account-changed'), findsOneWidget);
    expect(_themeState('back').hitTestable(), findsOneWidget);
    expect(card, findsNothing);
    expect(_themeState('retry'), findsNothing);
  });

  testWidgets('refresh revalidates loaded older history with new cursors',
      (tester) async {
    final repository = _DeferredRepository();
    final container = ProviderContainer(
      overrides: [
        currentAccountIdProvider.overrideWithValue('learner'),
        currentAccountReaderProvider.overrideWithValue(() => 'learner'),
        chatRepositoryProvider.overrideWithValue(repository),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: const MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child:
                ConversationHistoryList(mode: ConversationHistoryMode.practice),
          ),
        ),
      ),
    ));
    repository.historyRequests[0].complete(_history('현재', cursor: 'old'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('이전 기록 더 보기'));
    await tester.pump();
    repository.historyRequests[1]
        .complete(_history('이전', cursor: 'still-older'));
    await tester.pumpAndSettle();
    expect(find.text('이전'), findsOneWidget);

    container.invalidate(chatHistoryProvider);
    await tester.pump();
    repository.historyRequests[2].complete(_history('현재', cursor: 'fresh'));
    await tester.pump();
    expect(find.text('이전'), findsOneWidget);
    expect(repository.historyCursors, [null, 'old', null, 'fresh']);
    repository.historyRequests[3].complete(_history('교체된 이전', cursor: 'more'));
    await tester.pumpAndSettle();
    expect(find.text('현재'), findsOneWidget);
    expect(find.text('교체된 이전'), findsOneWidget);
    expect(find.text('이전'), findsNothing);
    await tester.tap(find.text('이전 기록 더 보기'));
    await tester.pump();
    expect(repository.historyCursors.last, 'more');
    repository.historyRequests[4].complete(_history('더 오래된 기록'));
    await tester.pumpAndSettle();
    expect(find.text('더 오래된 기록'), findsOneWidget);
  });

  testWidgets('first history error and retry share the confirmed empty height',
      (tester) async {
    final repository = _DeferredRepository();
    final container = ProviderContainer(
      overrides: [
        currentAccountIdProvider.overrideWithValue('learner'),
        currentAccountReaderProvider.overrideWithValue(() => 'learner'),
        chatRepositoryProvider.overrideWithValue(repository),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: const MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: Column(
              children: [
                ConversationHistoryList(mode: ConversationHistoryMode.practice),
                Text('After history'),
              ],
            ),
          ),
        ),
      ),
    ));
    double position() => tester.getTopLeft(find.text('After history')).dy;
    final loadingTop = position();
    expect(find.text('아직 회화 기록이 없어요'), findsNothing);

    repository.historyRequests.single.completeError(StateError('history down'));
    await tester.pumpAndSettle();
    expect(repository.historyRequests, hasLength(1));
    expect(find.text('기록을 불러올 수 없습니다.'), findsOneWidget);
    expect(position(), closeTo(loadingTop, 2));

    await tester.tap(find.text('다시 시도'));
    await tester.pump();
    expect(repository.historyRequests, hasLength(2));
    expect(find.text('기록을 불러올 수 없습니다.'), findsNothing);
    expect(find.text('아직 회화 기록이 없어요'), findsNothing);
    expect(position(), closeTo(loadingTop, 2));

    repository.historyRequests.last.complete(const HistoryPage(history: []));
    await tester.pumpAndSettle();
    expect(find.text('아직 회화 기록이 없어요'), findsOneWidget);
    expect(position(), closeTo(loadingTop, 2));

    container.invalidate(chatHistoryProvider);
    await tester.pump();
    expect(repository.historyRequests, hasLength(3));
    expect(find.text('아직 회화 기록이 없어요'), findsOneWidget);
    expect(position(), closeTo(loadingTop, 2));

    repository.historyRequests.last.completeError(_temporaryFailure);
    await tester.pumpAndSettle();
    expect(find.text('아직 회화 기록이 없어요'), findsOneWidget);
    expect(find.text('최신 기록을 불러오지 못했어요.'), findsOneWidget);
    expect(position(), closeTo(loadingTop, 2));
  });

  testWidgets('history retains same-account rows and hides them on a switch',
      (tester) async {
    final repository = _DeferredRepository();
    var account = 'learner';
    final container = ProviderContainer(
      retry: (_, __) => null,
      overrides: [
        currentAccountIdProvider.overrideWith((_) => account),
        currentAccountReaderProvider.overrideWithValue(() => account),
        chatRepositoryProvider.overrideWithValue(repository),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: const MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child:
                ConversationHistoryList(mode: ConversationHistoryMode.practice),
          ),
        ),
      ),
    ));
    expect(find.text('아직 회화 기록이 없어요'), findsNothing);
    repository.historyRequests.single.complete(_history('기존 연습'));
    await tester.pumpAndSettle();
    expect(find.text('기존 연습'), findsOneWidget);

    container.invalidate(chatHistoryProvider);
    await tester.pump();
    expect(repository.historyRequests, hasLength(2));
    expect(find.text('기존 연습'), findsOneWidget);
    repository.historyRequests.last.completeError(_temporaryFailure);
    await tester.pumpAndSettle();
    expect(find.text('최신 기록을 불러오지 못했어요.'), findsOneWidget);
    expect(find.text('기존 연습'), findsOneWidget);

    account = 'other-learner';
    await tester.tap(find.text('기존 연습'));
    await tester.pump();
    expect(find.byType(VoiceCallRecordPage), findsNothing);
    container.invalidate(currentAccountIdProvider);
    await tester.pump();
    expect(repository.historyRequests, hasLength(3));
    expect(find.text('기존 연습'), findsNothing);
    expect(find.text('아직 회화 기록이 없어요'), findsNothing);
    repository.historyRequests.last.complete(_history('새 계정 연습'));
    await tester.pumpAndSettle();
    expect(find.text('새 계정 연습'), findsOneWidget);
    expect(find.text('기존 연습'), findsNothing);
  });

  testWidgets(
      'catalog refresh preserves the summary and retry slot, auth does not',
      (tester) async {
    final repository = _DeferredRepository();
    final container = await _mountHub(tester, repository);
    repository.catalogRequests.single
        .complete(tokyoFirstDayEpisodes.map(_scenario).toList());
    await tester.pumpAndSettle();
    final category = find.text('상황별 회화 연습');
    final position = tester.getTopLeft(category).dy;

    container.invalidate(scenariosProvider('TRAVEL'));
    await tester.pumpAndSettle();
    expect(find.byType(ConversationJourneyCard), findsOneWidget);
    expect(tester.getTopLeft(category).dy, closeTo(position, 2));
    repository.catalogRequests.last.completeError(_temporaryFailure);
    await tester.pumpAndSettle();
    final retry =
        find.byKey(const ValueKey('conversation-journey-refresh-retry'));
    expect(retry.hitTestable(), findsOneWidget);
    expect(find.text('연습 시작'), findsOneWidget);
    expect(tester.getTopLeft(category).dy, closeTo(position, 2));

    await tester.ensureVisible(retry);
    await tester.tap(retry);
    await tester.pump();
    expect(repository.catalogRequests, hasLength(3));
    expect(find.byType(ConversationJourneyCard), findsOneWidget);
    repository.catalogRequests.last.completeError(
      const ApiException(message: 'expired', statusCode: 401),
    );
    await tester.pumpAndSettle();
    expect(find.byType(ConversationJourneyCard), findsNothing);
    expect(find.text('연습 시작'), findsNothing);
    expect(find.text('추천 회화를 불러오지 못했어요.'), findsOneWidget);
  });

  testWidgets('a switched account never sees a pending old catalog response',
      (tester) async {
    final repository = _DeferredRepository();
    var account = 'learner';
    final container = await _mountHub(
      tester,
      repository,
      accountReader: () => account,
    );
    repository.catalogRequests.single
        .complete(tokyoFirstDayEpisodes.map(_scenario).toList());
    await tester.pumpAndSettle();
    expect(find.byType(ConversationJourneyCard), findsOneWidget);
    container.invalidate(scenariosProvider('TRAVEL'));
    await tester.pump();
    final oldRefresh = repository.catalogRequests.last;

    account = 'different-learner';
    container.invalidate(conversationJourneyProgressProvider('learner'));
    await tester.pumpAndSettle();
    expect(find.byType(ConversationJourneyCard), findsNothing);
    expect(repository.catalogRequests, hasLength(2));
    container.invalidate(currentAccountIdProvider);
    await tester.pumpAndSettle();
    expect(repository.catalogRequests, hasLength(3));
    expect(find.byType(ConversationJourneyCard), findsNothing);
    oldRefresh.complete(tokyoFirstDayEpisodes.map(_scenario).toList());
    await tester.pumpAndSettle();
    expect(find.byType(ConversationJourneyCard), findsNothing);
    repository.catalogRequests.last.completeError(_temporaryFailure);
    await tester.pumpAndSettle();
    expect(find.byType(ConversationJourneyCard), findsNothing);
    expect(find.text('연습 시작'), findsNothing);
  });

  testWidgets('loaded history and scroll survive a transient refresh failure',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 812));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final repository = _DeferredRepository();
    final scroll = ScrollController();
    addTearDown(scroll.dispose);
    final container = ProviderContainer(overrides: [
      currentAccountIdProvider.overrideWithValue('learner'),
      currentAccountReaderProvider.overrideWithValue(() => 'learner'),
      chatRepositoryProvider.overrideWithValue(repository),
    ]);
    addTearDown(container.dispose);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(2)),
          child: child!,
        ),
        home: Scaffold(
          body: SingleChildScrollView(
            controller: scroll,
            child: const Column(children: [
              ConversationHistoryList(mode: ConversationHistoryMode.practice),
              Text('After loaded history'),
            ]),
          ),
        ),
      ),
    ));
    final records =
        List.generate(14, (index) => _history('기록 $index').history.single);
    repository.historyRequests.single.complete(HistoryPage(history: records));
    await tester.pumpAndSettle();
    scroll.jumpTo(300);
    await tester.pump();
    final afterTop = tester.getTopLeft(find.text('After loaded history')).dy;

    container.invalidate(chatHistoryProvider);
    await tester.pump();
    expect(scroll.offset, 300);
    expect(find.text('기록 13'), findsOneWidget);
    repository.historyRequests.last.completeError(_temporaryFailure);
    await tester.pumpAndSettle();
    expect(scroll.offset, 300);
    expect(find.text('기록 13'), findsOneWidget);
    expect(tester.getTopLeft(find.text('After loaded history')).dy, afterTop);

    container.invalidate(chatHistoryProvider);
    await tester.pump();
    repository.historyRequests.last.completeError(
      const ApiException(message: 'forbidden', statusCode: 403),
    );
    await tester.pumpAndSettle();
    expect(find.text('기록 13'), findsNothing);
    expect(find.text('기록을 불러올 수 없습니다.'), findsOneWidget);
    expect(retainedChatRead(container.read(chatHistoryProvider)), isNull);

    container.invalidate(chatHistoryProvider);
    await tester.pump();
    expect(find.text('기록 13'), findsNothing);
    repository.historyRequests.last.complete(_history('다시 확인', cursor: 'next'));
    await tester.pumpAndSettle();
    expect(repository.historyRequests, hasLength(4));
    expect(find.text('다시 확인'), findsOneWidget);
  });

  for (final status in [401, 403]) {
    testWidgets('history pagination $status hides the old account snapshot',
        (tester) async {
      final repository = _DeferredRepository();
      final container = ProviderContainer(overrides: [
        currentAccountIdProvider.overrideWithValue('learner'),
        currentAccountReaderProvider.overrideWithValue(() => 'learner'),
        chatRepositoryProvider.overrideWithValue(repository),
      ]);
      addTearDown(container.dispose);
      await tester.pumpWidget(UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: Scaffold(
            body:
                ConversationHistoryList(mode: ConversationHistoryMode.practice),
          ),
        ),
      ));
      repository.historyRequests.single
          .complete(_history('보호할 기록', cursor: 'older'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('이전 기록 더 보기'));
      await tester.pump();
      repository.historyRequests.last.completeError(
        ApiException(message: 'not authorized', statusCode: status),
      );
      await tester.pumpAndSettle();
      expect(find.text('보호할 기록'), findsNothing);
      expect(find.text('기록을 불러올 수 없습니다.'), findsOneWidget);
      expect(retainedChatRead(container.read(chatHistoryProvider)), isNull);
      await container.read(chatHistoryProvider.notifier).loadMore();
      expect(repository.historyRequests, hasLength(2));
    });
  }

  for (final failure in <Object>[
    const ApiException(message: 'expired', statusCode: 401),
    const ApiException(message: 'forbidden', statusCode: 403),
    const FormatException('invalid progress'),
  ]) {
    testWidgets(
        'progress $failure excludes its old summary without refetching catalog',
        (tester) async {
      final repository = _DeferredRepository();
      final progress = <Completer<Set<String>>>[];
      final container = await _mountHub(
        tester,
        repository,
        loadProgress: () {
          final request = Completer<Set<String>>();
          progress.add(request);
          return request.future;
        },
      );
      repository.catalogRequests.single
          .complete(tokyoFirstDayEpisodes.map(_scenario).toList());
      progress.single.complete({tokyoFirstDayEpisodes.first.scenarioId});
      await tester.pumpAndSettle();
      expect(find.byType(ConversationJourneyCard), findsOneWidget);
      container.invalidate(conversationJourneyProgressProvider('learner'));
      await tester.pumpAndSettle();
      expect(find.byType(ConversationJourneyCard), findsOneWidget);
      progress.last.completeError(failure);
      await tester.pumpAndSettle();
      expect(find.byType(ConversationJourneyCard), findsNothing);
      expect(find.text('연습 시작'), findsNothing);
      expect(find.text('추천 회화를 불러오지 못했어요.'), findsOneWidget);
      expect(repository.catalogRequests, hasLength(1));
      await tester.tap(find.text('다시 시도'));
      await tester.pumpAndSettle();
      expect(progress, hasLength(3));
      expect(repository.catalogRequests, hasLength(1));
      expect(find.byType(ConversationJourneyCard), findsNothing);
      progress.last.complete({});
      await tester.pumpAndSettle();
      expect(find.byType(ConversationJourneyCard), findsOneWidget);
    });
  }
}

const _temporaryFailure = ApiException(message: 'unavailable', statusCode: 503);

Future<void> _openThemePage(WidgetTester tester) async {
  final menu = _themeState('menu');
  if (menu.hitTestable().evaluate().isEmpty) await tester.ensureVisible(menu);
  await tester.tap(menu);
  await tester.pumpAndSettle();
  expect(find.text('회화 테마'), findsOneWidget);
}

Finder _themeState(String state) =>
    find.byKey(ValueKey('conversation-theme-$state'));

Future<ProviderContainer> _mountHub(
  WidgetTester tester,
  _DeferredRepository repository, {
  Size viewport = const Size(375, 812),
  double textScale = 1,
  String Function()? accountReader,
  FutureOr<Set<String>> Function()? loadProgress,
}) async {
  await tester.binding.setSurfaceSize(viewport);
  addTearDown(() => tester.binding.setSurfaceSize(null));
  SharedPreferences.setMockInitialValues({});
  final preferences = await SharedPreferences.getInstance();
  final readAccount = accountReader ?? () => 'learner';
  final container = ProviderContainer(
    overrides: [
      currentAccountIdProvider.overrideWith((_) => readAccount()),
      currentAccountReaderProvider.overrideWithValue(readAccount),
      sharedPreferencesProvider.overrideWithValue(preferences),
      chatRepositoryProvider.overrideWithValue(repository),
      conversationJourneyProgressProvider('learner')
          .overrideWith((_) => loadProgress?.call() ?? <String>{}),
    ],
  );
  addTearDown(container.dispose);
  await tester.pumpWidget(UncontrolledProviderScope(
    container: container,
    child: MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: const ChatHubPage(),
    ),
  ));
  return container;
}

class _DeferredRepository extends ChatRepository {
  final catalogRequests = <Completer<List<ScenarioModel>>>[];
  final historyRequests = <Completer<HistoryPage>>[];
  final historyCursors = <String?>[];

  @override
  Future<List<ScenarioModel>> fetchScenarios({String? category}) {
    final request = Completer<List<ScenarioModel>>();
    catalogRequests.add(request);
    return request.future;
  }

  @override
  Future<HistoryPage> fetchHistory({int limit = 5, String? cursor}) {
    final request = Completer<HistoryPage>();
    historyRequests.add(request);
    historyCursors.add(cursor);
    return request.future;
  }
}

ScenarioModel _scenario(ConversationJourneyEpisode episode) => ScenarioModel(
      id: episode.scenarioId,
      title: episode.title,
      titleJa: episode.place,
      description: episode.goals.first,
      category: 'TRAVEL',
      difficulty: 'BEGINNER',
      estimatedMinutes: 3,
      keyExpressions: episode.examples,
      situation: episode.place,
      yourRole: '여행객',
      aiRole: '직원',
    );

HistoryPage _history(String title, {String? cursor}) =>
    HistoryPage(nextCursor: cursor, history: [
      ConversationModel(
        id: title,
        type: 'VOICE',
        createdAt: '2026-11-01T00:00:00Z',
        messageCount: 2,
        scenario: ConversationScenario(
          title: title,
          titleJa: '',
          category: 'TRAVEL',
          difficulty: 'BEGINNER',
        ),
      ),
    ]);
