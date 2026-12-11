import 'package:app/core/audio/audio_settings_provider.dart';
import 'package:app/core/audio/feedback_provider.dart';
import 'package:app/core/audio/feedback_service.dart';
import 'package:app/core/strings/app_strings.dart';
import 'package:app/features/settings/presentation/settings_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _RecordingFeedbackService implements FeedbackService {
  final List<GameSoundEvent> played = [];
  final List<GameSoundEvent> hapticOnly = [];

  @override
  Future<void> play(GameSoundEvent event) async {
    played.add(event);
  }

  @override
  Future<void> playHapticOnly(GameSoundEvent event) async {
    hapticOnly.add(event);
  }

  @override
  Future<void> preload() async {}

  @override
  void dispose() {}
}

void main() {
  final testPackageInfo = PackageInfo(
    appName: 'KelimeVS',
    packageName: 'com.riestudio.kelimevs',
    version: '1.2.3',
    buildNumber: '45',
    buildSignature: '',
  );

  group('SettingsScreen Ses ve Titreşim Anahtarları', () {
    testWidgets('varsayılan olarak açık görünür ve metinler doğrudur',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      final fakeFeedback = _RecordingFeedbackService();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            packageInfoProvider.overrideWith((ref) async => testPackageInfo),
            feedbackServiceProvider.overrideWithValue(fakeFeedback),
          ],
          child: const MaterialApp(
            home: SettingsScreen(isDebug: false),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text(AppStrings.settingsSectionAudioHaptics), findsOneWidget);
      expect(find.text(AppStrings.settingsSoundEffectsTitle), findsOneWidget);
      expect(
        find.text(AppStrings.settingsSoundEffectsSubtitle),
        findsOneWidget,
      );
      expect(find.text(AppStrings.settingsHapticsTitle), findsOneWidget);
      expect(find.text(AppStrings.settingsHapticsSubtitle), findsOneWidget);

      final soundSwitch = tester.widget<Switch>(
        find.byKey(const Key('settings_sound_effects_switch')),
      );
      final hapticsSwitch = tester.widget<Switch>(
        find.byKey(const Key('settings_haptics_switch')),
      );
      expect(soundSwitch.value, isTrue);
      expect(hapticsSwitch.value, isTrue);
    });

    testWidgets(
        'kapatılırken geri bildirim çalmaz, açılırken uygun toggle geri bildirimi çalar ve kaydedilir',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      final fakeFeedback = _RecordingFeedbackService();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            packageInfoProvider.overrideWith((ref) async => testPackageInfo),
            feedbackServiceProvider.overrideWithValue(fakeFeedback),
          ],
          child: const MaterialApp(
            home: SettingsScreen(isDebug: false),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final soundSwitchFinder =
          find.byKey(const Key('settings_sound_effects_switch'));
      final hapticsSwitchFinder =
          find.byKey(const Key('settings_haptics_switch'));

      // Kapatma: ses/titreşim tetiklenmemeli.
      await tester.tap(soundSwitchFinder);
      await tester.pumpAndSettle();
      await tester.tap(hapticsSwitchFinder);
      await tester.pumpAndSettle();

      expect(fakeFeedback.played, isEmpty);
      expect(fakeFeedback.hapticOnly, isEmpty);

      final prefsAfterOff = await SharedPreferences.getInstance();
      expect(
        prefsAfterOff.getBool(
          SharedPreferencesSoundHapticSettingsRepository.soundEnabledKey,
        ),
        isFalse,
      );
      expect(
        prefsAfterOff.getBool(
          SharedPreferencesSoundHapticSettingsRepository.hapticsEnabledKey,
        ),
        isFalse,
      );

      // Tekrar açma: ses anahtarı -> play(toggle), titreşim anahtarı -> playHapticOnly(toggle)
      await tester.tap(soundSwitchFinder);
      await tester.pumpAndSettle();
      await tester.tap(hapticsSwitchFinder);
      await tester.pumpAndSettle();

      expect(fakeFeedback.played, [GameSoundEvent.toggle]);
      expect(fakeFeedback.hapticOnly, [GameSoundEvent.toggle]);

      final prefsAfterOn = await SharedPreferences.getInstance();
      expect(
        prefsAfterOn.getBool(
          SharedPreferencesSoundHapticSettingsRepository.soundEnabledKey,
        ),
        isTrue,
      );
      expect(
        prefsAfterOn.getBool(
          SharedPreferencesSoundHapticSettingsRepository.hapticsEnabledKey,
        ),
        isTrue,
      );
    });
  });
}
