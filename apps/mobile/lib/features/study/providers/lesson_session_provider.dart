import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/current_account_provider.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/providers/user_preferences_provider.dart';
import '../data/lesson_checkpoint_store.dart';
import '../data/lesson_recognition_feedback_repository.dart';
import '../data/lesson_reorder_feedback_repository.dart';
import '../data/models/lesson_models.dart';
import '../domain/lesson_checkpoint.dart';
import '../domain/lesson_submission.dart';
import '../domain/lesson_study_activity.dart';
import '../domain/lesson_flow_policy.dart';
import '../domain/lesson_practice_layout.dart';
import '../domain/lesson_session_state.dart';
import 'lesson_pilot_telemetry_provider.dart';
import 'lesson_session_service.dart';
import 'study_provider.dart';
import 'saved_lesson_entry_provider.dart';
import 'lesson_activity_sync_provider.dart';

export '../domain/lesson_session_state.dart';

/// Tests can control activity time without changing clocks used by auth/API.
final lessonStudyClockProvider =
    Provider<DateTime Function()>((ref) => DateTime.now);

/// A fresh account-bound GET for every visit; never hydrate an account's draft
/// using a cached detail response belonging to a previous signed-in account.
final lessonResumeDetailProvider = FutureProvider.autoDispose
    .family<LessonDetailModel?, String>((ref, lessonId) async {
  final owner = ref.watch(currentAccountIdProvider);
  final controller = ref.read(lessonSessionProvider(lessonId).notifier);
  // Receipts survive deleted/edited content: restore before any detail GET.
  if (await controller.restoreSubmission()) return null;
  final detail =
      await ref.read(studyRepositoryProvider).fetchLessonDetail(lessonId);
  if (!ref.mounted || ref.read(currentAccountReaderProvider)() != owner) {
    throw const LessonCheckpointStorageException();
  }
  await ref.read(lessonSessionProvider(lessonId).notifier).initialize(detail);
  return detail;
});

class LessonSessionController extends Notifier<LessonSessionState> {
  LessonSessionController(this.lessonId);
  final String lessonId;

  String? _owner;
  int _generation = 0;
  int _feedbackEpoch = 0;
  int _writeVersion = 0;
  bool _initialized = false;
  bool _acknowledged = false;
  bool _closing = false;
  bool _preserveRawCheckpoint = false;
  LessonDetailModel? _detail;
  String _progressStamp = 'null';
  DateTime? _lastStudiedAt;
  Future<void>? _initializing;
  LessonSubmissionEnvelope? _submission;
  String? _activityAttemptId;
  final _unpersistedActivities = <String, LessonStudyActivityDraft>{};

  LessonSessionActions get actions => LessonSessionActions._(this, _generation);

  @override
  LessonSessionState build() {
    _owner = ref.watch(currentAccountIdProvider);
    _generation++;
    _writeVersion = 0;
    _initialized = false;
    _acknowledged = false;
    _closing = false;
    _preserveRawCheckpoint = false;
    _detail = null;
    _lastStudiedAt = null;
    _initializing = null;
    _submission = null;
    _activityAttemptId = null;
    _unpersistedActivities.clear();
    ref.onDispose(() => _generation++);
    return const LessonSessionState();
  }

  bool _current(int generation) =>
      ref.mounted &&
      generation == _generation &&
      _owner != null &&
      ref.read(currentAccountReaderProvider)() == _owner;

  bool get _editable =>
      _initialized &&
      !_closing &&
      _current(_generation) &&
      !state.submitting &&
      !state.starting &&
      !state.submissionPending &&
      !state.serverRecorded &&
      state.result == null;

  Future<bool> restoreSubmission() async {
    if (_initialized) return _submission != null || state.receiptRecovery;
    final generation = _generation;
    final owner = _owner;
    if (owner == null) throw const LessonCheckpointStorageException();
    final raw =
        await ref.read(lessonCheckpointStoreProvider).read(owner, lessonId);
    if (!_current(generation) || raw == null) return false;
    LessonSubmissionEnvelope? envelope;
    try {
      envelope = LessonSubmissionEnvelope.inspect(raw, owner, lessonId);
    } on FormatException {
      // Legacy malformed records retain their established fail-closed handling.
      // A new/unknown envelope must remain reachable without current content.
      if (!raw.contains('"version":2') && !raw.contains('"protocolVersion"')) {
        return false;
      }
      _preserveRawCheckpoint = true;
      _initialized = true;
      state = state.copyWith(
          receiptRecovery: true,
          submissionPending: true,
          notice: '저장된 제출 정보를 안전하게 읽을 수 없어요. 답안을 새로 제출하지 않고 보관할게요.');
      return true;
    }
    if (envelope == null) return false;
    _submission = envelope;
    _acknowledged = envelope.acknowledged;
    _initialized = true;
    _lastStudiedAt = LessonCheckpoint.readLastStudiedAt(envelope.draft);
    state = state.copyWith(
        receiptRecovery: true,
        submissionPending: true,
        submissionCanRetry: !envelope.acknowledged,
        submissionCanCheck: true,
        restored: true,
        notice: '저장된 제출 결과를 확인하고 있어요.');
    await checkSubmission();
    return true;
  }

  Future<void> initialize(LessonDetailModel detail) async {
    if (_initialized || await restoreSubmission()) return;
    final generation = _generation;
    return _initializing ??= _initialize(detail).whenComplete(() {
      if (_current(generation)) _initializing = null;
    });
  }

  Future<void> _initialize(LessonDetailModel detail) async {
    final generation = _generation;
    final owner = _owner;
    if (owner == null) throw const LessonCheckpointStorageException();
    final store = ref.read(lessonCheckpointStoreProvider);
    final raw = await store.read(owner, lessonId);
    if (!_current(generation)) return;
    _detail = detail;
    final activityStore = ref.read(lessonActivityJournalStoreProvider);
    if (activityStore != null) {
      _activityAttemptId =
          await activityStore.readActivityAttemptId(owner, lessonId);
      if (!_current(generation)) return;
    }
    _progressStamp = lessonProgressStamp(detail.progress);
    final seed = Random.secure().nextInt(1 << 30);
    state = LessonSessionState(
      seed: seed,
      layout: LessonPracticeLayout.create(detail, seed),
      hasRecognitionStep: lessonRecognitionQuestions(detail).isNotEmpty,
      hasReorderStep: lessonReorderQuestions(detail).isNotEmpty,
    );
    _initialized = true;
    if (raw == null) {
      if (detail.progress?.status == 'IN_PROGRESS') {
        state = state.copyWith(
            notice: '이 기기에 저장된 진행이 없어 처음부터 안내해 드려요. 기존 학습 기록은 그대로예요.');
      }
      return;
    }
    try {
      final checkpoint = LessonCheckpoint.decode(raw, detail);
      _lastStudiedAt = checkpoint.lastStudiedAt;
      if (checkpoint.acknowledged) {
        _acknowledged = true;
        state = state.copyWith(
            serverRecorded: true,
            serverProgress: detail.progress,
            notice: '제출이 완료된 레슨이에요. 저장된 답안을 다시 보내지 않아요.');
        await _clearCheckpoint();
      } else if (checkpoint.progressStamp != _progressStamp &&
          !_startOnlyProgressChange(checkpoint, detail.progress)) {
        state = state.copyWith(
            serverRecorded: true,
            serverProgress: detail.progress,
            notice: '서버의 레슨 기록이 변경됐어요. 중복 제출을 막기 위해 저장된 답안을 다시 보내지 않아요.');
        await _clearCheckpoint();
      } else {
        state = checkpoint.state.copyWith(
          notice: checkpoint.state.submissionPending
              ? '제출 결과를 확인하고 있어요. 중복 반영을 막기 위해 답안을 다시 보내지 않아요.'
              : '이 기기에 저장된 위치에서 이어서 학습해요.',
        );
      }
    } on FormatException {
      if (_knownNonPending(raw)) {
        state = state.copyWith(
            notice: '레슨 내용이나 저장 형식이 바뀌어 처음부터 안내해 드려요. 서버의 학습 기록은 그대로예요.');
        await _clearCheckpoint();
        return;
      }
      _preserveRawCheckpoint = true;
      // Unreadable data could contain a pending POST. Do not silently turn it
      // into a new attempt; a local reset must not manufacture exactly-once.
      state = state.copyWith(
          submissionPending: true,
          notice:
              '저장된 이어하기 정보를 안전하게 읽을 수 없어요. 레슨 기록을 확인해 주세요. 답안을 자동으로 다시 보내지 않아요.');
    }
  }

  bool _startOnlyProgressChange(
      LessonCheckpoint checkpoint, LessonProgressModel? progress) {
    if (checkpoint.state.practiceStarted ||
        checkpoint.state.submissionPending ||
        progress?.status != 'IN_PROGRESS' ||
        progress?.attempts != 0) {
      return false;
    }
    try {
      final old = jsonDecode(checkpoint.progressStamp);
      return old == null ||
          (old is Map<String, dynamic> &&
              old['status'] == 'NOT_STARTED' &&
              old['attempts'] == 0);
    } on FormatException {
      return false;
    }
  }

  bool _knownNonPending(String raw) {
    if (raw.length > 512 * 1024) return false;
    try {
      final json = jsonDecode(raw);
      return json is Map<String, dynamic> &&
          json['lessonId'] == lessonId &&
          json['submissionPending'] == false &&
          json['acknowledged'] == false;
    } on FormatException {
      return false;
    }
  }

  Future<bool> _persist() {
    if (_preserveRawCheckpoint) return Future<bool>.value(true);
    if (_submission != null) return _persistSubmission();
    final detail = _detail;
    final owner = _owner;
    if (detail == null ||
        owner == null ||
        !_initialized ||
        !_current(_generation)) {
      return Future<bool>.value(false);
    }
    final generation = _generation;
    final version = ++_writeVersion;
    var payload = LessonCheckpoint(
            state: state,
            progressStamp: _progressStamp,
            acknowledged: _acknowledged,
            lastStudiedAt: _lastStudiedAt)
        .encode(detail);
    if (payload.length > 512 * 1024 && _lastStudiedAt != null) {
      // Ranking metadata must not prevent an otherwise valid legacy-sized
      // checkpoint from preserving its position and answers.
      final withoutStudyTime = LessonCheckpoint(
              state: state,
              progressStamp: _progressStamp,
              acknowledged: _acknowledged)
          .encode(detail);
      if (withoutStudyTime.length <= 512 * 1024) payload = withoutStudyTime;
    }
    if (payload.length > 512 * 1024) {
      state = state.copyWith(storageError: true);
      return Future<bool>.value(false);
    }
    final write = (() async {
      try {
        await _writeCheckpointPayload(owner, payload);
        if (_current(generation)) {
          ref.invalidate(savedLessonLookupProvider(
              (accountId: owner, lessonId: lessonId)));
          ref.invalidate(savedSubmissionIdsProvider(owner));
        }
        if (_current(generation) && version == _writeVersion) {
          state = state.copyWith(storageError: false);
        }
        return true;
      } catch (_) {
        if (_current(generation)) state = state.copyWith(storageError: true);
        return false;
      }
    })();
    return write;
  }

  Future<bool> _persistSubmission() async {
    final submission = _submission;
    final owner = _owner;
    final generation = _generation;
    if (submission == null || owner == null || !_current(generation)) {
      return false;
    }
    final payload = submission.encode(acknowledged: _acknowledged);
    if (payload.length > 512 * 1024) {
      state = state.copyWith(storageError: true);
      return false;
    }
    try {
      await _writeCheckpointPayload(owner, payload);
      if (!_current(generation)) return false;
      ref.invalidate(
          savedLessonLookupProvider((accountId: owner, lessonId: lessonId)));
      ref.invalidate(savedSubmissionIdsProvider(owner));
      state = state.copyWith(storageError: false);
      return true;
    } catch (_) {
      if (_current(generation)) state = state.copyWith(storageError: true);
      return false;
    }
  }

  Future<bool> _clearCheckpoint() {
    final owner = _owner;
    if (owner == null || !_current(_generation)) {
      return Future<bool>.value(false);
    }
    final generation = _generation;
    final store = ref.read(lessonCheckpointStoreProvider);
    final version = ++_writeVersion;
    final removal = (() async {
      try {
        await store.remove(owner, lessonId);
        if (_current(generation)) {
          ref.invalidate(savedLessonLookupProvider(
              (accountId: owner, lessonId: lessonId)));
          ref.invalidate(savedSubmissionIdsProvider(owner));
        }
        if (_current(generation) && version == _writeVersion) {
          state = state.copyWith(storageError: false);
        }
        return true;
      } catch (_) {
        if (_current(generation)) state = state.copyWith(storageError: true);
        return false;
      }
    })();
    return removal;
  }

  Future<void> _writeCheckpointPayload(String owner, String payload) async {
    final requests = _unpersistedActivities.values.toList();
    final journal = ref.read(lessonActivityJournalStoreProvider);
    final attemptId = _activityAttemptId;
    if (requests.isNotEmpty && journal != null && attemptId != null) {
      await journal.writeCheckpointAndActivities(
          owner, lessonId, payload, attemptId, requests);
      for (final request in requests) {
        _unpersistedActivities.remove(request.activityId);
      }
      if (_current(_generation) && _owner == owner) {
        unawaited(ref.read(lessonActivitySyncProvider.notifier).sync());
      }
    } else {
      await ref
          .read(lessonCheckpointStoreProvider)
          .write(owner, lessonId, payload);
    }
  }

  void _queueActivity(String kind, Map<String, dynamic> answer) {
    final owner = _owner;
    final version = _detail?.activityContentVersion;
    if (!_editable ||
        owner == null ||
        version == null ||
        ref.read(lessonActivityJournalStoreProvider) == null) {
      return;
    }
    _activityAttemptId ??= newLessonActivityId();
    final request = LessonStudyActivityDraft.create(
        owner: owner,
        attemptId: _activityAttemptId!,
        contentVersion: version,
        kind: kind,
        answer: answer);
    _unpersistedActivities[request.activityId] = request;
  }

  /// Explicit navigation waits for durable writes. OS termination can interrupt
  /// a write; the UI never promises persistence when a write has failed.
  Future<bool> flush() async {
    if (!_initialized) return true;
    // Do not delete the only ID until its acknowledgement is durable.
    if (_acknowledged && _submission != null) {
      if (!await _persistSubmission()) return false;
      return _clearCheckpoint();
    }
    if (_acknowledged || state.serverRecorded) return _clearCheckpoint();
    return _persist();
  }

  void _change(LessonSessionState next) {
    if (!_editable || _sameActivityState(state, next)) return;
    _recordStudyActivity();
    state = next;
    unawaited(_persist());
  }

  void _recordStudyActivity() =>
      _lastStudiedAt = ref.read(lessonStudyClockProvider)().toUtc();

  bool _sameActivityState(LessonSessionState a, LessonSessionState b) =>
      a.step == b.step &&
      a.vocabIndex == b.vocabIndex &&
      a.grammarIndex == b.grammarIndex &&
      a.recognitionIndex == b.recognitionIndex &&
      a.reorderIndex == b.reorderIndex &&
      a.practiceStarted == b.practiceStarted &&
      a.recognitionSelection == b.recognitionSelection &&
      a.matchingLeft == b.matchingLeft &&
      a.matchingRight == b.matchingRight &&
      setEquals(a.matchingMatched, b.matchingMatched) &&
      listEquals(a.reorderSelected, b.reorderSelected) &&
      listEquals(a.reorderSelectedSlots, b.reorderSelectedSlots) &&
      listEquals(a.reorderAvailable, b.reorderAvailable) &&
      mapEquals(a.answers, b.answers);

  void goToVocabLearning() {
    if (!_editable || state.step != LessonStep.contextPreview) return;
    _trackStepCompleted(state.step);
    _change(state.copyWith(step: LessonStep.vocabLearning));
  }

  void goToGrammarLearning() {
    if (!_editable || state.step != LessonStep.vocabLearning) return;
    _trackStepCompleted(state.step);
    _change(state.copyWith(step: LessonStep.grammarLearning));
  }

  void goToGuidedReading() {
    if (!_editable ||
        (state.step != LessonStep.grammarLearning &&
            !(state.step == LessonStep.vocabLearning &&
                (_detail?.grammarItems.isEmpty ?? true)))) {
      return;
    }
    _trackStepCompleted(state.step);
    _change(state.copyWith(step: LessonStep.guidedReading));
  }

  void setVocabIndex(int index) {
    if (state.step == LessonStep.vocabLearning) {
      _change(state.copyWith(vocabIndex: index));
    }
  }

  void setGrammarIndex(int index) {
    if (state.step == LessonStep.grammarLearning) {
      _change(state.copyWith(grammarIndex: index));
    }
  }

  LessonQuestionModel? _currentRecognitionQuestion({int? expectedOrder}) {
    final detail = _detail;
    if (!_editable || state.step != LessonStep.recognition || detail == null) {
      return null;
    }
    final questions = lessonRecognitionQuestions(detail);
    final index = state.recognitionIndex;
    if (index < 0 || index >= questions.length) return null;
    final question = questions[index];
    if (expectedOrder != null && question.order != expectedOrder) return null;
    return question;
  }

  void selectRecognition(String selected, {int? expectedOrder}) {
    final question = _currentRecognitionQuestion(expectedOrder: expectedOrder);
    if (question == null ||
        state.answers.containsKey(question.order) ||
        !(question.options ?? []).any((option) => option.id == selected)) {
      return;
    }
    if (state.recognitionSelection == null) {
      _queueActivity('RECOGNITION', {
        'questionOrder': question.order,
        'selectedAnswer': selected,
      });
    }
    _change(state.copyWith(recognitionSelection: selected));
  }

  void confirmRecognition(int expectedOrder) {
    final question = _currentRecognitionQuestion(expectedOrder: expectedOrder);
    final selected = state.recognitionSelection;
    if (question == null ||
        selected == null ||
        state.answers.containsKey(expectedOrder) ||
        !(question.options ?? []).any((option) => option.id == selected)) {
      return;
    }
    final answers = Map<int, Map<String, dynamic>>.of(state.answers)
      ..[expectedOrder] = {
        'order': expectedOrder,
        'selectedAnswer': selected,
        'responseMs': 0,
      };
    _change(state.copyWith(answers: answers, recognitionSelection: null));
    unawaited(requestRecognitionFeedback(expectedOrder));
  }

  Future<void> requestRecognitionFeedback(int expectedOrder) async {
    final question = _currentRecognitionQuestion(expectedOrder: expectedOrder);
    final version = _detail?.recognitionFeedbackVersion;
    final owner = _owner;
    final selected = state.answers[expectedOrder]?['selectedAnswer'];
    if (question == null ||
        version == null ||
        owner == null ||
        selected is! String ||
        state.recognitionFeedback.containsKey(expectedOrder) ||
        state.recognitionFeedbackUnavailable.contains(expectedOrder) ||
        state.recognitionFeedbackInFlight.contains(expectedOrder)) {
      return;
    }
    final generation = _generation;
    final epoch = _feedbackEpoch;
    bool requestIsCurrent() => _current(generation) && epoch == _feedbackEpoch;
    state = state.copyWith(recognitionFeedbackInFlight: {
      ...state.recognitionFeedbackInFlight,
      expectedOrder,
    });
    try {
      final result = await ref
          .read(lessonRecognitionFeedbackRepositoryProvider)
          .check(
            owner: owner,
            lessonId: lessonId,
            questionOrder: expectedOrder,
            feedbackVersion: version,
            selectedAnswer: selected,
          )
          .timeout(const Duration(seconds: 8));
      if (!requestIsCurrent() ||
          !_editable ||
          _detail?.recognitionFeedbackVersion != version ||
          state.answers[expectedOrder]?['selectedAnswer'] != selected ||
          result.feedbackVersion != version ||
          result.questionOrder != expectedOrder ||
          result.selectedAnswer != selected ||
          !(question.options ?? [])
              .any((option) => option.id == result.correctAnswer)) {
        return;
      }
      state = state.copyWith(recognitionFeedback: {
        ...state.recognitionFeedback,
        expectedOrder: result,
      });
      unawaited(_persist());
    } on ApiException catch (error) {
      // A missing or changed question cannot be retried against this version.
      if (requestIsCurrent() &&
          _editable &&
          const {400, 404, 409, 422}.contains(error.statusCode)) {
        state = state.copyWith(recognitionFeedbackUnavailable: {
          ...state.recognitionFeedbackUnavailable,
          expectedOrder,
        });
      }
    } on TimeoutException {
      // Keep the saved selection and let the learner resume or retry.
    } on FormatException {
      // The answer is already saved. Ending the pending state allows retry or
      // continuing to the existing final lesson result.
    } finally {
      if (requestIsCurrent()) {
        state = state.copyWith(
          recognitionFeedbackInFlight: {...state.recognitionFeedbackInFlight}
            ..remove(expectedOrder),
        );
      }
    }
  }

  void previousRecognition(int expectedOrder) {
    if (_currentRecognitionQuestion(expectedOrder: expectedOrder) == null) {
      return;
    }
    if (state.recognitionIndex == 0) {
      goBack();
    } else {
      _change(state.copyWith(recognitionIndex: state.recognitionIndex - 1));
    }
  }

  void nextRecognition(int expectedOrder) {
    final question = _currentRecognitionQuestion(expectedOrder: expectedOrder);
    if (question == null ||
        state.recognitionFeedbackInFlight.contains(expectedOrder)) {
      return;
    }
    final answer = state.answers[question.order];
    if (answer != null) answerRecognition(_detail!, answer);
  }

  void answerMatching(
      {required String leftVocabularyId,
      required String rightVocabularyId,
      required Set<int> matched,
      int? left,
      int? right}) {
    if (!_editable || state.step != LessonStep.matching) return;
    final ids = state.layout.matchingVocabIds;
    if (!ids.contains(leftVocabularyId) || !ids.contains(rightVocabularyId)) {
      return;
    }
    _queueActivity('MATCHING', {
      'leftVocabularyId': leftVocabularyId,
      'rightVocabularyId': rightVocabularyId
    });
    final next = state.copyWith(
        matchingMatched: Set<int>.from(matched),
        matchingLeft: left,
        matchingRight: right);
    if (_sameActivityState(state, next)) {
      unawaited(_persist());
    } else {
      _change(next);
    }
  }

  void updateMatching({required Set<int> matched, int? left, int? right}) {
    if (state.step == LessonStep.matching) {
      _change(state.copyWith(
          matchingMatched: Set<int>.from(matched),
          matchingLeft: left,
          matchingRight: right));
    }
  }

  void updateReorder({
    int? expectedOrder,
    required List<String> selected,
    required List<String> available,
    List<int> selectedSlots = const [],
  }) {
    if (state.step != LessonStep.sentenceReorder ||
        (expectedOrder != null &&
            (_currentReorderQuestion(expectedOrder) == null ||
                state.answers.containsKey(expectedOrder)))) {
      return;
    }
    _change(state.copyWith(
      reorderSelected: List<String>.from(selected),
      reorderSelectedSlots: List<int>.from(selectedSlots),
      reorderAvailable: List<String>.from(available),
    ));
  }

  void goBack() {
    if (!_editable || state.canPop) return;
    final previousStep = switch (state.step) {
      LessonStep.sentenceReorder
          when !state.restored && state.layout.matchingVocabIds.length < 2 =>
        state.hasRecognitionStep
            ? LessonStep.recognition
            : LessonStep.guidedReading,
      LessonStep.matching when !state.hasRecognitionStep =>
        LessonStep.guidedReading,
      LessonStep.guidedReading when _detail?.grammarItems.isEmpty ?? true =>
        LessonStep.vocabLearning,
      _ => LessonStep.values[state.step.index - 1],
    };
    _change(state.copyWith(step: previousStep));
  }

  Future<void> startPractice(LessonDetailModel detail) async {
    if (!_initialized) await initialize(detail);
    if (!_editable || state.starting) return;
    if (state.practiceStarted) {
      _change(state.copyWith(
          step: state.hasRecognitionStep
              ? LessonStep.recognition
              : LessonStep.matching));
      return;
    }
    final generation = _generation;
    final service = ref.read(lessonSessionServiceProvider);
    final telemetry = ref.read(lessonPilotTelemetryProvider);
    state = state.copyWith(starting: true, startErrorMessage: null);
    try {
      final progress = await service.startLesson(detail.id);
      if (!_current(generation)) return;
      _progressStamp = lessonProgressStamp(progress);
    } catch (error) {
      if (_current(generation)) {
        state = state.copyWith(
            starting: false, startErrorMessage: _userMessage(error));
      }
      return;
    }
    if (!_current(generation)) return;
    final plan = buildLessonPracticePlan(detail);
    telemetry.trackLessonStarted(
        lessonId: detail.id,
        lessonNo: detail.lessonNo,
        chapterLessonNo: detail.chapterLessonNo,
        hasRecognitionStep: plan.hasRecognitionStep,
        hasReorderStep: plan.hasReorderStep,
        recognitionQuestionCount: plan.recognitionQuestions.length,
        reorderQuestionCount: plan.reorderQuestions.length);
    _recordStudyActivity();
    state = state.copyWith(
        step: plan.hasRecognitionStep
            ? LessonStep.recognition
            : LessonStep.matching,
        hasRecognitionStep: plan.hasRecognitionStep,
        hasReorderStep: plan.hasReorderStep,
        practiceStarted: true,
        starting: false);
    await _persist();
  }

  void skipRecognition() {
    if (!_editable) return;
    _trackStepCompleted(LessonStep.recognition, skipped: true);
    _change(state.copyWith(step: LessonStep.matching));
  }

  void answerRecognition(
      LessonDetailModel detail, Map<String, dynamic> answer) {
    if (!_editable || state.step != LessonStep.recognition) return;
    final questions = lessonRecognitionQuestions(detail);
    final question = questions[state.recognitionIndex];
    if (answer['order'] != question.order) return;
    final alreadyConfirmed = state.answers.containsKey(question.order);
    final answers = Map<int, Map<String, dynamic>>.from(state.answers)
      ..[question.order] = Map<String, dynamic>.from(answer);
    if (state.recognitionIndex < questions.length - 1) {
      _change(state.copyWith(
          answers: answers,
          recognitionSelection:
              alreadyConfirmed ? state.recognitionSelection : null,
          recognitionIndex: state.recognitionIndex + 1));
    } else {
      _trackStepCompleted(LessonStep.recognition);
      _change(state.copyWith(
          answers: answers,
          recognitionSelection: null,
          step: LessonStep.matching));
    }
  }

  Future<void> completeMatching(
      {required LessonDetailModel detail, String? jlptLevel}) async {
    if (!_editable) return;
    if (state.step != LessonStep.matching) return;
    _trackStepCompleted(LessonStep.matching);
    if (!state.hasReorderStep) {
      await submitAnswers(lessonId: detail.id, jlptLevel: jlptLevel);
    } else {
      _change(state.copyWith(step: LessonStep.sentenceReorder));
    }
  }

  LessonQuestionModel? _currentReorderQuestion(int expectedOrder) {
    final detail = _detail;
    if (!_editable ||
        state.step != LessonStep.sentenceReorder ||
        detail == null) {
      return null;
    }
    final questions = lessonReorderQuestions(detail);
    if (state.reorderIndex >= questions.length) return null;
    final question = questions[state.reorderIndex];
    return question.order == expectedOrder ? question : null;
  }

  void confirmReorder(int expectedOrder, List<String> submittedOrder) {
    final question = _currentReorderQuestion(expectedOrder);
    if (question == null ||
        state.answers.containsKey(expectedOrder) ||
        submittedOrder.isEmpty ||
        submittedOrder.length != (question.tokens ?? []).length) {
      return;
    }
    final order = List<String>.unmodifiable(submittedOrder);
    _queueActivity('SENTENCE_REORDER', {
      'questionOrder': expectedOrder,
      'submittedOrder': order,
    });
    final answers = Map<int, Map<String, dynamic>>.of(state.answers)
      ..[expectedOrder] = {
        'order': expectedOrder,
        'submittedOrder': order,
        'responseMs': 0,
      };
    _change(state.copyWith(answers: answers));
    unawaited(requestReorderFeedback(expectedOrder));
  }

  Future<void> requestReorderFeedback(int expectedOrder) async {
    final version = _detail?.reorderFeedbackVersion;
    final owner = _owner;
    final submitted = state.answers[expectedOrder]?['submittedOrder'];
    if (_currentReorderQuestion(expectedOrder) == null ||
        version == null ||
        owner == null ||
        submitted is! List ||
        state.reorderFeedback.containsKey(expectedOrder) ||
        state.reorderFeedbackUnavailable.contains(expectedOrder) ||
        state.reorderFeedbackInFlight.contains(expectedOrder)) {
      return;
    }
    final order = submitted.cast<String>();
    final generation = _generation;
    final epoch = _feedbackEpoch;
    bool requestIsCurrent() => _current(generation) && epoch == _feedbackEpoch;
    state = state.copyWith(reorderFeedbackInFlight: {
      ...state.reorderFeedbackInFlight,
      expectedOrder,
    });
    try {
      final result = await ref
          .read(lessonReorderFeedbackRepositoryProvider)
          .check(
            owner: owner,
            lessonId: lessonId,
            questionOrder: expectedOrder,
            feedbackVersion: version,
            submittedOrder: order,
          )
          .timeout(const Duration(seconds: 8));
      if (!requestIsCurrent() ||
          !_editable ||
          _detail?.reorderFeedbackVersion != version ||
          !identical(
              state.answers[expectedOrder]?['submittedOrder'], submitted) ||
          result.feedbackVersion != version ||
          result.questionOrder != expectedOrder ||
          !listEquals(result.submittedOrder, order) ||
          result.correctPositions.length != order.length ||
          result.isCorrect !=
              result.correctPositions.every((position) => position)) {
        return;
      }
      state = state.copyWith(reorderFeedback: {
        ...state.reorderFeedback,
        expectedOrder: result,
      });
      unawaited(_persist());
    } on ApiException catch (error) {
      if (requestIsCurrent() &&
          _editable &&
          const {400, 404, 409, 422}.contains(error.statusCode)) {
        state = state.copyWith(reorderFeedbackUnavailable: {
          ...state.reorderFeedbackUnavailable,
          expectedOrder,
        });
      }
    } on TimeoutException {
      // The checked answer is already saved. Feedback can be retried.
    } on FormatException {
      // A malformed response cannot grade the checked answer.
    } finally {
      if (requestIsCurrent()) {
        state = state.copyWith(
          reorderFeedbackInFlight: {...state.reorderFeedbackInFlight}
            ..remove(expectedOrder),
        );
      }
    }
  }

  Future<void> nextReorder(int expectedOrder, {String? jlptLevel}) async {
    if (_currentReorderQuestion(expectedOrder) == null ||
        !state.answers.containsKey(expectedOrder) ||
        state.reorderFeedbackInFlight.contains(expectedOrder)) {
      return;
    }
    if (state.reorderIndex < lessonReorderQuestions(_detail!).length - 1) {
      _change(state.copyWith(
          reorderIndex: state.reorderIndex + 1,
          reorderSelected: const [],
          reorderSelectedSlots: const [],
          reorderAvailable: null));
    } else {
      _trackStepCompleted(LessonStep.sentenceReorder);
      await submitAnswers(lessonId: lessonId, jlptLevel: jlptLevel);
    }
  }

  Future<void> submitAnswers(
      {required String lessonId, String? jlptLevel}) async {
    if (!_initialized || !_editable) return;
    final generation = _generation;
    final service = ref.read(lessonSessionServiceProvider);
    final telemetry = ref.read(lessonPilotTelemetryProvider);
    final ordered = state.answers.keys.toList()..sort();
    final answers = [
      for (final key in ordered) Map<String, dynamic>.from(state.answers[key]!)
    ];
    final owner = _owner;
    final detail = _detail;
    if (owner == null || detail == null) return;
    final resolvedJlptLevel =
        jlptLevel ?? ref.read(userPreferencesProvider).jlptLevel;
    try {
      final draft =
          LessonSubmissionDraft.create(owner: owner, answers: answers);
      final legacy = LessonCheckpoint(
              state: state.copyWith(submissionPending: true),
              progressStamp: _progressStamp,
              lastStudiedAt: _lastStudiedAt)
          .encode(detail);
      _submission = LessonSubmissionEnvelope(
          lessonId: lessonId,
          submission: draft,
          draft: jsonDecode(legacy) as Map<String, dynamic>,
          title: detail.title,
          jlptLevel: resolvedJlptLevel);
    } catch (_) {
      state = state.copyWith(
          submissionErrorMessage: '제출 정보를 안전하게 만들지 못했어요. 잠시 후 다시 시도해 주세요.');
      return;
    }
    state = state.copyWith(
        submitting: true,
        submissionPending: true,
        submissionCanRetry: true,
        submissionCanCheck: true,
        submissionErrorMessage: null);
    // The complete immutable request, not only a marker, precedes the POST.
    if (!await _persistSubmission()) {
      if (_current(generation)) {
        // Retain the ID even if storage may have partially succeeded.
        state = state.copyWith(
            submitting: false,
            submissionErrorMessage: '답안을 기기에 저장하지 못해 제출하지 않았어요. 저장을 재시도해 주세요.');
      }
      return;
    }
    if (!_current(generation)) return;
    try {
      final receipt = await service.submitSubmission(
          lessonId: lessonId,
          jlptLevel: resolvedJlptLevel,
          submission: _submission!.submission);
      if (!_current(generation)) return;
      await _acceptReceipt(receipt);
      if (!_current(generation)) return;
      final result = receipt.result;
      telemetry.trackLessonSubmitted(
          lessonId: lessonId,
          outcome: 'success',
          answerCount: ordered.length,
          status: result.status,
          scoreCorrect: result.scoreCorrect,
          scoreTotal: result.scoreTotal,
          srsItemsRegistered: result.srsItemsRegistered);
      if (result.status == 'COMPLETED') {
        telemetry.trackLessonCompleted(
            lessonId: lessonId,
            scoreCorrect: result.scoreCorrect,
            scoreTotal: result.scoreTotal,
            srsItemsRegistered: result.srsItemsRegistered);
      }
    } catch (error) {
      if (!_current(generation)) return;
      telemetry.trackLessonSubmitted(
          lessonId: lessonId,
          outcome: 'failure',
          answerCount: ordered.length,
          errorType: error.runtimeType.toString());
      state = state.copyWith(
          submitting: false,
          submissionErrorMessage: '${_userMessage(error)} 제출 결과를 먼저 확인해 주세요.',
          notice: '답안은 안전하게 보관했어요. 같은 제출의 결과를 먼저 확인해 주세요.');
      await _persistSubmission();
    }
  }

  Future<void> _acceptReceipt(LessonSubmissionReceiptModel receipt) async {
    final submission = _submission;
    if (submission == null ||
        receipt.submissionId != submission.submission.submissionId) {
      throw const FormatException('Receipt ID mismatch');
    }
    _acknowledged = true;
    state = state.copyWith(
        step: LessonStep.result,
        result: receipt.result,
        receipt: receipt,
        submitting: false,
        submissionPending: false,
        submissionCanRetry: false,
        submissionCanCheck: false,
        submissionErrorMessage: null,
        notice: state.receiptRecovery
            ? '처음 제출한 결과를 복구했어요. 학습 기록을 다시 반영하지 않았어요.'
            : null);
    final generation = _generation;
    if (await _persistSubmission() && _current(generation)) {
      await _clearCheckpoint();
    }
  }

  Future<void> retrySubmission() async {
    final submission = _submission;
    if (!_initialized ||
        submission == null ||
        _acknowledged ||
        !state.submissionPending ||
        state.submitting ||
        !_current(_generation)) {
      return;
    }
    final generation = _generation;
    state = state.copyWith(submitting: true);
    // Always lookup first. 404 does not prove that another POST cannot commit.
    try {
      final service = ref.read(lessonSessionServiceProvider);
      final existing = await service.lookupSubmission(
          lessonId: lessonId,
          submission: submission.submission,
          jlptLevel: submission.jlptLevel);
      if (!_current(generation)) return;
      if (existing != null) {
        await _acceptReceipt(existing);
        return;
      }
      if (!await _persistSubmission() || !_current(generation)) {
        if (_current(generation)) {
          state = state.copyWith(submitting: false);
        }
        return;
      }
      final receipt = await service.submitSubmission(
          lessonId: lessonId,
          submission: submission.submission,
          jlptLevel: submission.jlptLevel);
      if (_current(generation)) {
        await _acceptReceipt(receipt);
      }
    } catch (error) {
      if (_current(generation)) {
        state = state.copyWith(
            submitting: false, submissionErrorMessage: _userMessage(error));
      }
    }
  }

  Future<void> checkSubmission() async {
    if (!_initialized ||
        !state.submissionPending ||
        state.submitting ||
        _preserveRawCheckpoint) {
      return;
    }
    final generation = _generation;
    final submission = _submission;
    if (submission != null) {
      state = state.copyWith(submitting: true);
      try {
        final receipt = await ref
            .read(lessonSessionServiceProvider)
            .lookupSubmission(
                lessonId: lessonId,
                submission: submission.submission,
                jlptLevel: submission.jlptLevel);
        if (!_current(generation)) return;
        if (receipt != null) {
          await _acceptReceipt(receipt);
        } else {
          state = state.copyWith(
              submitting: false,
              notice: '아직 제출 결과를 확인하지 못했어요. 같은 답안으로 다시 확인하거나 재시도할 수 있어요.');
        }
      } catch (error) {
        if (_current(generation)) {
          state = state.copyWith(
              submitting: false, submissionErrorMessage: _userMessage(error));
        }
      }
      return;
    }
    final repository = ref.read(studyRepositoryProvider);
    state = state.copyWith(submitting: true);
    try {
      final detail = await repository.fetchLessonDetail(lessonId);
      if (!_current(generation)) return;
      final stamp = lessonProgressStamp(detail.progress);
      if (stamp != _progressStamp) {
        _detail = detail;
        _progressStamp = stamp;
        state = state.copyWith(
            submitting: false,
            submissionPending: false,
            serverRecorded: true,
            serverProgress: detail.progress,
            notice: '서버의 레슨 기록이 변경됐어요. 저장된 답안을 다시 보내지 않아요.');
        await _clearCheckpoint();
      } else {
        state = state.copyWith(
            submitting: false,
            notice:
                '아직 제출 결과를 확정할 수 없어요. 잠시 후 다시 확인해 주세요. 저장된 답안은 보관하고 다시 보내지 않아요.');
      }
    } catch (error) {
      if (_current(generation)) {
        state = state.copyWith(
            submitting: false, submissionErrorMessage: _userMessage(error));
      }
    }
  }

  void clearStartError() {
    if (state.startErrorMessage != null) {
      state = state.copyWith(startErrorMessage: null);
    }
  }

  void clearSubmissionError() {
    if (state.submissionErrorMessage != null) {
      state = state.copyWith(submissionErrorMessage: null);
    }
  }

  Future<void> reset() async {
    if (!_current(_generation) ||
        state.submissionPending ||
        state.serverRecorded ||
        state.submitting) {
      return;
    }
    final generation = _generation;
    final detail = _detail;
    if (detail == null || !await _clearCheckpoint() || !_current(generation)) {
      return;
    }
    ref
        .read(lessonPilotTelemetryProvider)
        .trackLessonRetryClicked(lessonId: lessonId);
    _initialized = false;
    _acknowledged = false;
    _submission = null;
    _activityAttemptId = null;
    _feedbackEpoch++;
    // The previous completed response is not a baseline for a new attempt.
    ref.invalidate(lessonResumeDetailProvider(lessonId));
  }

  void _trackStepCompleted(LessonStep step, {bool skipped = false}) {
    if (step == LessonStep.result) return;
    ref.read(lessonPilotTelemetryProvider).trackLessonStepCompleted(
        lessonId: lessonId, step: step.name, skipped: skipped);
  }
}

String _userMessage(Object error) => switch (error) {
      final ApiException exception => exception.userMessage,
      final DioException exception =>
        ApiException.fromDioException(exception).userMessage,
      _ => '일시적인 오류가 발생했어요. 잠시 후 다시 시도해 주세요.',
    };

final lessonSessionProvider = NotifierProvider.autoDispose
    .family<LessonSessionController, LessonSessionState, String>(
        (lessonId) => LessonSessionController(lessonId));

/// Widget callbacks carry the identity generation of the frame that created
/// them. A disposed animation from account A cannot act on account B's state.
class LessonSessionActions {
  const LessonSessionActions._(this._controller, this._generation);
  final LessonSessionController _controller;
  final int _generation;
  bool get isCurrent => _controller._current(_generation);
  void beginClosing() {
    if (isCurrent) _controller._closing = true;
  }

  void cancelClosing() {
    if (isCurrent) _controller._closing = false;
  }

  bool get _current => isCurrent;
  void goToVocabLearning() {
    if (_current) _controller.goToVocabLearning();
  }

  void goToGrammarLearning() {
    if (_current) _controller.goToGrammarLearning();
  }

  void goToGuidedReading() {
    if (_current) _controller.goToGuidedReading();
  }

  void goBack() {
    if (_current) _controller.goBack();
  }

  void setVocabIndex(int value) {
    if (_current) _controller.setVocabIndex(value);
  }

  void setGrammarIndex(int value) {
    if (_current) _controller.setGrammarIndex(value);
  }

  void selectRecognition(int expectedOrder, String value) {
    if (_current) {
      _controller.selectRecognition(value, expectedOrder: expectedOrder);
    }
  }

  void confirmRecognition(int expectedOrder) {
    if (_current) _controller.confirmRecognition(expectedOrder);
  }

  void requestRecognitionFeedback(int expectedOrder) {
    if (_current) {
      unawaited(_controller.requestRecognitionFeedback(expectedOrder));
    }
  }

  void previousRecognition(int expectedOrder) {
    if (_current) _controller.previousRecognition(expectedOrder);
  }

  void skipRecognition() {
    if (_current) _controller.skipRecognition();
  }

  Future<void> startPractice(LessonDetailModel detail) async {
    if (_current) await _controller.startPractice(detail);
  }

  void nextRecognition(int expectedOrder) {
    if (_current) _controller.nextRecognition(expectedOrder);
  }

  void updateMatching({required Set<int> matched, int? left, int? right}) {
    if (_current) {
      _controller.updateMatching(matched: matched, left: left, right: right);
    }
  }

  void answerMatching(
      {required String leftVocabularyId,
      required String rightVocabularyId,
      required Set<int> matched,
      int? left,
      int? right}) {
    if (_current) {
      _controller.answerMatching(
          leftVocabularyId: leftVocabularyId,
          rightVocabularyId: rightVocabularyId,
          matched: matched,
          left: left,
          right: right);
    }
  }

  void updateReorder({
    required int expectedOrder,
    required List<String> selected,
    required List<String> available,
    required List<int> selectedSlots,
  }) {
    if (_current) {
      _controller.updateReorder(
        expectedOrder: expectedOrder,
        selected: selected,
        available: available,
        selectedSlots: selectedSlots,
      );
    }
  }

  Future<void> completeMatching(
      {required LessonDetailModel detail, String? jlptLevel}) async {
    if (_current) {
      await _controller.completeMatching(detail: detail, jlptLevel: jlptLevel);
    }
  }

  void confirmReorder(int expectedOrder, List<String> submittedOrder) {
    if (_current) _controller.confirmReorder(expectedOrder, submittedOrder);
  }

  void requestReorderFeedback(int expectedOrder) {
    if (_current) unawaited(_controller.requestReorderFeedback(expectedOrder));
  }

  void nextReorder(int expectedOrder) {
    if (_current) unawaited(_controller.nextReorder(expectedOrder));
  }

  Future<void> submitAnswers(
      {required String lessonId, String? jlptLevel}) async {
    if (_current) {
      await _controller.submitAnswers(lessonId: lessonId, jlptLevel: jlptLevel);
    }
  }

  Future<void> checkSubmission() async {
    if (_current) await _controller.checkSubmission();
  }

  Future<void> retrySubmission() async {
    if (_current) await _controller.retrySubmission();
  }

  Future<void> reset() async {
    if (_current) await _controller.reset();
  }

  Future<bool> flush() async => _current ? await _controller.flush() : false;
}
