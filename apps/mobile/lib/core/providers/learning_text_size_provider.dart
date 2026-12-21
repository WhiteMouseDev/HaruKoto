import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../settings/device_settings.dart';
import 'device_settings_provider.dart';

export '../settings/device_settings.dart' show LearningTextSize;

final learningTextSizeProvider = Provider<LearningTextSize>(
  (ref) => ref.watch(
    deviceSettingsProvider.select((settings) => settings.learningTextSize),
  ),
);
