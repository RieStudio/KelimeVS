import 'dart:async';

import 'package:app/core/audio/audio_settings_provider.dart';
import 'package:app/core/audio/feedback_provider.dart';
import 'package:app/core/audio/feedback_service.dart';
import 'package:app/core/strings/app_strings.dart';
import 'package:app/features/profile/application/profile_notifier.dart';
import 'package:app/features/profile/data/profile_api_client.dart';
import 'package:app/features/settings/presentation/settings_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _RecordingFeedbackService implements FeedbackService {
  final List<GameSoundEvent> played = [];

  @override
  Future<void> play(GameSoundEvent event, {HapticPattern? hapticOverride}) async {
    played.add(event);
  }

  @override
  Future<void> playHapticOnly(GameSoundEvent event) async {}

  @override
  Future<void> preload() async {}

  @override
  void dispose() {}
}

class _FakeSoundPoolPlayer implements SoundPoolPlayer {
  final List<String> playedAssets = [];

  @override
  bool isAssetPreloaded(String assetPath) => true;

  @override
  Future<void> playAsset(
    String assetPath, {
    double volume = 1.0,
    int releaseDelayMs = 1200,
  }) async {
    playedAssets.add(assetPath);
  }

  @override
  Future<void> preloadAsset(String assetPath) async {}

  @override
  Future<void> dispose() async {}
}

class _FakeHapticDriver implements HapticDriver {
  final List<HapticPattern> triggered = [];

  @override
  Future<void> trigger(HapticPattern pattern) async {
    triggered.add(pattern);
  }
}

class _FakeLifecycleChecker implements AppLifecycleChecker {
  @override
  bool get isForeground => true;

  @override
  void dispose() {}
}

class _DelayedProfileApiClient implements ProfileApiClient {
  Completer<bool> completer = Completer<bool>();

  @override
  Future<bool> updateAllowMatchRequests(bool allow) => completer.future;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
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
        '(c, d, e) ses ve titreşim switchleri: ses açarken çalar kapatırken çalmaz; titreşim ses açıkken çalar, açarken haptic üretir',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      final fakeSound = _FakeSoundPoolPlayer();
      final fakeHaptic = _FakeHapticDriver();
      var fakeNow = DateTime(2026, 1, 1, 12, 0, 0);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            packageInfoProvider.overrideWith((ref) async => testPackageInfo),
            feedbackServiceProvider.overrideWith((ref) {
              final service = AudioHapticFeedbackService(
                readSettings: () => ref.read(audioSettingsProvider),
                soundPlayer: fakeSound,
                hapticDriver: fakeHaptic,
                lifecycleChecker: _FakeLifecycleChecker(),
                now: () => fakeNow,
                preloadStepDelay: Duration.zero,
              );
              ref.onDispose(service.dispose);
              return service;
            }),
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

      // 1. Titreşimi kapat (ses açıkken): ses çalar, haptic ÇALMAZ.
      await tester.tap(hapticsSwitchFinder);
      await tester.pumpAndSettle();
      expect(fakeSound.playedAssets, ['sounds/toggle.mp3']);
      expect(fakeHaptic.triggered, isEmpty);

      // 2. Titreşimi aç (ses açıkken): hem ses hem hissedilir mediumImpact haptic çalar.
      fakeNow = fakeNow.add(const Duration(milliseconds: 100));
      await tester.tap(hapticsSwitchFinder);
      await tester.pumpAndSettle();
      expect(fakeSound.playedAssets, ['sounds/toggle.mp3', 'sounds/toggle.mp3']);
      expect(fakeHaptic.triggered, [HapticPattern.mediumImpact]);

      // 3. Sesi kapat: hiçbir ses ve haptic çalmaz.
      fakeNow = fakeNow.add(const Duration(milliseconds: 100));
      await tester.tap(soundSwitchFinder);
      await tester.pumpAndSettle();
      expect(fakeSound.playedAssets.length, 2);
      expect(fakeHaptic.triggered.length, 1);

      // 4. Ses kapalıyken titreşimi kapat ve tekrar aç: ses ÇALMAZ, açarken mediumImpact haptic çalar.
      fakeNow = fakeNow.add(const Duration(milliseconds: 100));
      await tester.tap(hapticsSwitchFinder);
      await tester.pumpAndSettle();
      expect(fakeSound.playedAssets.length, 2);
      expect(fakeHaptic.triggered.length, 1);

      fakeNow = fakeNow.add(const Duration(milliseconds: 100));
      await tester.tap(hapticsSwitchFinder);
      await tester.pumpAndSettle();
      expect(fakeSound.playedAssets.length, 2);
      expect(fakeHaptic.triggered, [
        HapticPattern.mediumImpact,
        HapticPattern.mediumImpact,
      ]);

      // 5. Sesi tekrar aç: ses ve selectionClick haptic çalar.
      fakeNow = fakeNow.add(const Duration(milliseconds: 100));
      await tester.tap(soundSwitchFinder);
      await tester.pumpAndSettle();
      expect(fakeSound.playedAssets.length, 3);
      expect(fakeHaptic.triggered, [
        HapticPattern.mediumImpact,
        HapticPattern.mediumImpact,
        HapticPattern.selectionClick,
      ]);
    });

    testWidgets(
        '(a, b) maç istekleri switchi API beklenirken hemen toggle çalar, başarı/hatada ikinci ses çalmaz',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      final fakeFeedback = _RecordingFeedbackService();
      final delayedApi = _DelayedProfileApiClient();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            packageInfoProvider.overrideWith((ref) async => testPackageInfo),
            feedbackServiceProvider.overrideWithValue(fakeFeedback),
            profileApiClientProvider.overrideWithValue(delayedApi),
          ],
          child: const MaterialApp(
            home: SettingsScreen(isDebug: false),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final matchSwitchFinder =
          find.byKey(const Key('settings_allow_match_requests_switch'));

      // 1. Dokunma anında (API henüz dönmeden) toggle hemen çalmalı.
      await tester.tap(matchSwitchFinder);
      await tester.pump();
      expect(fakeFeedback.played, [GameSoundEvent.toggle]);

      // API başarıyla dönünce ikinci bir ses çalmamalı.
      delayedApi.completer.complete(true);
      await tester.pumpAndSettle();
      expect(fakeFeedback.played, [GameSoundEvent.toggle]);

      // 2. API hatasında ek ses çalmamalı.
      delayedApi.completer = Completer<bool>();
      await tester.tap(matchSwitchFinder);
      await tester.pump();
      expect(fakeFeedback.played, [GameSoundEvent.toggle, GameSoundEvent.toggle]);

      delayedApi.completer.complete(false);
      await tester.pumpAndSettle();
      expect(fakeFeedback.played.length, 2);
    });
  });
}
