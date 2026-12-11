import 'dart:ui';

import 'package:app/core/audio/feedback_service.dart';
import 'package:app/core/audio/sound_haptic_settings.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeSoundPoolPlayer implements SoundPoolPlayer {
  final List<String> playedAssets = [];
  final List<double> playedVolumes = [];
  final List<int> playedReleaseDelays = [];
  final List<String> preloadedAssets = [];
  bool throwOnPlay = false;
  bool throwOnceOnPlay = false;
  bool throwOnPreload = false;
  bool disposed = false;

  @override
  bool isAssetPreloaded(String assetPath) =>
      preloadedAssets.contains(assetPath);

  @override
  Future<void> playAsset(
    String assetPath, {
    double volume = 1.0,
    int releaseDelayMs = 1200,
  }) async {
    if (throwOnceOnPlay) {
      throwOnceOnPlay = false;
      throw Exception('Transient play error: $assetPath');
    }
    if (throwOnPlay) {
      throw Exception('Missing asset: $assetPath');
    }
    playedAssets.add(assetPath);
    playedVolumes.add(volume);
    playedReleaseDelays.add(releaseDelayMs);
  }

  @override
  Future<void> preloadAsset(String assetPath) async {
    if (throwOnPreload) {
      throw Exception('Missing preload asset: $assetPath');
    }
    preloadedAssets.add(assetPath);
  }

  @override
  Future<void> dispose() async {
    disposed = true;
  }
}

class _FakeHapticDriver implements HapticDriver {
  final List<HapticPattern> triggeredPatterns = [];

  @override
  Future<void> trigger(HapticPattern pattern) async {
    triggeredPatterns.add(pattern);
  }
}

class _FakeLifecycleChecker implements AppLifecycleChecker {
  @override
  bool isForeground;
  bool disposed = false;

  _FakeLifecycleChecker({this.isForeground = true});

  @override
  void dispose() {
    disposed = true;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('AudioHapticFeedbackService', () {
    late SoundHapticSettings settings;
    late _FakeSoundPoolPlayer soundPlayer;
    late _FakeHapticDriver hapticDriver;
    late _FakeLifecycleChecker lifecycle;
    late DateTime currentTime;
    late AudioHapticFeedbackService service;

    setUp(() {
      settings = const SoundHapticSettings(
        soundEnabled: true,
        hapticsEnabled: true,
      );
      soundPlayer = _FakeSoundPoolPlayer();
      hapticDriver = _FakeHapticDriver();
      lifecycle = _FakeLifecycleChecker(isForeground: true);
      currentTime = DateTime(2026, 1, 1, 12, 0, 0);

      service = AudioHapticFeedbackService(
        readSettings: () => settings,
        soundPlayer: soundPlayer,
        hapticDriver: hapticDriver,
        lifecycleChecker: lifecycle,
        now: () => currentTime,
        preloadStepDelay: Duration.zero,
      );
    });

    tearDown(() {
      service.dispose();
    });

    test('ayarlar açıkken hem ses hem titreşim tetikler ve volume/releaseDelayMs iletir',
        () async {
      await service.play(GameSoundEvent.correct);

      expect(soundPlayer.playedAssets, ['sounds/correct.mp3']);
      expect(soundPlayer.playedVolumes, [0.9]);
      expect(soundPlayer.playedReleaseDelays, [1000]);
      expect(hapticDriver.triggeredPatterns, [HapticPattern.lightImpact]);
    });

    test('kFeedbackEventConfigs her olay için geçerli volume (0-1) ve releaseDelayMs içerir',
        () {
      for (final event in GameSoundEvent.values) {
        final cfg = kFeedbackEventConfigs[event];
        expect(cfg, isNotNull, reason: '$event yapılandırması eksik');
        expect(cfg!.volume, inInclusiveRange(0.0, 1.0));
        expect(cfg.releaseDelayMs, greaterThanOrEqualTo(450));
      }
    });

    test('soundEnabled false iken ses çalmaz, titreşim çalışır', () async {
      settings = const SoundHapticSettings(
        soundEnabled: false,
        hapticsEnabled: true,
      );

      await service.play(GameSoundEvent.wrong);

      expect(soundPlayer.playedAssets, isEmpty);
      expect(hapticDriver.triggeredPatterns, [HapticPattern.mediumImpact]);
    });

    test('hapticsEnabled false iken titreşim tetiklenmez, ses çalar',
        () async {
      settings = const SoundHapticSettings(
        soundEnabled: true,
        hapticsEnabled: false,
      );

      await service.play(GameSoundEvent.wrong);

      expect(soundPlayer.playedAssets, ['sounds/wrong.mp3']);
      expect(hapticDriver.triggeredPatterns, isEmpty);
    });

    test('her iki ayar da kapalıyken hiçbir şey tetiklenmez', () async {
      settings = const SoundHapticSettings(
        soundEnabled: false,
        hapticsEnabled: false,
      );

      await service.play(GameSoundEvent.tap);

      expect(soundPlayer.playedAssets, isEmpty);
      expect(hapticDriver.triggeredPatterns, isEmpty);
    });

    test('playHapticOnly yalnızca titreşimi tetikler', () async {
      await service.playHapticOnly(GameSoundEvent.toggle);

      expect(soundPlayer.playedAssets, isEmpty);
      expect(hapticDriver.triggeredPatterns, [HapticPattern.selectionClick]);
    });

    test('aynı sesi art arda 25 kez çalmada her çağrı oynatıcıya ulaşır',
        () async {
      const count = 25;
      for (var i = 0; i < count; i++) {
        await service.play(GameSoundEvent.toggle);
        currentTime = currentTime.add(const Duration(milliseconds: 100));
      }

      expect(soundPlayer.playedAssets.length, count);
      expect(
        soundPlayer.playedAssets.every((p) => p == 'sounds/toggle.mp3'),
        isTrue,
      );
      expect(hapticDriver.triggeredPatterns.length, count);
    });

    test('bir çalma hatasından sonra sonraki çağrılar çalışmaya devam eder',
        () async {
      soundPlayer.throwOnceOnPlay = true;

      await service.play(GameSoundEvent.toggle);
      expect(soundPlayer.playedAssets, isEmpty);

      currentTime = currentTime.add(const Duration(milliseconds: 100));
      await service.play(GameSoundEvent.toggle);
      currentTime = currentTime.add(const Duration(milliseconds: 100));
      await service.play(GameSoundEvent.toggle);

      expect(soundPlayer.playedAssets, [
        'sounds/toggle.mp3',
        'sounds/toggle.mp3',
      ]);
    });

    test('throttle aralığı içindeki tekrar çağrıları yok sayar ve zamanla sıfırlanır',
        () async {
      // tap cooldown: 50 ms
      await service.play(GameSoundEvent.tap);
      currentTime = currentTime.add(const Duration(milliseconds: 30));
      await service.play(GameSoundEvent.tap);

      expect(soundPlayer.playedAssets.length, 1);
      expect(hapticDriver.triggeredPatterns.length, 1);

      // Toplam 60 ms geçmiş olsun (50 ms üstünde)
      currentTime = currentTime.add(const Duration(milliseconds: 30));
      await service.play(GameSoundEvent.tap);

      expect(soundPlayer.playedAssets.length, 2);
      expect(hapticDriver.triggeredPatterns.length, 2);
    });

    test('farklı olaylar birbirinden bağımsız throttle uygulanır', () async {
      await service.play(GameSoundEvent.tap);
      // Hemen 10 ms sonra farklı bir olay (correct) tetiklenir; engellenmemeli.
      currentTime = currentTime.add(const Duration(milliseconds: 10));
      await service.play(GameSoundEvent.correct);
      // Aynı olay (tap) 10 ms içinde tekrar gelirse engellenmeli.
      await service.play(GameSoundEvent.tap);

      expect(soundPlayer.playedAssets, [
        'sounds/tap.mp3',
        'sounds/correct.mp3',
      ]);
    });

    test('arka plandayken engeller, ön plana dönünce tekrar çalar', () async {
      final realLifecycle = WidgetsBindingLifecycleChecker();
      final lcService = AudioHapticFeedbackService(
        readSettings: () => settings,
        soundPlayer: soundPlayer,
        hapticDriver: hapticDriver,
        lifecycleChecker: realLifecycle,
        now: () => currentTime,
      );
      addTearDown(lcService.dispose);

      // Paused durumuna geç
      realLifecycle.didChangeAppLifecycleState(AppLifecycleState.paused);
      await lcService.play(GameSoundEvent.matchWin);
      expect(soundPlayer.playedAssets, isEmpty);
      expect(hapticDriver.triggeredPatterns, isEmpty);

      // Resumed durumuna dön
      realLifecycle.didChangeAppLifecycleState(AppLifecycleState.resumed);
      await lcService.play(GameSoundEvent.matchWin);
      expect(soundPlayer.playedAssets, ['sounds/match_win.mp3']);
      expect(hapticDriver.triggeredPatterns, [HapticPattern.heavyImpact]);
    });

    test('eksik veya bozuk asset çalınamadığında çökmez ve titreşim çalışır',
        () async {
      soundPlayer.throwOnPlay = true;

      await expectLater(service.play(GameSoundEvent.purchase), completes);
      expect(soundPlayer.playedAssets, isEmpty);
      expect(hapticDriver.triggeredPatterns, [HapticPattern.mediumImpact]);
    });

    test('eksik asset önyüklemesinde çökmez ve diğerlerini yüklemeye devam eder',
        () async {
      soundPlayer.throwOnPreload = true;
      await expectLater(service.preload(), completes);
    });

    test('preload tüm GameSoundEvent değerlerini öncelik sırasıyla önyükler',
        () async {
      await service.preload();

      expect(soundPlayer.preloadedAssets.take(4).toList(), [
        'sounds/tap.mp3',
        'sounds/correct.mp3',
        'sounds/wrong.mp3',
        'sounds/tick.mp3',
      ]);
      expect(
        soundPlayer.preloadedAssets.length,
        19,
      );
      expect(
        soundPlayer.preloadedAssets.length,
        GameSoundEvent.values.length,
      );
      expect(kFeedbackEventConfigs[GameSoundEvent.opponentFound]!.volume, 0.8);
      expect(
        kFeedbackEventConfigs[GameSoundEvent.opponentFound]!.releaseDelayMs,
        1800,
      );
      expect(kFeedbackEventConfigs[GameSoundEvent.roundStart]!.volume, 0.8);
      expect(
        kFeedbackEventConfigs[GameSoundEvent.roundStart]!.releaseDelayMs,
        1800,
      );
      for (final event in GameSoundEvent.values) {
        final assetPath = kFeedbackEventConfigs[event]!.soundAssetPath;
        expect(soundPlayer.preloadedAssets, contains(assetPath));
        expect(soundPlayer.isAssetPreloaded(assetPath), isTrue);
      }
    });

    test('ses kapalıyken de preload çalışır ama play ses çalmaz', () async {
      settings = const SoundHapticSettings(
        soundEnabled: false,
        hapticsEnabled: true,
      );

      await service.preload();
      expect(
        soundPlayer.preloadedAssets.length,
        19,
      );
      expect(
        soundPlayer.preloadedAssets.length,
        GameSoundEvent.values.length,
      );
      expect(kFeedbackEventConfigs[GameSoundEvent.opponentFound]!.volume, 0.8);
      expect(
        kFeedbackEventConfigs[GameSoundEvent.opponentFound]!.releaseDelayMs,
        1800,
      );
      expect(kFeedbackEventConfigs[GameSoundEvent.roundStart]!.volume, 0.8);
      expect(
        kFeedbackEventConfigs[GameSoundEvent.roundStart]!.releaseDelayMs,
        1800,
      );

      await service.play(GameSoundEvent.correct);
      expect(soundPlayer.playedAssets, isEmpty);
      expect(hapticDriver.triggeredPatterns, [HapticPattern.lightImpact]);
    });

    test('dispose çağrısı yaşam döngüsü ve ses oynatıcıyı temizler', () {
      service.dispose();

      expect(lifecycle.disposed, isTrue);
      expect(soundPlayer.disposed, isTrue);
    });
  });
}
