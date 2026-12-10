import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:harukoto_mobile/core/auth/current_account_provider.dart';
import 'package:harukoto_mobile/core/providers/shared_preferences_provider.dart';
import 'package:harukoto_mobile/features/chat/data/models/scenario_model.dart';
import 'package:harukoto_mobile/features/chat/presentation/chat_entry_mode.dart';
import 'package:harukoto_mobile/features/chat/presentation/chat_hub_page.dart';
import 'package:harukoto_mobile/features/chat/presentation/voice_call_page.dart';
import 'package:harukoto_mobile/features/chat/presentation/voice_call_summary_page.dart';
import 'package:harukoto_mobile/features/chat/presentation/widgets/expression_practice_card.dart';
import 'package:harukoto_mobile/features/chat/presentation/widgets/scenario_list_view.dart';
import 'package:harukoto_mobile/features/chat/presentation/widgets/scenario_preparation_sheet.dart';
import 'package:harukoto_mobile/features/chat/presentation/widgets/text_tab.dart';
import 'package:harukoto_mobile/features/chat/providers/chat_provider.dart';
import 'package:harukoto_mobile/features/chat/providers/voice_call_session_provider.dart';
import 'package:harukoto_mobile/features/study/data/models/wordbook_entry_model.dart';
import 'package:harukoto_mobile/features/study/domain/study_repository.dart';
import 'package:harukoto_mobile/features/study/providers/study_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _hotel = ScenarioModel(
  id: 'hotel',
  title: '호텔 체크인',
  titleJa: 'ホテルのチェックイン',
  description: '예약을 확인하고 체크인해 보세요.',
  category: 'TRAVEL',
  difficulty: 'N5',
  estimatedMinutes: 3,
  keyExpressions: ['予約しています。'],
  situation: '호텔 프런트에서 체크인하기',
  yourRole: '투숙객',
  aiRole: '프런트 직원',
);

void main() {
  for (final scale in [1.0, 1.6]) {
    testWidgets('both modes remain usable at 320px with text scale $scale',
        (tester) async {
      _smallViewport(tester);
      SharedPreferences.setMockInitialValues({});
      final preferences = await SharedPreferences.getInstance();
      await tester.pumpWidget(ProviderScope(
        overrides: [
          currentAccountIdProvider.overrideWithValue(null),
          sharedPreferencesProvider.overrideWithValue(preferences),
        ],
        child: _app(const ChatHubPage(), scale),
      ));
      await tester.pumpAndSettle();
      expect(find.text('회화 연습'), findsOneWidget);
      expect(find.text('AI 친구 통화'), findsOneWidget);
      expect(find.text('여행').hitTestable(), findsOneWidget);
      final freeChat =
          find.byKey(const ValueKey('conversation-text-practice-banner'));
      await tester.scrollUntilVisible(
        freeChat,
        80,
        scrollable: find
            .descendant(
                of: find.byType(TextTab), matching: find.byType(Scrollable))
            .first,
      );
      expect(tester.getBottomRight(find.text('자유주제')).dy,
          lessThan(tester.getTopLeft(freeChat).dy));
      expect(freeChat.hitTestable(), findsOneWidget);
      expect(tester.getSize(freeChat).height, greaterThanOrEqualTo(48));
      await tester.ensureVisible(find.text('AI 친구 통화'));
      await tester.tap(find.text('AI 친구 통화'));
      await tester.pumpAndSettle();
      expect(find.text('친구에게 전화하기'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('microphone recovery stays actionable at text scale $scale',
        (tester) async {
      _smallViewport(tester);
      final controller = _InterruptedCall();
      await tester.pumpWidget(ProviderScope(
        overrides: [voiceCallSessionProvider.overrideWith(() => controller)],
        child: _app(const VoiceCallPage(characterName: '하루'), scale),
      ));
      await tester.pump();
      expect(find.text('마이크 일시중지'), findsOneWidget);
      await tester.tap(find.text('마이크 다시 연결'));
      await tester.pump();
      expect(controller.recoveryRequests, 1);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
    });

    testWidgets('saved friend call can finish without feedback at scale $scale',
        (tester) async {
      _smallViewport(tester);
      var feedbackRequests = 0;
      await tester.pumpWidget(_app(
        VoiceCallSummaryPage(
          request: const VoiceCallAnalysisRequest(
            transcript: [
              {'role': 'user', 'text': '今日は楽しかった。'},
            ],
            durationSeconds: 65,
            characterName: '하루',
            recordSaved: true,
            analysisEnabled: false,
          ),
          onRequestFeedback: () => feedbackRequests++,
        ),
        scale,
      ));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('마치기'), 150);
      expect(feedbackRequests, 0);
      expect(find.text('원할 때 피드백 보기'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  for (final scale in [1.0, 1.6, 2.0]) {
    testWidgets(
        'scenario-list preparation respects the inset at text scale $scale',
        (tester) async {
      _smallViewport(tester);
      tester.view.padding = const FakeViewPadding(top: 44, bottom: 34);
      addTearDown(tester.view.resetPadding);
      ScenarioModel? selected;
      await tester.pumpWidget(ProviderScope(
        overrides: [
          currentAccountIdProvider.overrideWithValue('learner'),
          currentAccountReaderProvider.overrideWithValue(() => 'learner'),
          scenariosProvider('TRAVEL').overrideWith((ref) async => [_hotel]),
        ],
        child: _app(
          ScenarioListView(
            category: 'TRAVEL',
            entryMode: ChatEntryMode.text,
            starting: false,
            onBack: () {},
            onStartConversation: (scenario) => selected = scenario,
          ),
          scale,
        ),
      ));
      await tester.pumpAndSettle();
      await tester.tap(find.text(_hotel.title));
      await tester.pumpAndSettle();

      final preparation = find.byType(ScenarioPreparationSheet);
      final route = ModalRoute.of<ChatEntryMode>(tester.element(preparation));
      expect(
          (route! as ModalBottomSheetRoute<ChatEntryMode>).useSafeArea, isTrue);
      expect(tester.getTopLeft(preparation).dy, greaterThanOrEqualTo(44));
      expect(find.text('예약을 확인하고 체크인해 보세요.'), findsNothing);
      expect(find.text('미션 준비'), findsOneWidget);
      expect(find.text('나  투숙객'), findsOneWidget);
      expect(find.text('상대  프런트 직원'), findsOneWidget);
      final textPractice = find.widgetWithText(OutlinedButton, '글로 연습');
      expect(find.text('말하기로 연습').hitTestable(), findsOneWidget);
      expect(textPractice.hitTestable(), findsOneWidget);
      expect(tester.getSize(textPractice).height, greaterThanOrEqualTo(48));
      await tester.tap(textPractice);
      await tester.pumpAndSettle();
      expect(selected?.id, _hotel.id);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('the full text practice banner opens text practice',
      (tester) async {
    var freeChatRequests = 0;
    await tester.pumpWidget(ProviderScope(
      overrides: [currentAccountIdProvider.overrideWithValue(null)],
      child: MaterialApp(
        home: Scaffold(
          body: TextTab(
            onFreeChat: () => freeChatRequests++,
            onSelectCategory: (category) {},
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    final banner =
        find.byKey(const ValueKey('conversation-text-practice-banner'));
    await tester.tapAt(tester.getTopLeft(banner) + const Offset(12, 12));
    await tester.tap(find.text('대화가 부담스럽다면?'));
    await tester.tap(find.text('글로 자유롭게 연습하기'));
    expect(freeChatRequests, 3);
  });

  testWidgets('expression recall and save lead to the existing wordbook',
      (tester) async {
    _smallViewport(tester);
    const japaneseAnswer = '予約しています。';
    const koreanHint = '예약했어요.';
    final repository = _ExpressionRepository();
    await tester.pumpWidget(ProviderScope(
      overrides: [
        currentAccountIdProvider.overrideWithValue('test-owner'),
        currentAccountReaderProvider.overrideWithValue(() => 'test-owner'),
        studyRepositoryProvider.overrideWithValue(repository),
      ],
      child: _app(
        const Scaffold(
          body: SafeArea(
            child: SingleChildScrollView(
              child: ExpressionPracticeCard(
                expression: japaneseAnswer,
                meaning: koreanHint,
              ),
            ),
          ),
        ),
        1.6,
      ),
    ));
    final background = find.byType(ExpressionPracticeCard);
    Finder answerPaint(String text) => find
        .ancestor(
          of: find.descendant(of: background, matching: find.text(text)),
          matching: find.byType(Opacity),
        )
        .first;
    final answerSemantics =
        find.semantics.byLabel(RegExp(RegExp.escape(japaneseAnswer)));
    expect(tester.widget<Opacity>(answerPaint(japaneseAnswer)).opacity, 1);
    expect(answerSemantics, findsOne);

    await tester.tap(find.text('혼자 다시 말해보기'));
    await tester.pumpAndSettle();
    expect(tester.widget<Opacity>(answerPaint(japaneseAnswer)).opacity, 0);
    expect(tester.widget<Opacity>(answerPaint(koreanHint)).opacity, 0);
    expect(answerSemantics, findsNothing);
    expect(find.semantics.byLabel(RegExp(RegExp.escape(koreanHint))), findsOne);
    expect(find.semantics.byLabel(RegExp('단어장에 표현 저장')), findsNothing);
    expect(find.textContaining('녹음하지 않아요'), findsOneWidget);
    await tester.ensureVisible(find.text('표현 펼쳐서 확인'));
    await tester.tap(find.text('표현 펼쳐서 확인'));
    await tester.pumpAndSettle();
    expect(find.text('다시 가리고 연습'), findsOneWidget);
    expect(answerSemantics, findsOne);
    expect(tester.widget<Opacity>(answerPaint(japaneseAnswer)).opacity, 0);

    await tester.tap(find.text('다시 가리고 연습'));
    await tester.pumpAndSettle();
    expect(answerSemantics, findsNothing);
    await tester.ensureVisible(find.text('마치기'));
    await tester.tap(find.text('마치기'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 40));
    expect(tester.widget<Opacity>(answerPaint(japaneseAnswer)).opacity, 0);
    await tester.pumpAndSettle();
    expect(tester.widget<Opacity>(answerPaint(japaneseAnswer)).opacity, 1);
    expect(answerSemantics, findsOne);
    await tester.ensureVisible(find.text('단어장에 표현 저장'));
    await tester.tap(find.text('단어장에 표현 저장'));
    await tester.pumpAndSettle();
    expect(repository.preserveExisting, isTrue);
    await tester.ensureVisible(find.text('단어장에서 보기'));
    await tester.tap(find.text('단어장에서 보기'));
    await tester.pumpAndSettle();
    expect(find.text('단어장'), findsOneWidget);
    expect(find.text(japaneseAnswer), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

void _smallViewport(WidgetTester tester) {
  tester.view.physicalSize = const Size(320, 568);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Widget _app(Widget home, double scale) => MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(scale)),
        child: child!,
      ),
      home: home,
    );

class _InterruptedCall extends VoiceCallSessionController {
  int recoveryRequests = 0;
  @override
  VoiceCallSessionState build() => const VoiceCallSessionState(
        status: VoiceCallStatus.connected,
        hasConnected: true,
        microphoneInterrupted: true,
      );
  @override
  Future<void> initialize(VoiceCallSessionRequest request) async {}
  @override
  Future<bool> resumeMicrophone() async {
    recoveryRequests++;
    return true;
  }
}

class _ExpressionRepository implements StudyRepository {
  bool preserveExisting = false;
  @override
  Future<void> addWord({
    required String word,
    required String reading,
    required String meaningKo,
    String source = 'MANUAL',
    bool preserveExisting = false,
    String? note,
  }) async {
    this.preserveExisting = preserveExisting;
  }

  @override
  Future<({List<WordbookEntryModel> entries, int total, int totalPages})>
      fetchWordbook({
    int page = 1,
    String sort = 'recent',
    String search = '',
    String filter = 'ALL',
    int limit = 20,
  }) async =>
          (
            entries: preserveExisting
                ? const [
                    WordbookEntryModel(
                      id: 'saved-expression',
                      word: '予約しています。',
                      reading: '',
                      meaningKo: '예약했어요.',
                      source: 'CONVERSATION',
                      createdAt: '2026-11-03T00:00:00Z',
                    ),
                  ]
                : <WordbookEntryModel>[],
            total: preserveExisting ? 1 : 0,
            totalPages: 1,
          );
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
