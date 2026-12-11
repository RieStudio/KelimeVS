import 'dart:async';

import 'package:app/core/audio/audio_settings_provider.dart';
import 'package:app/core/audio/sound_haptic_settings.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _DelayedFakeRepository implements SoundHapticSettingsRepository {
  final Completer<SoundHapticSettings> _loadCompleter = Completer();
  bool? lastSavedSound;
  bool? lastSavedHaptics;

  void completeLoad(SoundHapticSettings settings) {
    if (!_loadCompleter.isCompleted) {
      _loadCompleter.complete(settings);
    }
  }

  @override
  Future<SoundHapticSettings> load() => _loadCompleter.future;

  @override
  Future<void> saveHapticsEnabled(bool enabled) async {
    lastSavedHaptics = enabled;
  }

  @override
  Future<void> saveSoundEnabled(bool enabled) async {
    lastSavedSound = enabled;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('AudioSettingsNotifier & SharedPreferences persistence', () {
    test('varsayılan olarak soundEnabled ve hapticsEnabled true gelir', () {
      SharedPreferences.setMockInitialValues({});
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final settings = container.read(audioSettingsProvider);
      expect(settings.soundEnabled, isTrue);
      expect(settings.hapticsEnabled, isTrue);
    });

    test('SharedPreferences içindeki kayıtlı değerleri yükler', () async {
      SharedPreferences.setMockInitialValues({
        SharedPreferencesSoundHapticSettingsRepository.soundEnabledKey: false,
        SharedPreferencesSoundHapticSettingsRepository.hapticsEnabledKey: true,
      });

      final container = ProviderContainer();
      addTearDown(container.dispose);

      // İlk okuma tamamlanana kadar güvenli varsayılan (true) döner.
      expect(container.read(audioSettingsProvider).soundEnabled, isTrue);

      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);

      final loaded = container.read(audioSettingsProvider);
      expect(loaded.soundEnabled, isFalse);
      expect(loaded.hapticsEnabled, isTrue);
    });

    test('setSoundEnabled ve setHapticsEnabled değerleri kalıcı olarak kaydeder',
        () async {
      SharedPreferences.setMockInitialValues({});
      final container = ProviderContainer();
      addTearDown(container.dispose);

      await container.read(audioSettingsProvider.notifier).setSoundEnabled(false);
      await container
          .read(audioSettingsProvider.notifier)
          .setHapticsEnabled(false);

      final current = container.read(audioSettingsProvider);
      expect(current.soundEnabled, isFalse);
      expect(current.hapticsEnabled, isFalse);

      final prefs = await SharedPreferences.getInstance();
      expect(
        prefs.getBool(
          SharedPreferencesSoundHapticSettingsRepository.soundEnabledKey,
        ),
        isFalse,
      );
      expect(
        prefs.getBool(
          SharedPreferencesSoundHapticSettingsRepository.hapticsEnabledKey,
        ),
        isFalse,
      );
    });

    test('ilk okuma tamamlanmadan yapılan kullanıcı değişikliği ezilmez',
        () async {
      final repo = _DelayedFakeRepository();
      final container = ProviderContainer(
        overrides: [
          soundHapticSettingsRepositoryProvider.overrideWithValue(repo),
        ],
      );
      addTearDown(container.dispose);

      // Okuma bitmeden kullanıcı sesi kapatsın.
      await container.read(audioSettingsProvider.notifier).setSoundEnabled(false);

      // Diskten eski (true, false) değerleri gelsin.
      repo.completeLoad(
        const SoundHapticSettings(soundEnabled: true, hapticsEnabled: false),
      );
      await Future<void>.delayed(Duration.zero);

      final state = container.read(audioSettingsProvider);
      expect(state.soundEnabled, isFalse);
      expect(state.hapticsEnabled, isFalse);
      expect(repo.lastSavedSound, isFalse);
    });
  });
}
