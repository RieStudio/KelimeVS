import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/auth/application/auth_notifier.dart';
import '../../features/online/data/auth_token_provider.dart';
import '../../features/profile/application/profile_notifier.dart';
import '../../features/store/application/store_notifier.dart';
import '../config/ad_config.dart';
import '../network/network_status_provider.dart';
import '../strings/app_strings.dart';
import 'ad_rewards_api_client.dart';
import 'ad_rewards_state.dart';
import 'ad_service.dart';
import 'ads_log.dart';
import 'pending_ad_claim_store.dart';

/// Testlerde override edilebilen reklam servisi sağlayıcısı.
final adServiceProvider = Provider<AdService>((ref) {
  return GoogleMobileAdsService();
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
  final bool Function()? isAdsEnabledOverride;
  bool _isInitializing = false;
  DateTime? _lastAttemptAt;

  AdConsentNotifier({this.isAdsEnabledOverride});

  bool get _isAdsEnabled =>
      isAdsEnabledOverride != null ? isAdsEnabledOverride!() : AdConfig.isAdsEnabled;

  @override
  AdConsentState build() => const AdConsentState();

  /// Kill-switch kapalıysa (devre dışıysa) UMP veya SDK'yı hiç çağırmaz.
  Future<void> initialize({bool force = false}) async {
    if (!_isAdsEnabled) {
      adsLog('AdConsentNotifier.initialize skipped: isAdsEnabled=false');
      return;
    }
    if (_isInitializing || state.isSdkInitialized) {
      adsLog(
        'AdConsentNotifier.initialize skipped: '
        'isInitializing=$_isInitializing isSdkInitialized=${state.isSdkInitialized}',
      );
      return;
    }
    final now = DateTime.now();
    if (!force &&
        _lastAttemptAt != null &&
        now.difference(_lastAttemptAt!) < _retryCooldown) {
      adsLog('AdConsentNotifier.initialize skipped: retry cooldown');
      return;
    }

    _isInitializing = true;
    _lastAttemptAt = now;
    try {
      final service = ref.read(adServiceProvider);
      final result = await service.initialize();
      state = result;
      if (result.isSdkInitialized && AdConfig.rewardedAdUnitId.isNotEmpty) {
        adsLog('AdConsentNotifier triggering preloadRewarded');
        unawaited(
          service.preloadRewarded(adUnitId: AdConfig.rewardedAdUnitId),
        );
      } else {
        adsLog(
          'AdConsentNotifier preloadRewarded skipped: '
          'isSdkInitialized=${result.isSdkInitialized} '
          'rewardedIdEmpty=${AdConfig.rewardedAdUnitId.isEmpty}',
        );
      }
    } finally {
      _isInitializing = false;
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
  dismissed,
  notReady,
  energyFull,
  error,
}

@immutable
class RewardedClaimOutcome {
  final RewardedClaimOutcomeStatus status;
  final String message;

  const RewardedClaimOutcome({
    required this.status,
    required this.message,
  });
}

@immutable
class AdRewardControllerState {
  final bool isClaiming;
  final int? cooldownEndLocalMs;

  const AdRewardControllerState({
    this.isClaiming = false,
    this.cooldownEndLocalMs,
  });

  AdRewardControllerState copyWith({
    bool? isClaiming,
    int? cooldownEndLocalMs,
    bool clearCooldownEndLocalMs = false,
  }) {
    return AdRewardControllerState(
      isClaiming: isClaiming ?? this.isClaiming,
      cooldownEndLocalMs: clearCooldownEndLocalMs
          ? null
          : (cooldownEndLocalMs ?? this.cooldownEndLocalMs),
    );
  }
}

class AdRewardController extends Notifier<AdRewardControllerState> {
  bool _isRetryingPending = false;
  final bool Function()? isAdsEnabledOverride;
  final int Function() _nowMs;
  int? _serverClockOffsetMs;
  int? _lastSyncedNextClaimAtMs;

  AdRewardController({
    this.isAdsEnabledOverride,
    int Function()? nowMs,
  }) : _nowMs = nowMs ?? (() => DateTime.now().millisecondsSinceEpoch);

  bool get _isAdsEnabled =>
      isAdsEnabledOverride != null ? isAdsEnabledOverride!() : AdConfig.isAdsEnabled;

  @override
  AdRewardControllerState build() {
    ref.listen<ProfileState>(profileProvider, (_, next) {
      _syncCooldownFromProfile(next);
    });
    final initialProfile = ref.read(profileProvider);
    _lastSyncedNextClaimAtMs = initialProfile.adRewards.nextClaimAtMs;
    return AdRewardControllerState(
      cooldownEndLocalMs: _computeCooldownEndFromServer(
        nextClaimAtMs: initialProfile.adRewards.nextClaimAtMs,
        serverNowMs: initialProfile.serverNowMs,
      ),
    );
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
    if (nextClaimAtMs == null) {
      _lastSyncedNextClaimAtMs = null;
      if (state.cooldownEndLocalMs != null) {
        state = state.copyWith(clearCooldownEndLocalMs: true);
      }
      return;
    }
    if (nextClaimAtMs != _lastSyncedNextClaimAtMs ||
        (profile.serverNowMs != null && _serverClockOffsetMs == null)) {
      _lastSyncedNextClaimAtMs = nextClaimAtMs;
      final endLocalMs = _computeCooldownEndFromServer(
        nextClaimAtMs: nextClaimAtMs,
        serverNowMs: profile.serverNowMs,
      );
      state = state.copyWith(
        cooldownEndLocalMs: endLocalMs,
        clearCooldownEndLocalMs: endLocalMs == null,
      );
    }
  }

  Future<void> preloadIfReady() async {
    if (!_isAdsEnabled) {
      adsLog('rewarded load skipped reason=disabled');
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

  Future<RewardedClaimOutcome> watchAndClaim(String type) async {
    if (state.isClaiming) {
      adsLog('rewarded show skipped reason=claiming');
      return const RewardedClaimOutcome(
        status: RewardedClaimOutcomeStatus.notReady,
        message: AppStrings.adRewardLoading,
      );
    }
    if (!_isAdsEnabled) {
      adsLog('rewarded show skipped reason=disabled');
      return const RewardedClaimOutcome(
        status: RewardedClaimOutcomeStatus.error,
        message: AppStrings.adRewardDisabledError,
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

    state = state.copyWith(isClaiming: true);
    try {
      final claimId = generateSecureAdClaimId();
      final earned = await service.showRewarded();
      if (!earned) {
        return const RewardedClaimOutcome(
          status: RewardedClaimOutcomeStatus.dismissed,
          message: AppStrings.adRewardDismissed,
        );
      }

      final pendingStore = ref.read(pendingAdClaimStoreProvider);
      await pendingStore.save(
        PendingAdClaim(
          type: type,
          claimId: claimId,
          createdAtMs: _nowMs(),
        ),
      );

      final result = await ref
          .read(adRewardsApiClientProvider)
          .claimReward(type: type, claimId: claimId);
      return await _handleClaimResult(result, type, pendingStore);
    } finally {
      state = state.copyWith(isClaiming: false);
    }
  }

  Future<void> retryPendingClaim() async {
    if (_isRetryingPending || !_isAdsEnabled) return;
    if (ref.read(networkStatusProvider).status == NetworkStatus.offline) return;

    final pendingStore = ref.read(pendingAdClaimStoreProvider);
    final pending = await pendingStore.load();
    if (pending == null) return;

    _isRetryingPending = true;
    try {
      final result = await ref
          .read(adRewardsApiClientProvider)
          .claimReward(type: pending.type, claimId: pending.claimId);
      await _handleClaimResult(result, pending.type, pendingStore);
    } finally {
      _isRetryingPending = false;
    }
  }

  Future<RewardedClaimOutcome> _handleClaimResult(
    AdRewardClaimResult result,
    String type,
    PendingAdClaimStore pendingStore,
  ) async {
    switch (result) {
      case AdRewardClaimSuccess():
        await pendingStore.clear();
        await ref.read(profileProvider.notifier).updateCoins(result.coins);
        ref.read(profileProvider.notifier).updateEnergy(result.energy);
        final currentInfo = ref.read(profileProvider).adRewards;
        final endLocalMs = _computeCooldownEndFromServer(
          nextClaimAtMs: result.nextClaimAtMs,
          serverNowMs: null,
        );
        _lastSyncedNextClaimAtMs = result.nextClaimAtMs;
        state = state.copyWith(
          cooldownEndLocalMs: endLocalMs,
          clearCooldownEndLocalMs: endLocalMs == null,
        );
        ref.read(profileProvider.notifier).updateAdRewards(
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
              ),
            );
        unawaited(ref.read(storeNotifierProvider.notifier).refresh());
        final amount = type == 'energy'
            ? currentInfo.energyAmount
            : currentInfo.coinsAmount;
        return RewardedClaimOutcome(
          status: RewardedClaimOutcomeStatus.granted,
          message: type == 'energy'
              ? AppStrings.adRewardEnergyGranted(amount)
              : AppStrings.adRewardCoinsGranted(amount),
        );

      case AdRewardClaimTooSoon(:final retryAfterSeconds, :final nextClaimAtMs):
        await pendingStore.clear();
        final endLocalMs = _nowMs() + math.max(0, retryAfterSeconds) * 1000;
        _lastSyncedNextClaimAtMs = nextClaimAtMs;
        state = state.copyWith(cooldownEndLocalMs: endLocalMs);
        if (nextClaimAtMs != null) {
          final currentInfo = ref.read(profileProvider).adRewards;
          ref.read(profileProvider.notifier).updateAdRewards(
                currentInfo.copyWith(nextClaimAtMs: nextClaimAtMs),
              );
        }
        return RewardedClaimOutcome(
          status: RewardedClaimOutcomeStatus.error,
          message: AppStrings.adRewardTooSoon(retryAfterSeconds),
        );

      case AdRewardClaimDailyLimitReached(
          :final remainingEnergy,
          :final remainingCoins
        ):
        await pendingStore.clear();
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
        return const RewardedClaimOutcome(
          status: RewardedClaimOutcomeStatus.error,
          message: AppStrings.adRewardDailyLimitError,
        );

      case AdRewardClaimEnergyFull():
        await pendingStore.clear();
        final currentEnergy = ref.read(profileProvider).energy;
        if (currentEnergy != null && !currentEnergy.isFull) {
          ref.read(profileProvider.notifier).updateEnergy(
                currentEnergy.copyWith(
                  current: currentEnergy.max,
                  clearNextEnergyAtMs: true,
                ),
              );
        }
        return const RewardedClaimOutcome(
          status: RewardedClaimOutcomeStatus.energyFull,
          message: AppStrings.adRewardEnergyFullError,
        );

      case AdRewardClaimAdsDisabled():
        await pendingStore.clear();
        final currentInfo = ref.read(profileProvider).adRewards;
        ref.read(profileProvider.notifier).updateAdRewards(
              currentInfo.copyWith(enabled: false),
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

      case AdRewardClaimPermanentError(:final message):
        await pendingStore.clear();
        return RewardedClaimOutcome(
          status: RewardedClaimOutcomeStatus.error,
          message: message,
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