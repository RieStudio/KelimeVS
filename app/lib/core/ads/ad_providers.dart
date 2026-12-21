import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/auth/application/auth_notifier.dart';
import '../../features/online/data/auth_token_provider.dart';
import '../../features/profile/application/profile_notifier.dart';
import '../../features/profile/application/public_profile_provider.dart';
import '../../features/store/application/store_notifier.dart';
import '../audio/feedback_provider.dart';
import '../audio/feedback_service.dart';
import '../config/ad_config.dart';
import '../legal/legal_consent_provider.dart';
import '../legal/legal_consent_state.dart';
import '../network/network_status_provider.dart';
import '../strings/app_strings.dart';
import 'ad_rewards_api_client.dart';
import 'ad_rewards_state.dart';
import 'ad_service.dart';
import 'ads_log.dart';
import 'pending_ad_claim_store.dart';

/// Testlerde override edilebilen reklam servisi sağlayıcısı.
final adServiceProvider = Provider<AdService>((ref) {
  return GoogleMobileAdsService(
    isOnline: () => ref.read(networkStatusProvider).status != NetworkStatus.offline,
  );
});

final adRewardsApiClientProvider = Provider<AdRewardsApiClient>((ref) {
  final onDeleted = ref.watch(accountDeletedHandlerProvider);
  return HttpAdRewardsApiClient(
    authTokenProvider: const FirebaseAuthTokenProvider(),
    onAccountDeleted: onDeleted,
  );
});

final pendingAdClaimStoreProvider = Provider<PendingAdClaimStore>((ref) {
  return const SharedPreferencesPendingAdClaimStore();
});

/// Reklam onay ve başlatma durumunu yöneten Riverpod Notifier.
class AdConsentNotifier extends Notifier<AdConsentState> {
  static const Duration _retryCooldown = Duration(seconds: 15);

  /// İlk kurulumda UMP hatası/timeout sonrası otomatik kurtarma aralıkları (sn).
  static const List<int> umpRetryDelaysSeconds = <int>[20, 60];

  final bool Function()? isAdsEnabledOverride;
  final DateTime Function() _now;
  bool _isInitializing = false;
  DateTime? _lastAttemptAt;
  Timer? _umpRetryTimer;
  int _umpRetryAttempt = 0;

  AdConsentNotifier({
    this.isAdsEnabledOverride,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  bool get _isAdsEnabled =>
      isAdsEnabledOverride != null ? isAdsEnabledOverride!() : AdConfig.isAdsEnabled;

  @override
  AdConsentState build() {
    ref.onDispose(() {
      _umpRetryTimer?.cancel();
      _umpRetryTimer = null;
    });
    return const AdConsentState();
  }

  /// Kill-switch kapalıysa veya reklam tercihi henüz seçilmediyse SDK'yı hiç çağırmaz.
  Future<void> initialize({bool force = false}) async {
    if (!_isAdsEnabled) {
      adsLog('AdConsentNotifier.initialize skipped: isAdsEnabled=false');
      return;
    }
    final legalConsent = ref.read(legalConsentProvider);
    if (!legalConsent.isAdPreferenceSelected) {
      adsLog('AdConsentNotifier.initialize skipped: adPreference=unset');
      return;
    }
    if (_isInitializing || state.isSdkInitialized) {
      adsLog(
        'AdConsentNotifier.initialize skipped: '
        'isInitializing=$_isInitializing isSdkInitialized=${state.isSdkInitialized}',
      );
      return;
    }
    final now = _now();
    if (!force &&
        _lastAttemptAt != null &&
        now.difference(_lastAttemptAt!) < _retryCooldown) {
      adsLog('AdConsentNotifier.initialize skipped: retry cooldown');
      return;
    }

    _umpRetryTimer?.cancel();
    _umpRetryTimer = null;
    _isInitializing = true;
    _lastAttemptAt = now;
    try {
      final service = ref.read(adServiceProvider);
      service.setAdPersonalizationPreference(legalConsent.adPreference);
      final result = await service.initialize();
      if (!ref.mounted) return;
      state = result;
      if (result.isSdkInitialized) {
        _umpRetryAttempt = 0;
        if (AdConfig.rewardedAdUnitId.isNotEmpty) {
          adsLog('AdConsentNotifier triggering preloadRewarded');
          unawaited(
            service.preloadRewarded(adUnitId: AdConfig.rewardedAdUnitId),
          );
        } else {
          adsLog(
            'AdConsentNotifier preloadRewarded skipped: rewardedIdEmpty=true',
          );
        }
      } else {
        adsLog(
          'AdConsentNotifier preloadRewarded skipped: isSdkInitialized=false',
        );
        if (!result.canRequestAds) {
          _scheduleUmpRetry();
        }
      }
    } finally {
      _isInitializing = false;
    }
  }

  void _scheduleUmpRetry() {
    if (!ref.mounted || !_isAdsEnabled || state.isSdkInitialized) return;
    if (_umpRetryAttempt >= umpRetryDelaysSeconds.length) {
      adsLog(
        'ump retry exhausted maxAttempts=${umpRetryDelaysSeconds.length}',
      );
      return;
    }
    final delaySec = umpRetryDelaysSeconds[_umpRetryAttempt];
    _umpRetryAttempt++;
    adsLog('ump retry scheduled attempt=$_umpRetryAttempt delaySec=$delaySec');
    _umpRetryTimer?.cancel();
    _umpRetryTimer = Timer(Duration(seconds: delaySec), () {
      _umpRetryTimer = null;
      if (!ref.mounted || state.isSdkInitialized || _isInitializing) return;
      if (ref.read(networkStatusProvider).status == NetworkStatus.offline) {
        return;
      }
      if (!ref.read(legalConsentProvider).isAdPreferenceSelected) return;
      unawaited(initialize(force: true));
    });
  }

  /// Reklam kişiselleştirme tercihi değiştiğinde önbellekteki reklamları
  /// temizler ve yeni tercihle yeniden yükler (SDK henüz başlamadıysa başlatır).
  Future<void> onAdPreferenceChanged(
    AdPersonalizationPreference preference,
  ) async {
    final service = ref.read(adServiceProvider);
    service.setAdPersonalizationPreference(preference);

    if (preference == AdPersonalizationPreference.unset) {
      await service.resetCachedAds();
      return;
    }

    if (!_isAdsEnabled) return;

    if (state.isSdkInitialized) {
      await service.resetCachedAds();
      if (state.canRequestAds && AdConfig.rewardedAdUnitId.isNotEmpty) {
        unawaited(
          service.preloadRewarded(adUnitId: AdConfig.rewardedAdUnitId),
        );
      }
    } else {
      await initialize(force: true);
    }
  }

  /// Ayarlar ekranından gizlilik seçenekleri formunu açar ve durumu günceller.
  Future<void> showPrivacyOptionsForm() async {
    if (!_isAdsEnabled) return;
    final nextStatus =
        await ref.read(adServiceProvider).showPrivacyOptionsForm();
    if (nextStatus != AdConsentPrivacyStatus.unknown) {
      state = state.copyWith(privacyOptionsStatus: nextStatus);
    }
  }
}

final adConsentProvider = NotifierProvider<AdConsentNotifier, AdConsentState>(
  AdConsentNotifier.new,
);

enum RewardedClaimOutcomeStatus {
  granted,
  pending,
  dismissed,
  notReady,
  energyFull,
  error,
}

@immutable
class RewardedClaimOutcome {
  final RewardedClaimOutcomeStatus status;
  final String message;
  final int coinsAdded;
  final int energyAdded;

  const RewardedClaimOutcome({
    required this.status,
    required this.message,
    this.coinsAdded = 0,
    this.energyAdded = 0,
  });
}

@immutable
class AdRewardControllerState {
  final bool isClaiming;
  final int? cooldownEndLocalMs;
  final Map<AdPlacement, int> placementCooldownEndLocalMs;

  const AdRewardControllerState({
    this.isClaiming = false,
    this.cooldownEndLocalMs,
    this.placementCooldownEndLocalMs = const {},
  });

  int? placementCooldownFor(AdPlacement placement) =>
      placementCooldownEndLocalMs[placement];

  AdRewardControllerState copyWith({
    bool? isClaiming,
    int? cooldownEndLocalMs,
    bool clearCooldownEndLocalMs = false,
    Map<AdPlacement, int>? placementCooldownEndLocalMs,
  }) {
    return AdRewardControllerState(
      isClaiming: isClaiming ?? this.isClaiming,
      cooldownEndLocalMs: clearCooldownEndLocalMs
          ? null
          : (cooldownEndLocalMs ?? this.cooldownEndLocalMs),
      placementCooldownEndLocalMs:
          placementCooldownEndLocalMs ?? this.placementCooldownEndLocalMs,
    );
  }
}

class AdRewardController extends Notifier<AdRewardControllerState> {
  bool _isRetryingPending = false;
  final bool Function()? isAdsEnabledOverride;
  final int Function() _nowMs;
  final Future<void> Function(Duration duration) _wait;
  int? _serverClockOffsetMs;
  int? _lastSyncedNextClaimAtMs;
  Map<AdPlacement, int?> _lastSyncedPlacementNextClaimAtMs = const {};

  AdRewardController({
    this.isAdsEnabledOverride,
    int Function()? nowMs,
    Future<void> Function(Duration duration)? wait,
  })  : _nowMs = nowMs ?? (() => DateTime.now().millisecondsSinceEpoch),
        _wait = wait ?? Future<void>.delayed;

  bool get _isAdsEnabled =>
      isAdsEnabledOverride != null ? isAdsEnabledOverride!() : AdConfig.isAdsEnabled;

  int Function() get nowMs => _nowMs;

  @override
  AdRewardControllerState build() {
    ref.listen<ProfileState>(profileProvider, (_, next) {
      _syncCooldownFromProfile(next);
    });
    final initialProfile = ref.read(profileProvider);
    _lastSyncedNextClaimAtMs = initialProfile.adRewards.nextClaimAtMs;
    final globalEnd = _computeCooldownEndFromServer(
      nextClaimAtMs: initialProfile.adRewards.nextClaimAtMs,
      serverNowMs: initialProfile.serverNowMs,
    );
    final placementEnds = _computePlacementCooldownsFromProfile(initialProfile);
    _lastSyncedPlacementNextClaimAtMs = {
      for (final p in AdPlacement.values)
        p: initialProfile.adRewards.placements?[p]?.nextClaimAtMs,
    };
    return AdRewardControllerState(
      cooldownEndLocalMs: globalEnd,
      placementCooldownEndLocalMs: placementEnds,
    );
  }

  Map<AdPlacement, int> _computePlacementCooldownsFromProfile(
    ProfileState profile,
  ) {
    final map = profile.adRewards.placements;
    if (map == null) return const {};
    final out = <AdPlacement, int>{};
    for (final entry in map.entries) {
      final end = _computeCooldownEndFromServer(
        nextClaimAtMs: entry.value.nextClaimAtMs,
        serverNowMs: profile.serverNowMs,
      );
      if (end != null) {
        out[entry.key] = end;
      }
    }
    return Map<AdPlacement, int>.unmodifiable(out);
  }

  int? _computeCooldownEndFromServer({
    required int? nextClaimAtMs,
    required int? serverNowMs,
  }) {
    final now = _nowMs();
    if (serverNowMs != null) {
      _serverClockOffsetMs = serverNowMs - now;
    }
    if (nextClaimAtMs == null) return null;
    final refServerNow = serverNowMs ?? (now + (_serverClockOffsetMs ?? 0));
    final remainingMs = math.max(0, nextClaimAtMs - refServerNow);
    return now + remainingMs;
  }

  void _syncCooldownFromProfile(ProfileState profile) {
    final nextClaimAtMs = profile.adRewards.nextClaimAtMs;
    int? nextGlobalEnd = state.cooldownEndLocalMs;
    bool clearGlobal = false;
    if (nextClaimAtMs == null) {
      _lastSyncedNextClaimAtMs = null;
      if (state.cooldownEndLocalMs != null) {
        clearGlobal = true;
        nextGlobalEnd = null;
      }
    } else if (nextClaimAtMs != _lastSyncedNextClaimAtMs ||
        (profile.serverNowMs != null && _serverClockOffsetMs == null)) {
      _lastSyncedNextClaimAtMs = nextClaimAtMs;
      nextGlobalEnd = _computeCooldownEndFromServer(
        nextClaimAtMs: nextClaimAtMs,
        serverNowMs: profile.serverNowMs,
      );
      clearGlobal = nextGlobalEnd == null;
    }

    final currentPlacements = profile.adRewards.placements;
    Map<AdPlacement, int>? nextPlacementEnds;
    bool placementsChanged = false;
    for (final p in AdPlacement.values) {
      if (_lastSyncedPlacementNextClaimAtMs[p] !=
          currentPlacements?[p]?.nextClaimAtMs) {
        placementsChanged = true;
        break;
      }
    }
    if (placementsChanged ||
        (profile.serverNowMs != null && _serverClockOffsetMs == null)) {
      _lastSyncedPlacementNextClaimAtMs = {
        for (final p in AdPlacement.values)
          p: currentPlacements?[p]?.nextClaimAtMs,
      };
      nextPlacementEnds = _computePlacementCooldownsFromProfile(profile);
    }

    if (clearGlobal ||
        nextGlobalEnd != state.cooldownEndLocalMs ||
        nextPlacementEnds != null) {
      state = state.copyWith(
        cooldownEndLocalMs: nextGlobalEnd,
        clearCooldownEndLocalMs: clearGlobal,
        placementCooldownEndLocalMs: nextPlacementEnds,
      );
    }
  }

  Future<void> preloadIfReady() async {
    if (!_isAdsEnabled) {
      adsLog('rewarded load skipped reason=disabled');
      return;
    }
    if (!ref.read(legalConsentProvider).isAdPreferenceSelected) {
      adsLog('rewarded load skipped reason=adPreferenceUnset');
      return;
    }
    final network = ref.read(networkStatusProvider).status;
    if (network == NetworkStatus.offline) {
      adsLog('rewarded load skipped reason=offline');
      return;
    }
    final consent = ref.read(adConsentProvider);
    if (!consent.isSdkInitialized) {
      adsLog('rewarded load skipped reason=sdkNotInitialized');
      return;
    }
    if (!consent.canRequestAds) {
      adsLog('rewarded load skipped reason=consent');
      return;
    }

    final service = ref.read(adServiceProvider);
    final status = service.rewardedStatusListenable.value;

    if (status == AdRewardedLoadStatus.idle ||
        status == AdRewardedLoadStatus.failed) {
      await service.preloadRewarded(adUnitId: AdConfig.rewardedAdUnitId);
    } else {
      adsLog('rewarded load skipped reason=status_${status.name}');
    }
  }

  /// Eski imza ile geriye dönük uyumluluk (`wall_energy` / `store_coins`).
  Future<RewardedClaimOutcome> watchAndClaim(String type) {
    final placement =
        type == 'energy' ? AdPlacement.wallEnergy : AdPlacement.storeCoins;
    return watchAndClaimPlacement(placement);
  }

  /// Yer (`placement`) bazlı tek birleşik ödüllü reklam akışı.
  Future<RewardedClaimOutcome> watchAndClaimPlacement(
    AdPlacement placement, {
    String? matchId,
    AdRewardKind? rewardKind,
    bool deferVisualReward = false,
  }) async {
    if (state.isClaiming) {
      adsLog('rewarded show skipped reason=claiming');
      return const RewardedClaimOutcome(
        status: RewardedClaimOutcomeStatus.notReady,
        message: AppStrings.adRewardLoading,
      );
    }
    final profile = ref.read(profileProvider);
    final adRewards = profile.adRewards;
    if (!_isAdsEnabled || !adRewards.enabled) {
      adsLog('rewarded show skipped reason=disabled');
      return const RewardedClaimOutcome(
        status: RewardedClaimOutcomeStatus.error,
        message: AppStrings.adRewardDisabledError,
      );
    }
    if (!ref.read(legalConsentProvider).isAdPreferenceSelected) {
      adsLog('rewarded show skipped reason=adPreferenceUnset');
      return const RewardedClaimOutcome(
        status: RewardedClaimOutcomeStatus.notReady,
        message: AppStrings.adRewardNotReady,
      );
    }

    if (!adRewards.isPlacementAware &&
        (placement == AdPlacement.winDouble ||
            placement == AdPlacement.lossBreath)) {
      return const RewardedClaimOutcome(
        status: RewardedClaimOutcomeStatus.error,
        message: AppStrings.adRewardGenericError,
      );
    }

    if (!adRewards.canClaimPlacement(placement)) {
      return const RewardedClaimOutcome(
        status: RewardedClaimOutcomeStatus.error,
        message: AppStrings.adRewardDailyLimitError,
      );
    }

    final cooldownEnd = math.max(
      state.cooldownEndLocalMs ?? 0,
      state.placementCooldownFor(placement) ?? 0,
    );
    final now = _nowMs();
    if (cooldownEnd > now) {
      final remSec = ((cooldownEnd - now) / 1000).ceil();
      return RewardedClaimOutcome(
        status: RewardedClaimOutcomeStatus.error,
        message: AppStrings.adRewardTooSoon(remSec),
      );
    }

    final wantsEnergy = placement == AdPlacement.wallEnergy ||
        (placement == AdPlacement.lossBreath &&
            rewardKind == AdRewardKind.energy);
    if (wantsEnergy && (profile.energy?.isFull ?? false)) {
      return const RewardedClaimOutcome(
        status: RewardedClaimOutcomeStatus.energyFull,
        message: AppStrings.adRewardEnergyFullError,
      );
    }

    final service = ref.read(adServiceProvider);
    if (service.rewardedStatusListenable.value != AdRewardedLoadStatus.ready) {
      adsLog(
        'rewarded show skipped reason=notReady '
        'status=${service.rewardedStatusListenable.value.name}',
      );
      unawaited(preloadIfReady());
      return const RewardedClaimOutcome(
        status: RewardedClaimOutcomeStatus.notReady,
        message: AppStrings.adRewardNotReady,
      );
    }

    final uid = ref.read(currentUserIdProvider);
    if (uid == null || uid.trim().isEmpty) {
      adsLog('rewarded show skipped reason=missingUid');
      return const RewardedClaimOutcome(
        status: RewardedClaimOutcomeStatus.error,
        message: AppStrings.adRewardGenericError,
      );
    }

    state = state.copyWith(isClaiming: true);
    try {
      final api = ref.read(adRewardsApiClientProvider);
      final pendingStore = ref.read(pendingAdClaimStoreProvider);

      // Yer bazlı SSV akışı: 1) /ads/start -> token
      final startResult = await api.startSession(
        placement: placement,
        matchId: matchId,
        rewardKind: rewardKind,
      );

      switch (startResult) {
        case AdStartSessionSuccess(:final token, :final expiresAtMs):
          final earned = await service.showRewarded(
            userId: uid.trim(),
            customData: token,
          );
          if (!earned) {
            return const RewardedClaimOutcome(
              status: RewardedClaimOutcomeStatus.dismissed,
              message: AppStrings.adRewardDismissed,
            );
          }

          await pendingStore.save(
            PendingAdClaim.token(
              token: token,
              placement: placement,
              rewardKind: rewardKind,
              expiresAtMs: expiresAtMs,
              createdAtMs: _nowMs(),
            ),
          );

          final claimResult = await _claimTokenWithRetries(
            api,
            token: token,
            rewardKind: rewardKind,
          );

          return await _handleClaimResult(
            claimResult,
            pendingStore,
            fallbackType:
                placement == AdPlacement.wallEnergy ? 'energy' : 'coins',
            fallbackPlacement: placement,
            fallbackRewardKind: rewardKind,
            deferVisualReward: deferVisualReward,
          );

        case AdStartSessionTooSoon(
            :final retryAfterSeconds,
            :final nextClaimAtMs,
            :final adRewards,
          ):
          _applyErrorAdRewards(adRewards);
          if (adRewards == null) {
            _applyCooldown(retryAfterSeconds, nextClaimAtMs);
          }
          return RewardedClaimOutcome(
            status: RewardedClaimOutcomeStatus.error,
            message: AppStrings.adRewardTooSoon(retryAfterSeconds),
          );

        case AdStartSessionDailyLimitReached(:final adRewards):
          _applyErrorAdRewards(adRewards);
          return const RewardedClaimOutcome(
            status: RewardedClaimOutcomeStatus.error,
            message: AppStrings.adRewardDailyLimitError,
          );

        case AdStartSessionEnergyFull(:final adRewards):
          _applyErrorAdRewards(adRewards);
          _markEnergyFullInProfile();
          return const RewardedClaimOutcome(
            status: RewardedClaimOutcomeStatus.energyFull,
            message: AppStrings.adRewardEnergyFullError,
          );

        case AdStartSessionAdsDisabled(:final adRewards):
          _applyErrorAdRewards(
            adRewards ??
                ref.read(profileProvider).adRewards.copyWith(enabled: false),
          );
          return const RewardedClaimOutcome(
            status: RewardedClaimOutcomeStatus.error,
            message: AppStrings.adRewardDisabledError,
          );

        case AdStartSessionAccountDeleted():
          return const RewardedClaimOutcome(
            status: RewardedClaimOutcomeStatus.error,
            message: AppStrings.adRewardGenericError,
          );

        case AdStartSessionIneligible(
            :final code,
            :final message,
            :final adRewards,
          ):
          _applyErrorAdRewards(adRewards);
          return RewardedClaimOutcome(
            status: RewardedClaimOutcomeStatus.error,
            message: _mapPermanentErrorCode(code, message),
          );

        case AdStartSessionRetryableError(:final message):
          return RewardedClaimOutcome(
            status: RewardedClaimOutcomeStatus.error,
            message: message,
          );
      }
    } finally {
      state = state.copyWith(isClaiming: false);
    }
  }

  Future<AdRewardClaimResult> _claimTokenWithRetries(
    AdRewardsApiClient api, {
    required String token,
    AdRewardKind? rewardKind,
    int maxSsvPendingRetries = 4,
  }) async {
    var tooEarlyRetries = 0;
    var ssvPendingRetries = 0;

    while (true) {
      final result = await api.claimWithToken(
        token: token,
        rewardKind: rewardKind,
      );

      if (result case AdRewardClaimTooEarly(:final retryAfterSeconds)) {
        if (tooEarlyRetries < 1) {
          tooEarlyRetries++;
          final waitSec = math.max(1, math.min(retryAfterSeconds, 30));
          await _wait(Duration(seconds: waitSec));
          continue;
        }
      } else if (result case AdRewardClaimSsvPending(:final retryAfterSeconds)) {
        if (ssvPendingRetries < maxSsvPendingRetries) {
          ssvPendingRetries++;
          final waitSec = (retryAfterSeconds > 0 ? retryAfterSeconds : 2)
              .clamp(1, 10);
          await _wait(Duration(seconds: waitSec));
          continue;
        }
      }

      return result;
    }
  }

  Future<void> retryPendingClaim() async {
    if (_isRetryingPending || !_isAdsEnabled) return;
    if (ref.read(networkStatusProvider).status == NetworkStatus.offline) return;

    final pendingStore = ref.read(pendingAdClaimStoreProvider);
    final pending = await pendingStore.load();
    if (pending == null) return;

    if (pending.isExpiredAt(_nowMs())) {
      await pendingStore.clear();
      return;
    }

    if (!pending.isTokenClaim) {
      // Eski {type, claimId} yolu kapatıldığı için artık yeniden denenmez.
      await pendingStore.clear();
      return;
    }

    _isRetryingPending = true;
    try {
      final api = ref.read(adRewardsApiClientProvider);
      final result = await _claimTokenWithRetries(
        api,
        token: pending.token!,
        rewardKind: pending.rewardKind,
        maxSsvPendingRetries: 0,
      );
      await _handleClaimResult(
        result,
        pendingStore,
        fallbackType:
            pending.placement == AdPlacement.wallEnergy ? 'energy' : 'coins',
        fallbackPlacement: pending.placement,
        fallbackRewardKind: pending.rewardKind,
      );
    } finally {
      _isRetryingPending = false;
    }
  }

  void _applyErrorAdRewards(AdRewardsInfo? adRewards) {
    if (adRewards == null) return;
    ref.read(profileProvider.notifier).updateAdRewards(adRewards);
  }

  void _applyCooldown(int retryAfterSeconds, int? nextClaimAtMs) {
    final endLocalMs = _nowMs() + math.max(0, retryAfterSeconds) * 1000;
    _lastSyncedNextClaimAtMs = nextClaimAtMs;
    state = state.copyWith(cooldownEndLocalMs: endLocalMs);
    if (nextClaimAtMs != null) {
      final currentInfo = ref.read(profileProvider).adRewards;
      ref.read(profileProvider.notifier).updateAdRewards(
            currentInfo.copyWith(nextClaimAtMs: nextClaimAtMs),
          );
    }
  }

  void _markEnergyFullInProfile() {
    final currentEnergy = ref.read(profileProvider).energy;
    if (currentEnergy != null && !currentEnergy.isFull) {
      ref.read(profileProvider.notifier).updateEnergy(
            currentEnergy.copyWith(
              current: currentEnergy.max,
              clearNextEnergyAtMs: true,
            ),
          );
    }
  }

  String _mapPermanentErrorCode(String code, String fallbackMessage) {
    return switch (code) {
      'already_claimed' => AppStrings.adRewardAlreadyClaimedError,
      'token_expired' => AppStrings.adRewardTokenExpiredError,
      'match_window_expired' => AppStrings.adRewardMatchWindowExpiredError,
      'match_not_eligible' ||
      'match_required' =>
        AppStrings.adRewardMatchNotEligibleError,
      'ads_disabled' => AppStrings.adRewardDisabledError,
      'energy_full' => AppStrings.adRewardEnergyFullError,
      'daily_limit_reached' => AppStrings.adRewardDailyLimitError,
      _ => fallbackMessage.isNotEmpty
          ? fallbackMessage
          : AppStrings.adRewardGenericError,
    };
  }

  Future<RewardedClaimOutcome> _handleClaimResult(
    AdRewardClaimResult result,
    PendingAdClaimStore pendingStore, {
    required String fallbackType,
    AdPlacement? fallbackPlacement,
    AdRewardKind? fallbackRewardKind,
    bool deferVisualReward = false,
  }) async {
    switch (result) {
      case AdRewardClaimSuccess():
        await pendingStore.clear();
        unawaited(
          ref.read(feedbackServiceProvider).play(GameSoundEvent.rewardClaim),
        );
        final currentProfile = ref.read(profileProvider);
        final currentInfo = currentProfile.adRewards;
        final effectivePlacement = result.placement ?? fallbackPlacement;
        final int coinsAdded = result.coinsAdded > 0
            ? result.coinsAdded
            : (result.energyAdded == 0 &&
                    (fallbackType == 'coins' ||
                        effectivePlacement == AdPlacement.storeCoins)
                ? currentInfo.coinsAmount
                : 0);
        final int energyAdded = result.energyAdded > 0
            ? result.energyAdded
            : (result.coinsAdded == 0 &&
                    (fallbackType == 'energy' ||
                        effectivePlacement == AdPlacement.wallEnergy)
                ? currentInfo.energyAmount
                : 0);
        if (deferVisualReward) {
          final rawCoinDelta = result.coins - currentProfile.coins;
          final holdCoins = coinsAdded > 0
              ? coinsAdded
              : (rawCoinDelta > 0 ? rawCoinDelta : 0);
          final rawEnergyDelta = currentProfile.energy != null
              ? result.energy.current - currentProfile.energy!.current
              : energyAdded;
          final holdEnergy = energyAdded > 0
              ? energyAdded
              : (rawEnergyDelta > 0 ? rawEnergyDelta : 0);
          final currentPending = ref.read(pendingVisualRewardProvider);
          ref.read(pendingVisualRewardProvider.notifier).hold(
                coins: holdCoins,
                energy: holdEnergy,
                coinBaseline: holdCoins > 0
                    ? currentPending.displayedCoins(currentProfile.coins)
                    : null,
                energyBaseline: holdEnergy > 0 && currentProfile.energy != null
                    ? currentPending
                        .displayedEnergy(currentProfile.energy!.current)
                    : null,
              );
        }
        await ref.read(profileProvider.notifier).updateCoins(result.coins);
        ref.read(profileProvider.notifier).updateEnergy(result.energy);
        final endLocalMs = _computeCooldownEndFromServer(
          nextClaimAtMs: result.nextClaimAtMs,
          serverNowMs: null,
        );
        _lastSyncedNextClaimAtMs = result.nextClaimAtMs;
        state = state.copyWith(
          cooldownEndLocalMs: endLocalMs,
          clearCooldownEndLocalMs: endLocalMs == null,
        );
        final nextAdRewards = result.adRewards ??
            currentInfo.copyWith(
              energy: AdRewardQuota(
                remaining: result.remainingEnergy,
                cap: currentInfo.energy.cap,
              ),
              coins: AdRewardQuota(
                remaining: result.remainingCoins,
                cap: currentInfo.coins.cap,
              ),
              nextClaimAtMs: result.nextClaimAtMs,
              clearNextClaimAtMs: result.nextClaimAtMs == null,
            );
        ref.read(profileProvider.notifier).updateAdRewards(nextAdRewards);
        unawaited(
          ref
              .read(storeNotifierProvider.notifier)
              .refreshEnergySilently(force: true),
        );

        final message = energyAdded > 0
            ? AppStrings.adRewardEnergyGranted(energyAdded)
            : AppStrings.adRewardCoinsGranted(coinsAdded);
        return RewardedClaimOutcome(
          status: RewardedClaimOutcomeStatus.granted,
          message: message,
          coinsAdded: coinsAdded,
          energyAdded: energyAdded,
        );

      case AdRewardClaimSsvPending():
        // Token PendingAdClaimStore'da korunur; arka plan retryPendingClaim tamamlar.
        return const RewardedClaimOutcome(
          status: RewardedClaimOutcomeStatus.pending,
          message: AppStrings.adRewardVerifyingPendingInfo,
        );

      case AdRewardClaimTooEarly():
        await pendingStore.clear();
        return const RewardedClaimOutcome(
          status: RewardedClaimOutcomeStatus.error,
          message: AppStrings.adRewardGenericError,
        );

      case AdRewardClaimTooSoon(
          :final retryAfterSeconds,
          :final nextClaimAtMs,
          :final adRewards,
        ):
        await pendingStore.clear();
        _applyErrorAdRewards(adRewards);
        if (adRewards == null) {
          _applyCooldown(retryAfterSeconds, nextClaimAtMs);
        }
        return RewardedClaimOutcome(
          status: RewardedClaimOutcomeStatus.error,
          message: AppStrings.adRewardTooSoon(retryAfterSeconds),
        );

      case AdRewardClaimDailyLimitReached(
          :final remainingEnergy,
          :final remainingCoins,
          :final adRewards,
        ):
        await pendingStore.clear();
        if (adRewards != null) {
          _applyErrorAdRewards(adRewards);
        } else {
          final currentInfo = ref.read(profileProvider).adRewards;
          ref.read(profileProvider.notifier).updateAdRewards(
                currentInfo.copyWith(
                  energy: AdRewardQuota(
                    remaining: remainingEnergy,
                    cap: currentInfo.energy.cap,
                  ),
                  coins: AdRewardQuota(
                    remaining: remainingCoins,
                    cap: currentInfo.coins.cap,
                  ),
                ),
              );
        }
        return const RewardedClaimOutcome(
          status: RewardedClaimOutcomeStatus.error,
          message: AppStrings.adRewardDailyLimitError,
        );

      case AdRewardClaimEnergyFull(:final adRewards):
        await pendingStore.clear();
        _applyErrorAdRewards(adRewards);
        _markEnergyFullInProfile();
        return const RewardedClaimOutcome(
          status: RewardedClaimOutcomeStatus.energyFull,
          message: AppStrings.adRewardEnergyFullError,
        );

      case AdRewardClaimAdsDisabled(:final adRewards):
        await pendingStore.clear();
        _applyErrorAdRewards(
          adRewards ??
              ref.read(profileProvider).adRewards.copyWith(enabled: false),
        );
        return const RewardedClaimOutcome(
          status: RewardedClaimOutcomeStatus.error,
          message: AppStrings.adRewardDisabledError,
        );

      case AdRewardClaimAccountDeleted():
        await pendingStore.clear();
        return const RewardedClaimOutcome(
          status: RewardedClaimOutcomeStatus.error,
          message: AppStrings.adRewardGenericError,
        );

      case AdRewardClaimPermanentError(
          :final code,
          :final message,
          :final adRewards,
        ):
        await pendingStore.clear();
        _applyErrorAdRewards(adRewards);
        return RewardedClaimOutcome(
          status: RewardedClaimOutcomeStatus.error,
          message: _mapPermanentErrorCode(code, message),
        );

      case AdRewardClaimRetryableError(:final message):
        return RewardedClaimOutcome(
          status: RewardedClaimOutcomeStatus.error,
          message: message,
        );
    }
  }
}

final adRewardControllerProvider =
    NotifierProvider<AdRewardController, AdRewardControllerState>(
  AdRewardController.new,
);
