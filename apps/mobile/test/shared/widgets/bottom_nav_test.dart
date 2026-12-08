import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:harukoto_mobile/shared/widgets/bottom_nav.dart';

void main() {
  testWidgets('default text keeps the original five labels and dock height',
      (tester) async {
    await _pumpNav(tester, width: 375, scale: 1);

    for (final label in ['홈', '학습', '퀴즈', '실전회화', '마이페이지']) {
      expect(find.text(label), findsOneWidget);
    }
    expect(tester.getSize(find.byType(BottomNav)).height, closeTo(80, 1));
  });

  testWidgets('wide tabs keep their full labels even with enlarged text',
      (tester) async {
    await _pumpNav(tester, width: 700, scale: 2);

    expect(find.text('실전회화'), findsOneWidget);
    expect(find.text('마이페이지'), findsOneWidget);
    expect(
      tester.widget<Text>(find.text('마이페이지')).textScaler!.scale(11),
      22,
    );
  });

  for (final width in [320.0, 375.0]) {
    for (final scale in [2.0, 3.4]) {
      testWidgets('one enlarged line fits at ${width.toInt()}dp and ${scale}x',
          (tester) async {
        await _pumpNav(tester, width: width, scale: scale);

        expect(find.text('회화'), findsOneWidget);
        expect(find.text('마이'), findsOneWidget);

        final dock = find.byType(BottomNav);
        final labels = find.descendant(of: dock, matching: find.byType(Text));
        expect(labels, findsNWidgets(5));
        final tops = <double>{};
        for (final element in labels.evaluate()) {
          final label = find.byWidget(element.widget);
          final text = tester.widget<Text>(label);
          final scaledSize = text.textScaler!.scale(text.style!.fontSize!);
          expect(scaledSize, greaterThanOrEqualTo(22 - 0.01));
          expect(scaledSize, lessThanOrEqualTo(11 * scale + 0.01));
          expect(text.maxLines, 1);
          expect(tester.renderObject<RenderParagraph>(label).didExceedMaxLines,
              isFalse);
          tops.add(tester.getTopLeft(label).dy);
        }
        expect(tops, hasLength(1));
        expect(tester.getSize(dock).height, lessThan(115));
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('system Bold Text fits the widest compact label at maximum size',
      (tester) async {
    await _pumpNav(tester, width: 320, scale: 3.4, boldText: true);

    for (final label in ['회화', '마이']) {
      final paragraph = tester.renderObject<RenderParagraph>(find.text(label));
      expect(paragraph.didExceedMaxLines, isFalse);
      expect(paragraph.text.style!.fontWeight, FontWeight.bold);
    }
  });

  testWidgets('compact labels retain full accessibility and both tap paths',
      (tester) async {
    final handle = tester.ensureSemantics();
    try {
      final taps = <int>[];
      await _pumpNav(tester, width: 320, scale: 3.4, onTap: taps.add);

      expect(find.bySemanticsLabel('마이 탭'), findsNothing);
      expect(find.bySemanticsLabel('회화 탭'), findsNothing);
      final profile = tester.getSemantics(find.bySemanticsLabel('마이페이지 탭'));
      expect(profile, isSemantics(isButton: true, isSelected: true));
      final conversation = tester.getSemantics(find.bySemanticsLabel('실전회화 탭'));
      expect(conversation, isSemantics(isButton: true, isSelected: false));
      expect(conversation.getSemanticsData().hasAction(SemanticsAction.tap),
          isTrue);

      await tester.tap(find.text('마이'));
      conversation.owner!.performAction(conversation.id, SemanticsAction.tap);
      expect(taps, [4, 3]);
    } finally {
      handle.dispose();
    }
  });
}

Future<void> _pumpNav(
  WidgetTester tester, {
  required double width,
  required double scale,
  bool boldText = false,
  ValueChanged<int>? onTap,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, 568);
  tester.view.padding = const FakeViewPadding(bottom: 24);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetPadding);

  await tester.pumpWidget(
    MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(scale),
          boldText: boldText,
        ),
        child: child!,
      ),
      home: Scaffold(
        bottomNavigationBar: BottomNav(currentIndex: 4, onTap: onTap ?? (_) {}),
      ),
    ),
  );
  await tester.pump();
}
