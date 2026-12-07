import 'package:flutter/material.dart';

import '../../../../core/constants/colors.dart';
import '../../../../core/constants/sizes.dart';
import '../../../../core/theme/haru_typography.dart';
import '../../../../shared/widgets/app_sheet_handle.dart';
import '../../../../shared/widgets/haru_button_styles.dart';

Future<int?> showTodayStudyGoalPicker({
  required BuildContext context,
  required int currentGoal,
  required String title,
}) {
  final isLight = Theme.of(context).brightness == Brightness.light;
  return showModalBottomSheet<int>(
    context: context,
    useRootNavigator: true,
    useSafeArea: true,
    isScrollControlled: true,
    showDragHandle: false,
    backgroundColor: isLight ? AppColors.lightCard : null,
    shape: AppSizes.sheetShape,
    builder: (_) => _TodayStudyGoalPicker(
      currentGoal: currentGoal,
      title: title,
    ),
  );
}

class _TodayStudyGoalPicker extends StatefulWidget {
  const _TodayStudyGoalPicker({required this.currentGoal, required this.title});

  final int currentGoal;
  final String title;

  @override
  State<_TodayStudyGoalPicker> createState() => _TodayStudyGoalPickerState();
}

class _TodayStudyGoalPickerState extends State<_TodayStudyGoalPicker> {
  late int _selectedGoal = widget.currentGoal;
  late final _goals = {5, 10, 15, 20, 30, widget.currentGoal}.toList()..sort();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isLight = theme.brightness == Brightness.light;
    final foreground =
        isLight ? AppColors.redesignForeground : colors.onSurface;
    final selectedForeground = isLight ? AppColors.brandPink : colors.primary;
    final selectedBackground = isLight
        ? AppColors.redesignVocabulary.withValues(alpha: 0.15)
        : colors.primary.withValues(alpha: 0.08);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Flexible(
          child: SingleChildScrollView(
            primary: false,
            padding: const EdgeInsets.fromLTRB(
              AppSizes.pageHorizontal,
              AppSizes.pageHorizontal,
              AppSizes.pageHorizontal,
              0,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const AppSheetHandle.todayStudy(),
                const SizedBox(height: AppSizes.md),
                Semantics(
                  header: true,
                  child: Text(
                    widget.title,
                    textAlign: TextAlign.center,
                    style: HaruTypography.krTitle2.copyWith(color: foreground),
                  ),
                ),
                const SizedBox(height: AppSizes.md),
                for (final goal in _goals)
                  TextButton(
                    onPressed: () => setState(() => _selectedGoal = goal),
                    style: TextButton.styleFrom(
                      alignment: AlignmentDirectional.centerStart,
                      splashFactory: NoSplash.splashFactory,
                      minimumSize: const Size(0, AppSizes.buttonHeight),
                      visualDensity: VisualDensity.standard,
                      // Align the visible Pretendard glyphs to the Figma row.
                      padding: const EdgeInsets.fromLTRB(
                        AppSizes.md,
                        5.5,
                        AppSizes.md,
                        10.5,
                      ),
                      backgroundColor: goal == _selectedGoal
                          ? selectedBackground
                          : Colors.transparent,
                      foregroundColor: goal == _selectedGoal
                          ? selectedForeground
                          : foreground,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(AppSizes.gap),
                      ),
                      textStyle: HaruTypography.krCompactButton.copyWith(
                        height: 1.5,
                        fontWeight: goal == _selectedGoal
                            ? FontWeight.w500
                            : FontWeight.w400,
                      ),
                    ).copyWith(
                      overlayColor: HaruButtonStyles.pressOverlay(foreground),
                    ),
                    child: Semantics(
                      selected: goal == _selectedGoal,
                      inMutuallyExclusiveGroup: true,
                      child: Text('$goal개'),
                    ),
                  ),
              ],
            ),
          ),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(
            AppSizes.pageHorizontal,
            AppSizes.md,
            AppSizes.pageHorizontal,
            AppSizes.lg + MediaQuery.paddingOf(context).bottom,
          ),
          child: FilledButton(
            onPressed: () {
              if (ModalRoute.of(context)?.isCurrent ?? false) {
                Navigator.of(context).pop(_selectedGoal);
              }
            },
            style:
                HaruButtonStyles.primary(context, size: HaruButtonSize.regular),
            child: const Text('목표 저장', textAlign: TextAlign.center),
          ),
        ),
      ],
    );
  }
}
