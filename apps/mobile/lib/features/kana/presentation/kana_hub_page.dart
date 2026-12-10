import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons/lucide_icons.dart';
import '../../../core/auth/current_account_provider.dart';
import '../../../core/constants/colors.dart';
import '../../../core/constants/sizes.dart';
import '../../../core/network/api_exception.dart';
import '../../../shared/widgets/app_error_retry.dart';
import '../../../shared/widgets/app_skeleton.dart';
import '../data/models/kana_progress_model.dart';
import '../providers/kana_provider.dart';
import 'widgets/kana_type_card.dart';

class KanaHubPage extends ConsumerStatefulWidget {
  const KanaHubPage({super.key});

  @override
  ConsumerState<KanaHubPage> createState() => _KanaHubPageState();
}

class _KanaHubPageState extends ConsumerState<KanaHubPage> {
  ({String owner, KanaProgressModel progress})? _snapshot;

  bool _isCurrent(String? owner) =>
      mounted &&
      owner != null &&
      ref.read(currentAccountIdProvider) == owner &&
      ref.read(currentAccountReaderProvider)() == owner;

  void _retry(String? owner) {
    if (_isCurrent(owner) && !ref.read(kanaProgressProvider).isLoading) {
      ref.invalidate(kanaProgressProvider);
    }
  }

  @override
  Widget build(BuildContext context) {
    final owner = ref.watch(currentAccountIdProvider);
    if (!_isCurrent(owner)) {
      _snapshot = null;
      return const Scaffold(
          body: SafeArea(
              child: Center(child: Text('계정을 확인한 뒤 가나 학습을 다시 열어 주세요.'))));
    }
    final progressAsync = ref.watch(kanaProgressProvider);
    final temporaryError = isTemporaryReadFailure(progressAsync.error);
    if (_snapshot?.owner != owner ||
        (progressAsync.hasError && !temporaryError)) {
      _snapshot = null;
    }
    final fresh = progressAsync.isLoading ? null : progressAsync.asData?.value;
    if (owner != null && fresh != null) {
      _snapshot = (owner: owner, progress: fresh);
    }
    final progressState =
        _snapshot == null ? progressAsync : AsyncData(_snapshot!.progress);
    final refreshFailed = temporaryError && !progressAsync.isLoading;
    final theme = Theme.of(context);

    return Scaffold(
      body: SafeArea(
        child: progressState.when(
          loading: () => const AppSkeleton(
            itemCount: 3,
            itemHeights: [28, 120, 120],
          ),
          error: (error, _) => AppErrorRetry(
            onRetry: () => _retry(owner),
          ),
          data: (progress) {
            return ListView(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSizes.md,
                vertical: AppSizes.md,
              ),
              children: [
                const SizedBox(height: AppSizes.sm),
                Stack(
                  alignment: AlignmentDirectional.centerEnd,
                  children: [
                    SizedBox(
                      width: double.infinity,
                      child: Padding(
                        padding: const EdgeInsetsDirectional.only(end: 40),
                        child: Text(
                          '가나 학습',
                          style: theme.textTheme.headlineSmall?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                    if (refreshFailed)
                      PositionedDirectional(
                        end: 0,
                        top: 0,
                        bottom: 0,
                        child: IconButton(
                          tooltip: '가나 학습 갱신 실패. 다시 불러오기',
                          padding: EdgeInsets.zero,
                          visualDensity: VisualDensity.compact,
                          onPressed: () => _retry(owner),
                          icon: const Icon(LucideIcons.rotateCw, size: 18),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: AppSizes.xs),
                Text(
                  '일본어의 기본! 히라가나와 가타카나를 배워보세요.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
                  ),
                ),
                const SizedBox(height: AppSizes.lg),

                // Hiragana card
                KanaTypeCard(
                  character: 'あ',
                  title: '히라가나 배우기',
                  subtitle:
                      '${progress.hiragana.learned}/${progress.hiragana.total}자 학습',
                  progressPct: progress.hiragana.pct,
                  onTap: () {
                    if (_isCurrent(owner)) {
                      context.push('/study/kana/hiragana');
                    }
                  },
                ),
                const SizedBox(height: AppSizes.md),

                // Katakana card
                KanaTypeCard(
                  character: 'ア',
                  title: '가타카나 배우기',
                  subtitle:
                      '${progress.katakana.learned}/${progress.katakana.total}자 학습',
                  progressPct: progress.katakana.pct,
                  onTap: () {
                    if (_isCurrent(owner)) {
                      context.push('/study/kana/katakana');
                    }
                  },
                ),
                const SizedBox(height: AppSizes.md),

                // 50-sound chart link
                Card(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(AppSizes.cardRadius),
                    onTap: () {
                      if (_isCurrent(owner)) {
                        context.push('/study/kana/chart');
                      }
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 16,
                      ),
                      child: Row(
                        children: [
                          Icon(
                            LucideIcons.grid,
                            size: 20,
                            color: theme.colorScheme.onSurface
                                .withValues(alpha: 0.5),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              '50음도 차트 보기',
                              style: theme.textTheme.bodyLarge?.copyWith(
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                          Icon(
                            LucideIcons.chevronRight,
                            size: 16,
                            color: theme.colorScheme.onSurface
                                .withValues(alpha: 0.4),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                // N5 lesson transition CTA
                Card(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(AppSizes.cardRadius),
                    onTap: () {
                      if (_isCurrent(owner)) {
                        context.go('/study');
                      }
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 16,
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            LucideIcons.bookOpen,
                            size: 20,
                            color: AppColors.primaryStrong,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'N5 레슨 시작하기',
                                  style: theme.textTheme.bodyLarge?.copyWith(
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.primaryStrong,
                                  ),
                                ),
                                Text(
                                  '가나를 배웠다면 단어와 문법을 시작해보세요',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: theme.colorScheme.onSurface
                                        .withValues(alpha: 0.5),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const Icon(
                            LucideIcons.arrowRight,
                            size: 16,
                            color: AppColors.primaryStrong,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
