import 'package:app/core/audio/feedback_service.dart';
import 'package:app/core/audio/sound_haptic_settings.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeSoundPoolPlayer implements SoundPoolPlayer {
  final List<String> playedAssets = [];
  final List<String> preloadedAssets = [];
  bool throwOnPlay = false;
  bool throwOnPreload = false;
  bool disposed = false;

  @override
  Future<void> playAsset(String assetPath) async {
    if (throwOnPlay) {
      throw Exception('Missing asset: $assetPath');
    }
    playedAssets.add(assetPath);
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
      );
    });

    tearDown(() {
      service.dispose();
    });

    test('ayarlar açıkken hem ses hem titreşim tetikler', () async {
      await service.play(GameSoundEvent.correct);

      expect(soundPlayer.playedAssets, ['sounds/correct.mp3']);
      expect(hapticDriver.triggeredPatterns, [HapticPattern.lightImpact]);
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

    test('arka plandayken (isForeground == false) ses ve titreşim tetiklenmez',
        () async {
      lifecycle.isForeground = false;

      await service.play(GameSoundEvent.matchWin);

      expect(soundPlayer.playedAssets, isEmpty);
      expect(hapticDriver.triggeredPatterns, isEmpty);
    });

    test('throttle aralığı içindeki tekrar çağrıları yok sayar', () async {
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

    test('preload sık kullanılan tüm olayları önyükler', () async {
      await service.preload();

      expect(soundPlayer.preloadedAssets, [
        'sounds/tap.mp3',
        'sounds/correct.mp3',
        'sounds/wrong.mp3',
        'sounds/tick.mp3',
      ]);
    });

    test('dispose çağrısı yaşam döngüsü ve ses oynatıcıyı temizler', () {
      service.dispose();

      expect(lifecycle.disposed, isTrue);
      expect(soundPlayer.disposed, isTrue);
    });
  });
}
