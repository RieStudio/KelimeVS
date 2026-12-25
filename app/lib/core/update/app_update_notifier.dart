import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/match_request/application/presence_controller.dart';
import '../../features/match_request/presentation/global_match_request_overlay.dart';
import 'app_update_service.dart';
import 'root_route_tracker.dart';

/// Testlerde override edilebilen güncelleme servisi sağlayıcısı.
final appUpdateServiceProvider = Provider<AppUpdateService>((ref) {
  return PlayAppUpdateService();
});

/// Kök navigator rota derinliğini izleyen paylaşımlı gözlemci.
final rootRouteTrackerProvider = Provider<RootRouteTracker>((ref) {
  final tracker = RootRouteTracker();
  ref.onDispose(tracker.dispose);
  return tracker;
});

/// `busy -> idle` geçişinde yeniden doğrulama öncesi bekleme süresi.
final appUpdateIdleDebounceProvider = Provider<Duration>((ref) {
  return const Duration(seconds: 2);
});

/// Play immediate ekranı kapandıktan sonra gelen artçı `resumed` olaylarını
/// bastırma süresi (döngüyü önler).
final appUpdateResumedCooldownProvider = Provider<Duration>((ref) {
  return const Duration(seconds: 2);
});

/// Kök navigator'ı ilk rotaya döndüren yardımcı (testlerde override edilebilir).
final popToRootActionProvider = Provider<VoidCallback>((ref) {
  return () {
    rootNavigatorKey.currentState?.popUntil((route) => route.isFirst);
  };
});

/// Zaman sağlayıcısı (testlerde sahte saat verilebilir).
final appUpdateClockProvider = Provider<DateTime Function()>((ref) {
  return DateTime.now;
});

/// "Şimdi Güncelle" butonuna basıldığında dönen sonuç.
enum UpdateActionResult {
  ignored,
  unlocked,
  checkFailed,
  updated,
  denied,
  openedStore,
  storeOpenFailed,
}

/// Zorunlu güncelleme durumu (yalnızca bellekte tutulur, diske YAZILMAZ).
@immutable
class AppUpdateState {
  /// Engel ekranının (`ForceUpdateScreen`) aktif olup olmadığı.
  final bool isLocked;

  /// `checkForUpdate` isteğinin sürüp sürmediği.
  final bool isChecking;

  /// `performImmediateUpdate` akışının şu an açık olup olmadığı.
  final bool isImmediateFlowActive;

  /// Son denemede mağaza bağlantısı açılamadıysa `true`.
  final bool storeOpenFailed;

  const AppUpdateState({
    this.isLocked = false,
    this.isChecking = false,
    this.isImmediateFlowActive = false,
    this.storeOpenFailed = false,
  });

  AppUpdateState copyWith({
    bool? isLocked,
    bool? isChecking,
    bool? isImmediateFlowActive,
    bool? storeOpenFailed,
  }) {
    return AppUpdateState(
      isLocked: isLocked ?? this.isLocked,
      isChecking: isChecking ?? this.isChecking,
      isImmediateFlowActive:
          isImmediateFlowActive ?? this.isImmediateFlowActive,
      storeOpenFailed: storeOpenFailed ?? this.storeOpenFailed,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is AppUpdateState &&
        other.isLocked == isLocked &&
        other.isChecking == isChecking &&
        other.isImmediateFlowActive == isImmediateFlowActive &&
        other.storeOpenFailed == storeOpenFailed;
  }

  @override
  int get hashCode => Object.hash(
        isLocked,
        isChecking,
        isImmediateFlowActive,
        storeOpenFailed,
      );
}

/// Zorunlu Google Play immediate güncelleme akışını yöneten Notifier.
///
/// Kurallar:
/// 1. Play ekranı veya engel ekranı yalnızca `presence == idle` ve kök rota en
///    üstteyken başlar. `busy -> idle` geçişinde ~2 sn debounce uygulanır;
///    soğuk açılışta beklemeden kontrol edilir.
/// 2. Üstte açık rota/dialog/bottom sheet varken beklenir; kullanıcı ana ekrana
///    dönünce tetiklenir. `resumed` anında güncelleme zorunluysa ve `idle` ise
///    kök navigator'da `popUntil(isFirst)` çağrılıp engel ekranı gösterilir.
/// 3. Kilit kalıcı değildir ve diske yazılmaz. Her `resumed` ve "Şimdi Güncelle"
///    tıklamasında `checkForUpdate` yeniden çağrılır; `updateNotAvailable`
///    dönerse kilit kalkar, kilitliyken hata/timeout dönerse kilit korunur.
/// 4. Play ekranı açıkken ikinci kez `performImmediateUpdate` çağrılmaz ve
///    kapanıştaki artçı `resumed` olayı döngü yaratmaz.
class AppUpdateNotifier extends Notifier<AppUpdateState> {
  Timer? _idleDebounceTimer;
  DateTime? _ignoreResumedUntil;
  bool _pendingCheck = false;
  bool _pendingPrompt = false;
  bool _isDisposed = false;
  late RootRouteTracker _routeTracker;

  @override
  AppUpdateState build() {
    _idleDebounceTimer?.cancel();
    _idleDebounceTimer = null;
    _ignoreResumedUntil = null;
    _pendingCheck = false;
    _pendingPrompt = false;
    _isDisposed = false;

    _routeTracker = ref.watch(rootRouteTrackerProvider);
    _routeTracker.addListener(_onRouteChanged);

    ref.listen<UserPresenceState>(
      presenceControllerProvider,
      _onPresenceChanged,
    );

    ref.onDispose(() {
      _isDisposed = true;
      _idleDebounceTimer?.cancel();
      _idleDebounceTimer = null;
      _routeTracker.removeListener(_onRouteChanged);
    });

    return const AppUpdateState();
  }

  /// Soğuk açılışta beklemeden güncelleme kontrolü yapar.
  Future<void> checkOnColdStart() async {
    if (_isDisposed) return;
    final service = ref.read(appUpdateServiceProvider);
    if (!service.isSupportedPlatform) return;
    if (state.isChecking || state.isImmediateFlowActive) return;

    final presence = ref.read(presenceControllerProvider);
    if (presence != UserPresenceState.idle || !_routeTracker.isRootRouteTop) {
      _pendingCheck = true;
      return;
    }

    await _checkAndMaybeEngage(
      popToRootBeforeLock: false,
      triggerImmediate: true,
    );
  }

  /// Uygulama ön plana döndüğünde (`AppLifecycleState.resumed`) çağrılır.
  Future<void> onAppResumed() async {
    if (_isDisposed) return;
    final service = ref.read(appUpdateServiceProvider);
    if (!service.isSupportedPlatform) return;

    // Play ekranı zaten açıkken veya hemen kapandıktan sonraki artçı resumed olayını yoksay.
    if (state.isImmediateFlowActive) return;
    final now = ref.read(appUpdateClockProvider)();
    final ignoreUntil = _ignoreResumedUntil;
    if (ignoreUntil != null && now.isBefore(ignoreUntil)) return;

    if (state.isChecking) return;

    final presence = ref.read(presenceControllerProvider);
    await _checkAndMaybeEngage(
      popToRootBeforeLock: presence == UserPresenceState.idle,
      triggerImmediate: presence == UserPresenceState.idle,
      allowPromptWhileBusy: false,
    );
  }

  /// `ForceUpdateScreen` üzerindeki "Şimdi Güncelle" butonuna basıldığında çalışır.
  Future<UpdateActionResult> onUpdatePressed() async {
    if (_isDisposed) return UpdateActionResult.ignored;
    final service = ref.read(appUpdateServiceProvider);
    if (!service.isSupportedPlatform) {
      state = state.copyWith(isLocked: false, storeOpenFailed: false);
      return UpdateActionResult.unlocked;
    }
    if (state.isChecking || state.isImmediateFlowActive) {
      return UpdateActionResult.ignored;
    }

    state = state.copyWith(isChecking: true, storeOpenFailed: false);
    final UpdateCheckResult result;
    try {
      result = await service.checkForUpdate();
    } finally {
      if (!_isDisposed) {
        state = state.copyWith(isChecking: false);
      }
    }
    if (_isDisposed) return UpdateActionResult.ignored;

    switch (result) {
      case UpdateCheckResult.updateNotAvailable:
        _unlock();
        return UpdateActionResult.unlocked;

      case UpdateCheckResult.error:
        // Kilitliyken hata/timeout dönerse kilit korunur.
        return UpdateActionResult.checkFailed;

      case UpdateCheckResult.updateAvailable:
        final outcome = await _performImmediateUpdateGuarded();
        if (_isDisposed) return UpdateActionResult.ignored;
        switch (outcome) {
          case ImmediateUpdateOutcome.success:
            return UpdateActionResult.updated;
          case ImmediateUpdateOutcome.userDenied:
            return UpdateActionResult.denied;
          case ImmediateUpdateOutcome.failed:
            final opened = await service.openStorePage();
            if (!_isDisposed && !opened) {
              state = state.copyWith(storeOpenFailed: true);
            }
            return opened
                ? UpdateActionResult.openedStore
                : UpdateActionResult.storeOpenFailed;
        }
    }
  }

  void _onPresenceChanged(UserPresenceState? prev, UserPresenceState next) {
    if (_isDisposed) return;
    final service = ref.read(appUpdateServiceProvider);
    if (!service.isSupportedPlatform) return;

    if (next == UserPresenceState.busy) {
      _idleDebounceTimer?.cancel();
      _idleDebounceTimer = null;
      return;
    }

    if (prev == UserPresenceState.busy && next == UserPresenceState.idle) {
      _idleDebounceTimer?.cancel();
      final delay = ref.read(appUpdateIdleDebounceProvider);
      _idleDebounceTimer = Timer(delay, _onIdleDebounceElapsed);
    }
  }

  void _onIdleDebounceElapsed() {
    _idleDebounceTimer = null;
    if (_isDisposed) return;
    final service = ref.read(appUpdateServiceProvider);
    if (!service.isSupportedPlatform) return;
    if (state.isImmediateFlowActive || state.isChecking) return;

    final presence = ref.read(presenceControllerProvider);
    if (presence != UserPresenceState.idle || !_routeTracker.isRootRouteTop) {
      if (_pendingCheck || _pendingPrompt) {
        return;
      }
      _pendingCheck = true;
      return;
    }

    if (_pendingPrompt) {
      _pendingPrompt = false;
      _pendingCheck = false;
      _engageLock();
      unawaited(_performImmediateUpdateGuarded());
      return;
    }

    if (!state.isLocked) {
      _pendingCheck = false;
      unawaited(
        _checkAndMaybeEngage(
          popToRootBeforeLock: false,
          triggerImmediate: true,
        ),
      );
    }
  }

  void _onRouteChanged() {
    if (_isDisposed) return;
    final service = ref.read(appUpdateServiceProvider);
    if (!service.isSupportedPlatform) return;
    if (!_routeTracker.isRootRouteTop) return;
    if (state.isImmediateFlowActive || state.isChecking) return;
    // idle geçişi debounce süresi dolmadıysa timer'ı bekle.
    if (_idleDebounceTimer?.isActive == true) return;
    if (ref.read(presenceControllerProvider) != UserPresenceState.idle) return;

    if (_pendingPrompt) {
      _pendingPrompt = false;
      _pendingCheck = false;
      _engageLock();
      unawaited(_performImmediateUpdateGuarded());
      return;
    }

    if (_pendingCheck && !state.isLocked) {
      _pendingCheck = false;
      unawaited(
        _checkAndMaybeEngage(
          popToRootBeforeLock: false,
          triggerImmediate: true,
        ),
      );
    }
  }

  Future<void> _checkAndMaybeEngage({
    required bool popToRootBeforeLock,
    required bool triggerImmediate,
    bool allowPromptWhileBusy = false,
  }) async {
    final service = ref.read(appUpdateServiceProvider);
    state = state.copyWith(isChecking: true);
    final UpdateCheckResult result;
    try {
      result = await service.checkForUpdate();
    } finally {
      if (!_isDisposed) {
        state = state.copyWith(isChecking: false);
      }
    }
    if (_isDisposed) return;

    switch (result) {
      case UpdateCheckResult.updateNotAvailable:
        _unlock();
        return;

      case UpdateCheckResult.error:
        // Kilitli değilse fail-open; kilitliyse kilit korunur.
        return;

      case UpdateCheckResult.updateAvailable:
        final presence = ref.read(presenceControllerProvider);
        final canEngageNow = (popToRootBeforeLock &&
                presence == UserPresenceState.idle) ||
            (allowPromptWhileBusy ||
                (presence == UserPresenceState.idle &&
                    _routeTracker.isRootRouteTop));

        if (!canEngageNow) {
          _pendingPrompt = true;
          return;
        }

        _pendingPrompt = false;
        _pendingCheck = false;

        if (popToRootBeforeLock && !_routeTracker.isRootRouteTop) {
          ref.read(popToRootActionProvider)();
        }

        _engageLock();
        if (triggerImmediate) {
          await _performImmediateUpdateGuarded();
        }
        return;
    }
  }

  void _engageLock() {
    if (!state.isLocked) {
      state = state.copyWith(isLocked: true, storeOpenFailed: false);
    }
  }

  void _unlock() {
    _pendingCheck = false;
    _pendingPrompt = false;
    if (state.isLocked || state.storeOpenFailed) {
      state = state.copyWith(isLocked: false, storeOpenFailed: false);
    }
  }

  Future<ImmediateUpdateOutcome> _performImmediateUpdateGuarded() async {
    if (state.isImmediateFlowActive) {
      return ImmediateUpdateOutcome.failed;
    }
    final service = ref.read(appUpdateServiceProvider);
    state = state.copyWith(isImmediateFlowActive: true);
    try {
      return await service.performImmediateUpdate();
    } finally {
      if (!_isDisposed) {
        final cooldown = ref.read(appUpdateResumedCooldownProvider);
        _ignoreResumedUntil = ref.read(appUpdateClockProvider)().add(cooldown);
        state = state.copyWith(isImmediateFlowActive: false);
      }
    }
  }
}

final appUpdateProvider =
    NotifierProvider<AppUpdateNotifier, AppUpdateState>(
  AppUpdateNotifier.new,
);
