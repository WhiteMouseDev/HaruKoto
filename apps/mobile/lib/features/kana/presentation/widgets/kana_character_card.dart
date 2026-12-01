import 'package:flutter/material.dart';
import 'package:lucide_icons/lucide_icons.dart';
import '../../../../core/constants/colors.dart';
import '../../../../core/constants/sizes.dart';
import '../../../../shared/widgets/tts_play_button.dart';
import '../../data/models/kana_character_model.dart';

enum KanaCounterpartStatus { loading, empty, failed }

class KanaCharacterCard extends StatelessWidget {
  final KanaCharacterModel character;
  final KanaCharacterModel? correspondingCharacter;
  final KanaCounterpartStatus counterpartStatus;

  const KanaCharacterCard({
    super.key,
    required this.character,
    this.correspondingCharacter,
    this.counterpartStatus = KanaCounterpartStatus.empty,
  });

  String get _statusLabel {
    if (character.progress?.mastered == true) return '마스터';
    if (character.progress != null) return '학습중';
    return '미학습';
  }

  Color _statusColor(ThemeData theme) {
    if (character.progress?.mastered == true) return theme.colorScheme.primary;
    if (character.progress != null) return AppColors.hkBlueLight;
    return theme.colorScheme.onSurface.withValues(alpha: 0.4);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(AppSizes.md),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Handle bar
            Container(
              width: 36,
              height: 4,
              margin: const EdgeInsets.only(bottom: 16),
              decoration: BoxDecoration(
                color: theme.colorScheme.onSurface.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(2),
              ),
            ),

            // Header
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '문자 상세',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: _statusColor(theme).withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    _statusLabel,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: _statusColor(theme),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSizes.lg),

            // Large character
            Container(
              width: 128,
              height: 128,
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(20),
              ),
              alignment: Alignment.center,
              child: Text(
                character.character,
                style: const TextStyle(
                  fontSize: 56,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            const SizedBox(height: AppSizes.md),

            // Romaji + TTS button
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  character.romaji,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(width: 8),
                TtsPlayButton(
                  text: character.character,
                  iconSize: 22,
                ),
              ],
            ),
            const SizedBox(height: 2),
            Text(
              '발음: ${character.pronunciation}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
              ),
            ),
            const SizedBox(height: AppSizes.md),

            _buildCounterpart(context, theme),
            const SizedBox(height: AppSizes.md),

            // Example word
            if (character.exampleWord != null) ...[
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHigh,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '예시 단어',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color:
                            theme.colorScheme.onSurface.withValues(alpha: 0.5),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Text(
                          character.exampleWord!,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        if (character.exampleReading != null) ...[
                          const SizedBox(width: 8),
                          Text(
                            character.exampleReading!,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurface
                                  .withValues(alpha: 0.5),
                            ),
                          ),
                        ],
                      ],
                    ),
                    if (character.exampleMeaning != null)
                      Text(
                        character.exampleMeaning!,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurface
                              .withValues(alpha: 0.5),
                        ),
                      ),
                  ],
                ),
              ),
            ],

            // Progress stats
            if (character.progress != null) ...[
              const SizedBox(height: AppSizes.md),
              Row(
                children: [
                  _statBox(theme, '정답', '${character.progress!.correctCount}'),
                  const SizedBox(width: 8),
                  _statBox(
                      theme, '오답', '${character.progress!.incorrectCount}'),
                  const SizedBox(width: 8),
                  _statBox(theme, '연속', '${character.progress!.streak}회'),
                ],
              ),
            ],
            const SizedBox(height: AppSizes.sm),
          ],
        ),
      ),
    );
  }

  Widget _buildCounterpart(BuildContext context, ThemeData theme) {
    final counterpart = correspondingCharacter;
    final otherScript = character.kanaType == 'HIRAGANA' ? '가타카나' : '히라가나';
    final detail = counterpart?.romaji ??
        switch (counterpartStatus) {
          KanaCounterpartStatus.loading => '불러오는 중',
          KanaCounterpartStatus.empty => '대응 문자 없음',
          KanaCounterpartStatus.failed => '불러오기 실패',
        };
    final muted = theme.colorScheme.onSurface.withValues(alpha: 0.5);
    final subtitleStyle =
        (theme.textTheme.labelSmall ?? const TextStyle(fontSize: 11)).copyWith(
      color: muted,
      fontWeight: MediaQuery.boldTextOf(context) ? FontWeight.bold : null,
    );
    // Reserve the longest status line so the centered panel doesn't resize.
    final statusPainter = TextPainter(
      text: TextSpan(text: '대응 문자 없음', style: subtitleStyle),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final statusWidth = statusPainter.width;
    statusPainter.dispose();
    const glyphStyle = TextStyle(fontSize: 24);

    return Container(
      key: const ValueKey('kana-counterpart-slot'),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Stack(
            alignment: Alignment.center,
            children: [
              // Size the glyph area even when there is no counterpart to show.
              ExcludeSemantics(
                child: Opacity(
                  opacity: 0,
                  child: Text(character.character, style: glyphStyle),
                ),
              ),
              Positioned.fill(
                child: Center(
                  child: counterpart == null
                      ? Icon(LucideIcons.bookOpen, size: 16, color: muted)
                      : Text(counterpart.character, style: glyphStyle),
                ),
              ),
            ],
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '대응 $otherScript',
                  style: theme.textTheme.bodySmall
                      ?.copyWith(fontWeight: FontWeight.w500),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                ConstrainedBox(
                  constraints: BoxConstraints(minWidth: statusWidth),
                  child: Semantics(
                    liveRegion: true,
                    child: Text(
                      detail,
                      style: subtitleStyle,
                      strutStyle: StrutStyle.fromTextStyle(
                        subtitleStyle,
                        forceStrutHeight: true,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _statBox(ThemeData theme, String label, String value) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Column(
          children: [
            Text(
              label,
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
              ),
            ),
            const SizedBox(height: 2),
            Text(
              value,
              style: theme.textTheme.bodySmall?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
