import 'package:flutter/material.dart';

import '../../../../shared/widgets/app_skeleton.dart';

class LearnedWordsSummaryTile extends StatelessWidget {
  final String label;
  final int? value;
  final bool loading;
  final Color? valueColor;

  const LearnedWordsSummaryTile({
    super.key,
    required this.label,
    required this.value,
    required this.loading,
    this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          children: [
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
              ),
            ),
            Stack(
              alignment: Alignment.center,
              children: [
                Visibility(
                  visible: !loading,
                  maintainSize: true,
                  maintainAnimation: true,
                  maintainState: true,
                  child: Text(
                    value?.toString() ?? '—',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: valueColor,
                    ),
                  ),
                ),
                if (loading) const AppSkeletonBlock(width: 24, height: 12),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
