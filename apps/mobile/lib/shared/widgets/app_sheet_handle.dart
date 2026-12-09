import 'package:flutter/material.dart';
import '../../core/constants/sizes.dart';

/// Standard drag handle for bottom sheets.
class AppSheetHandle extends StatelessWidget {
  const AppSheetHandle({super.key}) : _compact = false;

  const AppSheetHandle.compact({super.key}) : _compact = true;

  const AppSheetHandle.todayStudy({Key? key}) : this.compact(key: key);

  final bool _compact;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Center(
      child: Container(
        width: _compact ? 36 : AppSizes.handleWidth,
        height: _compact ? 3 : AppSizes.handleHeight,
        decoration: BoxDecoration(
          color: _compact && colors.brightness == Brightness.light
              ? const Color(0xFFC9C9CF)
              : colors.onSurface.withValues(alpha: 0.2),
          borderRadius: BorderRadius.circular(
            _compact ? 500 : AppSizes.handleHeight / 2,
          ),
        ),
      ),
    );
  }
}
