import 'package:dio/dio.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/network/network_base.dart';
import '../domain/lesson_submission.dart';
import '../domain/study_repository.dart';
import '../domain/quiz_resume_exception.dart';
import 'models/lesson_models.dart';
import 'models/quiz_question_model.dart';
import 'models/quiz_session_model.dart';
import 'models/saved_quiz_model.dart';
import 'models/quiz_result_model.dart';
import 'models/review_summary_model.dart';
import 'models/smart_preview_model.dart';
import 'models/stage_model.dart';
import 'models/word_entry_model.dart';
import 'models/wordbook_entry_model.dart';
import 'models/recommendation_model.dart';

class ApiStudyRepository implements StudyRepository {
  final Dio _dio;

  ApiStudyRepository(this._dio);

  // ── Stages ──

  @override
  Future<List<StageModel>> fetchStages(
      String category, String jlptLevel) async {
    final response = await _dio.get<List<dynamic>>(
      '/study/stages',
      queryParameters: {'category': category, 'jlptLevel': jlptLevel},
    );
    return (response.data ?? [])
        .map((e) => StageModel.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  // ── Quiz ──

  @override
  Future<IncompleteSessionModel?> fetchIncompleteQuiz() async {
    final response = await _dio.get<Map<String, dynamic>>('/quiz/incomplete');
    final session = response.data!['session'];
    if (session == null) return null;
    return IncompleteSessionModel.fromJson(session as Map<String, dynamic>);
  }

  @override
  Future<SavedQuizPageModel> fetchIncompleteQuizzes({
    int limit = 20,
    String? cursor,
    String? quizType,
    String? jlptLevel,
  }) async {
    if (limit < 1 || limit > 50) throw RangeError.range(limit, 1, 50, 'limit');
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        '/quiz/incomplete-sessions',
        queryParameters: {
          'limit': limit,
          if (cursor != null) 'cursor': cursor,
          if (quizType != null) 'quizType': quizType,
          if (jlptLevel != null) 'jlptLevel': jlptLevel,
        },
      );
      return SavedQuizPageModel.fromJson(response.data!);
    } on DioException catch (error) {
      // Only a missing list endpoint permits the old representative fallback.
      // Auth/network/server errors must remain visible and must not start a quiz.
      if (error.response?.statusCode != 404 || cursor != null) rethrow;
      final legacy = await fetchIncompleteQuiz();
      return SavedQuizPageModel(
        legacyFallback: true,
        sessions: legacy != null &&
                (quizType == null || legacy.quizType == quizType) &&
                (jlptLevel == null || legacy.jlptLevel == jlptLevel)
            ? [SavedQuizModel.fromLegacy(legacy)]
            : const [],
      );
    }
  }

  @override
  Future<StudyStatsModel> fetchQuizStats(String level, String type) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/quiz/stats',
      queryParameters: {'level': level, 'type': type},
    );
    return StudyStatsModel.fromJson(response.data!);
  }

  @override
  Future<RecommendationModel> fetchRecommendations() async {
    final response =
        await _dio.get<Map<String, dynamic>>('/quiz/recommendations');
    return RecommendationModel.fromJson(response.data!);
  }

  // ── Smart Quiz ──

  @override
  Future<SmartPreviewModel> fetchSmartPreview({
    String category = 'VOCABULARY',
    String jlptLevel = 'N5',
  }) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/quiz/smart-preview',
      queryParameters: {'category': category, 'jlptLevel': jlptLevel},
    );
    return SmartPreviewModel.fromJson(response.data!);
  }

  @override
  Future<({String sessionId, List<QuizQuestionModel> questions, String? mode})>
      startSmartQuiz({
    String category = 'VOCABULARY',
    String jlptLevel = 'N5',
    int count = 20,
  }) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/quiz/smart-start',
      data: {
        'category': category,
        'jlptLevel': jlptLevel,
        'count': count,
      },
    );
    final data = response.data!;
    return (
      sessionId: data['sessionId'] as String,
      mode: data['mode'] as String?,
      questions: (data['questions'] as List<dynamic>? ?? [])
          .map((e) => QuizQuestionModel.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }

  @override
  Future<({String sessionId, List<QuizQuestionModel> questions, String? mode})>
      startQuiz({
    required String quizType,
    required String jlptLevel,
    required int count,
    String? mode,
    String? stageId,
  }) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/quiz/start',
      data: {
        'quizType': quizType,
        'jlptLevel': jlptLevel,
        'count': count,
        if (mode != null) 'mode': mode,
        if (mode == 'arrange') 'supportsAlternateTokenOrders': true,
        if (stageId != null) 'stageId': stageId,
      },
    );
    final data = response.data!;

    final questions = _questionsFromResponse(data);

    return (
      sessionId: data['sessionId'] as String,
      mode: data['mode'] as String?,
      questions: questions,
    );
  }

  @override
  Future<
      ({
        String sessionId,
        List<QuizQuestionModel> questions,
        List<String> answeredQuestionIds,
        int correctCount,
        String? quizType,
        String? mode,
      })> resumeQuiz(String sessionId) async {
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        '/quiz/resume',
        data: {
          'sessionId': sessionId,
          'supportsAlternateTokenOrders': true,
        },
      );
      final data = response.data!;
      return (
        sessionId: data['sessionId'] as String,
        mode: data['mode'] as String?,
        questions: _questionsFromResponse(data),
        answeredQuestionIds:
            (data['answeredQuestionIds'] as List<dynamic>? ?? [])
                .map((e) => e as String)
                .toList(),
        correctCount: data['correctCount'] as int,
        quizType: data['quizType'] as String?,
      );
    } on DioException catch (error) {
      final exception = ApiException.fromDioException(error);
      if (exception.statusCode == 409) {
        throw QuizResumeException(
          legacy: exception.message ==
              '이 퀴즈는 이전 형식으로 저장되어 이어서 불러올 수 없어요. 저장된 학습 기록은 유지됩니다.',
        );
      }
      rethrow;
    } on FormatException {
      throw const QuizResumeException();
    } on TypeError {
      throw const QuizResumeException();
    }
  }

  @override
  Future<
      ({
        String sessionId,
        List<QuizQuestionModel> questions,
        List<String> answeredQuestionIds,
        int correctCount,
        String? quizType,
        String? mode,
      })> startWrongAnswerReview(String sourceSessionId) async {
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        '/quiz/wrong-answer-review/start',
        data: {'sourceSessionId': sourceSessionId},
      );
      final data = response.data!;
      return (
        sessionId: data['sessionId'] as String,
        mode: data['mode'] as String?,
        questions: (data['questions'] as List<dynamic>)
            .map((e) => QuizQuestionModel.fromJson(e as Map<String, dynamic>))
            .toList(),
        answeredQuestionIds: (data['answeredQuestionIds'] as List<dynamic>)
            .map((e) => e as String)
            .toList(),
        correctCount: data['correctCount'] as int,
        quizType: data['quizType'] as String,
      );
    } on DioException catch (error) {
      final mapped = error.error;
      final exception = mapped is ApiException
          ? mapped
          : ApiException.fromResponse(
              error.response?.statusCode,
              error.response?.data,
              requestPath: error.requestOptions.path,
            );
      throw _WrongAnswerReviewException(exception);
    }
  }

  List<QuizQuestionModel> _questionsFromResponse(Map<String, dynamic> data) {
    // Answer option IDs identify pairs, while question IDs identify the
    // canonical vocabulary/grammar/sentence records accepted by /quiz/answer.
    final pairsById = <String, Map<String, dynamic>>{};
    for (final value in data['matchingPairs'] as List<dynamic>? ?? []) {
      final pair = value as Map<String, dynamic>;
      final id = pair['id'] as String;
      if (pairsById.containsKey(id)) throw const FormatException();
      pairsById[id] = pair;
    }
    final questions = (data['questions'] as List<dynamic>? ?? []).map((value) {
      final question = value as Map<String, dynamic>;
      final pair = pairsById[question['correctOptionId']];
      return QuizQuestionModel.fromJson({
        ...question,
        if (pair != null) 'word': pair['word'],
        if (pair != null) 'meaning': pair['meaning'],
      });
    }).toList();
    final total = data['totalQuestions'];
    if (total != null && (total is! int || total != questions.length)) {
      throw const FormatException();
    }
    return questions;
  }

  @override
  Future<void> answerQuestion({
    required String sessionId,
    required String questionId,
    required String selectedOptionId,
    required bool isCorrect,
    required int timeSpentSeconds,
    required String questionType,
  }) async {
    await _dio.post('/quiz/answer', data: {
      'sessionId': sessionId,
      'questionId': questionId,
      'selectedOptionId': selectedOptionId,
      'isCorrect': isCorrect,
      'timeSpentSeconds': timeSpentSeconds,
      'questionType': questionType,
    });
  }

  @override
  Future<QuizResultModel> completeQuiz(
    String sessionId, {
    String? stageId,
  }) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/quiz/complete',
      data: {
        'sessionId': sessionId,
        if (stageId != null) 'stageId': stageId,
      },
    );
    return QuizResultModel.fromJson(response.data!);
  }

  @override
  Future<List<WrongAnswerModel>> fetchWrongAnswersBySession(
      String sessionId) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/quiz/wrong-answers',
      queryParameters: {'session_id': sessionId},
    );
    final list = response.data!['wrongAnswers'] as List<dynamic>? ?? [];
    return list
        .map((e) => WrongAnswerModel.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  // ── Wrong Answers Page ──

  @override
  Future<QuizQuestionModel> fetchWrongWordPractice(String vocabularyId) async {
    final encodedId = Uri.encodeComponent(vocabularyId);
    final response = await _dio.get<Map<String, dynamic>>(
      '/study/wrong-answers/$encodedId/practice',
    );
    final data = response.data;
    if (data == null) throw const FormatException('Missing practice question');
    final question = QuizQuestionModel.fromJson(data);
    final options = question.options;
    final ids = options.map((option) => option.id).toSet();
    final meanings = options.map((option) => option.text.trim()).toSet();
    if (question.questionId != vocabularyId ||
        question.questionText.trim().isEmpty ||
        options.length < 2 ||
        options.length > 4 ||
        ids.length != options.length ||
        ids.any((id) => id.trim().isEmpty) ||
        meanings.length != options.length ||
        meanings.contains('') ||
        !ids.contains(question.correctOptionId)) {
      throw const FormatException('Invalid practice question');
    }
    return question;
  }

  @override
  Future<
      ({
        List<WrongEntryModel> entries,
        int total,
        int totalPages,
        WrongAnswersSummary summary,
        bool supportsSearchAndStatus,
      })> fetchWrongAnswers({
    int page = 1,
    String sort = 'most-wrong',
    String search = '',
    WrongAnswerStatus status = WrongAnswerStatus.all,
    int limit = 20,
  }) async {
    final query = search.trim();
    final statusFilter = switch (status) {
      WrongAnswerStatus.all => null,
      WrongAnswerStatus.learning => 'LEARNING',
      WrongAnswerStatus.mastered => 'MASTERED',
    };
    final response = await _dio.get<Map<String, dynamic>>(
      '/study/wrong-answers',
      queryParameters: {
        'page': page,
        'sort': sort,
        'limit': limit,
        if (query.isNotEmpty) 'search': query,
        if (statusFilter != null) 'status': statusFilter,
      },
    );
    final data = response.data!;
    return (
      entries: (data['entries'] as List<dynamic>? ?? [])
          .map((e) => WrongEntryModel.fromJson(e as Map<String, dynamic>))
          .toList(),
      total: data['total'] as int? ?? 0,
      totalPages: data['totalPages'] as int? ?? 1,
      summary:
          WrongAnswersSummary.fromJson(data['summary'] as Map<String, dynamic>),
      supportsSearchAndStatus: data['supportsSearchAndStatus'] == true,
    );
  }

  // ── Learned Words ──

  @override
  Future<
      ({
        List<LearnedWordModel> entries,
        int total,
        int totalPages,
        LearnedWordsSummary summary,
      })> fetchLearnedWords({
    int page = 1,
    String sort = 'recent',
    String search = '',
    String filter = 'ALL',
    int limit = 20,
  }) async {
    final params = <String, dynamic>{
      'page': page,
      'limit': limit,
      'sort': sort,
    };
    if (search.isNotEmpty) params['search'] = search;
    if (filter != 'ALL') params['filter'] = filter;

    final response = await _dio.get<Map<String, dynamic>>(
      '/study/learned-words',
      queryParameters: params,
    );
    final data = response.data!;
    return (
      entries: (data['entries'] as List<dynamic>? ?? [])
          .map((e) => LearnedWordModel.fromJson(e as Map<String, dynamic>))
          .toList(),
      total: data['total'] as int? ?? 0,
      totalPages: data['totalPages'] as int? ?? 1,
      summary:
          LearnedWordsSummary.fromJson(data['summary'] as Map<String, dynamic>),
    );
  }

  // ── Wordbook ──

  @override
  Future<
      ({
        List<WordbookEntryModel> entries,
        int total,
        int totalPages,
      })> fetchWordbook({
    int page = 1,
    String sort = 'recent',
    String search = '',
    String filter = 'ALL',
    int limit = 20,
  }) async {
    final params = <String, dynamic>{
      'page': page,
      'limit': limit,
      'sort': sort,
    };
    if (search.isNotEmpty) params['search'] = search;
    if (filter != 'ALL') params['source'] = filter;

    final response = await _dio.get<Map<String, dynamic>>(
      '/wordbook/',
      queryParameters: params,
    );
    final data = response.data!;
    return (
      entries: (data['entries'] as List<dynamic>? ?? [])
          .map((e) => WordbookEntryModel.fromJson(e as Map<String, dynamic>))
          .toList(),
      total: data['total'] as int? ?? 0,
      totalPages: data['totalPages'] as int? ?? 1,
    );
  }

  @override
  Future<void> addWord({
    required String word,
    required String reading,
    required String meaningKo,
    String source = 'MANUAL',
    bool preserveExisting = false,
    String? note,
  }) async {
    final response = await _dio.post<Map<String, dynamic>>('/wordbook/', data: {
      'word': word,
      'reading': reading,
      'meaningKo': meaningKo,
      'source': source,
      if (preserveExisting) 'preserveExisting': true,
      if (note != null) 'note': note,
    });
    final entry = response.data;
    if (source == 'MANUAL' &&
        preserveExisting &&
        (entry?['source'] != 'MANUAL' ||
            entry?['reading'] != reading ||
            entry?['meaningKo'] != meaningKo)) {
      throw const ApiException(
        statusCode: 409,
        message: '이미 단어장에 있는 단어예요.',
      );
    }
  }

  @override
  Future<WordbookEntryModel> fetchWordbookEntry(String id) async {
    final response = await _dio.get<Map<String, dynamic>>('/wordbook/$id');
    return WordbookEntryModel.fromJson(response.data!);
  }

  @override
  Future<void> updateWordbookEntry(
    String id, {
    required String word,
    required String reading,
    required String meaningKo,
  }) async {
    final response =
        await _dio.patch<Map<String, dynamic>>('/wordbook/$id', data: {
      'word': word,
      'reading': reading,
      'meaningKo': meaningKo,
    });
    final entry = response.data;
    // Older servers accept this request but ignore the word fields.
    if (entry?['word'] != word ||
        entry?['reading'] != reading ||
        entry?['meaningKo'] != meaningKo) {
      throw const ApiException(
        errorCode: 'WORDBOOK_EDIT_UNAVAILABLE',
        message: '단어 수정 기능을 사용할 수 없어요. 잠시 후 다시 시도해 주세요.',
      );
    }
  }

  @override
  Future<void> deleteWord(String id) async {
    await _dio.delete('/wordbook/$id');
  }

  // ── TTS ──

  @override
  Future<String> fetchTtsUrl(String vocabId) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/vocab/tts',
      data: {'id': vocabId},
    );
    return response.data!['audioUrl'] as String;
  }

  // ── Review Summary ──

  @override
  Future<ReviewSummaryModel> fetchReviewSummary(String jlptLevel) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/lessons/review/summary',
      queryParameters: {'jlptLevel': jlptLevel},
    );
    return ReviewSummaryModel.fromJson(response.data!);
  }

  // ── Lessons ──

  @override
  Future<ChapterListModel> fetchChapters(String jlptLevel) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/lessons/chapters',
      queryParameters: {'jlptLevel': jlptLevel},
    );
    return ChapterListModel.fromJson(response.data!);
  }

  @override
  Future<LessonDetailModel> fetchLessonDetail(String lessonId) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/lessons/$lessonId',
    );
    return LessonDetailModel.fromJson(response.data!);
  }

  @override
  Future<LessonProgressModel> startLesson(String lessonId) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/lessons/$lessonId/start',
    );
    return LessonProgressModel.fromJson(response.data!);
  }

  @override
  Future<LessonSubmitResultModel> submitLesson(
    String lessonId,
    List<Map<String, dynamic>> answers,
  ) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/lessons/$lessonId/submit',
      data: {'answers': answers},
    );
    return LessonSubmitResultModel.fromJson(response.data!);
  }

  @override
  Future<LessonSubmissionReceiptModel> submitLessonIdempotent(
      String lessonId, LessonSubmissionDraft submission) async {
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        '/lessons/$lessonId/submissions',
        data: submission.toJson(),
        options: Options(extra: {
          RequestMetadata.skipAuthRefresh: true,
          RequestMetadata.skipNetworkRetry: true,
        }),
      );
      final receipt = LessonSubmissionReceiptModel.fromJson(response.data!);
      if (receipt.submissionId != submission.submissionId) {
        throw const FormatException('Submission receipt ID mismatch');
      }
      return receipt;
    } on DioException catch (error) {
      throw LessonSubmissionException(ApiException.fromDioException(error));
    }
  }

  @override
  Future<LessonSubmissionReceiptModel?> fetchLessonSubmission(
      String lessonId, String submissionId, String expectedUserId) async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        '/lessons/$lessonId/submissions/$submissionId',
        queryParameters: {'expectedUserId': expectedUserId},
        options: Options(extra: {
          RequestMetadata.skipAuthRefresh: true,
          RequestMetadata.skipNetworkRetry: true,
        }),
      );
      final receipt = LessonSubmissionReceiptModel.fromJson(response.data!);
      if (receipt.submissionId != submissionId) {
        throw const FormatException('Submission receipt ID mismatch');
      }
      return receipt;
    } on DioException catch (error) {
      if (error.response?.statusCode == 404) return null;
      throw LessonSubmissionException(ApiException.fromDioException(error));
    }
  }
}

class _WrongAnswerReviewException extends ApiException {
  _WrongAnswerReviewException(ApiException error)
      : super(
          message: error.message,
          statusCode: error.statusCode,
          errorCode: error.errorCode,
          requestPath: error.requestPath,
        );

  @override
  String get userMessage {
    const contextualMessages = {
      '이번 퀴즈에서 복습할 오답이 없습니다',
      '완료한 퀴즈에서만 오답 복습을 시작할 수 있습니다',
      '이 퀴즈 유형은 이번 오답 복습을 지원하지 않습니다',
      '기존 퀴즈 기록을 안전하게 복원할 수 없습니다',
      '복습할 학습 항목을 찾을 수 없습니다',
    };
    if (statusCode == 400 || statusCode == 409) {
      return contextualMessages.contains(message)
          ? message
          : '이번 퀴즈의 오답 복습을 시작하지 못했어요. 학습으로 돌아가 다시 확인해 주세요.';
    }
    return super.userMessage;
  }
}
