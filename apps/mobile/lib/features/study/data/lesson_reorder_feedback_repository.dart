import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/current_account_provider.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/network/network_base.dart';
import '../../../core/providers/dio_provider.dart';
import '../domain/lesson_reorder_feedback.dart';

abstract class LessonReorderFeedbackRepository {
  Future<LessonReorderFeedback> check({
    required String owner,
    required String lessonId,
    required int questionOrder,
    required String feedbackVersion,
    required List<String> submittedOrder,
  });
}

class ApiLessonReorderFeedbackRepository
    implements LessonReorderFeedbackRepository {
  ApiLessonReorderFeedbackRepository(this._dio, this._currentOwner) {
    _guard = InterceptorsWrapper(onRequest: (options, handler) {
      final expected = options.extra[_ownerKey];
      if (expected != null && expected != _currentOwner()) {
        handler.reject(DioException(
          requestOptions: options,
          type: DioExceptionType.cancel,
          error: _ownerMismatch,
        ));
        return;
      }
      handler.next(options);
    });
    _dio.interceptors.add(_guard);
  }

  static const _ownerKey = '_lessonReorderFeedbackExpectedOwner';
  static const _ownerMismatch = ApiException(
    message: '답변한 계정으로 로그인한 뒤 다시 확인해 주세요.',
    statusCode: 403,
  );

  final Dio _dio;
  final String? Function() _currentOwner;
  late final Interceptor _guard;

  void dispose() => _dio.interceptors.remove(_guard);

  void _assertOwner(String owner) {
    if (_currentOwner() != owner) throw _ownerMismatch;
  }

  @override
  Future<LessonReorderFeedback> check({
    required String owner,
    required String lessonId,
    required int questionOrder,
    required String feedbackVersion,
    required List<String> submittedOrder,
  }) async {
    _assertOwner(owner);
    try {
      final response = await _dio.post<Object?>(
        '/lessons/$lessonId/questions/$questionOrder/reorder-feedback',
        data: {
          'expectedUserId': owner,
          'feedbackVersion': feedbackVersion,
          'submittedOrder': submittedOrder,
        },
        options: Options(extra: {
          _ownerKey: owner,
          // The request carries a specific owner's answer. Only retry it
          // explicitly through the lesson action after rechecking that owner.
          RequestMetadata.skipAuthRefresh: true,
          RequestMetadata.skipNetworkRetry: true,
        }),
      );
      _assertOwner(owner);
      final json = response.data;
      if (json is! Map<String, dynamic>) {
        throw const FormatException('Missing lesson reorder feedback');
      }
      final feedback = LessonReorderFeedback.fromJson(json);
      if (feedback.feedbackVersion != feedbackVersion ||
          feedback.questionOrder != questionOrder ||
          !listEquals(feedback.submittedOrder, submittedOrder)) {
        throw const FormatException('Lesson reorder feedback mismatch');
      }
      return feedback;
    } on DioException catch (error) {
      throw ApiException.fromDioException(error);
    }
  }
}

final lessonReorderFeedbackRepositoryProvider =
    Provider<LessonReorderFeedbackRepository>((ref) {
  final repository = ApiLessonReorderFeedbackRepository(
      ref.watch(dioProvider), ref.watch(currentAccountReaderProvider));
  ref.onDispose(repository.dispose);
  return repository;
});
