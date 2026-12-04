import 'package:flutter/material.dart';

import '../../../../core/constants/colors.dart';
import '../../data/models/word_entry_model.dart';
import 'learned_words_summary_tile.dart';

class LearnedWordsOverview extends StatelessWidget {
  final LearnedWordsSummary? summary;
  final bool loading;

  const LearnedWordsOverview({
    super.key,
    required this.summary,
    required this.loading,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    final isPending = summary == null && loading;
    return Semantics(
      container: true,
      label: summary != null
          ? null
          : isPending
              ? '학습 요약을 불러오는 중'
              : '학습 요약을 불러오지 못했어요',
      liveRegion: summary == null,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(
          children: [
            LearnedWordsSummaryTile(
              label: '전체',
              value: summary?.totalLearned,
              loading: isPending,
            ),
            const SizedBox(width: 8),
            LearnedWordsSummaryTile(
              label: '마스터',
              value: summary?.mastered,
              loading: isPending,
              valueColor: theme.colorScheme.primary,
            ),
            const SizedBox(width: 8),
            LearnedWordsSummaryTile(
              label: '학습중',
              value: summary?.learning,
              loading: isPending,
              valueColor: AppColors.info(theme.brightness),
            ),
          ],
        ),
      ),
    );
  }
}
