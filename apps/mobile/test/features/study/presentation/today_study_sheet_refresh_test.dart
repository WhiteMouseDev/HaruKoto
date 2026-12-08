import 'dart:async';
import 'dart:ui' show BoxHeightStyle, SemanticsAction;

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:harukoto_mobile/core/auth/current_account_provider.dart';
import 'package:harukoto_mobile/core/constants/colors.dart';
import 'package:harukoto_mobile/core/constants/sizes.dart';
import 'package:harukoto_mobile/core/providers/shared_preferences_provider.dart';
import 'package:harukoto_mobile/core/providers/study_clock_provider.dart';
import 'package:harukoto_mobile/core/providers/user_preferences_provider.dart';
import 'package:harukoto_mobile/features/home/data/home_repository.dart';
import 'package:harukoto_mobile/features/home/data/models/category_goals_model.dart';
import 'package:harukoto_mobile/features/home/data/models/dashboard_model.dart';
import 'package:harukoto_mobile/features/home/providers/home_provider.dart';
import 'package:harukoto_mobile/features/study/data/models/smart_preview_model.dart';
import 'package:harukoto_mobile/features/study/domain/study_repository.dart';
import 'package:harukoto_mobile/features/study/presentation/study_entry_flow.dart';
import 'package:harukoto_mobile/features/study/presentation/widgets/today_study_distribution_breakdown.dart';
import 'package:harukoto_mobile/features/study/presentation/widgets/today_study_progress_summary.dart';
import 'package:harukoto_mobile/features/study/presentation/widgets/today_study_sheet.dart';
import 'package:harukoto_mobile/features/study/presentation/widgets/today_study_start_button.dart';
import 'package:harukoto_mobile/features/study/providers/study_provider.dart';
import 'package:harukoto_mobile/shared/widgets/app_sheet_handle.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  for (final (bottomInset, tabHeight, viewport, textScale) in [
    (0.0, 56.0, const Size(320, 700), 1.5),
    (34.0, 56.0, const Size(320, 700), 1.5),
    (34.0, 184.0, const Size(402, 874), 3.4),
  ]) {
    testWidgets(
        'nested today study sheet clears the tab bar with $bottomInset '
        'bottom inset and $textScale text scale', (tester) async {
      const tabBar = ValueKey('study-shell-tab-bar');
      tester.view.padding = FakeViewPadding(bottom: bottomInset);
      addTearDown(tester.view.resetPadding);
      final container = await _pumpSheet(
        tester,
        _Scenario(),
        viewport: viewport,
        textScale: textScale,
        home: Scaffold(
          extendBody: true,
          bottomNavigationBar: SafeArea(
            key: tabBar,
            top: false,
            child: SizedBox(height: tabHeight),
          ),
          body: Navigator(
            onGenerateRoute: (_) => MaterialPageRoute<void>(
              builder: (context) => Scaffold(
                body: Center(
                  child: TextButton(
                    onPressed: () => showTodayStudySheetModal(
                      context,
                      jlptLevel: 'N5',
                      category: 'VOCABULARY',
                    ),
                    child: const Text('오늘 학습 열기'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      try {
        await tester.tap(find.text('오늘 학습 열기'));
        await tester.pumpAndSettle();

        final startButton = find.byType(TodayStudyStartButton);
        expect(startButton.hitTestable(), findsOneWidget);
        final tabBarTop = tester.getTopLeft(find.byKey(tabBar)).dy;
        expect(
          tabBarTop - tester.getBottomLeft(startButton).dy,
          closeTo(AppSizes.lg, 0.1),
        );
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox());
        container.dispose();
      }
    });
  }

  for (final brightness in Brightness.values) {
    testWidgets(
        'today sheet uses the approved typography, badge, and spacing in $brightness',
        (tester) async {
      final container = await _pumpSheet(
        tester,
        _Scenario(),
        viewport: const Size(375, 812),
        brightness: brightness,
      );
      try {
        final handle = find.descendant(
          of: find.byType(AppSheetHandle),
          matching: find.byType(Container),
        );
        final sheet = tester.getRect(find.byType(TodayStudySheet));
        final bounds = tester.getRect(handle);
        expect(bounds.size, const Size(36, 3));
        expect(bounds.center.dx, sheet.center.dx);
        expect(bounds.top - sheet.top, 20);

        final decoration =
            tester.widget<Container>(handle).decoration! as BoxDecoration;
        final colors = Theme.of(tester.element(handle)).colorScheme;
        expect(decoration.borderRadius, BorderRadius.circular(500));
        expect(
          decoration.color,
          brightness == Brightness.light
              ? const Color(0xFFC9C9CF)
              : colors.onSurface.withValues(alpha: 0.2),
        );

        final title = tester.widget<Text>(find.text('오늘의 단어')).style!;
        expect(title.fontFamily, 'Pretendard');
        expect(title.fontSize, 20);
        expect(title.fontWeight, FontWeight.w600);
        expect(title.height, 1.4);
        expect(title.letterSpacing, -0.5);

        final badge = find.text('N5');
        final badgeStyle = tester.widget<Text>(badge).style!;
        final badgeDecoration = tester
            .element(badge)
            .findAncestorWidgetOfExactType<DecoratedBox>()!
            .decoration as BoxDecoration;
        expect(
            badgeDecoration.color,
            brightness == Brightness.light
                ? AppColors.redesignVocabulary
                : colors.primaryContainer);
        expect(badgeStyle.color,
            brightness == Brightness.light ? Colors.white : AppColors.sakuraOn);
        expect(badgeStyle.fontSize, 12);
        expect(badgeStyle.fontWeight, FontWeight.w500);
        expect(badgeStyle.height, 1.4);
        expect(badgeStyle.letterSpacing, -0.3);

        final breakdown =
            tester.getRect(find.byType(TodayStudyDistributionBreakdown));
        expect(find.text('새로운 단어'), findsOneWidget);
        expect(find.text('복습할 단어'), findsOneWidget);
        expect(find.text('재도전 단어'), findsOneWidget);
        final progress = tester.getRect(find.byType(TodayStudyProgressSummary));
        final start = tester.getRect(find.byType(TodayStudyStartButton));
        expect(find.text('학습 시작 (12문제)'), findsOneWidget);
        final goalButton = find.ancestor(
          of: find.text('하루 목표 20개'),
          matching: find.byType(TextButton),
        );
        expect(tester.getSize(goalButton).height, greaterThanOrEqualTo(48));
        expect(tester.getRect(goalButton).bottom, breakdown.top);
        expect(breakdown.top - sheet.top, closeTo(110, 1));
        expect(breakdown.height, 77);
        expect(progress.top - sheet.top, closeTo(195, 1));
        expect(progress.top - breakdown.bottom, AppSizes.sm);
        expect(start.top - sheet.top, closeTo(243, 2));
        final distributionCount = tester.widget<Text>(find.text('12개'));
        expect(distributionCount.style!.fontSize, 18);
        expect(distributionCount.style!.fontWeight, FontWeight.w600);
        final countSpan = distributionCount.textSpan! as TextSpan;
        final unit = (countSpan.children!.single as TextSpan).style!;
        expect(unit.fontSize, 13);
        expect(unit.fontWeight, FontWeight.w400);

        final label = find.text('N5 단어 학습 현황');
        final count = find.text('0 / 100개');
        final labelStyle = tester.widget<Text>(label).style!;
        final countStyle = tester.widget<Text>(count).style!;
        expect(labelStyle.fontSize, 12);
        expect(labelStyle.fontWeight, FontWeight.w400);
        expect(countStyle.fontSize, 12);
        expect(countStyle.fontWeight, FontWeight.w500);
        expect(
          countStyle.color,
          brightness == Brightness.light
              ? const Color(0xFF111111)
              : colors.onSurface,
        );
        expect(tester.getRect(count).top, tester.getRect(label).top);
        expect(tester.getRect(count).right, closeTo(sheet.right - 33, 0.1));
      } finally {
        await tester.pumpWidget(const SizedBox());
        container.dispose();
      }
    });
  }

  testWidgets('word preview keeps sheet bounds through loading and retry',
      (tester) async {
    final initial = Completer<SmartPreviewModel>();
    final scenario = _Scenario()..nextResponse = initial.future;
    final container = await _pumpSheet(
      tester,
      scenario,
      viewport: const Size(375, 812),
    );
    try {
      final sheet = find.byType(TodayStudySheet);
      final bounds = tester.getRect(sheet);
      expect(find.text('학습 준비 중'), findsOneWidget);
      expect(_start(tester).onStart, isNull);

      initial.completeError(StateError('preview unavailable'));
      await tester.pumpAndSettle();
      expect(tester.getRect(sheet), bounds);
      expect(find.text('다시 시도'), findsOneWidget);

      final response = Completer<SmartPreviewModel>();
      scenario.nextResponse = response.future;
      await tester.tap(find.text('다시 시도'));
      await tester.pumpAndSettle();
      expect(tester.getRect(sheet), bounds);
      expect(_start(tester).onStart, isNull);

      response.complete(_preview(goal: 20));
      await tester.pumpAndSettle();
      expect(tester.getRect(sheet), bounds);
      expect(_start(tester).onStart, isNotNull);
    } finally {
      await tester.pumpWidget(const SizedBox());
      container.dispose();
    }
  });

  testWidgets('small grammar sheet scrolls while keeping its start visible',
      (tester) async {
    const openLabel = '오늘 문법 열기';
    const statusBarInset = 24.0;
    tester.view.padding = const FakeViewPadding(top: statusBarInset);
    addTearDown(tester.view.resetPadding);
    final scenario = _Scenario()
      ..nextResponse = Future.value(
        _preview(goal: 15, newCount: 2, review: 4, retry: 1),
      );
    final container = await _pumpSheet(
      tester,
      scenario,
      category: 'GRAMMAR',
      viewport: const Size(320, 360),
      textScale: 2,
      home: Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: TextButton(
              onPressed: () => showTodayStudySheetModal(
                context,
                jlptLevel: 'N5',
                category: 'GRAMMAR',
              ),
              child: const Text(openLabel),
            ),
          ),
        ),
      ),
    );
    try {
      await tester.tap(find.text(openLabel));
      await tester.pumpAndSettle();
      final sheet = find.byType(BottomSheet);
      expect(tester.getTopLeft(sheet).dy, statusBarInset);
      final startButton = find.byType(TodayStudyStartButton);
      expect(startButton.hitTestable(), findsOneWidget);
      final startBounds = tester.getRect(startButton);
      expect(find.text('오늘의 문법'), findsOneWidget);
      expect(find.text('하루 목표 15개'), findsOneWidget);
      expect(find.text('복습할\n문법'), findsOneWidget);
      expect(find.text('4개'), findsOneWidget);
      expect(find.text('재도전\n문법'), findsOneWidget);
      expect(find.text('1개'), findsOneWidget);
      expect(find.text('N5 문법 학습 현황'), findsOneWidget);
      await tester.drag(
          find.byType(SingleChildScrollView), const Offset(0, -160));
      await tester.pumpAndSettle();
      expect(startButton.hitTestable(), findsOneWidget);
      expect(tester.getRect(startButton), startBounds);
      expect(tester.getTopLeft(sheet).dy, statusBarInset);
      expect(tester.takeException(), isNull);
    } finally {
      await tester.pumpWidget(const SizedBox());
      container.dispose();
    }
  });

  for (final (category, subject, width) in [
    ('VOCABULARY', '단어', 375.0),
    ('GRAMMAR', '문법', 320.0),
  ]) {
    testWidgets('$subject captions wrap between words at 200% text size',
        (tester) async {
      final container = await _pumpSheet(
        tester,
        _Scenario(),
        category: category,
        viewport: Size(width, 640),
        textScale: 2,
      );
      try {
        final card = find.byType(TodayStudyDistributionBreakdown);
        for (final qualifier in ['새로운', '복습할', '재도전']) {
          final caption = find.descendant(
            of: card,
            matching: find.text('$qualifier\n$subject'),
          );
          expect(tester.widget<Text>(caption).semanticsLabel,
              '$qualifier $subject');
          final paragraph = tester.renderObject<RenderParagraph>(
            find.descendant(of: caption, matching: find.byType(RichText)),
          );
          final lineTops = paragraph
              .getBoxesForSelection(
                TextSelection(
                  baseOffset: 0,
                  extentOffset: qualifier.length + 1 + subject.length,
                ),
                boxHeightStyle: BoxHeightStyle.max,
              )
              .map((box) => box.top)
              .toSet();
          expect(lineTops, hasLength(2));
        }
        expect(
            find.byType(TodayStudyStartButton).hitTestable(), findsOneWidget);
        expect(_start(tester).onStart, isNotNull);
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox());
        container.dispose();
      }
    });
  }

  for (final (category, count, width) in [
    ('VOCABULARY', 10, 375.0),
    ('GRAMMAR', 15, 320.0),
  ]) {
    testWidgets('$category CTA keeps the count together at maximum text size',
        (tester) async {
      final semantics = tester.ensureSemantics();
      var starts = 0;
      try {
        await tester.pumpWidget(MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: const TextScaler.linear(3.12),
              boldText: true,
            ),
            child: child!,
          ),
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: width,
                child: Padding(
                  padding: AppSizes.pageHorizontalEdge,
                  child: TodayStudyStartButton(
                    totalCount: count,
                    category: category,
                    onStart: () => starts++,
                  ),
                ),
              ),
            ),
          ),
        ));
        final button = find.byType(FilledButton);
        final action = find.text('학습 시작');
        final countLabel = '($count문제)';
        final problemCount = find.text(countLabel);
        final buttonBounds = tester.getRect(button);
        final countBounds = tester.getRect(problemCount);
        expect(
            tester.getRect(action).bottom, lessThanOrEqualTo(countBounds.top));
        expect(countBounds.left, greaterThan(buttonBounds.left));
        expect(countBounds.right, lessThan(buttonBounds.right));
        expect(countBounds.bottom, lessThan(buttonBounds.bottom));
        expect(
          tester
              .renderObject<RenderParagraph>(problemCount)
              .getBoxesForSelection(
                TextSelection(baseOffset: 0, extentOffset: countLabel.length),
                boxHeightStyle: BoxHeightStyle.max,
              )
              .map((box) => box.top)
              .toSet(),
          hasLength(1),
        );

        final accessibleLabel = find.bySemanticsLabel('학습 시작 $countLabel');
        expect(accessibleLabel, findsOneWidget);
        expect(
          tester
              .getSemantics(accessibleLabel)
              .getSemanticsData()
              .hasAction(SemanticsAction.tap),
          isTrue,
        );
        await tester.tap(button);
        expect(starts, 1);
        expect(tester.takeException(), isNull);
      } finally {
        semantics.dispose();
      }
    });
  }

  testWidgets(
      'goal confirmation reloads once and disables start until fresh distribution arrives',
      (tester) async {
    final scenario = _Scenario();
    final container = await _pumpSheet(tester, scenario);
    final semantics = tester.ensureSemantics();
    try {
      expect(_start(tester).totalCount, 12);
      await _chooseThirty(tester);
      expect(container.read(userPreferencesProvider).dailyGoal, 30);
      expect(scenario.previewCalls, 1);
      expect(_start(tester).onStart, isNull);

      final refreshed = Completer<SmartPreviewModel>();
      scenario.nextResponse = refreshed.future;
      scenario.saveGate.complete();
      await tester.pump();
      await tester.pump();
      expect(scenario.previewCalls, 2);
      expect(find.text('학습 준비 중'), findsOneWidget);
      expect(_start(tester).onStart, isNull);
      expect(_start(tester).totalCount, 12);
      refreshed.complete(_preview(goal: 30, completed: 8));
      await tester.pumpAndSettle();
      expect(_start(tester).totalCount, 22);
      expect(_start(tester).onStart, isNotNull);
      expect(scenario.previewCalls, 2);
      expect(scenario.saveCalls, 1);
      expect(find.text('하루 목표 30개'), findsOneWidget);
      await tester.tap(find.text('하루 목표 30개'));
      await tester.pumpAndSettle();
      expect(
          tester.getSemantics(find.text('30개')), isSemantics(isSelected: true));
      expect(scenario.saveCalls, 1);
    } finally {
      semantics.dispose();
      await tester.pumpWidget(const SizedBox());
      container.dispose();
    }
  });

  testWidgets('goal picker matches Figma and reserves the bottom safe area',
      (tester) async {
    tester.view.padding = const FakeViewPadding(top: 24, bottom: 34);
    addTearDown(tester.view.resetPadding);
    final container = await _pumpSheet(
      tester,
      _Scenario(),
      viewport: const Size(375, 812),
    );
    try {
      await tester.tap(find.text('하루 목표 20개'));
      await tester.pumpAndSettle();
      final sheet = tester.getRect(find.byType(BottomSheet));
      final first = tester.getRect(find.widgetWithText(TextButton, '5개'));
      final second = tester.getRect(find.widgetWithText(TextButton, '10개'));
      final save = tester.getRect(find.widgetWithText(FilledButton, '목표 저장'));

      expect(sheet.height, closeTo(411 + 34, 0.1));
      expect(first.top - sheet.top, closeTo(83, 0.1));
      expect(first.left - sheet.left, 20);
      expect(first.size, const Size(335, 48));
      expect(second.top, first.bottom);
      expect(save.size, const Size(335, 48));
      expect(sheet.bottom - save.bottom, 24 + 34);
    } finally {
      await tester.pumpWidget(const SizedBox());
      container.dispose();
    }
  });

  testWidgets(
      'cancel and failed goal save preserve preview and restore the target',
      (tester) async {
    final scenario = _Scenario()..failSave = true;
    final container = await _pumpSheet(tester, scenario);
    try {
      await tester.tap(find.text('하루 목표 20개'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('30개'));
      await tester.pumpAndSettle();
      expect(find.text('목표 저장'), findsOneWidget);
      expect(scenario.saveCalls, 0);
      expect(container.read(userPreferencesProvider).dailyGoal, 20);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(scenario.previewCalls, 1);
      expect(scenario.saveCalls, 0);
      expect(_start(tester).totalCount, 12);

      await _chooseThirty(tester);
      expect(_start(tester).onStart, isNull);
      scenario.saveGate.complete();
      await tester.pumpAndSettle();
      expect(container.read(userPreferencesProvider).dailyGoal, 20);
      expect(find.text('하루 목표 20개'), findsOneWidget);
      expect(scenario.previewCalls, 1);
      expect(scenario.saveCalls, 1);
      expect(_start(tester).totalCount, 12);
      expect(_start(tester).onStart, isNotNull);
    } finally {
      await tester.pumpWidget(const SizedBox());
      container.dispose();
    }
  });

  testWidgets(
      'KST rollover hides old distribution during loading and error, then retries fresh',
      (tester) async {
    final scenario = _Scenario();
    final container = await _pumpSheet(tester, scenario);
    try {
      expect(_start(tester).totalCount, 12);
      final nextDay = Completer<SmartPreviewModel>();
      scenario.nextResponse = nextDay.future;
      scenario.now = DateTime.utc(2026, 10, 30, 15);
      container.read(studyDateProvider.notifier).refresh();
      await tester.pump();
      expect(find.text('학습 준비 중'), findsOneWidget);
      expect(_start(tester).onStart, isNull);
      expect(_start(tester).totalCount, 0);
      nextDay
          .completeError(StateError('synthetic unavailable new-day preview'));
      await tester.pumpAndSettle();
      expect(find.text('학습 정보를 불러오지 못했어요'), findsOneWidget);
      expect(find.text('다시 시도'), findsOneWidget);
      expect(_start(tester).totalCount, 0);
      scenario.nextResponse = Future.value(_preview(goal: 20, completed: 0));
      await tester.tap(find.text('다시 시도'));
      await tester.pumpAndSettle();
      expect(_start(tester).totalCount, 20);
      expect(_start(tester).onStart, isNotNull);
      expect(scenario.previewCalls, 3);
    } finally {
      await tester.pumpWidget(const SizedBox());
      container.dispose();
    }
  });

  testWidgets(
      'an opening account cannot start from an old callback after the reader switches',
      (tester) async {
    final scenario = _Scenario();
    final container = await _pumpSheet(tester, scenario);
    try {
      final start = _start(tester).onStart!;
      scenario.account = 'account-b';
      start();
      await tester.pump();
      expect(find.byType(TodayStudySheet), findsOneWidget);
      expect(scenario.saveCalls, 0);
    } finally {
      await tester.pumpWidget(const SizedBox());
      container.dispose();
    }
  });
  testWidgets(
      'a fresh non-preset server goal remains selectable and saves no changes',
      (tester) async {
    final scenario = _Scenario()..goal = 25;
    final container = await _pumpSheet(tester, scenario);
    final semantics = tester.ensureSemantics();
    try {
      expect(container.read(userPreferencesProvider).dailyGoal, 20);
      expect(find.text('하루 목표 25개'), findsOneWidget);
      expect(_start(tester).totalCount, 17);
      expect(_start(tester).onStart, isNotNull);
      await tester.tap(find.text('하루 목표 25개'));
      await tester.pumpAndSettle();
      expect(
          tester.getSemantics(find.text('25개')), isSemantics(isSelected: true));
      await tester.tap(find.text('목표 저장'));
      await tester.pumpAndSettle();
      expect(scenario.saveCalls, 0);
      expect(scenario.previewCalls, 1);
      expect(_start(tester).onStart, isNotNull);
    } finally {
      semantics.dispose();
      await tester.pumpWidget(const SizedBox());
      container.dispose();
    }
  });
  testWidgets(
      'grammar edits refresh only its live preview and preserve the word goal',
      (tester) async {
    final scenario = _Scenario();
    final container = await _pumpSheet(tester, scenario, category: 'GRAMMAR');
    try {
      expect(_start(tester).totalCount, 7);
      expect(scenario.previewCalls, 1);
      container.read(vocabularyPreviewRefreshProvider.notifier).refresh();
      await tester.pumpAndSettle();
      expect(scenario.previewCalls, 1);

      await _chooseThirty(tester, currentGoal: 15);
      expect(_start(tester).onStart, isNull);
      final refreshed = Completer<SmartPreviewModel>();
      scenario.nextResponse = refreshed.future;
      scenario.saveGate.complete();
      await tester.pump();
      await tester.pump();
      expect(scenario.savedCategories, [DailyGoalCategory.grammar]);
      expect(container.read(userPreferencesProvider).dailyGoal, 20);
      expect(scenario.previewCalls, 2);
      expect(find.text('학습 준비 중'), findsOneWidget);
      expect(_start(tester).onStart, isNull);
      expect(_start(tester).totalCount, 7);
      refreshed.complete(_preview(goal: 30));
      await tester.pumpAndSettle();
      expect(find.text('하루 목표 30개'), findsOneWidget);
      expect(_start(tester).totalCount, 22);
      expect(_start(tester).onStart, isNotNull);
    } finally {
      await tester.pumpWidget(const SizedBox());
      container.dispose();
    }
  });

  testWidgets('an account change makes the old live sheet unavailable',
      (tester) async {
    final scenario = _Scenario();
    final container = await _pumpSheet(tester, scenario);
    try {
      scenario.account = 'account-b';
      container.invalidate(currentAccountIdProvider);
      await tester.pumpAndSettle();
      expect(find.text('계정이 변경되어 다시 열어주세요'), findsOneWidget);
      expect(find.text('닫기'), findsOneWidget);
      expect(_start(tester).totalCount, 0);
    } finally {
      await tester.pumpWidget(const SizedBox());
      container.dispose();
    }
  });
}

TodayStudyStartButton _start(WidgetTester tester) =>
    tester.widget<TodayStudyStartButton>(find.byType(TodayStudyStartButton));

Future<void> _chooseThirty(WidgetTester tester, {int currentGoal = 20}) async {
  await tester.tap(find.text('하루 목표 $currentGoal개'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('30개'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('목표 저장'));
  await tester.pump();
  await tester.pump();
}

Future<ProviderContainer> _pumpSheet(
  WidgetTester tester,
  _Scenario scenario, {
  String category = 'VOCABULARY',
  Size viewport = const Size(390, 900),
  double textScale = 1,
  Brightness brightness = Brightness.light,
  Widget? home,
}) async {
  tester.view.physicalSize = viewport;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  SharedPreferences.setMockInitialValues({'user_daily_goal_v2:account-a': 20});
  final prefs = await SharedPreferences.getInstance();
  final container = ProviderContainer(overrides: [
    currentAccountIdProvider.overrideWith((ref) => scenario.account),
    currentAccountReaderProvider.overrideWithValue(() => scenario.account),
    studyClockProvider.overrideWithValue(() => scenario.now),
    sharedPreferencesProvider.overrideWithValue(prefs),
    studyRepositoryProvider.overrideWithValue(_StudyRepository(scenario)),
    homeRepositoryProvider.overrideWithValue(_HomeRepository(scenario)),
  ]);
  await tester.pumpWidget(UncontrolledProviderScope(
    container: container,
    child: MaterialApp(
      theme: ThemeData(brightness: brightness),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: home ??
          Scaffold(
            body: Align(
              alignment: Alignment.bottomCenter,
              child: TodayStudySheet(jlptLevel: 'N5', category: category),
            ),
          ),
    ),
  ));
  await tester.pumpAndSettle();
  return container;
}

class _Scenario {
  String account = 'account-a';
  DateTime now = DateTime.utc(2026, 10, 30, 14);
  int goal = 20;
  int grammarGoal = 15;
  final savedCategories = <DailyGoalCategory>[];
  int previewCalls = 0;
  int saveCalls = 0;
  bool failSave = false;
  final saveGate = Completer<void>();
  Future<SmartPreviewModel>? nextResponse;
}

class _StudyRepository extends Fake implements StudyRepository {
  _StudyRepository(this.scenario);
  final _Scenario scenario;
  @override
  Future<SmartPreviewModel> fetchSmartPreview(
      {String category = 'VOCABULARY', String jlptLevel = 'N5'}) {
    scenario.previewCalls++;
    final goal = category == 'GRAMMAR' ? scenario.grammarGoal : scenario.goal;
    return scenario.nextResponse ?? Future.value(_preview(goal: goal));
  }
}

class _HomeRepository extends HomeRepository {
  _HomeRepository(this.scenario) : super(Dio());
  final _Scenario scenario;

  @override
  Future<DashboardModel> fetchDashboard() async => DashboardModel.fromJson({
        'today': {
          'categoryGoals': {
            'date': studyDateKey(studyDateInKorea(scenario.now)),
            'vocabulary': {'target': scenario.goal, 'answeredCount': 8},
            'grammar': {'target': scenario.grammarGoal, 'answeredCount': 8},
            'sentence': {'target': 10, 'answeredCount': 0},
          },
        },
      });

  @override
  Future<int> updateCategoryDailyGoal(
      DailyGoalCategory category, int goal) async {
    scenario.savedCategories.add(category);
    scenario.saveCalls++;
    await scenario.saveGate.future;
    if (scenario.failSave) throw StateError('synthetic failed goal save');
    if (category == DailyGoalCategory.grammar) {
      scenario.grammarGoal = goal;
    } else {
      scenario.goal = goal;
    }
    return goal;
  }
}

SmartPreviewModel _preview({
  int goal = 20,
  int completed = 8,
  int? newCount,
  int review = 0,
  int retry = 0,
}) =>
    SmartPreviewModel.fromJson({
      'poolSize': {'newReady': 100, 'reviewDue': review, 'retryDue': retry},
      'sessionDistribution': {
        'new': newCount ?? goal - completed,
        'review': review,
        'retry': retry,
        'total': goal - completed
      },
      'dailyGoal': goal,
      'todayCompleted': completed,
      'overallProgress': {
        'total': 100,
        'studied': 0,
        'mastered': 0,
        'percentage': 0
      },
    });
