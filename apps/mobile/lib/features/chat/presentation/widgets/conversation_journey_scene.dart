import 'package:flutter/material.dart';

import '../../../../shared/widgets/app_skeleton.dart';

class ConversationJourneyScene extends StatelessWidget {
  const ConversationJourneyScene({
    super.key,
    required this.episodeNumber,
    this.height = 112,
    this.alignment = Alignment.center,
  });

  final int episodeNumber;
  final double height;
  final Alignment alignment;

  static const hubHeight = 120.0;

  static AssetImage? imageForEpisode(int episodeNumber) =>
      switch (episodeNumber) {
        1 => const AssetImage(
            'assets/images/conversation/tokyo-airport-train-tickets.webp'),
        2 => const AssetImage(
            'assets/images/conversation/tokyo-hotel-luggage-drop.webp'),
        3 => const AssetImage(
            'assets/images/conversation/tokyo-cafe-takeout.webp'),
        _ => null,
      };

  @override
  Widget build(BuildContext context) {
    final image = imageForEpisode(episodeNumber);
    final colors = Theme.of(context).colorScheme;
    final fallback = ColoredBox(
      color: colors.brightness == Brightness.light
          ? const Color(0xFFFEF0F2)
          : colors.surfaceContainerHigh,
    );

    return SizedBox(
      width: double.infinity,
      height: height,
      child: image == null
          ? fallback
          : Image(
              image: image,
              fit: BoxFit.cover,
              alignment: alignment,
              excludeFromSemantics: true,
              frameBuilder: (_, child, frame, loadedSynchronously) =>
                  loadedSynchronously || frame != null
                      ? child
                      : const AppSkeletonBlock(radius: 0),
              errorBuilder: (_, __, ___) => fallback,
            ),
    );
  }
}
