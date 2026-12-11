import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'sound_haptic_settings.dart';

/// Ses ve titreşim ayarlarının kalıcılık soyutlaması.
abstract interface class SoundHapticSettingsRepository {
  Future<SoundHapticSettings> load();
  Future<void> saveSoundEnabled(bool enabled);
  Future<void> saveHapticsEnabled(bool enabled);
}

/// [SharedPreferences] tabanlı ses ve titreşim ayarları deposu.
class SharedPreferencesSoundHapticSettingsRepository
    implements SoundHapticSettingsRepository {
  static const String soundEnabledKey = 'settings.sound_enabled';
  static const String hapticsEnabledKey = 'settings.haptics_enabled';

  const SharedPreferencesSoundHapticSettingsRepository();

  @override
  Future<SoundHapticSettings> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return SoundHapticSettings(
        soundEnabled: prefs.getBool(soundEnabledKey) ?? true,
        hapticsEnabled: prefs.getBool(hapticsEnabledKey) ?? true,
      );
    } catch (_) {
      return const SoundHapticSettings();
    }
  }

  @override
  Future<void> saveSoundEnabled(bool enabled) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(soundEnabledKey, enabled);
    } catch (_) {
      // Kalıcılık hatası uygulama akışını bozmamalı.
    }
  }

  @override
  Future<void> saveHapticsEnabled(bool enabled) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(hapticsEnabledKey, enabled);
    } catch (_) {
      // Kalıcılık hatası uygulama akışını bozmamalı.
    }
  }
}

final soundHapticSettingsRepositoryProvider =
    Provider<SoundHapticSettingsRepository>((ref) {
  return const SharedPreferencesSoundHapticSettingsRepository();
});

/// Ses efektleri ve titreşim ayarlarını yöneten Riverpod Notifier.
///
/// İlk disk okuması tamamlanana kadar güvenli varsayılanları (`true`, `true`)
/// sunar; kullanıcı okuma bitmeden bir ayarı değiştirirse yükleme sonucu
/// kullanıcının seçimini ezmez.
class AudioSettingsNotifier extends Notifier<SoundHapticSettings> {
  bool _hasUserModifiedSound = false;
  bool _hasUserModifiedHaptics = false;

  @override
  SoundHapticSettings build() {
    unawaited(_loadInitial());
    return const SoundHapticSettings();
  }

  Future<void> _loadInitial() async {
    final repo = ref.read(soundHapticSettingsRepositoryProvider);
    final loaded = await repo.load();
    if (!ref.mounted) return;
    state = SoundHapticSettings(
      soundEnabled:
          _hasUserModifiedSound ? state.soundEnabled : loaded.soundEnabled,
      hapticsEnabled: _hasUserModifiedHaptics
          ? state.hapticsEnabled
          : loaded.hapticsEnabled,
    );
  }

  Future<void> setSoundEnabled(bool enabled) async {
    _hasUserModifiedSound = true;
    state = state.copyWith(soundEnabled: enabled);
    await ref
        .read(soundHapticSettingsRepositoryProvider)
        .saveSoundEnabled(enabled);
  }

  Future<void> setHapticsEnabled(bool enabled) async {
    _hasUserModifiedHaptics = true;
    state = state.copyWith(hapticsEnabled: enabled);
    await ref
        .read(soundHapticSettingsRepositoryProvider)
        .saveHapticsEnabled(enabled);
  }
}

final audioSettingsProvider =
    NotifierProvider<AudioSettingsNotifier, SoundHapticSettings>(
  AudioSettingsNotifier.new,
);
