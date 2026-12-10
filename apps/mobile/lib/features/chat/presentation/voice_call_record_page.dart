import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/current_account_provider.dart';
import '../../../core/constants/sizes.dart';
import '../../../core/network/api_exception.dart';
import '../../../shared/widgets/app_error_retry.dart';
import '../data/models/conversation_model.dart';
import '../data/models/chat_response_models.dart';
import '../data/models/feedback_model.dart';
import '../providers/conversation_feedback_provider.dart';
import '../providers/chat_provider.dart';
import '../providers/voice_call_analysis_request_factory.dart';
import 'call_analysis_launch.dart';
import 'conversation_feedback_launch.dart';
import 'widgets/chat_read_refresh_status.dart';

/// Saved voice history never generates feedback merely by being opened.
class VoiceCallRecordPage extends ConsumerStatefulWidget {
  const VoiceCallRecordPage(
      {super.key, required this.conversation, this.ownerAccountId});
  final ConversationModel conversation;
  final String? ownerAccountId;

  @override
  ConsumerState<VoiceCallRecordPage> createState() =>
      _VoiceCallRecordPageState();
}

class _VoiceCallRecordPageState extends ConsumerState<VoiceCallRecordPage> {
  FeedbackSummary? _generatedFeedback;
  bool _openingFeedback = false;
  String? _ownerAccountId;
  bool _scopeLost = false;

  @override
  void initState() {
    super.initState();
    _ownerAccountId =
        widget.ownerAccountId ?? ref.read(currentAccountReaderProvider)();
  }

  bool _isCurrentOwner() =>
      mounted &&
      !_scopeLost &&
      _ownerAccountId != null &&
      ref.read(currentAccountIdProvider) == _ownerAccountId &&
      ref.read(currentAccountReaderProvider)() == _ownerAccountId;

  Future<void> _openScenarioFeedback(
    VoiceCallAnalysisRequest request,
    FeedbackSummary? feedback,
  ) async {
    if (_openingFeedback || !_isCurrentOwner()) return;
    _openingFeedback = true;
    final route = feedback == null
        ? callAnalysisRoute(
            request,
            isScenarioPractice: true,
            onFeedbackReady: (feedback) {
              if (_isCurrentOwner()) {
                setState(() => _generatedFeedback = feedback);
              }
            },
          )
        : conversationFeedbackRoute(
            context,
            conversationId: widget.conversation.id,
            initialFeedback: feedback,
            ownerAccountId: _ownerAccountId,
            isScenarioPractice: true,
          );
    try {
      await Navigator.of(context).push(route);
    } finally {
      _openingFeedback = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final conversation = widget.conversation;
    ref.watch(currentAccountIdProvider);
    if (!_isCurrentOwner()) {
      _scopeLost = true;
      _generatedFeedback = null;
      return Scaffold(
        appBar: AppBar(title: const Text('대화 기록')),
        body: const Center(child: Text('계정이 바뀌었어요. 기록을 다시 열어 주세요.')),
      );
    }
    final readKey =
        (ownerAccountId: _ownerAccountId!, conversationId: conversation.id);
    final record = ref.watch(conversationDetailProvider(readKey));
    if (record.hasError && !isTemporaryReadFailure(record.error)) {
      _generatedFeedback = null;
    }
    final detail = visibleAccountChatRead(
        record, _ownerAccountId, ref.read(currentAccountReaderProvider)());
    final visible = detail != null
        ? AsyncData(detail)
        : record.isLoading || !record.hasError
            ? const AsyncLoading<ConversationDetail>()
            : AsyncError<ConversationDetail>(record.error!, record.stackTrace!);
    final isScenarioPractice =
        !conversation.isFriendCall && conversation.scenario != null;
    return Scaffold(
      appBar: AppBar(title: const Text('대화 기록')),
      body: visible.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, __) => AppErrorRetry(onRetry: () {
          if (_isCurrentOwner()) {
            ref.invalidate(conversationDetailProvider(readKey));
          }
        }),
        data: (detail) {
          final ended = detail.endedAt != null;
          final feedback = _generatedFeedback ?? detail.feedbackSummary;
          final transcript = detail.messages
              .where((message) =>
                  const ['user', 'assistant', 'ai'].contains(message.role) &&
                  message.messageJa.trim().isNotEmpty)
              .map((message) => <String, String>{
                    'role': message.role == 'user' ? 'user' : 'assistant',
                    'text': message.messageJa,
                  })
              .toList();
          final hasUserSpeech =
              transcript.any((turn) => turn['role'] == 'user');
          final request = VoiceCallAnalysisRequest(
            conversationId: conversation.id,
            transcript: transcript,
            // Persisted ended sessions reuse their original usage. There is no
            // measured duration field in the history API; do not infer it.
            durationSeconds: 0,
            recordSaved: ended,
            wasConnected: ended,
            analysisEnabled: ended,
            characterName: conversation.character?.name,
          );
          return ListView(
            key: PageStorageKey(
                ('call-record', _ownerAccountId, conversation.id)),
            padding: const EdgeInsets.all(AppSizes.lg),
            children: [
              Text(
                  conversation.character != null
                      ? '${conversation.character!.name}와의 통화'
                      : conversation.scenario?.title ?? '음성 대화',
                  style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: AppSizes.sm),
              ChatReadRefreshStatus(
                failed: record.hasError && !record.isLoading,
                label: '최신 기록 확인 실패 · 다시 시도',
                onRetry: () {
                  if (_isCurrentOwner()) {
                    ref.invalidate(conversationDetailProvider(readKey));
                  }
                },
              ),
              Text(ended
                  ? '저장된 대화 ${transcript.length}개 발화'
                  : '마무리되지 않은 연결 준비 기록'),
              if (!ended) ...[
                const SizedBox(height: AppSizes.md),
                const Text(
                    '앱이 닫히기 전에 저장되지 않은 발화는 복원할 수 없어요. 이 기록을 정리하고 새 대화를 시작할 수 있어요.'),
                const SizedBox(height: AppSizes.md),
                FilledButton(
                  onPressed: () {
                    if (!_isCurrentOwner()) return;
                    openCallAnalysisPage(
                      context,
                      request,
                      isScenarioPractice: isScenarioPractice,
                    );
                  },
                  child: const Text('연결 준비 기록 정리하기'),
                ),
              ] else if (feedback != null) ...[
                const SizedBox(height: AppSizes.md),
                FilledButton(
                  onPressed: isScenarioPractice
                      ? () =>
                          unawaited(_openScenarioFeedback(request, feedback))
                      : () {
                          if (!_isCurrentOwner()) return;
                          openConversationFeedbackPage(
                            context,
                            conversationId: conversation.id,
                            initialFeedback: feedback,
                            ownerAccountId: _ownerAccountId,
                          );
                        },
                  child: const Text('저장된 피드백 보기'),
                ),
              ] else ...[
                const SizedBox(height: AppSizes.md),
                const Text('대화 기록이 저장되어 있어요. 원할 때만 피드백을 요청해 보세요.'),
                if (hasUserSpeech) ...[
                  const SizedBox(height: AppSizes.sm),
                  OutlinedButton(
                    onPressed: isScenarioPractice
                        ? () => unawaited(_openScenarioFeedback(request, null))
                        : () {
                            if (_isCurrentOwner()) {
                              openCallAnalysisPage(context, request);
                            }
                          },
                    child: const Text('이 대화 피드백 요청하기'),
                  ),
                ],
              ],
              const SizedBox(height: AppSizes.lg),
              const Text('음성 인식으로 남긴 텍스트라 실제 말한 내용과 다를 수 있어요.'),
              const SizedBox(height: AppSizes.md),
              if (transcript.isEmpty) const Text('저장된 발화가 없어요.'),
              ...transcript.map((turn) => Padding(
                    padding: const EdgeInsets.only(bottom: AppSizes.md),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(turn['role'] == 'user' ? '나' : '상대',
                            style: Theme.of(context).textTheme.labelMedium),
                        const SizedBox(height: AppSizes.xs),
                        Text(turn['text']!),
                      ],
                    ),
                  )),
            ],
          );
        },
      ),
    );
  }
}
