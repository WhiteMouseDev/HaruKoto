import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:harukoto_mobile/features/chat/presentation/conversation_theme_page.dart';

void main() {
  testWidgets('theme page keeps its navigation usable at large text sizes',
      (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    tester.view.padding = const FakeViewPadding(top: 44, bottom: 34);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPadding);

    final available = ValueNotifier(true);
    addTearDown(available.dispose);
    var openCount = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: const TextScaler.linear(2),
          ),
          child: child!,
        ),
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => Navigator.of(context).push<void>(
                  MaterialPageRoute(
                    builder: (_) => ValueListenableBuilder<bool>(
                      valueListenable: available,
                      builder: (_, isAvailable, __) => isAvailable
                          ? ConversationThemePage(
                              practicedCount: 1,
                              totalCount: 3,
                              onOpenTheme: () => openCount++,
                            )
                          : const ConversationThemePage.empty(),
                    ),
                  ),
                ),
                child: const Text('테마 열기'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('테마 열기'));
    await tester.pumpAndSettle();

    final title = find.text('회화 테마');
    expect(tester.getTopLeft(title).dy, greaterThanOrEqualTo(44));
    expect(find.text('1개'), findsOneWidget);
    expect(find.text('1 / 3장면'), findsOneWidget);

    final card =
        find.byKey(const ValueKey('conversation-theme-tokyo-first-day'));
    await tester.ensureVisible(card);
    await tester.tap(card);
    expect(openCount, 1);

    available.value = false;
    await tester.pumpAndSettle();
    expect(find.text('0개'), findsOneWidget);
    expect(find.text('지금 연습할 회화 테마가 없어요'), findsOneWidget);
    expect(card, findsNothing);
    expect(find.text('1 / 3장면'), findsNothing);
    expect(tester.takeException(), isNull);

    await tester.tap(find.byKey(const ValueKey('conversation-theme-back')));
    await tester.pumpAndSettle();
    expect(find.text('테마 열기'), findsOneWidget);
  });
}
