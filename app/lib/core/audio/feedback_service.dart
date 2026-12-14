import 'dart:async';
import 'dart:math' as math;

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:vibration/vibration.dart';

import 'sound_haptic_settings.dart';

/// Uygulama genelinde ses efekti ve titreşim tetikleyebilen olaylar.
enum GameSoundEvent {
  tap,
  toggle,
  correct,
  opponentCorrect,
  wrong,
  near,
  repeated,
  tick,
  opponentFound,
  roundStart,
  roundWin,
  roundLose,
  matchWin,
  matchLose,
  matchDraw,
  coin,
  energy,
  rewardClaim,
  purchase,
}

/// Desteklenen titreşim desenleri.
enum HapticPattern {
  none,
  selectionClick,
  lightImpact,
  mediumImpact,
  heavyImpact,
}

/// Bir olayın ses dosyası, ses seviyesi, iade gecikmesi, titreşim tipi ve
/// minimum tekrar aralığı tanımı.
@immutable
class FeedbackEventConfig {
  /// `audioplayers` [AssetSource] için `assets/` göreli yolu (`sounds/*.mp3`).
  final String soundAssetPath;
  final HapticPattern haptic;
  final Duration cooldown;

  /// Çalma ses seviyesi (`0.0` - `1.0`).
  final double volume;

  /// `AudioPool.start()` sonrası oynatıcının `stop()` ile havuza iade edilme süresi.
  final int releaseDelayMs;

  const FeedbackEventConfig({
    required this.soundAssetPath,
    required this.haptic,
    required this.cooldown,
    required this.volume,
    required this.releaseDelayMs,
  });
}

/// Tüm [GameSoundEvent] değerleri için merkezi ses, titreşim ve throttle tablosu.
const Map<GameSoundEvent, FeedbackEventConfig> kFeedbackEventConfigs = {
  GameSoundEvent.tap: FeedbackEventConfig(
    soundAssetPath: 'sounds/tap.mp3',
    haptic: HapticPattern.selectionClick,
    cooldown: Duration(milliseconds: 50),
    volume: 0.5,
    releaseDelayMs: 900,
  ),
  GameSoundEvent.toggle: FeedbackEventConfig(
    soundAssetPath: 'sounds/toggle.mp3',
    haptic: HapticPattern.selectionClick,
    cooldown: Duration(milliseconds: 60),
    volume: 0.5,
    releaseDelayMs: 450,
  ),
  GameSoundEvent.correct: FeedbackEventConfig(
    soundAssetPath: 'sounds/correct.mp3',
    haptic: HapticPattern.lightImpact,
    cooldown: Duration(milliseconds: 120),
    volume: 0.9,
    releaseDelayMs: 1000,
  ),
  GameSoundEvent.opponentCorrect: FeedbackEventConfig(
    soundAssetPath: 'sounds/opponent_correct.mp3',
    haptic: HapticPattern.none,
    cooldown: Duration(milliseconds: 150),
    volume: 0.4,
    releaseDelayMs: 900,
  ),
  GameSoundEvent.wrong: FeedbackEventConfig(
    soundAssetPath: 'sounds/wrong.mp3',
    haptic: HapticPattern.mediumImpact,
    cooldown: Duration(milliseconds: 120),
    volume: 0.8,
    releaseDelayMs: 900,
  ),
  GameSoundEvent.near: FeedbackEventConfig(
    soundAssetPath: 'sounds/near.mp3',
    haptic: HapticPattern.lightImpact,
    cooldown: Duration(milliseconds: 120),
    volume: 0.7,
    releaseDelayMs: 900,
  ),
  GameSoundEvent.repeated: FeedbackEventConfig(
    soundAssetPath: 'sounds/repeated.mp3',
    haptic: HapticPattern.lightImpact,
    cooldown: Duration(milliseconds: 120),
    volume: 0.6,
    releaseDelayMs: 900,
  ),
  GameSoundEvent.tick: FeedbackEventConfig(
    soundAssetPath: 'sounds/tick.mp3',
    haptic: HapticPattern.none,
    cooldown: Duration(milliseconds: 400),
    volume: 0.45,
    releaseDelayMs: 800,
  ),
  GameSoundEvent.opponentFound: FeedbackEventConfig(
    soundAssetPath: 'sounds/opponent_found.mp3',
    haptic: HapticPattern.mediumImpact,
    cooldown: Duration(milliseconds: 500),
    volume: 0.8,
    releaseDelayMs: 1800,
  ),
  GameSoundEvent.roundStart: FeedbackEventConfig(
    soundAssetPath: 'sounds/round_start.mp3',
    haptic: HapticPattern.lightImpact,
    cooldown: Duration(milliseconds: 150),
    volume: 0.8,
    releaseDelayMs: 1800,
  ),
  GameSoundEvent.roundWin: FeedbackEventConfig(
    soundAssetPath: 'sounds/round_win.mp3',
    haptic: HapticPattern.mediumImpact,
    cooldown: Duration(milliseconds: 150),
    volume: 0.9,
    releaseDelayMs: 1500,
  ),
  GameSoundEvent.roundLose: FeedbackEventConfig(
    soundAssetPath: 'sounds/round_lose.mp3',
    haptic: HapticPattern.lightImpact,
    cooldown: Duration(milliseconds: 150),
    volume: 0.7,
    releaseDelayMs: 1500,
  ),
  GameSoundEvent.matchWin: FeedbackEventConfig(
    soundAssetPath: 'sounds/match_win.mp3',
    haptic: HapticPattern.heavyImpact,
    cooldown: Duration(milliseconds: 150),
    volume: 1.0,
    releaseDelayMs: 2800,
  ),
  GameSoundEvent.matchLose: FeedbackEventConfig(
    soundAssetPath: 'sounds/match_lose.mp3',
    haptic: HapticPattern.mediumImpact,
    cooldown: Duration(milliseconds: 150),
    volume: 1.0,
    releaseDelayMs: 2500,
  ),
  GameSoundEvent.matchDraw: FeedbackEventConfig(
    soundAssetPath: 'sounds/match_draw.mp3',
    haptic: HapticPattern.lightImpact,
    cooldown: Duration(milliseconds: 150),
    volume: 1.0,
    releaseDelayMs: 2000,
  ),
  GameSoundEvent.coin: FeedbackEventConfig(
    soundAssetPath: 'sounds/coin.mp3',
    haptic: HapticPattern.selectionClick,
    cooldown: Duration(milliseconds: 80),
    volume: 0.8,
    releaseDelayMs: 1000,
  ),
  GameSoundEvent.energy: FeedbackEventConfig(
    soundAssetPath: 'sounds/energy.mp3',
    haptic: HapticPattern.selectionClick,
    cooldown: Duration(milliseconds: 80),
    volume: 0.7,
    releaseDelayMs: 1000,
  ),
  GameSoundEvent.rewardClaim: FeedbackEventConfig(
    soundAssetPath: 'sounds/reward_claim.mp3',
    haptic: HapticPattern.mediumImpact,
    cooldown: Duration(milliseconds: 150),
    volume: 0.9,
    releaseDelayMs: 1800,
  ),
  GameSoundEvent.purchase: FeedbackEventConfig(
    soundAssetPath: 'sounds/purchase.mp3',
    haptic: HapticPattern.mediumImpact,
    cooldown: Duration(milliseconds: 150),
    volume: 0.8,
    releaseDelayMs: 1300,
  ),
};

/// Uygulama açılışında öncelikle önyüklenecek yüksek öncelikli olaylar.
const List<GameSoundEvent> kPriorityPreloadSoundEvents = [
  GameSoundEvent.tap,
  GameSoundEvent.correct,
  GameSoundEvent.wrong,
  GameSoundEvent.tick,
];

/// Tüm ses olaylarının önyükleme sırası (önce 4 öncelikli, ardından kalanlar).
final List<GameSoundEvent> kAllPreloadSoundEvents = List.unmodifiable([
  ...kPriorityPreloadSoundEvents,
  ...GameSoundEvent.values
      .where((event) => !kPriorityPreloadSoundEvents.contains(event)),
]);

void _feedbackLog(String message) {
  if (kDebugMode) {
    debugPrint('[FEEDBACK] $message');
  }
}

/// Ses efektleri ve titreşim geri bildirimi için ana servis arayüzü.
abstract interface class FeedbackService {
  Future<void> play(GameSoundEvent event, {HapticPattern? hapticOverride});

  /// Yalnızca titreşimi tetikler (örn. ses kapalıyken veya yalnızca titreşim
  /// anahtarı açılırken).
  Future<void> playHapticOnly(GameSoundEvent event);

  Future<void> preload();

  void dispose();
}

/// Düşük gecikmeli ses oynatıcı havuzu soyutlaması (testlerde sahtelenebilir).
abstract interface class SoundPoolPlayer {
  bool isAssetPreloaded(String assetPath);
  Future<void> preloadAsset(String assetPath);
  Future<void> playAsset(
    String assetPath, {
    double volume = 1.0,
    int releaseDelayMs = 1200,
  });
  Future<void> dispose();
}

/// Platform titreşim soyutlaması (testlerde sahtelenebilir).
abstract interface class HapticDriver {
  Future<void> trigger(HapticPattern pattern);
}

/// Uygulamanın ön planda olup olmadığını bildiren yaşam döngüsü soyutlaması.
abstract interface class AppLifecycleChecker {
  bool get isForeground;
  void dispose();
}

/// Her ses asset'i için ayrı [AudioPool] yöneten düşük gecikmeli oynatıcı.
///
/// Android `SoundPoolPlayer` (`PlayerMode.lowLatency`) kullanıldığında oynatıcı
/// üzerinde `stop()` çağrılmadan `streamId` ve `playing` bayrağı sıfırlanmaz.
/// Bu sınıf her asset için [AudioPool] (`minPlayers: 1`, `maxPlayers: 3`) kurar
/// ve `pool.start()` sonrası kısa efekt tamamlanma penceresinin ardından dönen
/// `stop` fonksiyonunu çağırarak oynatıcıyı havuza geri kazandırır.
class AudioplayersSoundPoolPlayer implements SoundPoolPlayer {
  final int minPlayersPerSound;
  final int maxPlayersPerSound;
  final Duration autoReleaseDelay;

  final Map<String, AudioPool> _pools = {};
  final Map<String, Future<AudioPool>> _creatingPools = {};
  final Set<Timer> _pendingStopTimers = {};
  bool _disposed = false;
  bool _platformUnavailable = false;

  /// Kullanıcının arka plan müziğini kesmeyen ses odağı yapılandırması.
  static final AudioContext _audioContext = AudioContext(
    android: const AudioContextAndroid(
      isSpeakerphoneOn: false,
      stayAwake: false,
      contentType: AndroidContentType.sonification,
      usageType: AndroidUsageType.game,
      audioFocus: AndroidAudioFocus.none,
    ),
    iOS: AudioContextIOS(
      category: AVAudioSessionCategory.ambient,
    ),
  );

  AudioplayersSoundPoolPlayer({
    this.minPlayersPerSound = 1,
    this.maxPlayersPerSound = 3,
    this.autoReleaseDelay = const Duration(milliseconds: 1200),
  });

  Future<AudioPool> _getOrCreatePool(
    String assetPath, {
    required bool isPreload,
  }) async {
    await AudioPlayer.global.ensureInitialized();

    final existing = _pools[assetPath];
    if (existing != null) return existing;

    final inFlight = _creatingPools[assetPath];
    if (inFlight != null) return inFlight;

    final future = AudioPool.create(
      source: AssetSource(assetPath),
      minPlayers: minPlayersPerSound,
      maxPlayers: maxPlayersPerSound,
      playerMode: PlayerMode.lowLatency,
      audioContext: _audioContext,
    );
    _creatingPools[assetPath] = future;

    try {
      final pool = await future;
      if (_disposed) {
        await pool.dispose();
        throw StateError('SoundPoolPlayer disposed during pool creation');
      }
      _pools[assetPath] = pool;
      _feedbackLog(
        'pool_ready asset=$assetPath mode=${isPreload ? 'preloaded' : 'lazy'} '
        'activePools=${_pools.length}',
      );
      return pool;
    } finally {
      _creatingPools.remove(assetPath);
    }
  }

  Future<void> _invalidatePool(String assetPath) async {
    final pool = _pools.remove(assetPath);
    if (pool != null) {
      try {
        await pool.dispose();
      } catch (_) {}
    }
  }

  bool _hasServicesBinding() {
    try {
      final binding = ServicesBinding.instance;
      if (binding.runtimeType.toString().contains('TestWidgetsFlutterBinding')) {
        return false;
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  bool isAssetPreloaded(String assetPath) => _pools.containsKey(assetPath);

  @override
  Future<void> preloadAsset(String assetPath) async {
    if (_disposed || _platformUnavailable || !_hasServicesBinding()) return;
    try {
      await _getOrCreatePool(assetPath, isPreload: true);
    } on MissingPluginException {
      _platformUnavailable = true;
    }
  }

  @override
  Future<void> playAsset(
    String assetPath, {
    double volume = 1.0,
    int releaseDelayMs = 1200,
  }) async {
    if (_disposed || _platformUnavailable || !_hasServicesBinding()) return;
    final AudioPool pool;
    try {
      pool = await _getOrCreatePool(assetPath, isPreload: false);
    } on MissingPluginException {
      _platformUnavailable = true;
      return;
    }
    if (_disposed) return;

    final safeVolume = volume.clamp(0.0, 1.0).toDouble();
    final safeDelayMs = releaseDelayMs > 0 ? releaseDelayMs : 1200;

    _feedbackLog(
      'play_start asset=$assetPath volume=$safeVolume '
      'releaseDelayMs=$safeDelayMs activePools=${_pools.length}',
    );
    try {
      final stop = await pool.start(volume: safeVolume);
      if (_disposed) {
        await stop();
        return;
      }
      late final Timer timer;
      timer = Timer(Duration(milliseconds: safeDelayMs), () {
        _pendingStopTimers.remove(timer);
        if (!_disposed) {
          unawaited(stop().catchError((Object _) {}));
        }
      });
      _pendingStopTimers.add(timer);
    } catch (e) {
      // Hata alan havuzu temizle ki sonraki çağrı sıfırdan yeniden kurabilsin.
      await _invalidatePool(assetPath);
      rethrow;
    }
  }

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    for (final timer in _pendingStopTimers) {
      timer.cancel();
    }
    _pendingStopTimers.clear();

    final pools = _pools.values.toList();
    _pools.clear();
    _creatingPools.clear();
    for (final pool in pools) {
      try {
        await pool.dispose();
      } catch (_) {}
    }
  }
}

/// Flutter yerleşik [HapticFeedback] sürücüsü (iOS ve geri çekilme için).
class FlutterHapticDriver implements HapticDriver {
  const FlutterHapticDriver();

  @override
  Future<void> trigger(HapticPattern pattern) async {
    switch (pattern) {
      case HapticPattern.none:
        return;
      case HapticPattern.selectionClick:
        await HapticFeedback.selectionClick();
      case HapticPattern.lightImpact:
        await HapticFeedback.lightImpact();
      case HapticPattern.mediumImpact:
        await HapticFeedback.mediumImpact();
      case HapticPattern.heavyImpact:
        await HapticFeedback.heavyImpact();
    }
  }
}

/// Bir titreşim deseni için motor süresi (ms) ve şiddeti (1-255).
@immutable
class VibratorSpec {
  final int durationMs;
  final int amplitude;

  const VibratorSpec({
    required this.durationMs,
    required this.amplitude,
  });
}

/// `vibration` paketi için test edilebilir arka uç arayüzü.
abstract interface class VibratorBackend {
  Future<bool> hasVibrator();
  Future<bool> hasAmplitudeControl();
  Future<void> vibrate({required int duration, int amplitude = -1});
  Future<void> cancel();
}

/// `vibration` eklentisini çağıran üretim arka ucu.
class VibrationPluginBackend implements VibratorBackend {
  const VibrationPluginBackend();

  @override
  Future<bool> hasVibrator() => Vibration.hasVibrator();

  @override
  Future<bool> hasAmplitudeControl() => Vibration.hasAmplitudeControl();

  @override
  Future<void> vibrate({required int duration, int amplitude = -1}) {
    return Vibration.vibrate(duration: duration, amplitude: amplitude);
  }

  @override
  Future<void> cancel() => Vibration.cancel();
}

/// Android'de sistem dokunmatik geri bildirim ayarından bağımsız gerçek titreşim
/// motoru ([Vibration]) kullanan sürücü.
class VibratorHapticDriver implements HapticDriver {
  static const int maxDurationMs = 60;

  static const Map<HapticPattern, VibratorSpec> patternSpecs = {
    HapticPattern.selectionClick: VibratorSpec(durationMs: 20, amplitude: 135),
    HapticPattern.lightImpact: VibratorSpec(durationMs: 28, amplitude: 175),
    HapticPattern.mediumImpact: VibratorSpec(durationMs: 40, amplitude: 220),
    HapticPattern.heavyImpact: VibratorSpec(durationMs: 56, amplitude: 255),
  };

  final VibratorBackend _backend;
  final HapticDriver _fallbackDriver;

  bool? _hasVibrator;
  bool? _hasAmplitudeControl;
  Future<void>? _capabilityInitFuture;

  VibratorHapticDriver({
    VibratorBackend? backend,
    HapticDriver? fallbackDriver,
  })  : _backend = backend ?? const VibrationPluginBackend(),
        _fallbackDriver = fallbackDriver ?? const FlutterHapticDriver();

  Future<void> _ensureCapabilities() async {
    if (_hasVibrator != null) return;
    final existing = _capabilityInitFuture;
    if (existing != null) {
      await existing;
      return;
    }

    final future = () async {
      try {
        final hasVib = await _backend.hasVibrator();
        _hasVibrator = hasVib;
        if (hasVib) {
          _hasAmplitudeControl = await _backend.hasAmplitudeControl();
        } else {
          _hasAmplitudeControl = false;
        }
      } catch (e) {
        _hasVibrator = false;
        _hasAmplitudeControl = false;
        _feedbackLog('haptic_capability_error error=$e');
      }
    }();
    _capabilityInitFuture = future;
    await future;
    _capabilityInitFuture = null;
  }

  @override
  Future<void> trigger(HapticPattern pattern) async {
    if (pattern == HapticPattern.none) return;
    final spec = patternSpecs[pattern];
    if (spec == null) return;

    await _ensureCapabilities();

    if (_hasVibrator != true) {
      try {
        await _fallbackDriver.trigger(pattern);
      } catch (e) {
        _feedbackLog('haptic_fallback_error error=$e');
      }
      return;
    }

    final safeDuration = math.min(maxDurationMs, spec.durationMs);
    final amplitude =
        (_hasAmplitudeControl == true) ? spec.amplitude.clamp(1, 255) : -1;

    // Fire-and-forget: art arda çağrılarda önceki titreşimi iptal edip yenisini başlat.
    unawaited(
      _fireVibration(duration: safeDuration, amplitude: amplitude),
    );
  }

  Future<void> _fireVibration({
    required int duration,
    required int amplitude,
  }) async {
    try {
      await _backend.cancel();
      await _backend.vibrate(duration: duration, amplitude: amplitude);
    } catch (e) {
      _feedbackLog('haptic_vibrate_error error=$e');
    }
  }
}

/// Platforma göre uygun [HapticDriver] seçer: Android'de [VibratorHapticDriver],
/// iOS/diğer platformlarda ve widget test ortamında [FlutterHapticDriver].
HapticDriver createDefaultHapticDriver({bool? isAndroidOverride}) {
  if (isAndroidOverride != null) {
    return isAndroidOverride
        ? VibratorHapticDriver()
        : const FlutterHapticDriver();
  }
  try {
    if (ServicesBinding.instance.runtimeType
        .toString()
        .contains('TestWidgetsFlutterBinding')) {
      return const FlutterHapticDriver();
    }
  } catch (_) {}

  final isAndroid = !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  return isAndroid ? VibratorHapticDriver() : const FlutterHapticDriver();
}

/// [WidgetsBindingObserver] ile uygulamanın ön/arka plan durumunu izler.
class WidgetsBindingLifecycleChecker
    with WidgetsBindingObserver
    implements AppLifecycleChecker {
  bool _isForeground = true;
  bool _registered = false;

  WidgetsBindingLifecycleChecker() {
    try {
      final binding = WidgetsBinding.instance;
      binding.addObserver(this);
      _registered = true;
      final current = binding.lifecycleState;
      if (current != null) {
        _isForeground = current == AppLifecycleState.resumed;
      }
    } catch (_) {
      _isForeground = true;
    }
  }

  @override
  bool get isForeground => _isForeground;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _isForeground = state == AppLifecycleState.resumed;
  }

  @override
  void dispose() {
    if (_registered) {
      try {
        WidgetsBinding.instance.removeObserver(this);
      } catch (_) {}
      _registered = false;
    }
  }
}

/// Üretim ses ve titreşim servisi.
class AudioHapticFeedbackService implements FeedbackService {
  final SoundHapticSettings Function() _readSettings;
  final SoundPoolPlayer _soundPlayer;
  final HapticDriver _hapticDriver;
  final AppLifecycleChecker _lifecycleChecker;
  final DateTime Function() _now;
  final Duration _preloadStepDelay;

  final Map<GameSoundEvent, DateTime> _lastPlayedAt = {};
  final Set<GameSoundEvent> _loggedMissingAssets = {};
  final Set<GameSoundEvent> _firstPlayedEvents = {};
  Future<void>? _preloadFuture;
  Timer? _preloadStepTimer;
  Completer<void>? _preloadStepCompleter;
  bool _disposed = false;

  AudioHapticFeedbackService({
    required this._readSettings,
    SoundPoolPlayer? soundPlayer,
    HapticDriver? hapticDriver,
    AppLifecycleChecker? lifecycleChecker,
    DateTime Function()? now,
    this._preloadStepDelay = const Duration(milliseconds: 16),
  })  : _soundPlayer = soundPlayer ?? AudioplayersSoundPoolPlayer(),
        _hapticDriver = hapticDriver ?? createDefaultHapticDriver(),
        _lifecycleChecker =
            lifecycleChecker ?? WidgetsBindingLifecycleChecker(),
        _now = now ?? DateTime.now;

  @override
  Future<void> play(GameSoundEvent event, {HapticPattern? hapticOverride}) async {
    await _dispatch(
      event,
      includeSound: true,
      includeHaptic: true,
      hapticOverride: hapticOverride,
    );
  }

  @override
  Future<void> playHapticOnly(GameSoundEvent event) async {
    await _dispatch(event, includeSound: false, includeHaptic: true);
  }

  Future<void> _dispatch(
    GameSoundEvent event, {
    required bool includeSound,
    required bool includeHaptic,
    HapticPattern? hapticOverride,
  }) async {
    _feedbackLog('event=${event.name}');

    if (_disposed) {
      _feedbackLog('blocked event=${event.name} reason=disposed');
      return;
    }
    if (!_lifecycleChecker.isForeground) {
      _feedbackLog('blocked event=${event.name} reason=background');
      return;
    }

    final config = kFeedbackEventConfigs[event];
    if (config == null) return;

    final currentTime = _now();
    final lastTime = _lastPlayedAt[event];
    if (lastTime != null) {
      final elapsed = currentTime.difference(lastTime);
      if (elapsed < config.cooldown) {
        _feedbackLog(
          'blocked event=${event.name} reason=throttle '
          '(${elapsed.inMilliseconds}ms < ${config.cooldown.inMilliseconds}ms)',
        );
        return;
      }
    }
    _lastPlayedAt[event] = currentTime;

    final settings = _readSettings();

    final effectiveHaptic = hapticOverride ?? config.haptic;
    if (includeHaptic && effectiveHaptic != HapticPattern.none) {
      if (!settings.hapticsEnabled) {
        _feedbackLog('skipped event=${event.name} reason=haptics_disabled');
      } else {
        try {
          await _hapticDriver.trigger(effectiveHaptic);
        } catch (e) {
          _feedbackLog('haptic_error event=${event.name} error=$e');
        }
      }
    }

    if (includeSound) {
      if (!settings.soundEnabled) {
        _feedbackLog('skipped event=${event.name} reason=sound_disabled');
      } else {
        final bool wasPreloaded =
            _soundPlayer.isAssetPreloaded(config.soundAssetPath);
        final Stopwatch? sw = kDebugMode ? (Stopwatch()..start()) : null;
        try {
          await _soundPlayer.playAsset(
            config.soundAssetPath,
            volume: config.volume,
            releaseDelayMs: config.releaseDelayMs,
          );
          if (kDebugMode && _firstPlayedEvents.add(event)) {
            _feedbackLog(
              'first_play event=${event.name} preloaded=$wasPreloaded '
              'elapsedMs=${sw!.elapsedMilliseconds}',
            );
          }
          _feedbackLog(
            'play_ok event=${event.name} asset=${config.soundAssetPath}',
          );
        } catch (e) {
          if (_loggedMissingAssets.add(event)) {
            _feedbackLog(
              'play_error event=${event.name} asset=${config.soundAssetPath} '
              'error=$e',
            );
          }
        }
      }
    }
  }

  @override
  Future<void> preload() {
    if (_disposed) return Future.value();
    final existing = _preloadFuture;
    if (existing != null) return existing;

    final future = _runPreloadSequence().whenComplete(() {
      _preloadFuture = null;
    });
    _preloadFuture = future;
    return future;
  }

  Future<void> _runPreloadSequence() async {
    final Stopwatch? sw = kDebugMode ? (Stopwatch()..start()) : null;
    var loadedCount = 0;
    var failedCount = 0;

    for (final event in kAllPreloadSoundEvents) {
      if (_disposed) break;
      final config = kFeedbackEventConfigs[event];
      if (config == null) continue;
      try {
        await _soundPlayer.preloadAsset(config.soundAssetPath);
        loadedCount++;
      } catch (e) {
        failedCount++;
        if (_loggedMissingAssets.add(event)) {
          _feedbackLog(
            'preload_error event=${event.name} '
            'asset=${config.soundAssetPath} error=$e',
          );
        }
      }
      if (_disposed) break;
      await _waitPreloadStep();
    }

    if (kDebugMode && !_disposed) {
      _feedbackLog(
        'preload_complete loaded=$loadedCount failed=$failedCount '
        'elapsedMs=${sw!.elapsedMilliseconds}',
      );
    }
  }

  Future<void> _waitPreloadStep() async {
    if (_disposed || _preloadStepDelay <= Duration.zero) return;
    // TestWidgetsFlutterBinding ortamında (pumpAndSettle/postTest !timersPending
    // kontrolü) gereksiz asılı Timer bırakmamak için microtask ile ilerle.
    try {
      if (ServicesBinding.instance.runtimeType
          .toString()
          .contains('TestWidgetsFlutterBinding')) {
        await Future<void>.microtask(() {});
        return;
      }
    } catch (_) {
      return;
    }

    final completer = Completer<void>();
    _preloadStepCompleter = completer;
    _preloadStepTimer = Timer(_preloadStepDelay, () {
      _preloadStepTimer = null;
      _preloadStepCompleter = null;
      if (!completer.isCompleted) completer.complete();
    });
    await completer.future;
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _preloadStepTimer?.cancel();
    _preloadStepTimer = null;
    final stepCompleter = _preloadStepCompleter;
    _preloadStepCompleter = null;
    if (stepCompleter != null && !stepCompleter.isCompleted) {
      stepCompleter.complete();
    }
    _lifecycleChecker.dispose();
    unawaited(_soundPlayer.dispose());
  }
}

/// Testlerde veya platform kanalı olmayan ortamlarda kullanılabilen sessiz servis.
class NoopFeedbackService implements FeedbackService {
  const NoopFeedbackService();

  @override
  Future<void> play(GameSoundEvent event, {HapticPattern? hapticOverride}) async {}

  @override
  Future<void> playHapticOnly(GameSoundEvent event) async {}

  @override
  Future<void> preload() async {}

  @override
  void dispose() {}
}
