import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:harukoto_mobile/core/services/local_notification_service.dart';
import 'package:harukoto_mobile/core/settings/device_settings_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _channel = MethodChannel('dexterous.com/flutter/local_notifications');
const _preferences = {
  'notification_reminder_enabled': true,
  'notification_reminder_hour': 8,
  'notification_reminder_minute': 15,
  'notification_streak_defense_enabled': true,
};

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  final calls = <MethodCall>[];
  late bool authorized;
  late bool provisional;
  PlatformException? scheduleError;

  setUp(() {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    IOSFlutterLocalNotificationsPlugin.registerWith();
    SharedPreferences.setMockInitialValues(_preferences);
    calls.clear();
    authorized = false;
    provisional = false;
    scheduleError = null;
    binding.defaultBinaryMessenger.setMockMethodCallHandler(_channel,
        (call) async {
      calls.add(call);
      switch (call.method) {
        case 'initialize':
          return true;
        case 'checkPermissions':
          return {
            'isEnabled': authorized,
            'isProvisionalEnabled': provisional,
          };
        case 'zonedSchedule':
          if (scheduleError case final error?) {
            authorized = false;
            provisional = false;
            throw error;
          }
          return null;
        case 'cancel':
          return null;
        default:
          fail('Unexpected notification method: ${call.method}');
      }
    });
  });

  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    binding.defaultBinaryMessenger.setMockMethodCallHandler(_channel, null);
  });

  Future<void> hydrateStartupSettings() async {
    await LocalNotificationService.initialize();
    calls.removeWhere((call) => call.method == 'initialize');
    final settings = DeviceSettingsRepository(
      sharedPreferences: await SharedPreferences.getInstance(),
      soundDriver: _NoOpToggleDriver(),
      hapticDriver: _NoOpToggleDriver(),
    );
    await settings.hydrateRuntime(settings.load());
  }

  test('iOS without notification authorization can finish startup hydration',
      () async {
    await hydrateStartupSettings();

    expect(calls.map((call) => call.method), [
      'checkPermissions',
      'checkPermissions',
    ]);
    final prefs = await SharedPreferences.getInstance();
    for (final entry in _preferences.entries) {
      expect(prefs.get(entry.key), entry.value);
    }
  });

  for (final useProvisional in [false, true]) {
    test('iOS schedules with ${useProvisional ? 'provisional' : 'full'} access',
        () async {
      authorized = !useProvisional;
      provisional = useProvisional;

      await hydrateStartupSettings();

      expect(calls.map((call) => call.method), [
        'checkPermissions',
        'cancel',
        'zonedSchedule',
        'checkPermissions',
        'cancel',
        'zonedSchedule',
      ]);
      final arguments = calls
          .where((call) => call.method == 'zonedSchedule')
          .map((call) => call.arguments as Map<Object?, Object?>)
          .toList();
      expect(arguments.map((argument) => argument['id']), [1, 2]);
      expect(arguments.map((argument) => argument['timeZoneName']),
          everyElement('Asia/Seoul'));
      expect(arguments.map((argument) => argument['matchDateTimeComponents']),
          everyElement(DateTimeComponents.time.index));
    });
  }

  test('iOS authorization lost between checking and scheduling is harmless',
      () async {
    authorized = true;
    scheduleError = PlatformException(
      code: 'Error 2003',
      message: 'Source is not authorized.',
      details: 'UNErrorDomain',
    );

    await hydrateStartupSettings();

    expect(calls.map((call) => call.method), [
      'checkPermissions',
      'cancel',
      'zonedSchedule',
      'checkPermissions',
    ]);
  });

  test('Android keeps scheduling without the iOS permission check', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    AndroidFlutterLocalNotificationsPlugin.registerWith();

    await hydrateStartupSettings();

    expect(calls.map((call) => call.method), [
      'cancel',
      'zonedSchedule',
      'cancel',
      'zonedSchedule',
    ]);
  });

  for (final (code, domain) in [
    ('Error 2002', 'UNErrorDomain'),
    ('Error 2003', 'AnotherDomain'),
  ]) {
    test('an unrelated iOS scheduling exception propagates: $code/$domain',
        () async {
      authorized = true;
      scheduleError = PlatformException(code: code, details: domain);

      await expectLater(
          hydrateStartupSettings(),
          throwsA(isA<PlatformException>()
              .having((error) => error.code, 'code', code)
              .having((error) => error.details, 'details', domain)));
    });
  }
}

class _NoOpToggleDriver implements ToggleSettingDriver {
  @override
  Future<void> setEnabled(bool enabled) async {}
}
