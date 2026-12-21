import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/providers/learning_text_size_provider.dart';
import 'core/providers/theme_provider.dart';
import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';
import 'shared/widgets/learning_text.dart';

class HarukotoApp extends ConsumerWidget {
  const HarukotoApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(routerProvider);
    final themeMode = ref.watch(themeProvider);

    return MaterialApp.router(
      title: '하루코토',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: themeMode,
      routerConfig: router,
      builder: (context, child) => Consumer(
        child: child,
        builder: (context, ref, child) => LearningTextSizeScope(
          size: ref.watch(learningTextSizeProvider),
          child: child!,
        ),
      ),
    );
  }
}
