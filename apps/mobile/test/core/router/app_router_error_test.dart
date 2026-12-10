import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:harukoto_mobile/core/router/app_router.dart';
import 'package:harukoto_mobile/features/auth/providers/auth_provider.dart';

void main() {
  testWidgets('routing errors do not display authentication parameters',
      (tester) async {
    final container = ProviderContainer(
      overrides: [isAuthenticatedProvider.overrideWithValue(true)],
    );
    addTearDown(container.dispose);
    final router = container.read(routerProvider);
    final callback = Uri.parse('kakao-fixture://oauth/?code=synthetic-code');
    router.go(callback.toString());
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();

    expect(find.text('페이지를 열 수 없어요'), findsOneWidget);
    expect(find.textContaining('synthetic-code'), findsNothing);
    expect(find.textContaining('GoException'), findsNothing);

    await tester.tap(find.text('앱으로 돌아가기'));
    await tester.pump();
    expect(router.routeInformationProvider.value.uri.path, '/splash');
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 2));
  });
}
