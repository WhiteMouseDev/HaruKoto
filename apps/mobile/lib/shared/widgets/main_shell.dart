import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/providers/study_clock_provider.dart';
import '../../features/home/providers/study_activity_refresh_provider.dart';
import '../../features/study/providers/quiz_progress_refresh_provider.dart';
import 'bottom_nav.dart';
import 'offline_banner.dart';

class MainShell extends ConsumerStatefulWidget {
  final StatefulNavigationShell navigationShell;

  const MainShell({super.key, required this.navigationShell});

  /// Capture the shell action before opening a route on the root Navigator.
  static ValueChanged<int>? tabSelectorOf(BuildContext context) =>
      context.findAncestorStateOfType<_MainShellState>()?._selectTab;

  @override
  ConsumerState<MainShell> createState() => _MainShellState();
}

class _MainShellState extends ConsumerState<MainShell>
    with WidgetsBindingObserver {
  static const _minimumBackgroundDuration = Duration(minutes: 1);

  DateTime? _backgroundedAt;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _selectTab(int index) {
    if (!mounted) return;
    final navigationShell = widget.navigationShell;
    navigationShell.goBranch(
      index,
      initialLocation: index == navigationShell.currentIndex,
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused) {
      _backgroundedAt ??= ref.read(studyClockProvider)();
      return;
    }
    if (state != AppLifecycleState.resumed) return;

    final backgroundedAt = _backgroundedAt;
    _backgroundedAt = null;
    // The date timer may have fired while the app was hidden.
    final previousDate = backgroundedAt == null
        ? ref.read(studyDateProvider)
        : studyDateInKorea(backgroundedAt);
    ref.read(studyDateProvider.notifier).refresh();
    final studyDateChanged = ref.read(studyDateProvider) != previousDate;
    final wasAwayLongEnough = backgroundedAt != null &&
        ref.read(studyClockProvider)().difference(backgroundedAt) >=
            _minimumBackgroundDuration;
    if (studyDateChanged || wasAwayLongEnough) {
      ref.read(quizProgressRefreshProvider).refresh();
      ref.read(studyActivityRefreshProvider).refresh();
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(studyDateProvider);
    final navigationShell = widget.navigationShell;
    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          navigationShell,
          const Positioned(
            top: 4,
            left: 12,
            right: 12,
            child: SafeArea(
              bottom: false,
              child: Center(heightFactor: 1, child: OfflineBanner()),
            ),
          ),
        ],
      ),
      bottomNavigationBar: BottomNav(
        currentIndex: navigationShell.currentIndex,
        onTap: _selectTab,
      ),
      extendBody: true,
    );
  }
}
