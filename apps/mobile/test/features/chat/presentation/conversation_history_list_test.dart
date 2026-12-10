import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:harukoto_mobile/core/auth/current_account_provider.dart';
import 'package:harukoto_mobile/core/network/api_exception.dart';
import 'package:harukoto_mobile/features/chat/data/chat_repository.dart';
import 'package:harukoto_mobile/features/chat/data/models/conversation_model.dart';
import 'package:harukoto_mobile/features/chat/presentation/widgets/conversation_history_list.dart';
import 'package:harukoto_mobile/features/chat/providers/chat_provider.dart';

void main() {
  testWidgets('history displays a stored UTC instant in device local time',
      (tester) async {
    // Backend emits aware UTC timestamps. Preserve the learner's wall-clock time
    // after serialization, including in the Asia/Seoul UAT test environment.
    final localStart = DateTime(2026, 11, 3, 14, 7);
    final storedStart = localStart.toUtc().toIso8601String();
    await tester.pumpWidget(ProviderScope(
        overrides: [
          chatHistoryProvider.overrideWithBuild(
              (_, __) => ChatHistoryState(HistoryPage(history: [
                    ConversationModel(
                      id: 'hotel-call',
                      type: 'VOICE',
                      createdAt: storedStart,
                      messageCount: 5,
                      scenario: const ConversationScenario(
                          title: '호텔 체크인',
                          titleJa: 'ホテル',
                          category: 'TRAVEL',
                          difficulty: 'BEGINNER'),
                    )
                  ]))),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body:
                ConversationHistoryList(mode: ConversationHistoryMode.practice),
          ),
        )));
    await tester.pumpAndSettle();
    expect(find.text('11/3 14:07'), findsOneWidget);
    expect(find.text('호텔 체크인'), findsOneWidget);
    expect(find.text('5턴'), findsOneWidget);
  });

  testWidgets('both tabs filter mixed pages and can recover older history',
      (tester) async {
    final repository = _HistoryRepository();
    final selectedMode = ValueNotifier(ConversationHistoryMode.practice);
    addTearDown(selectedMode.dispose);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        currentAccountIdProvider.overrideWithValue('learner'),
        currentAccountReaderProvider.overrideWithValue(() => 'learner'),
        chatRepositoryProvider.overrideWithValue(repository),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: ValueListenableBuilder(
              valueListenable: selectedMode,
              builder: (_, mode, __) => ConversationHistoryList(mode: mode),
            ),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    final more = find.text('이전 기록 더 보기');
    expect(find.text('최근 기록에 해당하는 회화가 없어요'), findsOneWidget);
    expect(find.text('아직 회화 기록이 없어요'), findsNothing);
    expect(find.text('유키와의 통화'), findsNothing);

    await tester.tap(more);
    await tester.pumpAndSettle();
    expect(find.text('이전 기록을 불러오지 못했어요.'), findsOneWidget);

    await tester.tap(more);
    await tester.pumpAndSettle();
    expect(find.text('자유주제 음성 연습'), findsOneWidget);
    expect(find.text('유키와의 통화'), findsNothing);

    selectedMode.value = ConversationHistoryMode.friend;
    await tester.pumpAndSettle();
    expect(find.text('유키와의 통화'), findsOneWidget);
    expect(find.text('음성 통화'), findsOneWidget);
    expect(find.text('자유주제 음성 연습'), findsNothing);

    await tester.tap(more);
    await tester.pumpAndSettle();
    expect(more.hitTestable(), findsNothing);
    expect(find.text('유키와의 통화'), findsOneWidget);

    selectedMode.value = ConversationHistoryMode.practice;
    await tester.pumpAndSettle();
    expect(find.text('자유주제 음성 연습'), findsOneWidget);
    expect(find.text('자유주제 글 연습'), findsOneWidget);
    expect(find.text('유키와의 통화'), findsNothing);
    expect(repository.cursors, [null, 'page-two', 'page-two', 'page-three']);
  });
}

class _HistoryRepository extends ChatRepository {
  static const friend = ConversationCharacter(
    id: 'friend',
    name: '유키',
    nameJa: 'ゆき',
    avatarEmoji: '🌸',
  );
  static const freeVoice = ConversationScenario(
    title: '자유주제 음성 연습',
    titleJa: '',
    category: 'FREE',
    difficulty: '',
  );
  static const freeText = ConversationScenario(
    title: '자유주제 글 연습',
    titleJa: '',
    category: 'FREE',
    difficulty: '',
  );

  final cursors = <String?>[];

  ConversationModel _record(
    String id, {
    String type = 'VOICE',
    ConversationScenario? scenario,
    ConversationCharacter? character,
  }) =>
      ConversationModel(
        id: id,
        type: type,
        createdAt: '2026-11-01T00:00:00Z',
        messageCount: 2,
        scenario: scenario,
        character: character,
      );

  @override
  Future<HistoryPage> fetchHistory({int limit = 5, String? cursor}) async {
    cursors.add(cursor);
    final friendCall =
        _record('friend-call', character: friend, scenario: freeVoice);
    switch (cursor) {
      case null:
        return HistoryPage(history: [friendCall], nextCursor: 'page-two');
      case 'page-two':
        if (cursors.length == 2) {
          throw const ApiException(message: 'temporary error', statusCode: 503);
        }
        return HistoryPage(
          history: [
            _record('free-voice', scenario: freeVoice),
            _record('legacy')
          ],
          nextCursor: 'page-three',
        );
      case 'page-three':
        return HistoryPage(history: [
          friendCall,
          _record('free-text', type: 'TEXT', scenario: freeText),
        ]);
      default:
        throw StateError('unexpected cursor: $cursor');
    }
  }
}
