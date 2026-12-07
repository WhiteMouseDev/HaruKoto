import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:harukoto_mobile/features/study/presentation/widgets/today_study_goal_picker.dart';

void main() {
  testWidgets('compact goal picker scrolls options with save pinned',
      (tester) async {
    tester.view.physicalSize = const Size(320, 360);
    tester.view.devicePixelRatio = 1;
    tester.view.padding = const FakeViewPadding(top: 24, bottom: 34);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPadding);
    int? result;
    await tester.pumpWidget(MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: const TextScaler.linear(3.4)),
        child: child!,
      ),
      home: Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: TextButton(
              onPressed: () async {
                result = await showTodayStudyGoalPicker(
                  context: context,
                  currentGoal: 20,
                  title: '하루 목표 설정',
                );
              },
              child: const Text('설정 열기'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('설정 열기'));
    await tester.pumpAndSettle();

    final save = find.widgetWithText(FilledButton, '목표 저장');
    expect(save.hitTestable(), findsOneWidget);
    final pinned = tester.getRect(save);
    final last = find.text('30개');
    await tester.scrollUntilVisible(last, 65);
    await tester.pumpAndSettle();
    await tester.tap(last);
    await tester.pumpAndSettle();
    expect(result, isNull);
    expect(tester.getRect(save), pinned);

    final submit = tester.widget<FilledButton>(save).onPressed!;
    await tester.tap(save);
    submit();
    await tester.pumpAndSettle();
    expect(result, 30);
    expect(find.text('설정 열기'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
