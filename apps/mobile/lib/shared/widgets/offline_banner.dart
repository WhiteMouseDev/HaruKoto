import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/colors.dart';
import '../../core/network/connectivity_service.dart';

class OfflineBanner extends ConsumerStatefulWidget {
  const OfflineBanner({super.key});

  @override
  ConsumerState<OfflineBanner> createState() => _OfflineBannerState();
}

class _OfflineBannerState extends ConsumerState<OfflineBanner> {
  static const _displayDuration = Duration(seconds: 5);
  Timer? _dismissTimer;
  bool _visible = false;

  @override
  void initState() {
    super.initState();
    ref.listenManual(connectivityProvider, (previous, next) {
      final online = next.asData?.value;
      if (online == null || online == previous?.value) return;
      _dismissTimer?.cancel();
      setState(() => _visible = !online);
      if (!online) {
        _dismissTimer = Timer(_displayDuration, () {
          setState(() => _visible = false);
        });
      }
    }, fireImmediately: true);
  }

  @override
  void dispose() {
    _dismissTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_visible) return const SizedBox.shrink();
    return IgnorePointer(
      child: Semantics(
        liveRegion: true,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: AppColors.offlineBanner,
            borderRadius: BorderRadius.circular(8),
          ),
          child: const Text(
            '인터넷 연결이 없습니다',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Colors.white,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}
