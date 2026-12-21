import 'package:flutter/material.dart';

import '../../core/providers/learning_text_size_provider.dart';

class LearningTextSizeScope extends InheritedWidget {
  const LearningTextSizeScope({
    super.key,
    required this.size,
    required super.child,
  });

  final LearningTextSize size;

  static TextScaler scalerOf(BuildContext context) {
    final scope =
        context.dependOnInheritedWidgetOfExactType<LearningTextSizeScope>();
    final system = MediaQuery.textScalerOf(context);
    return scope?.size.textScaler(system) ?? system;
  }

  @override
  bool updateShouldNotify(LearningTextSizeScope oldWidget) =>
      size != oldWidget.size;
}

/// Applies the learning preference to this content without scaling controls.
class LearningText extends StatelessWidget {
  const LearningText(
    this.data, {
    super.key,
    this.style,
    this.textAlign,
    this.maxLines,
    this.overflow,
    this.semanticsLabel,
  });

  final String data;
  final TextStyle? style;
  final TextAlign? textAlign;
  final int? maxLines;
  final TextOverflow? overflow;
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) {
    return Text(
      data,
      style: style,
      textAlign: textAlign,
      maxLines: maxLines,
      overflow: overflow,
      semanticsLabel: semanticsLabel,
      textScaler: LearningTextSizeScope.scalerOf(context),
    );
  }
}
