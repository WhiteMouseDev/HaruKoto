import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:harukoto_mobile/core/auth/current_account_provider.dart';
import 'package:harukoto_mobile/core/network/api_exception.dart';
import 'package:harukoto_mobile/features/notifications/data/models/notification_model.dart';
import 'package:harukoto_mobile/features/notifications/data/notification_repository.dart';
import 'package:harukoto_mobile/features/notifications/presentation/notification_page.dart';
import 'package:harukoto_mobile/features/notifications/providers/notification_provider.dart';

const _emptyMessage = '새로운 알림이 없어요';
const _errorMessage = '알림을 불러오지 못했어요';
final _accountProvider =
    NotifierProvider<_TestAccount, String>(_TestAccount.new);

void main() {
  for (final textScale in [1.0, 2.0]) {
    testWidgets('notification placeholders match rows at text scale $textScale',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(375, 812));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final repository = _DeferredNotificationRepository();
      await _pumpNotifications(tester, repository, textScale: textScale);

      final initialSlots = [
        tester.getRect(_placeholder(0)),
        tester.getRect(_placeholder(1)),
      ];
      expect(initialSlots.first.left, 0);
      expect(initialSlots.first.width, 375);
      expect(find.text(_emptyMessage), findsNothing);

      repository.requests.single.complete(_messages());
      await tester.pumpAndSettle();

      expect([tester.getRect(_row('first')), tester.getRect(_row('second'))],
          initialSlots);
      expect(find.text('학습 연속 기록'), findsOneWidget);
      expect(find.text('알림 테스트'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
      'successful empty response and failed request have distinct states',
      (tester) async {
    final repository = _DeferredNotificationRepository();
    await _pumpNotifications(tester, repository);
    final titlePosition = tester.getRect(find.text('알림'));

    repository.requests.single.completeError(
      const ApiException(message: 'server unavailable', statusCode: 503),
    );
    await tester.pumpAndSettle();
    expect(find.text(_errorMessage), findsOneWidget);
    expect(find.text(_emptyMessage), findsNothing);
    expect(find.text('다시 시도'), findsOneWidget);
    expect(tester.getRect(find.text('알림')), titlePosition);
    await tester.pump(const Duration(seconds: 3));
    expect(repository.requests, hasLength(1));

    await tester.tap(find.text('다시 시도'));
    await tester.pumpAndSettle();
    expect(repository.requests, hasLength(2));
    expect(_placeholder(0), findsOneWidget);
    expect(find.text(_errorMessage), findsNothing);
    expect(find.text(_emptyMessage), findsNothing);
    repository.requests.last.complete(
      const NotificationsResponse(notifications: [], unreadCount: 0),
    );
    await tester.pumpAndSettle();
    expect(find.text(_emptyMessage), findsOneWidget);
    expect(find.text(_errorMessage), findsNothing);
    expect(tester.getRect(find.text('알림')), titlePosition);
  });

  testWidgets('read actions retain rows while the same account refreshes',
      (tester) async {
    final repository = _DeferredNotificationRepository();
    await _pumpNotifications(tester, repository);
    repository.requests.single.complete(_messages());
    await tester.pumpAndSettle();
    final secondBefore = tester.getRect(_row('second'));

    await tester.tap(_row('first'));
    await tester.pumpAndSettle();
    expect(repository.markedIds, ['first']);
    expect(repository.requests, hasLength(2));
    expect(_placeholder(0), findsNothing);
    expect(tester.getRect(_row('second')), secondBefore);

    repository.requests.last.complete(_messages(firstRead: true));
    await tester.pumpAndSettle();
    expect(tester.getRect(_row('second')), secondBefore);

    await tester.tap(find.byTooltip('모두 읽음'));
    await tester.pumpAndSettle();
    expect(repository.markAllCount, 1);
    expect(repository.requests, hasLength(3));
    expect(tester.getRect(_row('second')), secondBefore);

    repository.requests.last.complete(
      const NotificationsResponse(notifications: [], unreadCount: 0),
    );
    await tester.pumpAndSettle();
    expect(find.text(_emptyMessage), findsOneWidget);
  });

  testWidgets('a session change hides old rows and blocks older read actions',
      (tester) async {
    final repository = _DeferredNotificationRepository();
    var accountId = 'account-a';
    await _pumpNotifications(
      tester,
      repository,
      readAccount: () => accountId,
    );
    repository.requests.single.complete(_messages());
    await tester.pumpAndSettle();
    expect(_row('first'), findsOneWidget);

    accountId = 'account-b';
    await tester.tap(_row('first'));
    await tester.tap(find.byTooltip('모두 읽음'));
    await tester.pumpAndSettle();
    expect(repository.markedIds, isEmpty);
    expect(repository.markAllCount, 0);
    final scope = ProviderScope.containerOf(
        tester.element(find.byType(NotificationPage)));
    scope.read(_accountProvider.notifier).switchTo(accountId);
    await tester.pumpAndSettle();
    expect(repository.requests, hasLength(2));
    expect(_row('first'), findsNothing);
    expect(_placeholder(0), findsOneWidget);

    repository.requests.last.completeError(Exception('new account failure'));
    await tester.pumpAndSettle();
    expect(_row('first'), findsNothing);
    expect(find.text(_errorMessage), findsOneWidget);
  });

  testWidgets('opening a cached inbox refreshes and can retry with rows intact',
      (tester) async {
    final repository = _DeferredNotificationRepository();
    await tester.pumpWidget(ProviderScope(
      overrides: [
        currentAccountIdProvider.overrideWithValue('account-a'),
        currentAccountReaderProvider.overrideWithValue(() => 'account-a'),
        notificationRepositoryProvider.overrideWithValue(repository),
      ],
      child: MaterialApp(
        home: Consumer(builder: (context, ref, _) {
          ref.watch(notificationsProvider);
          return Scaffold(
            body: TextButton(
              onPressed: () => Navigator.of(context).push<void>(
                MaterialPageRoute(builder: (_) => const NotificationPage()),
              ),
              child: const Text('Open inbox'),
            ),
          );
        }),
      ),
    ));
    repository.requests.single.complete(_messages());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open inbox'));
    await tester.pumpAndSettle();
    expect(repository.requests, hasLength(2));
    expect(_row('first'), findsOneWidget);
    final firstPosition = tester.getRect(_row('first'));
    repository.requests.last.completeError(DioException(
      requestOptions: RequestOptions(path: '/notifications/'),
      type: DioExceptionType.connectionError,
    ));
    await tester.pumpAndSettle();
    expect(tester.getRect(_row('first')), firstPosition);
    await tester.tap(find.text('다시 시도'));
    await tester.pumpAndSettle();
    expect(repository.requests, hasLength(3));
    repository.requests.last.complete(_messages());
    await tester.pumpAndSettle();
    expect(find.text('알림을 업데이트하지 못했어요'), findsNothing);
  });

  testWidgets('a pull response cannot undo a confirmed mark read',
      (tester) async {
    final repository = _DeferredNotificationRepository();
    await _pumpNotifications(tester, repository);
    repository.requests.single.complete(_messages());
    await tester.pumpAndSettle();

    final refresh =
        tester.widget<RefreshIndicator>(find.byType(RefreshIndicator));
    final pulling = refresh.onRefresh();
    await tester.pump();
    expect(repository.requests, hasLength(2));
    await tester.tap(_row('first'));
    await tester.pumpAndSettle();
    expect(repository.requests, hasLength(3));

    repository.requests[2].complete(_messages(firstRead: true));
    await tester.pumpAndSettle();
    repository.requests[1].complete(_messages());
    await pulling;
    await tester.pumpAndSettle();
    await tester.tap(_row('first'));
    await tester.pumpAndSettle();
    expect(repository.markedIds, ['first']);
    expect(repository.requests, hasLength(3));
  });
}

Finder _placeholder(int index) =>
    find.byKey(ValueKey('notification-placeholder-$index'));

Finder _row(String id) => find.byKey(ValueKey('notification-row-$id'));

Future<void> _pumpNotifications(
  WidgetTester tester,
  _DeferredNotificationRepository repository, {
  double textScale = 1,
  String Function()? readAccount,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        currentAccountIdProvider
            .overrideWith((ref) => ref.watch(_accountProvider)),
        currentAccountReaderProvider.overrideWithValue(
          readAccount ?? () => 'account-a',
        ),
        notificationRepositoryProvider.overrideWithValue(repository),
      ],
      child: MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(textScale),
          ),
          child: child!,
        ),
        home: const NotificationPage(),
      ),
    ),
  );
  await tester.pump();
}

NotificationsResponse _messages({bool firstRead = false}) =>
    NotificationsResponse(
      notifications: [
        NotificationModel(
          id: 'first',
          type: 'streak',
          title: '학습 연속 기록',
          body: '오늘도 새로운 단어를 익히며 일본어 학습 기록을 이어가고 있어요.',
          isRead: firstRead,
          createdAt: DateTime.now(),
        ),
        NotificationModel(
          id: 'second',
          type: 'achievement',
          title: '알림 테스트',
          body: '새로운 업적을 달성했어요.',
          isRead: false,
          createdAt: DateTime.now(),
        ),
      ],
      unreadCount: firstRead ? 1 : 2,
    );

class _TestAccount extends Notifier<String> {
  @override
  String build() => 'account-a';

  void switchTo(String account) => state = account;
}

class _DeferredNotificationRepository extends NotificationRepository {
  _DeferredNotificationRepository() : super(Dio());

  final requests = <Completer<NotificationsResponse>>[];
  final markedIds = <String>[];
  int markAllCount = 0;

  @override
  Future<NotificationsResponse> fetchNotifications({int limit = 20}) {
    final response = Completer<NotificationsResponse>();
    requests.add(response);
    return response.future;
  }

  @override
  Future<void> markAsRead(String id) async {
    markedIds.add(id);
  }

  @override
  Future<void> markAllAsRead() async {
    markAllCount++;
  }
}
