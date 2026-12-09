import 'package:flutter/material.dart';

enum AppThemePreference {
  system,
  light,
  dark;

  ThemeMode get themeMode {
    switch (this) {
      case AppThemePreference.system:
        return ThemeMode.system;
      case AppThemePreference.light:
        return ThemeMode.light;
      case AppThemePreference.dark:
        return ThemeMode.dark;
    }
  }

  static AppThemePreference fromThemeMode(ThemeMode mode) {
    switch (mode) {
      case ThemeMode.system:
        return AppThemePreference.system;
      case ThemeMode.light:
        return AppThemePreference.light;
      case ThemeMode.dark:
        return AppThemePreference.dark;
    }
  }

  static AppThemePreference fromStorage(String? raw) {
    switch (raw) {
      case 'light':
        return AppThemePreference.light;
      case 'dark':
        return AppThemePreference.dark;
      case 'system':
        return AppThemePreference.system;
      default:
        return AppThemePreference.light;
    }
  }

  String toStorage() {
    switch (this) {
      case AppThemePreference.system:
        return 'system';
      case AppThemePreference.light:
        return 'light';
      case AppThemePreference.dark:
        return 'dark';
    }
  }
}

enum VocabularyQuizGradingMode { confirm, immediate }

class DeviceSettings {
  const DeviceSettings({
    this.themePreference = AppThemePreference.light,
    this.soundEnabled = true,
    this.hapticEnabled = true,
    this.vocabularyQuizGradingMode = VocabularyQuizGradingMode.confirm,
    this.reminderEnabled = true,
    this.reminderHour = 9,
    this.reminderMinute = 0,
    this.streakDefenseEnabled = true,
  });

  final AppThemePreference themePreference;
  final bool soundEnabled;
  final bool hapticEnabled;
  final VocabularyQuizGradingMode vocabularyQuizGradingMode;
  final bool reminderEnabled;
  final int reminderHour;
  final int reminderMinute;
  final bool streakDefenseEnabled;

  ThemeMode get themeMode => themePreference.themeMode;

  String get reminderTimeLabel {
    final period = reminderHour < 12 ? '오전' : '오후';
    final displayHour = reminderHour == 0
        ? 12
        : reminderHour > 12
            ? reminderHour - 12
            : reminderHour;
    return '$period $displayHour:${reminderMinute.toString().padLeft(2, '0')}';
  }

  DeviceSettings copyWith({
    AppThemePreference? themePreference,
    bool? soundEnabled,
    bool? hapticEnabled,
    VocabularyQuizGradingMode? vocabularyQuizGradingMode,
    bool? reminderEnabled,
    int? reminderHour,
    int? reminderMinute,
    bool? streakDefenseEnabled,
  }) {
    return DeviceSettings(
      themePreference: themePreference ?? this.themePreference,
      soundEnabled: soundEnabled ?? this.soundEnabled,
      hapticEnabled: hapticEnabled ?? this.hapticEnabled,
      vocabularyQuizGradingMode:
          vocabularyQuizGradingMode ?? this.vocabularyQuizGradingMode,
      reminderEnabled: reminderEnabled ?? this.reminderEnabled,
      reminderHour: reminderHour ?? this.reminderHour,
      reminderMinute: reminderMinute ?? this.reminderMinute,
      streakDefenseEnabled: streakDefenseEnabled ?? this.streakDefenseEnabled,
    );
  }
}
