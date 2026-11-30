import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:harukoto_mobile/core/network/api_exception.dart';
import 'package:harukoto_mobile/core/network/network_base.dart';
import 'package:harukoto_mobile/features/study/data/lesson_reorder_feedback_repository.dart';
import 'package:harukoto_mobile/features/study/data/models/lesson_models.dart';
import 'package:harukoto_mobile/features/study/domain/lesson_reorder_feedback.dart';

const _owner = 'owner-fixture';
const _lesson = 'lesson-fixture';
const _version = '2026-11-27T02:00:00+00:00';
const _path = '/lessons/$_lesson/questions/2/reorder-feedback';
const _response = {
  'feedbackVersion': _version,
  'questionOrder': 2,
  'submittedOrder': ['は', '私', 'は'],
  'correctPositions': [true, false, true],
  'isCorrect': false,
};

void main() {
  late Dio dio;
  late _Adapter adapter;
  late ApiLessonReorderFeedbackRepository repository;
  late String owner;

  setUp(() {
    owner = _owner;
    dio = Dio(BaseOptions(baseUrl: 'https://fixture.invalid/api/v1'));
    adapter = _Adapter();
    dio.httpClientAdapter = adapter;
    repository = ApiLessonReorderFeedbackRepository(dio, () => owner);
  });

  tearDown(() {
    repository.dispose();
    dio.close(force: true);
  });

  Future<LessonReorderFeedback> check() => repository.check(
        owner: _owner,
        lessonId: _lesson,
        questionOrder: 2,
        feedbackVersion: _version,
        submittedOrder: ['は', '私', 'は'],
      );

  test('posts the identity-bound token order without an automatic replay',
      () async {
    final feedback = await check();
    final request = adapter.requests.single;
    expect(request.method, 'POST');
    expect(request.path, _path);
    expect(request.queryParameters, isEmpty);
    expect(request.data, {
      'expectedUserId': _owner,
      'feedbackVersion': _version,
      'submittedOrder': ['は', '私', 'は'],
    });
    expect(request.extra[RequestMetadata.skipAuthRefresh], isTrue);
    expect(request.extra[RequestMetadata.skipNetworkRetry], isTrue);
    expect(feedback.toJson(), _response);
    expect(feedback.correctPositions, [true, false, true]);
  });

  test('keeps the capability optional for older lesson detail responses', () {
    expect(
      LessonDetailModel.fromJson({'id': _lesson}).reorderFeedbackVersion,
      isNull,
    );
    for (final version in [null, '', '  ', 1, 'a' * 65]) {
      expect(
        LessonDetailModel.fromJson({
          'id': _lesson,
          'reorderFeedbackVersion': version,
        }).reorderFeedbackVersion,
        isNull,
      );
    }
    expect(
      LessonDetailModel.fromJson({
        'id': _lesson,
        'reorderFeedbackVersion': _version,
      }).reorderFeedbackVersion,
      _version,
    );
  });

  test('rejects mismatched identity, grade, and malformed response shapes',
      () async {
    for (final body in [
      null,
      [_response],
      {..._response, 'feedbackVersion': 'other-version'},
      {..._response, 'questionOrder': 3},
      {..._response, 'questionOrder': '2'},
      {
        ..._response,
        'submittedOrder': ['私', 'は', 'は']
      },
      {
        ..._response,
        'correctPositions': [true, false]
      },
      {
        ..._response,
        'correctPositions': [true, 'false', true]
      },
      {..._response, 'isCorrect': 'false'},
      {..._response, 'isCorrect': true},
      {
        ..._response,
        'correctPositions': [true, true, true]
      },
    ]) {
      adapter.body = body;
      await expectLater(check(), throwsFormatException);
    }
  });

  test('an account change during asynchronous request setup sends nothing',
      () async {
    repository.dispose();
    final intercepting = Completer<void>();
    final proceed = Completer<void>();
    dio.interceptors
        .add(InterceptorsWrapper(onRequest: (options, handler) async {
      intercepting.complete();
      await proceed.future;
      handler.next(options);
    }));
    repository = ApiLessonReorderFeedbackRepository(dio, () => owner);

    final failure = expectLater(check(), throwsA(isA<ApiException>()));
    await intercepting.future;
    owner = 'different-owner';
    proceed.complete();
    await failure;
    expect(adapter.requests, isEmpty);
  });

  test('a response that arrives after an account change is discarded',
      () async {
    final received = Completer<void>();
    final respond = Completer<void>();
    adapter.beforeRespond = () async {
      received.complete();
      await respond.future;
    };

    final failure = expectLater(check(), throwsA(isA<ApiException>()));
    await received.future;
    owner = 'different-owner';
    respond.complete();
    await failure;
    expect(adapter.requests.single.path, _path);
  });
}

class _Adapter implements HttpClientAdapter {
  final requests = <RequestOptions>[];
  Future<void> Function()? beforeRespond;
  Object? body = _response;
  int status = 200;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    await beforeRespond?.call();
    return ResponseBody.fromString(jsonEncode(body), status, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    });
  }

  @override
  void close({bool force = false}) {}
}
