import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:app/core/ads/ad_providers.dart';
import 'package:app/core/ads/ad_rewards_api_client.dart';
import 'package:app/core/ads/ad_rewards_state.dart';
import 'package:app/core/ads/ad_service.dart';
import 'package:app/core/legal/legal_consent_provider.dart';
import 'package:app/core/legal/legal_consent_state.dart';
import 'package:app/core/ads/pending_ad_claim_store.dart';
import 'package:app/core/network/network_status_provider.dart';
import 'package:app/core/strings/app_strings.dart';
import 'package:app/core/theme/app_colors.dart';
import 'package:app/features/game/application/match_providers.dart';
import 'package:app/features/game/application/match_session.dart';
import 'package:app/features/game/application/match_ui_state.dart';
import 'package:app/features/game/domain/history/match_history_entry.dart';
import 'package:app/features/game/domain/match/match_config.dart';
import 'package:app/features/game/domain/match/match_state.dart';
import 'package:app/features/game/domain/models.dart';
import 'package:app/features/game/domain/reward_breakdown.dart';
import 'package:app/features/game/presentation/match_end_view.dart';
import 'package:app/features/profile/application/profile_notifier.dart';
import 'package:app/features/profile/application/public_profile_provider.dart';
import 'package:app/features/profile/domain/energy_state.dart';
import 'package:app/features/store/application/store_notifier.dart';
import 'package:app/features/store/domain/models/store_item.dart';
import 'package:app/features/store/presentation/widgets/coins_tab_view.dart';
import 'package:app/features/store/presentation/widgets/energy_depleted_bottom_sheet.dart';
import 'package:app/features/store/presentation/widgets/energy_tab_view.dart';

class _FakeAdService implements AdService {
  final ValueNotifier<bool> _bannerLoaded = ValueNotifier(false);
  final ValueNotifier<bool> _inMatchBannerLoaded = ValueNotifier(false);
  final ValueNotifier<AdRewardedLoadStatus> _rewardedStatus;
  bool rewardEarnedOnShow;
  int showRewardedCalls = 0;

  _FakeAdService({
    this.rewardEarnedOnShow = true,
    AdRewardedLoadStatus initialStatus = AdRewardedLoadStatus.ready,
  }) : _rewardedStatus = ValueNotifier(initialStatus);

  @override
  ValueListenable<bool> get isBannerLoadedListenable => _bannerLoaded;

  @override
  ValueListenable<bool> get isInMatchBannerLoadedListenable =>
      _inMatchBannerLoaded;

  @override
  ValueListenable<AdRewardedLoadStatus> get rewardedStatusListenable =>
      _rewardedStatus;

  @override
  bool get isBannerLoading => false;

  @override
  bool get isInMatchBannerLoading => false;

  @override
  bool get isInMatchBannerReady => _inMatchBannerLoaded.value;

  @override
  Future<void> retryBannerIfNeeded({
    required String adUnitId,
    int? width,
  }) async {}

  AdPersonalizationPreference _adPreference =
      AdPersonalizationPreference.personalized;

  @override
  AdPersonalizationPreference get adPersonalizationPreference => _adPreference;

  @override
  void setAdPersonalizationPreference(AdPersonalizationPreference preference) {
    _adPreference = preference;
  }

  @override
  Future<void> resetCachedAds() async {}

  @override
  Future<AdConsentState> initialize() async => const AdConsentState(
        isConsentChecked: true,
        canRequestAds: true,
        isSdkInitialized: true,
      );

  @override
  Future<AdConsentPrivacyStatus> showPrivacyOptionsForm() async =>
      AdConsentPrivacyStatus.notRequired;

  @override
  Future<void> loadBanner({required String adUnitId, required int width}) async {}

  @override
  Widget? buildBannerWidget() => null;

  @override
  Future<void> disposeBanner() async {}

  @override
  Future<void> loadInMatchBanner({required String adUnitId}) async {}

  @override
  Widget? buildInMatchBannerWidget() => null;

  @override
  Future<void> disposeInMatchBanner() async {}

  @override
  Future<void> preloadRewarded({required String adUnitId}) async {
    _rewardedStatus.value = AdRewardedLoadStatus.ready;
  }

  @override
  Future<bool> showRewarded({String? userId, String? customData}) async {
    showRewardedCalls++;
    return rewardEarnedOnShow;
  }
}

class _FakeNetworkNotifier extends NetworkStatusNotifier {
  final NetworkStatus _status;
  _FakeNetworkNotifier(this._status);

  @override
  NetworkState build() => NetworkState(status: _status);
}

class _FakeProfileNotifier extends ProfileNotifier {
  final ProfileState _initial;
  _FakeProfileNotifier(this._initial);

  @override
  ProfileState build() => _initial;
}

class _FakeSessionModeNotifier extends ActiveMatchSessionModeNotifier {
  final MatchSessionMode _mode;
  _FakeSessionModeNotifier(this._mode);

  @override
  MatchSessionMode build() => _mode;
}

class _FakeStoreNotifier extends StoreNotifier {
  @override
  StoreState build() => const StoreState(isLoading: false);

  @override
  Future<void> refresh() async {}
}

class _InMemoryPendingStore implements PendingAdClaimStore {
  PendingAdClaim? saved;
  int clearCount = 0;

  @override
  Future<void> clear() async {
    clearCount++;
    saved = null;
  }

  @override
  Future<PendingAdClaim?> load() async => saved;

  @override
  Future<void> save(PendingAdClaim claim) async {
    saved = claim;
  }
}

class _FakePlacementApiClient implements AdRewardsApiClient {
  final List<({AdPlacement placement, String? matchId, AdRewardKind? rewardKind})>
      startCalls = [];
  final List<({String token, AdRewardKind? rewardKind})> tokenClaimCalls = [];
  final List<({String type, String claimId})> legacyClaimCalls = [];

  AdStartSessionResult Function(
    AdPlacement placement,
    String? matchId,
    AdRewardKind? rewardKind,
  )? onStart;

  final List<AdRewardClaimResult> claimQueue = [];
  AdRewardClaimResult? fallbackClaimResult;

  @override
  Future<AdStartSessionResult> startSession({
    required AdPlacement placement,
    String? matchId,
    AdRewardKind? rewardKind,
  }) async {
    startCalls.add((
      placement: placement,
      matchId: matchId,
      rewardKind: rewardKind,
    ));
    if (onStart != null) {
      return onStart!(placement, matchId, rewardKind);
    }
    return AdStartSessionSuccess(
      token: 'ad_test_token_1234',
      expiresAtMs: 2_000_000_000_000,
      placement: placement,
    );
  }

  @override
  Future<AdRewardClaimResult> claimWithToken({
    required String token,
    AdRewardKind? rewardKind,
  }) async {
    tokenClaimCalls.add((token: token, rewardKind: rewardKind));
    if (claimQueue.isNotEmpty) {
      return claimQueue.removeAt(0);
    }
    return fallbackClaimResult ??
        const AdRewardClaimPermanentError('unconfigured', 'unconfigured');
  }

  @override
  Future<AdRewardClaimResult> claimReward({
    required String type,
    required String claimId,
  }) async {
    legacyClaimCalls.add((type: type, claimId: claimId));
    if (claimQueue.isNotEmpty) {
      return claimQueue.removeAt(0);
    }
    return fallbackClaimResult ??
        const AdRewardClaimPermanentError('unconfigured', 'unconfigured');
  }
}

AdRewardsInfo _fullPlacementAdRewards({
  int winDoubleRem = 4,
  int lossBreathRem = 3,
  int wallEnergyRem = 4,
  int storeCoinsRem = 2,
  int totalRem = 10,
  int? nextClaimAtMs,
}) {
  return AdRewardsInfo(
    enabled: true,
    energy: AdRewardQuota(remaining: wallEnergyRem, cap: 4),
    coins: AdRewardQuota(remaining: storeCoinsRem, cap: 2),
    energyAmount: 2,
    coinsAmount: 20,
    totalRemaining: totalRem,
    totalCap: 10,
    minViewSeconds: 12,
    nextClaimAtMs: nextClaimAtMs,
    placements: {
      AdPlacement.winDouble: AdRewardQuota(remaining: winDoubleRem, cap: 4),
      AdPlacement.lossBreath: AdRewardQuota(remaining: lossBreathRem, cap: 3),
      AdPlacement.wallEnergy: AdRewardQuota(remaining: wallEnergyRem, cap: 4),
      AdPlacement.storeCoins: AdRewardQuota(remaining: storeCoinsRem, cap: 2),
    },
    amounts: const AdRewardAmounts(
      wallEnergy: 2,
      storeCoins: 20,
      lossBreathCoins: 10,
      lossBreathEnergy: 1,
      winDoubleMaxCoins: 24,
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('AdRewardsInfo placement parse & eski sunucu uyumu', () {
    test('yeni alanlar tam parse edilir', () {
      final info = AdRewardsInfo.fromJson({
        'enabled': true,
        'totalRemaining': 9,
        'totalCap': 10,
        'minViewSeconds': 12,
        'nextClaimAtMs': 1700000045000,
        'energy': {'remaining': 4, 'cap': 4},
        'coins': {'remaining': 2, 'cap': 2},
        'energyAmount': 2,
        'coinsAmount': 20,
        'placements': {
          'win_double': {'remaining': 3, 'cap': 4},
          'loss_breath': {'remaining': 3, 'cap': 3},
          'wall_energy': {'remaining': 4, 'cap': 4},
          'store_coins': {'remaining': 1, 'cap': 2},
        },
        'amounts': {
          'wallEnergy': 2,
          'storeCoins': 20,
          'lossBreathCoins': 10,
          'lossBreathEnergy': 1,
          'winDoubleMaxCoins': 24,
        },
      });

      expect(info.isPlacementAware, isTrue);
      expect(info.totalRemaining, 9);
      expect(info.totalCap, 10);
      expect(info.minViewSeconds, 12);
      expect(info.remainingFor(AdPlacement.winDouble), 3);
      expect(info.capFor(AdPlacement.winDouble), 4);
      expect(info.remainingFor(AdPlacement.storeCoins), 1);
      expect(info.amounts.wallEnergy, 2);
      expect(info.amounts.storeCoins, 20);
      expect(info.amounts.lossBreathCoins, 10);
      expect(info.amounts.lossBreathEnergy, 1);
      expect(info.amounts.winDoubleMaxCoins, 24);
    });

    test('eski sunucuda placements eksikse null olur ve yeni yerler gizlenir', () {
      final info = AdRewardsInfo.fromJson({
        'enabled': true,
        'energy': {'remaining': 8, 'cap': 10},
        'coins': {'remaining': 7, 'cap': 10},
        'energyAmount': 1,
        'coinsAmount': 15,
      });

      expect(info.isPlacementAware, isFalse);
      expect(info.placements, isNull);
      expect(info.canClaimPlacement(AdPlacement.winDouble), isFalse);
      expect(info.canClaimPlacement(AdPlacement.lossBreath), isFalse);
      expect(info.canClaimPlacement(AdPlacement.wallEnergy), isTrue);
      expect(info.canClaimPlacement(AdPlacement.storeCoins), isTrue);
      expect(info.remainingFor(AdPlacement.wallEnergy), 8);
      expect(info.remainingFor(AdPlacement.storeCoins), 7);
    });
  });

  group('RewardedAdFlow akışı (sahte servislerle)', () {
    test('4 placement için başarılı akış profili ve adRewards durumunu günceller', () async {
      final fakeAd = _FakeAdService();
      final api = _FakePlacementApiClient();
      final pendingStore = _InMemoryPendingStore();
      var fakeNowMs = 1_700_000_000_000;

      final container = ProviderContainer(
        overrides: [
          legalConsentProvider.overrideWith(
            () => LegalConsentNotifier(
              initialStateOverride: LegalConsentState.accepted(),
            ),
          ),
          currentUserIdProvider.overrideWithValue('test_uid'),
          adServiceProvider.overrideWithValue(fakeAd),
          adRewardsApiClientProvider.overrideWithValue(api),
          pendingAdClaimStoreProvider.overrideWithValue(pendingStore),
          networkStatusProvider
              .overrideWith(() => _FakeNetworkNotifier(NetworkStatus.online)),
          profileProvider.overrideWith(
            () => _FakeProfileNotifier(
              ProfileState(
                isLoaded: true,
                coins: 100,
                energy: const EnergyState(enabled: true, current: 2, max: 6),
                adRewards: _fullPlacementAdRewards(),
              ),
            ),
          ),
          adRewardControllerProvider.overrideWith(
            () => AdRewardController(
              isAdsEnabledOverride: () => true,
              nowMs: () => fakeNowMs,
              wait: (_) async {},
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      // 1) win_double
      api.claimQueue.add(
        AdRewardClaimSuccess(
          type: '',
          placement: AdPlacement.winDouble,
          granted: true,
          alreadyProcessed: false,
          coins: 124,
          coinsAdded: 24,
          energy: const EnergyState(enabled: true, current: 2, max: 6),
          remainingEnergy: 4,
          remainingCoins: 2,
          adRewards: _fullPlacementAdRewards(winDoubleRem: 3, totalRem: 9),
        ),
      );
      var out = await container
          .read(adRewardControllerProvider.notifier)
          .watchAndClaimPlacement(AdPlacement.winDouble, matchId: 'm1');
      expect(out.status, RewardedClaimOutcomeStatus.granted);
      expect(out.coinsAdded, 24);
      expect(container.read(profileProvider).coins, 124);
      expect(api.startCalls.last.matchId, 'm1');

      // 2) loss_breath (coins)
      api.claimQueue.add(
        AdRewardClaimSuccess(
          type: '',
          placement: AdPlacement.lossBreath,
          granted: true,
          alreadyProcessed: false,
          coins: 134,
          coinsAdded: 10,
          energy: const EnergyState(enabled: true, current: 2, max: 6),
          remainingEnergy: 4,
          remainingCoins: 2,
          adRewards: _fullPlacementAdRewards(
            winDoubleRem: 3,
            lossBreathRem: 2,
            totalRem: 8,
          ),
        ),
      );
      out = await container
          .read(adRewardControllerProvider.notifier)
          .watchAndClaimPlacement(
            AdPlacement.lossBreath,
            matchId: 'm2',
            rewardKind: AdRewardKind.coins,
          );
      expect(out.status, RewardedClaimOutcomeStatus.granted);
      expect(out.coinsAdded, 10);

      // 3) wall_energy
      api.claimQueue.add(
        AdRewardClaimSuccess(
          type: '',
          placement: AdPlacement.wallEnergy,
          granted: true,
          alreadyProcessed: false,
          coins: 134,
          energyAdded: 2,
          energy: const EnergyState(enabled: true, current: 4, max: 6),
          remainingEnergy: 3,
          remainingCoins: 2,
          adRewards: _fullPlacementAdRewards(
            winDoubleRem: 3,
            lossBreathRem: 2,
            wallEnergyRem: 3,
            totalRem: 7,
          ),
        ),
      );
      out = await container
          .read(adRewardControllerProvider.notifier)
          .watchAndClaimPlacement(AdPlacement.wallEnergy);
      expect(out.status, RewardedClaimOutcomeStatus.granted);
      expect(out.energyAdded, 2);
      expect(container.read(profileProvider).energy?.current, 4);

      // 4) store_coins
      api.claimQueue.add(
        AdRewardClaimSuccess(
          type: '',
          placement: AdPlacement.storeCoins,
          granted: true,
          alreadyProcessed: false,
          coins: 154,
          coinsAdded: 20,
          energy: const EnergyState(enabled: true, current: 4, max: 6),
          remainingEnergy: 3,
          remainingCoins: 1,
          adRewards: _fullPlacementAdRewards(
            winDoubleRem: 3,
            lossBreathRem: 2,
            wallEnergyRem: 3,
            storeCoinsRem: 1,
            totalRem: 6,
          ),
        ),
      );
      out = await container
          .read(adRewardControllerProvider.notifier)
          .watchAndClaimPlacement(AdPlacement.storeCoins);
      expect(out.status, RewardedClaimOutcomeStatus.granted);
      expect(out.coinsAdded, 20);
      expect(pendingStore.saved, isNull);
    });

    test('too_early yanıtında sessizce bekleyip en fazla 1 kez yeniden dener', () async {
      final fakeAd = _FakeAdService();
      final api = _FakePlacementApiClient();
      final waitedDurations = <Duration>[];

      api.claimQueue.addAll([
        const AdRewardClaimTooEarly(retryAfterSeconds: 4),
        AdRewardClaimSuccess(
          type: '',
          placement: AdPlacement.storeCoins,
          granted: true,
          alreadyProcessed: false,
          coins: 120,
          coinsAdded: 20,
          energy: const EnergyState(enabled: true, current: 4, max: 6),
          remainingEnergy: 4,
          remainingCoins: 1,
          adRewards: _fullPlacementAdRewards(storeCoinsRem: 1, totalRem: 9),
        ),
      ]);

      final container = ProviderContainer(
        overrides: [
          legalConsentProvider.overrideWith(
            () => LegalConsentNotifier(
              initialStateOverride: LegalConsentState.accepted(),
            ),
          ),
          currentUserIdProvider.overrideWithValue('test_uid'),
          adServiceProvider.overrideWithValue(fakeAd),
          adRewardsApiClientProvider.overrideWithValue(api),
          pendingAdClaimStoreProvider.overrideWithValue(_InMemoryPendingStore()),
          networkStatusProvider
              .overrideWith(() => _FakeNetworkNotifier(NetworkStatus.online)),
          profileProvider.overrideWith(
            () => _FakeProfileNotifier(
              ProfileState(
                isLoaded: true,
                coins: 100,
                adRewards: _fullPlacementAdRewards(),
              ),
            ),
          ),
          adRewardControllerProvider.overrideWith(
            () => AdRewardController(
              isAdsEnabledOverride: () => true,
              wait: (d) async => waitedDurations.add(d),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      final out = await container
          .read(adRewardControllerProvider.notifier)
          .watchAndClaimPlacement(AdPlacement.storeCoins);

      expect(out.status, RewardedClaimOutcomeStatus.granted);
      expect(waitedDurations, [const Duration(seconds: 4)]);
      expect(api.tokenClaimCalls.length, 2);
    });

    test('reklam erken kapatılırsa ödül talebi gönderilmez', () async {
      final fakeAd = _FakeAdService(rewardEarnedOnShow: false);
      final api = _FakePlacementApiClient();
      final pending = _InMemoryPendingStore();

      final container = ProviderContainer(
        overrides: [
          legalConsentProvider.overrideWith(
            () => LegalConsentNotifier(
              initialStateOverride: LegalConsentState.accepted(),
            ),
          ),
          currentUserIdProvider.overrideWithValue('test_uid'),
          adServiceProvider.overrideWithValue(fakeAd),
          adRewardsApiClientProvider.overrideWithValue(api),
          pendingAdClaimStoreProvider.overrideWithValue(pending),
          networkStatusProvider
              .overrideWith(() => _FakeNetworkNotifier(NetworkStatus.online)),
          profileProvider.overrideWith(
            () => _FakeProfileNotifier(
              ProfileState(
                isLoaded: true,
                adRewards: _fullPlacementAdRewards(),
              ),
            ),
          ),
          adRewardControllerProvider.overrideWith(
            () => AdRewardController(isAdsEnabledOverride: () => true),
          ),
        ],
      );
      addTearDown(container.dispose);

      final out = await container
          .read(adRewardControllerProvider.notifier)
          .watchAndClaimPlacement(AdPlacement.storeCoins);

      expect(out.status, RewardedClaimOutcomeStatus.dismissed);
      expect(api.startCalls.length, 1);
      expect(api.tokenClaimCalls, isEmpty);
      expect(pending.saved, isNull);
    });

    test('hata kodları sakin mesaj döner: daily_limit, energy_full, already_claimed, token_expired, ads_disabled',
        () async {
      final fakeAd = _FakeAdService();
      final api = _FakePlacementApiClient();

      final container = ProviderContainer(
        overrides: [
          legalConsentProvider.overrideWith(
            () => LegalConsentNotifier(
              initialStateOverride: LegalConsentState.accepted(),
            ),
          ),
          currentUserIdProvider.overrideWithValue('test_uid'),
          adServiceProvider.overrideWithValue(fakeAd),
          adRewardsApiClientProvider.overrideWithValue(api),
          pendingAdClaimStoreProvider.overrideWithValue(_InMemoryPendingStore()),
          networkStatusProvider
              .overrideWith(() => _FakeNetworkNotifier(NetworkStatus.online)),
          profileProvider.overrideWith(
            () => _FakeProfileNotifier(
              ProfileState(
                isLoaded: true,
                energy: const EnergyState(enabled: true, current: 5, max: 6),
                adRewards: _fullPlacementAdRewards(),
              ),
            ),
          ),
          adRewardControllerProvider.overrideWith(
            () => AdRewardController(isAdsEnabledOverride: () => true),
          ),
        ],
      );
      addTearDown(container.dispose);

      api.onStart = (_, __, ___) => const AdStartSessionDailyLimitReached();
      var out = await container
          .read(adRewardControllerProvider.notifier)
          .watchAndClaimPlacement(AdPlacement.storeCoins);
      expect(out.status, RewardedClaimOutcomeStatus.error);
      expect(out.message, AppStrings.adRewardDailyLimitError);

      api.onStart = (_, __, ___) => const AdStartSessionEnergyFull();
      out = await container
          .read(adRewardControllerProvider.notifier)
          .watchAndClaimPlacement(
            AdPlacement.lossBreath,
            matchId: 'm1',
            rewardKind: AdRewardKind.energy,
          );
      expect(out.status, RewardedClaimOutcomeStatus.energyFull);
      expect(out.message, AppStrings.adRewardEnergyFullError);

      api.onStart = (_, __, ___) => const AdStartSessionIneligible(
            code: 'already_claimed',
            message: 'already',
          );
      out = await container
          .read(adRewardControllerProvider.notifier)
          .watchAndClaimPlacement(AdPlacement.winDouble, matchId: 'm1');
      expect(out.message, AppStrings.adRewardAlreadyClaimedError);

      api.onStart = null;
      api.claimQueue.add(
        const AdRewardClaimPermanentError('token_expired', 'expired'),
      );
      out = await container
          .read(adRewardControllerProvider.notifier)
          .watchAndClaimPlacement(AdPlacement.storeCoins);
      expect(out.message, AppStrings.adRewardTokenExpiredError);

      api.claimQueue.add(const AdRewardClaimAdsDisabled());
      out = await container
          .read(adRewardControllerProvider.notifier)
          .watchAndClaimPlacement(AdPlacement.storeCoins);
      expect(out.message, AppStrings.adRewardDisabledError);
    });

    test('ağ hatasında token saklanır; süre içinde yeniden denenir, süre dolunca sessizce atılır',
        () async {
      SharedPreferences.setMockInitialValues({});
      const store = SharedPreferencesPendingAdClaimStore();
      final fakeAd = _FakeAdService();
      final api = _FakePlacementApiClient();
      var fakeNowMs = 1_700_000_000_000;

      api.onStart = (p, _, __) => AdStartSessionSuccess(
            token: 'ad_pending_tok_1',
            expiresAtMs: fakeNowMs + 600_000,
            placement: p,
          );
      api.claimQueue.add(const AdRewardClaimRetryableError());

      final container = ProviderContainer(
        overrides: [
          legalConsentProvider.overrideWith(
            () => LegalConsentNotifier(
              initialStateOverride: LegalConsentState.accepted(),
            ),
          ),
          currentUserIdProvider.overrideWithValue('test_uid'),
          adServiceProvider.overrideWithValue(fakeAd),
          adRewardsApiClientProvider.overrideWithValue(api),
          pendingAdClaimStoreProvider.overrideWithValue(store),
          networkStatusProvider
              .overrideWith(() => _FakeNetworkNotifier(NetworkStatus.online)),
          profileProvider.overrideWith(
            () => _FakeProfileNotifier(
              ProfileState(
                isLoaded: true,
                coins: 100,
                adRewards: _fullPlacementAdRewards(),
              ),
            ),
          ),
          adRewardControllerProvider.overrideWith(
            () => AdRewardController(
              isAdsEnabledOverride: () => true,
              nowMs: () => fakeNowMs,
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      // Network error -> saved as pending token claim
      final out = await container
          .read(adRewardControllerProvider.notifier)
          .watchAndClaimPlacement(AdPlacement.storeCoins);
      expect(out.status, RewardedClaimOutcomeStatus.error);
      final saved = await store.load();
      expect(saved?.isTokenClaim, isTrue);
      expect(saved?.token, 'ad_pending_tok_1');

      // Retry within TTL -> succeeds and clears
      api.claimQueue.add(
        AdRewardClaimSuccess(
          type: '',
          placement: AdPlacement.storeCoins,
          granted: true,
          alreadyProcessed: false,
          coins: 120,
          coinsAdded: 20,
          energy: const EnergyState(enabled: true, current: 4, max: 6),
          remainingEnergy: 4,
          remainingCoins: 1,
          adRewards: _fullPlacementAdRewards(storeCoinsRem: 1, totalRem: 9),
        ),
      );
      await container.read(adRewardControllerProvider.notifier).retryPendingClaim();
      expect(await store.load(), isNull);
      expect(api.tokenClaimCalls.last.token, 'ad_pending_tok_1');

      // Expired token -> silently dropped without API call
      await store.save(
        PendingAdClaim.token(
          token: 'ad_expired_tok_2',
          placement: AdPlacement.storeCoins,
          expiresAtMs: fakeNowMs + 1_000,
          createdAtMs: fakeNowMs,
        ),
      );
      fakeNowMs += 2_000;
      final callsBefore = api.tokenClaimCalls.length;
      await container.read(adRewardControllerProvider.notifier).retryPendingClaim();
      expect(api.tokenClaimCalls.length, callsBefore);
      expect(await store.load(), isNull);
    });
  });

  group('UI görünürlük, ranked/solo eşitliği ve taşma testleri', () {
    MatchState buildMatchState({required bool isWinner, String? endedBy}) {
      return MatchState(
        config: const MatchConfig(),
        playerIds: const ['me', 'opp'],
        scores: isWinner ? const {'me': 2, 'opp': 1} : const {'me': 1, 'opp': 2},
        decisiveRounds: 3,
        totalRoundsPlayed: 3,
        phase: MatchPhase.matchFinished,
        currentQuestion: const Question(
          id: 'q1',
          categoryId: 'c1',
          text: 'Soru',
          answers: [],
        ),
        usedAnswerIds: const {},
        turnPlayerId: null,
        deadlineMs: 0,
        remainingNearMisses: const {'me': 0, 'opp': 0},
        usedQuestionIds: const {},
        currentRoundAttempts: const [],
        roundHistory: const [],
        winnerId: isWinner ? 'me' : 'opp',
        endedBy: endedBy,
      );
    }

    Widget buildMatchEndHarness({
      required MatchUiState uiState,
      required ProfileState profileState,
      MatchSessionMode mode = MatchSessionMode.online,
      AdService? adService,
      AdRewardsApiClient? apiClient,
      Size size = const Size(360, 740),
      double textScale = 1.0,
    }) {
      final fakeAd = adService ?? _FakeAdService();
      final api = apiClient ?? _FakePlacementApiClient();
      return ProviderScope(
        key: UniqueKey(),
        overrides: [
          legalConsentProvider.overrideWith(
            () => LegalConsentNotifier(
              initialStateOverride: LegalConsentState.accepted(),
            ),
          ),
          currentUserIdProvider.overrideWithValue('test_uid'),
          activeMatchSessionModeProvider
              .overrideWith(() => _FakeSessionModeNotifier(mode)),
          activeMatchUiStateProvider.overrideWithValue(uiState),
          profileProvider.overrideWith(() => _FakeProfileNotifier(profileState)),
          storeNotifierProvider.overrideWith(_FakeStoreNotifier.new),
          adServiceProvider.overrideWithValue(fakeAd),
          adRewardsApiClientProvider.overrideWithValue(api),
          pendingAdClaimStoreProvider.overrideWithValue(_InMemoryPendingStore()),
          networkStatusProvider
              .overrideWith(() => _FakeNetworkNotifier(NetworkStatus.online)),
          adRewardControllerProvider.overrideWith(
            () => AdRewardController(isAdsEnabledOverride: () => true),
          ),
        ],
        child: MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(
              size: size,
              textScaler: TextScaler.linear(textScale),
            ),
            child: const Scaffold(body: MatchEndView()),
          ),
        ),
      );
    }

    MatchHistoryEntry historyEntry(
      String matchId, {
      bool isWin = true,
      bool isForfeit = false,
    }) {
      return MatchHistoryEntry(
        id: matchId,
        matchId: matchId,
        opponentName: 'Rakip',
        finishedAtMs: 1700000000000,
        myScore: isWin ? 2 : 1,
        opponentScore: isWin ? 1 : 2,
        result: isWin ? MatchResult.win : MatchResult.lose,
        endType: isForfeit ? MatchEndType.forfeit : MatchEndType.normal,
        roundRecords: const [],
      );
    }

    testWidgets('win_double galibiyette görünür, tıklanınca Eklendi onayına döner; ranked ve solo aynıdır',
        (tester) async {
      final api = _FakePlacementApiClient()
        ..fallbackClaimResult = AdRewardClaimSuccess(
          type: '',
          placement: AdPlacement.winDouble,
          granted: true,
          alreadyProcessed: false,
          coins: 148,
          coinsAdded: 24,
          energy: const EnergyState(enabled: true, current: 5, max: 6),
          remainingEnergy: 4,
          remainingCoins: 2,
          adRewards: _fullPlacementAdRewards(winDoubleRem: 3, totalRem: 9),
        );

      final uiState = MatchUiState(
        matchState: buildMatchState(isWinner: true),
        myPlayerId: 'me',
        coinsAwarded: 34,
        rewardBreakdown: const RewardBreakdown(
          base: 24,
          firstWin: 0,
          streak: 10,
          comeback: 0,
          tempoPercent: 100,
          matchIndexToday: 2,
        ),
        lastSavedMatch: historyEntry('match_win_1'),
      );

      final profile = ProfileState(
        isLoaded: true,
        coins: 124,
        energy: const EnergyState(enabled: true, current: 5, max: 6),
        adRewards: _fullPlacementAdRewards(),
      );

      // Ranked
      await tester.pumpWidget(
        buildMatchEndHarness(
          uiState: uiState,
          profileState: profile,
          mode: MatchSessionMode.online,
          apiClient: api,
          size: const Size(360, 800),
          textScale: 1.4,
        ),
      );
      await tester.pump();
      expect(find.byKey(const Key('match_end_win_double_button')), findsOneWidget);
      expect(find.text('Ödülü ikiye katla +24'), findsOneWidget);
      expect(find.byKey(const Key('match_end_win_double_coin_icon')), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Tap -> granted -> Eklendi · +24
      await tester.ensureVisible(
        find.byKey(const Key('match_end_win_double_button')),
      );
      await tester.tap(find.byKey(const Key('match_end_win_double_button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('match_end_win_double_claimed')), findsOneWidget);
      expect(find.text('Eklendi · +24'), findsOneWidget);

      // Solo (bot) shows identical button
      await tester.pumpWidget(
        buildMatchEndHarness(
          uiState: uiState,
          profileState: profile,
          mode: MatchSessionMode.bot,
          size: const Size(360, 800),
        ),
      );
      await tester.pump();
      expect(find.byKey(const Key('match_end_win_double_button')), findsOneWidget);
      expect(find.text('Ödülü ikiye katla +24'), findsOneWidget);
      expect(find.byKey(const Key('match_end_win_double_coin_icon')), findsOneWidget);
    });

    testWidgets('win_double hak bitince gizlenir, bekleme varsa devre dışı kalır',
        (tester) async {
      final uiState = MatchUiState(
        matchState: buildMatchState(isWinner: true),
        myPlayerId: 'me',
        coinsAwarded: 24,
        rewardBreakdown: const RewardBreakdown(
          base: 24,
          firstWin: 0,
          streak: 0,
          comeback: 0,
          tempoPercent: 100,
          matchIndexToday: 1,
        ),
        lastSavedMatch: historyEntry('match_win_2'),
      );

      // Hak bitti -> gizli
      await tester.pumpWidget(
        buildMatchEndHarness(
          uiState: uiState,
          profileState: ProfileState(
            isLoaded: true,
            adRewards: _fullPlacementAdRewards(winDoubleRem: 0),
          ),
        ),
      );
      await tester.pump();
      expect(find.byKey(const Key('match_end_win_double_button')), findsNothing);

      // Bekleme var -> "Bekle: ..."
      final nowMs = DateTime.now().millisecondsSinceEpoch;
      await tester.pumpWidget(
        buildMatchEndHarness(
          uiState: uiState,
          profileState: ProfileState(
            isLoaded: true,
            serverNowMs: nowMs,
            adRewards: _fullPlacementAdRewards(nextClaimAtMs: nowMs + 25_000),
          ),
        ),
      );
      await tester.pump();
      expect(find.byKey(const Key('match_end_win_double_button')), findsOneWidget);
      expect(find.textContaining('Bekle:'), findsOneWidget);
    });

    testWidgets('normal yenilgide loss_breath reklam kartı ve "Bir nefes" başlığı gösterilmez; 360dp + 1.4x taşma olmaz',
        (tester) async {
      final uiState = MatchUiState(
        matchState: buildMatchState(isWinner: false),
        myPlayerId: 'me',
        coinsAwarded: 12,
        rewardBreakdown: const RewardBreakdown(
          base: 12,
          firstWin: 0,
          streak: 0,
          comeback: 0,
          tempoPercent: 100,
          matchIndexToday: 1,
        ),
        lastSavedMatch: historyEntry('match_loss_1', isWin: false),
      );

      await tester.pumpWidget(
        buildMatchEndHarness(
          uiState: uiState,
          profileState: ProfileState(
            isLoaded: true,
            energy: const EnergyState(enabled: true, current: 3, max: 6),
            adRewards: _fullPlacementAdRewards(),
          ),
          size: const Size(360, 800),
          textScale: 1.4,
        ),
      );
      await tester.pump();
      expect(find.byKey(const Key('match_end_loss_breath_card')), findsNothing);
      expect(find.text('Bir nefes'), findsNothing);
      expect(find.byKey(const Key('match_end_loss_breath_coins_button')), findsNothing);
      expect(find.byKey(const Key('match_end_loss_breath_energy_button')), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('forfeit, void, friendly ve eski sunucu (placements==null) durumlarında yeni yerler gizlenir',
        (tester) async {
      final baseProfile = ProfileState(
        isLoaded: true,
        energy: const EnergyState(enabled: true, current: 3, max: 6),
        adRewards: _fullPlacementAdRewards(),
      );

      // 1) Forfeit
      await tester.pumpWidget(
        buildMatchEndHarness(
          uiState: MatchUiState(
            matchState: buildMatchState(isWinner: false, endedBy: 'forfeit'),
            myPlayerId: 'me',
            coinsAwarded: 0,
            rewardBreakdown: const RewardBreakdown(
              base: 0,
              firstWin: 0,
              streak: 0,
              comeback: 0,
              tempoPercent: 100,
              matchIndexToday: 1,
            ),
            lastSavedMatch:
                historyEntry('m_forfeit', isWin: false, isForfeit: true),
          ),
          profileState: baseProfile,
        ),
      );
      await tester.pump();
      expect(find.byKey(const Key('match_end_loss_breath_card')), findsNothing);

      // 2) Void
      await tester.pumpWidget(
        buildMatchEndHarness(
          uiState: MatchUiState(
            matchState: buildMatchState(isWinner: false),
            myPlayerId: 'me',
            isVoided: true,
            coinsAwarded: 0,
            rewardBreakdown: const RewardBreakdown(
              base: 0,
              firstWin: 0,
              streak: 0,
              comeback: 0,
              tempoPercent: 100,
              matchIndexToday: 1,
            ),
          ),
          profileState: baseProfile,
        ),
      );
      await tester.pump();
      expect(find.byKey(const Key('match_end_win_double_button')), findsNothing);
      expect(find.byKey(const Key('match_end_loss_breath_card')), findsNothing);

      // 3) Friendly
      await tester.pumpWidget(
        buildMatchEndHarness(
          uiState: MatchUiState(
            matchState: buildMatchState(isWinner: true),
            myPlayerId: 'me',
            isFriendly: true,
            coinsAwarded: 24,
            rewardBreakdown: const RewardBreakdown(
              base: 24,
              firstWin: 0,
              streak: 0,
              comeback: 0,
              tempoPercent: 100,
              matchIndexToday: 1,
            ),
          ),
          profileState: baseProfile,
        ),
      );
      await tester.pump();
      expect(find.byKey(const Key('match_end_win_double_button')), findsNothing);

      // 4) Legacy server (placements == null)
      await tester.pumpWidget(
        buildMatchEndHarness(
          uiState: MatchUiState(
            matchState: buildMatchState(isWinner: true),
            myPlayerId: 'me',
            coinsAwarded: 30,
            rewardBreakdown: const RewardBreakdown(
              base: 30,
              firstWin: 0,
              streak: 0,
              comeback: 0,
              tempoPercent: 100,
              matchIndexToday: 1,
            ),
            lastSavedMatch: historyEntry('m_legacy'),
          ),
          profileState: ProfileState(
            isLoaded: true,
            adRewards: AdRewardsInfo.fromJson({
              'enabled': true,
              'energy': {'remaining': 5, 'cap': 10},
              'coins': {'remaining': 5, 'cap': 10},
            }),
          ),
        ),
      );
      await tester.pump();
      expect(find.byKey(const Key('match_end_win_double_button')), findsNothing);
    });

    testWidgets('mola paneli ve mağaza sekmeleri yeni metinleri/kalan hakları taşmasız gösterir',
        (tester) async {
      final profile = ProfileState(
        isLoaded: true,
        coins: 100,
        energy: const EnergyState(enabled: true, current: 2, max: 6),
        adRewards: _fullPlacementAdRewards(),
      );

      Widget wrap(Widget child) => ProviderScope(
            key: UniqueKey(),
            overrides: [
          legalConsentProvider.overrideWith(
            () => LegalConsentNotifier(
              initialStateOverride: LegalConsentState.accepted(),
            ),
          ),
              currentUserIdProvider.overrideWithValue('test_uid'),
              adServiceProvider.overrideWithValue(_FakeAdService()),
              adRewardsApiClientProvider
                  .overrideWithValue(_FakePlacementApiClient()),
              pendingAdClaimStoreProvider
                  .overrideWithValue(_InMemoryPendingStore()),
              networkStatusProvider.overrideWith(
                () => _FakeNetworkNotifier(NetworkStatus.online),
              ),
              profileProvider.overrideWith(() => _FakeProfileNotifier(profile)),
              adRewardControllerProvider.overrideWith(
                () => AdRewardController(isAdsEnabledOverride: () => true),
              ),
            ],
            child: MaterialApp(
              home: MediaQuery(
                data: const MediaQueryData(
                  size: Size(360, 740),
                  textScaler: TextScaler.linear(1.4),
                ),
                child: Scaffold(body: child),
              ),
            ),
          );

      // CoinsTabView (Bugün x/y satırı ve "Reklamla" öneki yok)
      await tester.pumpWidget(wrap(const CoinsTabView()));
      await tester.pump();
      expect(find.text('+20 jeton'), findsOneWidget);
      expect(find.textContaining('Reklamla'), findsNothing);
      expect(find.textContaining('Bugün'), findsNothing);
      expect(tester.takeException(), isNull);

      // EnergyTabView
      await tester.pumpWidget(
        wrap(
          const EnergyTabView(
            energy: EnergyState(enabled: true, current: 2, max: 6),
            userCoins: 100,
          ),
        ),
      );
      await tester.pump();
      expect(find.text('Reklamla +2 enerji'), findsOneWidget);
      expect(find.text('Bugün 4/4'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // EnergyDepletedBottomSheet
      await tester.pumpWidget(
        wrap(
          const EnergyDepletedBottomSheet(
            energy: EnergyState(enabled: true, current: 0, max: 6),
            userCoins: 100,
          ),
        ),
      );
      await tester.pump();
      expect(find.text('Reklamla +2 enerji'), findsOneWidget);
      expect(find.text('Bugün 4/4'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('store_coins 5 dk kırmızı geri sayım (5:00 -> 4:59 -> 0:00 aktif) ve uygulama yeniden açılışında sunucu nextClaimAtMs devamı',
        (tester) async {
      var fakeNowMs = 1_700_000_000_000;
      final fakeAd = _FakeAdService();
      final api = _FakePlacementApiClient();

      // 1) Uygulama yeniden açılışı simülasyonu: sunucu placements.store_coins.nextClaimAtMs ile başlar
      final reopenedProfile = ProfileState(
        isLoaded: true,
        coins: 100,
        serverNowMs: fakeNowMs,
        adRewards: AdRewardsInfo.fromJson({
          'enabled': true,
          'totalRemaining': 15,
          'totalCap': 16,
          'nextClaimAtMs': null,
          'energy': {'remaining': 4, 'cap': 4},
          'coins': {'remaining': 7, 'cap': 8},
          'energyAmount': 2,
          'coinsAmount': 20,
          'placements': {
            'win_double': {'remaining': 4, 'cap': 4, 'nextClaimAtMs': null},
            'loss_breath': {'remaining': 3, 'cap': 3, 'nextClaimAtMs': null},
            'wall_energy': {'remaining': 4, 'cap': 4, 'nextClaimAtMs': null},
            'store_coins': {
              'remaining': 7,
              'cap': 8,
              'nextClaimAtMs': fakeNowMs + 300_000,
            },
          },
          'amounts': {
            'wallEnergy': 2,
            'storeCoins': 20,
            'lossBreathCoins': 10,
            'lossBreathEnergy': 1,
            'winDoubleMaxCoins': 24,
          },
        }),
      );

      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
          legalConsentProvider.overrideWith(
            () => LegalConsentNotifier(
              initialStateOverride: LegalConsentState.accepted(),
            ),
          ),
            adServiceProvider.overrideWithValue(fakeAd),
            adRewardsApiClientProvider.overrideWithValue(api),
            pendingAdClaimStoreProvider.overrideWithValue(_InMemoryPendingStore()),
            networkStatusProvider
                .overrideWith(() => _FakeNetworkNotifier(NetworkStatus.online)),
            profileProvider.overrideWith(() => _FakeProfileNotifier(reopenedProfile)),
            adRewardControllerProvider.overrideWith(
              () => AdRewardController(
                isAdsEnabledOverride: () => true,
                nowMs: () => fakeNowMs,
              ),
            ),
          ],
          child: const MaterialApp(
            home: Scaffold(body: CoinsTabView()),
          ),
        ),
      );
      await tester.pump();

      // 5:00 kırmızı renkte görünür ve buton pasiftir
      final timerText = tester.widget<Text>(find.text('5:00'));
      expect(timerText.style?.color, AppColors.danger);
      await tester.tap(find.byKey(const Key('coins_tab_watch_ad_button')));
      await tester.pump();
      expect(fakeAd.showRewardedCalls, 0);

      // 1 saniye sonra 4:59
      fakeNowMs += 1_000;
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('4:59'), findsOneWidget);

      // Süre dolduğunda (300 sn tamamlandığında) buton otomatik aktif olur
      fakeNowMs += 299_000;
      await tester.pump(const Duration(seconds: 299));
      expect(find.text('+20 jeton'), findsOneWidget);
      expect(find.textContaining('Reklamla'), findsNothing);
      expect(find.text('4:59'), findsNothing);
    });
  });
}
