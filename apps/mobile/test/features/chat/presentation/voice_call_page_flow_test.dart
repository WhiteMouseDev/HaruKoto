import 'dart:ui' show SemanticsAction, Tristate;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:harukoto_mobile/core/theme/app_theme.dart';
import 'package:harukoto_mobile/features/chat/data/gemini_live_service.dart';
import 'package:harukoto_mobile/features/chat/data/models/conversation_journey_episode.dart';
import 'package:harukoto_mobile/features/chat/data/models/scenario_model.dart';
import 'package:harukoto_mobile/features/chat/presentation/voice_call_page.dart';
import 'package:harukoto_mobile/features/chat/presentation/widgets/call_waveform.dart';
import 'package:harukoto_mobile/features/chat/presentation/widgets/voice_call_help_sheet.dart';
import 'package:harukoto_mobile/features/chat/providers/voice_call_session_provider.dart';

void main() {
  testWidgets('the connected call shows listening only after microphone start',
      (tester) async {
    final controller = _HelpController(false);
    await tester.pumpWidget(ProviderScope(
      overrides: [voiceCallSessionProvider.overrideWith(() => controller)],
      child: const MaterialApp(home: VoiceCallPage(characterName: '친구')),
    ));
    await tester.pump();
    final waveform = find.byType(CallWaveformWidget);

    expect(find.text('연결됨'), findsOneWidget);
    expect(tester.widget<CallWaveformWidget>(waveform).mode, 'idle');
    controller.markMicrophoneStarted();
    await tester.pump();

    expect(find.text('연결됨 · 마이크 켜짐'), findsOneWidget);
    expect(tester.widget<CallWaveformWidget>(waveform).mode, 'listening');
    controller.setMuted(true);
    await tester.pump();

    expect(find.text('마이크 꺼짐'), findsOneWidget);
    expect(tester.widget<CallWaveformWidget>(waveform).mode, 'idle');
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  for (final scale in [1.0, 2.0]) {
    testWidgets('friend reconnect keeps caption and controls at scale $scale', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      try {
        tester.view.physicalSize = const Size(320, 640);
        tester.view.devicePixelRatio = 1;
        tester.view.padding = const FakeViewPadding(top: 44, bottom: 34);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPadding);
        final controller = _HelpController(false);
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              voiceCallSessionProvider.overrideWith(() => controller)
            ],
            child: MaterialApp(
              theme: scale == 1.0 ? AppTheme.light : AppTheme.dark,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: TextScaler.linear(scale)),
                child: child!,
              ),
              home: const VoiceCallPage(characterName: '친구'),
            ),
          ),
        );
        controller.markMicrophoneStarted();
        await tester.pump();

        final waveform = find.byType(CallWaveformWidget);
        final footer = find.byKey(const ValueKey('friend-call-footer'));
        final caption = find.text('お名前を教えてください。');
        final footerBefore = tester.getRect(footer);
        final end = find.bySemanticsLabel('통화 종료');
        final endBefore = tester.getCenter(end);
        bool canTap(String label) => tester
            .getSemantics(find.bySemanticsLabel(label))
            .getSemanticsData()
            .hasAction(SemanticsAction.tap);

        expect(find.text('통화 중 · 00:00'), findsOneWidget);
        expect(caption.hitTestable(), findsOneWidget);
        expect(tester.widget<CallWaveformWidget>(waveform).mode, 'listening');
        expect(canTap('음소거'), isTrue);
        expect(canTap('도움'), isTrue);

        // The call can drop before its elapsed time reaches one second.
        controller.markReconnecting();
        await tester.pump();
        expect(find.text('다시 연결하고 있어요').hitTestable(), findsOneWidget);
        expect(find.text('경과 시간 · 00:00'), findsOneWidget);
        expect(find.text('연결됨 · 마이크 켜짐'), findsNothing);
        expect(caption.hitTestable(), findsOneWidget);
        expect(tester.widget<CallWaveformWidget>(waveform).mode, 'idle');
        expect(tester.getRect(footer), footerBefore);
        expect(tester.getCenter(end), endBefore);
        expect(canTap('음소거'), isFalse);
        expect(canTap('도움'), isFalse);
        expect(canTap('통화 종료'), isTrue);
        expect(canTap('자막 켜짐'), isTrue);
        await tester.tap(find.text('음소거'), warnIfMissed: false);
        await tester.tap(find.text('도움'), warnIfMissed: false);
        expect(controller.state.isMuted, isFalse);
        expect(find.byType(VoiceCallHelpSheet), findsNothing);

        await tester.tap(find.text('자막 켜짐'));
        await tester.pump();
        expect(caption, findsNothing);
        expect(tester.getRect(footer), footerBefore);

        controller.markReconnected();
        await tester.pump();
        expect(find.text('다시 연결하고 있어요'), findsNothing);
        expect(caption, findsNothing);
        expect(canTap('음소거'), isTrue);
        expect(canTap('도움'), isTrue);
        expect(tester.getCenter(end), endBefore);
        expect(tester.widget<CallWaveformWidget>(waveform).mode, 'idle');
        await tester.tap(find.text('자막 꺼짐'));
        controller.markMicrophoneStarted();
        await tester.pump();
        expect(caption.hitTestable(), findsOneWidget);
        expect(tester.widget<CallWaveformWidget>(waveform).mode, 'listening');

        controller.markMicrophoneFailed();
        await tester.pump();
        expect(find.text('마이크 일시중지'), findsOneWidget);
        expect(find.text('마이크 다시 연결').hitTestable(), findsOneWidget);
        expect(canTap('음소거'), isFalse);
        expect(caption.hitTestable(), findsOneWidget);
        expect(tester.getCenter(end), endBefore);
        await tester.tap(find.text('마이크 다시 연결'));
        await tester.pump();
        expect(controller.resumeCalls, 1);
        expect(canTap('음소거'), isTrue);

        controller.markReconnecting();
        await tester.pump();
        await tester.tap(find.text('통화 종료'));
        expect(controller.endCalls, 1);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        await tester.pump();
      } finally {
        semantics.dispose();
      }
    });
  }

  testWidgets('a played greeting waits for the recorder and ignores failure',
      (tester) async {
    final controller = _HelpController(false);
    await tester.pumpWidget(ProviderScope(
      overrides: [voiceCallSessionProvider.overrideWith(() => controller)],
      child: const MaterialApp(home: VoiceCallPage(scenarioId: 'hotel')),
    ));
    controller.markGreetingPlaying();
    await tester.pump();
    expect(find.text('첫 인사를 듣는 중'), findsOneWidget);
    expect(find.text('이제 말해도 좋아요'), findsNothing);
    controller.markGreetingPlaybackConfirmed();
    await tester.pump();
    expect(find.text('첫 인사를 듣는 중'), findsNothing);
    expect(find.text('이제 말해도 좋아요'), findsNothing);
    expect(find.text('연결됨'), findsOneWidget);
    controller.markMicrophoneStarted();
    await tester.pump();
    expect(find.text('이제 말해도 좋아요'), findsOneWidget);
    controller.markMicrophoneFailed();
    await tester.pump();
    expect(find.text('이제 말해도 좋아요'), findsNothing);
    expect(find.text('마이크 일시중지'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  testWidgets('scenario reconnect keeps the caption and footer in place',
      (tester) async {
    final controller = _HelpController(false);
    await tester.pumpWidget(ProviderScope(
      overrides: [voiceCallSessionProvider.overrideWith(() => controller)],
      child: const MaterialApp(home: VoiceCallPage(scenarioId: 'hotel')),
    ));
    await tester.pump();
    final footer = find.byKey(const ValueKey('scenario-call-footer'));
    final caption = find.byKey(const ValueKey('scenario-call-caption'));
    final footerBefore = tester.getRect(footer);
    final captionBefore = tester.getRect(caption);
    controller.markReconnecting();
    await tester.pump();
    expect(find.text('다시 연결하고 있어요'), findsOneWidget);
    expect(find.text('お名前を教えてください。'), findsOneWidget);
    expect(tester.getRect(footer), footerBefore);
    expect(tester.getRect(caption), captionBefore);
    await tester.tap(find.text('자막'));
    await tester.pump();
    expect(find.text('자막이 꺼져 있어요.'), findsOneWidget);
    expect(tester.getRect(footer), footerBefore);
    expect(tester.getRect(caption), captionBefore);
  });

  testWidgets('scenario ends only after confirming the exit', (tester) async {
    final controller = _HelpController(false);
    await tester.pumpWidget(ProviderScope(
      overrides: [voiceCallSessionProvider.overrideWith(() => controller)],
      child: const MaterialApp(home: VoiceCallPage(scenarioId: 'hotel')),
    ));
    await tester.pump();
    await tester.tap(find.text('연습 종료'));
    await tester.pumpAndSettle();
    expect(find.text('연습을 종료할까요?'), findsOneWidget);
    expect(controller.endCalls, 0);
    await tester.tap(find.text('계속 연습'));
    await tester.pumpAndSettle();
    expect(controller.endCalls, 0);
    await tester.tap(find.text('연습 종료'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '연습 종료'));
    await tester.pumpAndSettle();
    expect(controller.endCalls, 1);
  });

  testWidgets('the speech cue is visible at 320dp with large text',
      (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    tester.view.padding = const FakeViewPadding(top: 44, bottom: 56);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPadding);
    final controller = _HelpController(false);
    await tester.pumpWidget(ProviderScope(
      overrides: [voiceCallSessionProvider.overrideWith(() => controller)],
      child: MaterialApp(
        theme: AppTheme.dark,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(2)),
          child: child!,
        ),
        home: VoiceCallPage(scenarioId: tokyoFirstDayEpisodes[1].scenarioId),
      ),
    ));
    await tester.pump();
    controller.markGreetingPlaybackConfirmed();
    controller.markMicrophoneStarted();
    await tester.pump();

    final status = find.byKey(const ValueKey('scenario-call-status'));
    final caption = find.byKey(const ValueKey('scenario-call-caption'));
    final footer = find.byKey(const ValueKey('scenario-call-footer'));
    final originalFooter = tester.getRect(footer);
    expect(find.text('이제 말해도 좋아요').hitTestable(), findsOneWidget);
    expect(tester.getBottomLeft(status).dy,
        lessThan(tester.getTopLeft(caption).dy));
    expect(find.text('연습\n종료').hitTestable(), findsOneWidget);

    controller.markReconnecting();
    await tester.pump();
    expect(find.text('다시 연결하고 있어요').hitTestable(), findsOneWidget);
    expect(tester.getRect(footer), originalFooter);
    expect(tester.takeException(), isNull);
  });

  for (final scale in [1.0, 2.0]) {
    testWidgets(
        'live caption stays above controls at 320px and text scale $scale',
        (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      tester.view.padding = const FakeViewPadding(top: 24, bottom: 24);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPadding);
      await tester.pumpWidget(ProviderScope(
        overrides: [
          voiceCallSessionProvider.overrideWith(() => _HelpController(false)),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: VoiceCallPage(
            scenarioId: 'hotel',
            scenario: ScenarioModel.fromJson({
              'id': 'hotel',
              'title': '체크인 전 짐 맡기기',
              'aiRole': '호텔 프런트 직원',
            }),
          ),
        ),
      ));
      await tester.pump();

      final caption = find.text('お名前を教えてください。');
      final captionsOn = find.text('자막').hitTestable();
      // At large text sizes the caption card scrolls independently of controls.
      await tester.ensureVisible(caption);
      await tester.pump();
      expect(caption.hitTestable(), findsOneWidget);
      expect(tester.getBottomLeft(caption).dy,
          lessThan(tester.getTopLeft(captionsOn).dy));
      await tester.tap(captionsOn);
      await tester.pump();

      expect(caption, findsNothing);
      expect(
        find.text('자막이 꺼져 있어요.').hitTestable(),
        findsOneWidget,
      );
      await tester.tap(captionsOn);
      await tester.pump();
      await tester.ensureVisible(caption);
      await tester.pump();
      expect(caption.hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('foreground recovery is explicit after app interruption at 320px',
      (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    final controller = _HelpController(true);
    await tester.pumpWidget(ProviderScope(
      overrides: [voiceCallSessionProvider.overrideWith(() => controller)],
      child: const MaterialApp(home: VoiceCallPage(characterName: '친구')),
    ));
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    expect(find.text('마이크 일시중지'), findsOneWidget);
    expect(find.text('연결됨 · 마이크 켜짐'), findsNothing);
    expect(
        tester
            .widget<FilledButton>(
                find.widgetWithText(FilledButton, '마이크 다시 연결'))
            .onPressed,
        isNull);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(controller.resumeCalls, 0);
    expect(find.text('마이크 다시 연결'), findsOneWidget);
    await tester.tap(find.text('마이크 다시 연결'));
    await tester.pump();
    expect(controller.resumeCalls, 1);
    expect(controller.state.isMuted, isTrue);
    expect(find.text('마이크 꺼짐'), findsOneWidget);
    expect(find.text('마이크 다시 연결'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  for (final initiallyMuted in [true, false]) {
    testWidgets(
        'help temporarily mutes then restores prior state ($initiallyMuted) at 320px',
        (tester) async {
      final semantics = tester.ensureSemantics();
      try {
        tester.view.physicalSize = const Size(320, 568);
        tester.view.devicePixelRatio = 1;
        tester.view.padding = const FakeViewPadding(top: 44, bottom: 34);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPadding);
        final controller = _HelpController(initiallyMuted);
        await tester.pumpWidget(ProviderScope(
          overrides: [voiceCallSessionProvider.overrideWith(() => controller)],
          child: MaterialApp(
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: const TextScaler.linear(2)),
              child: child!,
            ),
            home: const VoiceCallPage(scenarioId: 'hotel', characterName: '친구'),
          ),
        ));
        await tester.pump();
        controller.markMicrophoneStarted();
        await tester.pump(const Duration(milliseconds: 300));
        expect(tester.takeException(), isNull);
        for (final label in [
          if (initiallyMuted) '음소거 해제' else '음소거',
          '도움말',
          '연습 종료',
          '자막',
        ]) {
          final finder = find.bySemanticsLabel(label);
          expect(finder, findsOneWidget);
          final data = tester.getSemantics(finder).getSemanticsData();
          expect(data.flagsCollection.isButton, isTrue);
          expect(data.flagsCollection.isEnabled, isNot(Tristate.none));
          expect(data.flagsCollection.isEnabled, Tristate.isTrue);
          expect(data.hasAction(SemanticsAction.tap), isTrue);
        }
        await tester.tap(find.text('자막'));
        await tester.pump();
        expect(find.text('자막이 꺼져 있어요.'), findsOneWidget);
        expect(find.text('お名前を教えてください。'), findsNothing);
        await tester.tap(find.text('자막'));
        await tester.pump();
        expect(find.text('お名前を教えてください。'), findsOneWidget);
        // The label itself is part of the button's pointer target.
        await tester.ensureVisible(find.text('도움말'));
        await tester.pump();
        await tester.tap(find.text('도움말'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(controller.state.isMuted, isTrue);
        final help = find.byType(VoiceCallHelpSheet);
        final route = ModalRoute.of<GeminiLiveHelpAction>(tester.element(help));
        expect(
          (route! as ModalBottomSheetRoute<GeminiLiveHelpAction>).useSafeArea,
          isTrue,
        );
        expect(tester.getTopLeft(help).dy, greaterThanOrEqualTo(44));
        expect(find.text('답변 힌트 알려줘'), findsOneWidget);
        await tester.ensureVisible(find.text('다시 말해줘'));
        await tester.tap(find.text('다시 말해줘'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(controller.state.isMuted, initiallyMuted);
        expect(controller.action, GeminiLiveHelpAction.repeat);
        expect(controller.targetText, 'お名前を教えてください。');
        expect(tester.takeException(), isNull);
        await tester.tap(find.text('도움말'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        await tester.ensureVisible(find.text('대화로 돌아가기'));
        await tester.tap(find.text('대화로 돌아가기'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(controller.state.isMuted, initiallyMuted);
        controller.enterEnding();
        await tester.pump();
        final ended = tester
            .getSemantics(find.bySemanticsLabel('연습 종료'))
            .getSemanticsData();
        expect(ended.flagsCollection.isButton, isTrue);
        expect(ended.flagsCollection.isEnabled, isNot(Tristate.none));
        expect(ended.flagsCollection.isEnabled, Tristate.isFalse);
        expect(ended.hasAction(SemanticsAction.tap), isFalse);
        await tester.tap(find.bySemanticsLabel('연습 종료'));
        expect(controller.endCalls, 0);
        await tester.pumpWidget(const SizedBox());
        await tester.pump();
      } finally {
        semantics.dispose();
      }
    });
  }
}

class _HelpController extends VoiceCallSessionController {
  _HelpController(this.muted);
  final bool muted;
  GeminiLiveHelpAction? action;
  String? targetText;
  int endCalls = 0;
  int resumeCalls = 0;
  void markGreetingPlaying() {
    state = state.copyWith(firstGreetingPlaying: true);
  }

  void markGreetingPlaybackConfirmed() {
    state = state.copyWith(
        firstGreetingPlaying: false, firstGreetingPlaybackConfirmed: true);
  }

  void markReconnecting() {
    state = state.copyWith(
      status: VoiceCallStatus.connecting,
      microphoneStarted: false,
      firstGreetingPlaying: false,
      firstGreetingPlaybackConfirmed: false,
    );
  }

  void markReconnected() {
    state = state.copyWith(status: VoiceCallStatus.connected);
  }

  void markMicrophoneStarted() {
    state = state.copyWith(microphoneStarted: true);
  }

  void markMicrophoneFailed() {
    state = state.copyWith(
      firstGreetingPlaybackConfirmed: false,
      microphoneStarted: false,
      microphoneInterrupted: true,
    );
  }

  void enterEnding() {
    state = state.copyWith(status: VoiceCallStatus.ending);
  }

  @override
  Future<VoiceCallEndResult> endCall() async {
    endCalls++;
    return const VoiceCallEndResult(ignored: true);
  }

  @override
  VoiceCallSessionState build() => VoiceCallSessionState(
      status: VoiceCallStatus.connected,
      isMuted: muted,
      hasConnected: true,
      currentAiText: 'お名前を教えてください。');
  @override
  Future<void> initialize(VoiceCallSessionRequest request) async {}
  @override
  void toggleSubtitle() {
    state = state.copyWith(showSubtitle: !state.showSubtitle);
  }

  @override
  Future<bool> resumeMicrophone() async {
    resumeCalls++;
    state = state.copyWith(microphoneInterrupted: false);
    return true;
  }

  @override
  Future<bool> requestHelp(GeminiLiveHelpAction action,
      {String? targetText}) async {
    this.action = action;
    this.targetText = targetText;
    return true;
  }
}
