import '../data/models/lesson_models.dart';
import '../data/models/quiz_question_model.dart';
import '../data/models/quiz_result_model.dart';
import '../data/models/quiz_session_model.dart';
import '../data/models/saved_quiz_model.dart';
import '../data/models/recommendation_model.dart';
import '../data/models/review_summary_model.dart';
import '../data/models/smart_preview_model.dart';
import '../data/models/stage_model.dart';
import '../data/models/word_entry_model.dart';
import '../data/models/wordbook_entry_model.dart';
import 'lesson_submission.dart';

abstract class StudyRepository {
  Future<List<StageModel>> fetchStages(String category, String jlptLevel);

  Future<IncompleteSessionModel?> fetchIncompleteQuiz();

  Future<SavedQuizPageModel> fetchIncompleteQuizzes({
    int limit = 20,
    String? cursor,
    String? quizType,
    String? jlptLevel,
  });

  Future<StudyStatsModel> fetchQuizStats(String level, String type);

  Future<RecommendationModel> fetchRecommendations();

  Future<SmartPreviewModel> fetchSmartPreview({
    String category = 'VOCABULARY',
    String jlptLevel = 'N5',
  });

  Future<({String sessionId, List<QuizQuestionModel> questions, String? mode})>
      startSmartQuiz({
    String category = 'VOCABULARY',
    String jlptLevel = 'N5',
    int count = 20,
  });

  Future<({String sessionId, List<QuizQuestionModel> questions, String? mode})>
      startQuiz({
    required String quizType,
    required String jlptLevel,
    required int count,
    String? mode,
    String? stageId,
  });

  Future<
      ({
        String sessionId,
        List<QuizQuestionModel> questions,
        List<String> answeredQuestionIds,
        int correctCount,
        String? quizType,
        String? mode,
      })> resumeQuiz(String sessionId);

  Future<
      ({
        String sessionId,
        List<QuizQuestionModel> questions,
        List<String> answeredQuestionIds,
        int correctCount,
        String? quizType,
        String? mode,
      })> startWrongAnswerReview(String sourceSessionId);

  Future<void> answerQuestion({
    required String sessionId,
    required String questionId,
    required String selectedOptionId,
    required bool isCorrect,
    required int timeSpentSeconds,
    required String questionType,
  });

  Future<QuizResultModel> completeQuiz(
    String sessionId, {
    String? stageId,
  });

  Future<List<WrongAnswerModel>> fetchWrongAnswersBySession(String sessionId);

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
  });

  Future<QuizQuestionModel> fetchWrongWordPractice(String vocabularyId);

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
  });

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
  });

  Future<void> addWord({
    required String word,
    required String reading,
    required String meaningKo,
    String source = 'MANUAL',
    bool preserveExisting = false,
    String? note,
  });

  Future<WordbookEntryModel> fetchWordbookEntry(String id);

  Future<void> updateWordbookEntry(
    String id, {
    required String word,
    required String reading,
    required String meaningKo,
  });

  Future<void> deleteWord(String id);

  Future<String> fetchTtsUrl(String vocabId);

  Future<ReviewSummaryModel> fetchReviewSummary(String jlptLevel);

  Future<ChapterListModel> fetchChapters(String jlptLevel);

  Future<LessonDetailModel> fetchLessonDetail(String lessonId);

  Future<LessonProgressModel> startLesson(String lessonId);

  Future<LessonSubmitResultModel> submitLesson(
    String lessonId,
    List<Map<String, dynamic>> answers,
  );

  Future<LessonSubmissionReceiptModel> submitLessonIdempotent(
    String lessonId,
    LessonSubmissionDraft submission,
  );

  Future<LessonSubmissionReceiptModel?> fetchLessonSubmission(
    String lessonId,
    String submissionId,
    String expectedUserId,
  );
}
