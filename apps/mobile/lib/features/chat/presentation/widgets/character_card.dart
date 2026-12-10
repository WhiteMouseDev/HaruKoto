import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons/lucide_icons.dart';
import '../../../../core/constants/colors.dart';
import '../../../../core/constants/sizes.dart';
import '../../../../core/services/haptic_service.dart';
import '../../../../core/constants/character_assets.dart';
import '../../data/models/character_model.dart';

class CharacterCardWidget extends StatelessWidget {
  static const double _avatarSize = 56;
  static const double _borderWidth = 1;
  static const double minimumHeight =
      _avatarSize + 2 * (AppSizes.md + _borderWidth);

  final CharacterListItem character;
  final int? callCount;
  final bool? isFavorite;
  final VoidCallback onTap;
  final VoidCallback? onToggleFavorite;

  const CharacterCardWidget({
    super.key,
    required this.character,
    required this.callCount,
    required this.isFavorite,
    required this.onTap,
    required this.onToggleFavorite,
  });

  String get _lockedMessage {
    final requiredLevel =
        int.tryParse(character.unlockCondition ?? '', radix: 10);
    return requiredLevel != null && requiredLevel > 0
        ? '레벨 $requiredLevel 이상 필요'
        : '아직 해금되지 않았어요';
  }

  Widget _buildAvatar() {
    final localPath = CharacterAssets.pathFor(character.nameRomaji);
    if (localPath != null) {
      return ClipOval(
        child: Image.asset(
          localPath,
          width: _avatarSize,
          height: _avatarSize,
          fit: BoxFit.cover,
        ),
      );
    }
    if (character.avatarUrl != null) {
      return ClipOval(
        child: CachedNetworkImage(
          imageUrl: character.avatarUrl!,
          width: _avatarSize,
          height: _avatarSize,
          fit: BoxFit.cover,
          errorWidget: (_, __, ___) => Text(
            character.avatarEmoji,
            style: const TextStyle(fontSize: 24),
          ),
        ),
      );
    }
    return Text(
      character.avatarEmoji,
      style: const TextStyle(fontSize: 24),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final unlocked = character.isUnlocked;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(AppSizes.cardRadius),
        onTap: unlocked
            ? () {
                HapticService().selection();
                onTap();
              }
            : null,
        child: Opacity(
          opacity: unlocked ? 1.0 : 0.6,
          child: Container(
            padding: const EdgeInsets.all(AppSizes.md),
            decoration: BoxDecoration(
              color: colorScheme.surface,
              borderRadius: BorderRadius.circular(AppSizes.cardRadius),
              border: Border.all(
                width: _borderWidth,
                color: colorScheme.outline.withValues(alpha: 0.1),
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.04),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Row(
              children: [
                // Avatar
                Container(
                  width: _avatarSize,
                  height: _avatarSize,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        colorScheme.primary.withValues(alpha: 0.15),
                        colorScheme.tertiary.withValues(alpha: 0.1),
                      ],
                    ),
                  ),
                  child: Center(
                    child: !unlocked
                        ? Icon(LucideIcons.lock,
                            size: 20,
                            color: colorScheme.onSurface.withValues(alpha: 0.5))
                        : _buildAvatar(),
                  ),
                ),
                const SizedBox(width: AppSizes.md),

                // Info
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 4,
                        runSpacing: 2,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            character.name,
                            style: theme.textTheme.titleSmall
                                ?.copyWith(fontWeight: FontWeight.w600),
                          ),
                          Text(
                            '(${character.nameJa})',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color:
                                  colorScheme.onSurface.withValues(alpha: 0.5),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        character.description,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurface.withValues(alpha: 0.6),
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        unlocked
                            ? '${character.speechStyle} · ${character.targetLevel} · ${callCount == null ? '통화 —' : '$callCount회 통화'}'
                            : _lockedMessage,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: colorScheme.onSurface.withValues(alpha: 0.5),
                        ),
                      ),
                    ],
                  ),
                ),

                // Favorite + Call
                if (unlocked) ...[
                  Tooltip(
                      message: isFavorite == null ? '즐겨찾기 상태 확인 필요' : '즐겨찾기 변경',
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: onToggleFavorite == null
                            ? null
                            : () {
                                HapticService().selection();
                                onToggleFavorite!();
                              },
                        child: Padding(
                          padding: const EdgeInsets.all(8),
                          child: Icon(
                            LucideIcons.heart,
                            size: 18,
                            color: isFavorite == true
                                ? AppColors.hkRed(theme.brightness)
                                : colorScheme.onSurface.withValues(alpha: 0.4),
                          ),
                        ),
                      )),
                  const SizedBox(width: 4),
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: AppColors.callAccent.withValues(alpha: 0.15),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(LucideIcons.phone,
                        size: 16, color: AppColors.callAccent),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
