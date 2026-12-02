import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../../../core/constants/colors.dart';
import '../../../../core/constants/sizes.dart';
import '../../../../core/network/api_exception.dart';
import '../../../../core/theme/haru_typography.dart';
import '../../../../shared/widgets/app_card.dart';
import '../../../../shared/widgets/app_sheet_handle.dart';
import '../../../../shared/widgets/haru_button_styles.dart';
import '../../../study/presentation/wordbook_page.dart';
import '../../providers/conversation_expression_service.dart';

class ExpressionPracticeCard extends ConsumerStatefulWidget {
  const ExpressionPracticeCard(
      {super.key, required this.expression, required this.meaning});

  final String expression;
  final String meaning;

  @override
  ConsumerState<ExpressionPracticeCard> createState() =>
      _ExpressionPracticeCardState();
}

class _ExpressionPracticeCardState
    extends ConsumerState<ExpressionPracticeCard> {
  bool _recalling = false;
  bool _saving = false;
  bool _saved = false;

  Future<void> _openRecall() async {
    if (_recalling) return;
    final expression = widget.expression;
    final meaning = widget.meaning;
    setState(() => _recalling = true);

    ModalRoute<void>? route;
    try {
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (sheetContext) {
          route = ModalRoute.of<void>(sheetContext);
          return _RecallSheet(expression: expression, meaning: meaning);
        },
      );
      // A pop result arrives before the sheet and its scrim finish closing.
      await route?.completed;
    } finally {
      if (mounted) setState(() => _recalling = false);
    }
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      final inserted =
          await ref.read(conversationExpressionServiceProvider).save(
                expression: widget.expression,
                meaning: widget.meaning,
              );
      if (!mounted) return;
      setState(() => _saved = true);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(inserted ? '단어장에 표현을 저장했어요' : '이미 단어장에 있는 표현이에요'),
      ));
    } catch (error) {
      if (!mounted) return;
      final exception = error is ApiException
          ? error
          : error is DioException
              ? ApiException.fromDioException(error)
              : const ApiException(message: '표현을 저장하지 못했어요. 다시 시도해 주세요.');
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(exception.userMessage)));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final light = theme.brightness == Brightness.light;
    final colors = theme.colorScheme;
    final foreground = light ? AppColors.redesignForeground : colors.onSurface;
    final buttonStyle = OutlinedButton.styleFrom(
      minimumSize: const Size(0, AppSizes.buttonHeight),
      tapTargetSize: MaterialTapTargetSize.padded,
      visualDensity: VisualDensity.standard,
      backgroundColor: colors.surface,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSizes.gap,
        vertical: AppSizes.sm,
      ),
      side:
          BorderSide(color: light ? AppColors.redesignOutline : colors.outline),
      shape: const StadiumBorder(),
      textStyle: HaruTypography.krRegularButton,
    );

    return AppCard.compactSurface(
      darkSurface: colors.surfaceContainerHigh,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '기억할 표현 하나',
            style: HaruTypography.krTitle3.copyWith(color: foreground),
          ),
          const SizedBox(height: AppSizes.gap),
          Opacity(
            opacity: _recalling ? 0 : 1,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.expression,
                  style: _japaneseExpressionStyle.copyWith(color: foreground),
                ),
                if (widget.meaning.isNotEmpty) ...[
                  const SizedBox(height: AppSizes.xs),
                  Text(
                    widget.meaning,
                    style: HaruTypography.krBody3.copyWith(
                      color: light
                          ? AppColors.redesignMutedForeground
                          : colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: AppSizes.md),
          OutlinedButton.icon(
            onPressed: _recalling ? null : _openRecall,
            style: buttonStyle.copyWith(
              foregroundColor: WidgetStateProperty.resolveWith(
                (states) =>
                    states.contains(WidgetState.disabled) ? null : foreground,
              ),
            ),
            icon: const Icon(LucideIcons.messageSquare, size: AppSizes.iconSm),
            label: const Text('혼자 다시 말해보기', textAlign: TextAlign.center),
          ),
          const SizedBox(height: AppSizes.sm),
          OutlinedButton.icon(
            onPressed: _saving || _saved ? null : _save,
            style: buttonStyle,
            icon: Icon(
              _saved ? LucideIcons.check : LucideIcons.bookmark,
              size: AppSizes.iconSm,
            ),
            label: Text(
              _saving
                  ? '저장 중…'
                  : _saved
                      ? '저장된 표현'
                      : '단어장에 표현 저장',
              textAlign: TextAlign.center,
            ),
          ),
          if (_saved)
            TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const WordbookPage()),
              ),
              child: const Text('단어장에서 보기'),
            ),
        ],
      ),
    );
  }
}

final _japaneseExpressionStyle = HaruTypography.jpBody3.copyWith(
  fontSize: 20,
  fontWeight: FontWeight.w600,
  letterSpacing: -0.5,
);

class _RecallSheet extends StatefulWidget {
  const _RecallSheet({required this.expression, required this.meaning});
  final String expression;
  final String meaning;

  @override
  State<_RecallSheet> createState() => _RecallSheetState();
}

class _RecallSheetState extends State<_RecallSheet> {
  bool _revealed = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          AppSizes.pageHorizontal,
          AppSizes.sm,
          AppSizes.pageHorizontal,
          AppSizes.md,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            const AppSheetHandle(),
            const SizedBox(height: AppSizes.lg),
            Text(
              '표현을 보지 않고 말해볼까요?',
              style: HaruTypography.krTitle3.copyWith(color: colors.onSurface),
            ),
            const SizedBox(height: AppSizes.md),
            Text(
              widget.meaning.isEmpty ? '방금 본 표현을 떠올려 말해보세요.' : widget.meaning,
              style: HaruTypography.krTitle2.copyWith(color: colors.onSurface),
            ),
            const SizedBox(height: AppSizes.md),
            AppCard.compactSurface(
              darkSurface: colors.surfaceContainerHigh,
              child: Text(
                _revealed ? widget.expression : '일본어 표현 가림',
                textAlign: TextAlign.center,
                style: _revealed
                    ? _japaneseExpressionStyle.copyWith(color: colors.onSurface)
                    : HaruTypography.krBody3.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
              ),
            ),
            const SizedBox(height: AppSizes.md),
            FilledButton(
              onPressed: () => setState(() => _revealed = !_revealed),
              style: HaruButtonStyles.primary(context,
                  size: HaruButtonSize.regular),
              child: Text(_revealed ? '다시 가리고 연습' : '표현 펼쳐서 확인'),
            ),
            const SizedBox(height: AppSizes.sm),
            Text(
              '마이크를 켜거나 녹음하지 않아요. 표현을 펼쳐 스스로 확인하는 연습이에요.',
              textAlign: TextAlign.center,
              style: HaruTypography.krBody3.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('마치기'),
            ),
          ],
        ),
      ),
    );
  }
}
