import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../settings/device_settings.dart';
import '../settings/device_settings_repository.dart';
import 'shared_preferences_provider.dart';

final deviceSettingsRepositoryProvider = Provider<DeviceSettingsRepository>(
  (ref) {
    return DeviceSettingsRepository(
      sharedPreferences: ref.watch(sharedPreferencesProvider),
    );
  },
);

class DeviceSettingsNotifier extends Notifier<DeviceSettings> {
  Future<void> _pendingPreferenceWrite = Future<void>.value();

  DeviceSettingsRepository get _repository =>
      ref.read(deviceSettingsRepositoryProvider);

  @override
  DeviceSettings build() {
    return _repository.load();
  }

  Future<void> setThemeMode(ThemeMode themeMode) =>
      _enqueuePreferenceWrite(() async {
        if (state.themeMode == themeMode) return;
        await _repository.persistThemeMode(themeMode);
        if (!ref.mounted) return;
        state = state.copyWith(
          themePreference: AppThemePreference.fromThemeMode(themeMode),
        );
      });

  Future<void> setVocabularyQuizGradingMode(VocabularyQuizGradingMode mode) =>
      _enqueuePreferenceWrite(() async {
        if (state.vocabularyQuizGradingMode == mode) return;
        await _repository.persistVocabularyQuizGradingMode(mode);
        if (!ref.mounted) return;
        state = state.copyWith(vocabularyQuizGradingMode: mode);
      });

  Future<void> setLearningTextSize(LearningTextSize size) =>
      _enqueuePreferenceWrite(() async {
        if (state.learningTextSize == size) return;
        await _repository.persistLearningTextSize(size);
        if (!ref.mounted) return;
        state = state.copyWith(learningTextSize: size);
      });

  Future<void> _enqueuePreferenceWrite(Future<void> Function() persist) {
    final write = _pendingPreferenceWrite.then((_) async {
      if (!ref.mounted) return;
      await persist();
    });
    _pendingPreferenceWrite =
        write.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    return write;
  }

  Future<void> setSoundEnabled(bool enabled) async {
    state = state.copyWith(soundEnabled: enabled);
    await _repository.persistSoundEnabled(enabled);
  }

  Future<void> setHapticEnabled(bool enabled) async {
    state = state.copyWith(hapticEnabled: enabled);
    await _repository.persistHapticEnabled(enabled);
  }

  Future<void> setReminderEnabled(bool enabled) async {
    state = state.copyWith(reminderEnabled: enabled);
    await _repository.persistReminderEnabled(enabled);
  }

  Future<void> setReminderTime(int hour, int minute) async {
    state = state.copyWith(
      reminderHour: hour,
      reminderMinute: minute,
    );
    await _repository.persistReminderTime(hour, minute);
  }

  Future<void> setStreakDefenseEnabled(bool enabled) async {
    state = state.copyWith(streakDefenseEnabled: enabled);
    await _repository.persistStreakDefenseEnabled(enabled);
  }
}

final deviceSettingsProvider =
    NotifierProvider<DeviceSettingsNotifier, DeviceSettings>(
  DeviceSettingsNotifier.new,
);
