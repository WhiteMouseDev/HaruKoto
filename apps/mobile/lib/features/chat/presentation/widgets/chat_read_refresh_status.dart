import 'package:flutter/material.dart';

/// A reserved retry slot keeps verified content and its scroll extent stable.
class ChatReadRefreshStatus extends StatelessWidget {
  const ChatReadRefreshStatus({
    super.key,
    required this.failed,
    required this.label,
    required this.onRetry,
  });

  final bool failed;
  final String label;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Visibility(
        visible: failed,
        maintainSize: true,
        maintainState: true,
        maintainAnimation: true,
        child: TextButton(
          onPressed: failed ? onRetry : null,
          child: Text(label, textAlign: TextAlign.center),
        ),
      );
}
