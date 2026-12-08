import 'package:flutter/material.dart';

import '../../../../shared/widgets/haru_button_styles.dart';

class TodayStudyStartButton extends StatelessWidget {
  final int totalCount;
  final String category;
  final String? label;
  final VoidCallback? onStart;

  const TodayStudyStartButton({
    super.key,
    required this.totalCount,
    required this.category,
    required this.onStart,
    this.label,
  });

  @override
  Widget build(BuildContext context) {
    final emptyLabel = category == 'GRAMMAR' ? '학습할 문법이 없습니다' : '학습할 단어가 없습니다';
    return SizedBox(
      width: double.infinity,
      child: FilledButton(
        style: HaruButtonStyles.primary(context, size: HaruButtonSize.regular),
        onPressed: onStart,
        child: label != null || totalCount <= 0
            ? Text(label ?? emptyLabel, textAlign: TextAlign.center)
            : _startLabel(),
      ),
    );
  }

  Widget _startLabel() {
    const action = '학습 시작';
    final count = '($totalCount문제)';
    final fullLabel = '$action $count';
    return LayoutBuilder(
      builder: (context, constraints) {
        final style = DefaultTextStyle.of(context).style;
        final painter = TextPainter(
          text: TextSpan(
            text: fullLabel,
            style: MediaQuery.boldTextOf(context)
                ? style.copyWith(fontWeight: FontWeight.bold)
                : style,
          ),
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
          locale: Localizations.maybeLocaleOf(context),
        )..layout();
        final fitsOnOneLine = painter.width <= constraints.maxWidth;
        painter.dispose();
        if (fitsOnOneLine) {
          return Text(fullLabel, textAlign: TextAlign.center);
        }

        return Semantics(
          label: fullLabel,
          excludeSemantics: true,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(action, textAlign: TextAlign.center),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(count, softWrap: false),
              ),
            ],
          ),
        );
      },
    );
  }
}
