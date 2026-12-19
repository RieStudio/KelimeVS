import 'dart:async';

import 'package:app/core/ads/ad_providers.dart';
import 'package:app/core/ads/ad_rewards_api_client.dart';
import 'package:app/core/ads/ad_rewards_state.dart';
import 'package:app/core/ads/ad_service.dart';
import 'package:app/core/legal/legal_consent_provider.dart';
import 'package:app/core/legal/legal_consent_state.dart';
import 'package:app/core/ads/pending_ad_claim_store.dart';
import 'package:app/core/ads/widgets/rewarded_ad_button.dart';
import 'package:app/core/network/network_status_provider.dart';
import 'package:app/core/strings/app_strings.dart';
import 'package:app/features/profile/application/profile_notifier.dart';
import 'package:app/features/profile/application/public_profile_provider.dart';
import 'package:app/features/profile/data/profile_repository.dart';
import 'package:app/features/profile/domain/energy_state.dart';
import 'package:app/features/store/application/store_notifier.dart';
import 'package:app/features/store/domain/models/store_item.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeNetworkNotifier extends NetworkStatusNotifier {
  @override
  NetworkState build() => const NetworkState(status: NetworkStatus.online);
}

class _FakeProfileNotifier extends ProfileNotifier {
  final ProfileState _initial;
  _FakeProfileNotifier(this._initial);

  @override
  ProfileState build() => _initial;
}

class _FakeStoreNotifier extends StoreNotifier {
  @override
  StoreState build() => const StoreState();

  @override
  Future<void> refresh() async {}
}

class _FakeProfileRepository implements ProfileRepository {
  int _coins = 100;
  @override
  Future<int> getCoins({int defaultCoins = 100}) async => _coins;
  @override
  Future<void> setCoins(int coins) async => _coins = coins;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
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

class _QueuedAdRewardsApiClient implements AdRewardsApiClient {
  int startCalls = 0;
  int legacyCalls = 0;
  final List<String> tokenClaimCalls = [];
  final List<AdRewardClaimResult> queuedResults;
  static const AdRewardClaimResult _fallbackResult = AdRewardClaimPermanentError(
    'unexpected',
    AppStrings.adRewardGenericError,
  );

  _QueuedAdRewardsApiClient({
    required this.queuedResults,
  });

  @override
  Future<AdStartSessionResult> startSession({
    required AdPlacement placement,
    String? matchId,
    AdRewardKind? rewardKind,
  }) async {
    startCalls++;
    return AdStartSessionSuccess(
      token: 'ad_ssv_tok_$startCalls',
      expiresAtMs: DateTime.now().millisecondsSinceEpoch + 600000,
      placement: placement,
    );
  }

  @override
  Future<AdRewardClaimResult> claimWithToken({
    required String token,
    AdRewardKind? rewardKind,
  }) async {
    tokenClaimCalls.add(token);
    if (queuedResults.isNotEmpty) {
      return queuedResults.removeAt(0);
    }
    return _fallbackResult;
  }

  @override
  Future<AdRewardClaimResult> claimReward({
    required String type,
    required String claimId,
  }) async {
    legacyCalls++;
    return _fallbackResult;
  }
}

AdRewardsInfo _eligibleAdRewards({bool ssvRequired = true}) {
  return AdRewardsInfo(
    enabled: true,
    energy: const AdRewardQuota(remaining: 4, cap: 4),
    coins: const AdRewardQuota(remaining: 8, cap: 8),
    totalRemaining: 16,
    totalCap: 16,
    ssvRequired: ssvRequired,
    placements: const {
      AdPlacement.winDouble: AdRewardQuota(remaining: 4, cap: 4),
      AdPlacement.lossBreath: AdRewardQuota(remaining: 3, cap: 3),
      AdPlacement.wallEnergy: AdRewardQuota(remaining: 4, cap: 4),
      AdPlacement.storeCoins: AdRewardQuota(remaining: 8, cap: 8),
    },
  );
}

void main() {
  group('AdMob SSV Client Support', () {
    test('AdRewardsInfo parses ssvRequired and includes it in == and hashCode', () {
      final withoutField = AdRewardsInfo.fromJson({
        'enabled': true,
        'energy': {'remaining': 2, 'cap': 4},
        'coins': {'remaining': 4, 'cap': 8},
      });
      expect(withoutField.ssvRequired, isFalse);

      final withTrue = AdRewardsInfo.fromJson({
        'enabled': true,
        'ssvRequired': true,
        'energy': {'remaining': 2, 'cap': 4},
        'coins': {'remaining': 4, 'cap': 8},
      });
      expect(withTrue.ssvRequired, isTrue);
      expect(withTrue == withoutField, isFalse);
      expect(withTrue.hashCode == withoutField.hashCode, isFalse);
    });

    test('passes uid and token to showRewarded; aborts when uid is missing', () async {
      final fakeAd = FakeAdService();
      final api = _QueuedAdRewardsApiClient(
        queuedResults: [
          const AdRewardClaimSuccess(
            type: 'coins',
            placement: AdPlacement.storeCoins,
            granted: true,
            alreadyProcessed: false,
            coins: 120,
            coinsAdded: 20,
            energy: EnergyState(enabled: true, current: 6, max: 6),
            remainingEnergy: 4,
            remainingCoins: 7,
          ),
        ],
      );

      // 1) Missing uid -> does not start session or show ad
      final noUidContainer = ProviderContainer(
        overrides: [
          legalConsentProvider.overrideWith(
            () => LegalConsentNotifier(
              initialStateOverride: LegalConsentState.accepted(),
            ),
          ),
          currentUserIdProvider.overrideWithValue(null),
          adServiceProvider.overrideWithValue(fakeAd),
          adRewardsApiClientProvider.overrideWithValue(api),
          pendingAdClaimStoreProvider.overrideWithValue(_InMemoryPendingStore()),
          profileRepositoryProvider.overrideWithValue(_FakeProfileRepository()),
          networkStatusProvider.overrideWith(_FakeNetworkNotifier.new),
          profileProvider.overrideWith(
            () => _FakeProfileNotifier(
              ProfileState(
                isLoaded: true,
                coins: 100,
                adRewards: _eligibleAdRewards(),
              ),
            ),
          ),
          adRewardControllerProvider.overrideWith(
            () => AdRewardController(
              isAdsEnabledOverride: () => true,
              wait: (_) async {},
            ),
          ),
        ],
      );
      addTearDown(noUidContainer.dispose);

      final missingOutcome = await noUidContainer
          .read(adRewardControllerProvider.notifier)
          .watchAndClaimPlacement(AdPlacement.storeCoins);
      expect(missingOutcome.status, RewardedClaimOutcomeStatus.error);
      expect(api.startCalls, 0);
      expect(fakeAd.showRewardedCallCount, 0);

      // 2) Valid uid -> passes userId & token to showRewarded
      final validContainer = ProviderContainer(
        overrides: [
          legalConsentProvider.overrideWith(
            () => LegalConsentNotifier(
              initialStateOverride: LegalConsentState.accepted(),
            ),
          ),
          currentUserIdProvider.overrideWithValue('uid_ssv_123'),
          adServiceProvider.overrideWithValue(fakeAd),
          adRewardsApiClientProvider.overrideWithValue(api),
          pendingAdClaimStoreProvider.overrideWithValue(_InMemoryPendingStore()),
          profileRepositoryProvider.overrideWithValue(_FakeProfileRepository()),
          networkStatusProvider.overrideWith(_FakeNetworkNotifier.new),
          profileProvider.overrideWith(
            () => _FakeProfileNotifier(
              ProfileState(
                isLoaded: true,
                coins: 100,
                adRewards: _eligibleAdRewards(),
              ),
            ),
          ),
          adRewardControllerProvider.overrideWith(
            () => AdRewardController(
              isAdsEnabledOverride: () => true,
              wait: (_) async {},
            ),
          ),
        ],
      );
      addTearDown(validContainer.dispose);

      final okOutcome = await validContainer
          .read(adRewardControllerProvider.notifier)
          .watchAndClaimPlacement(AdPlacement.storeCoins);
      expect(okOutcome.status, RewardedClaimOutcomeStatus.granted);
      expect(fakeAd.lastShowUserId, 'uid_ssv_123');
      expect(fakeAd.lastShowCustomData, 'ad_ssv_tok_1');
    });

    test('ssv_pending: retries and grants on second attempt; after 4 retries preserves pending claim and completes via retryPendingClaim', () async {
      final fakeAd = FakeAdService();
      final pendingStore = _InMemoryPendingStore();
      final waits = <Duration>[];

      // Case A: 409 ssv_pending once, then 200 success
      final apiA = _QueuedAdRewardsApiClient(
        queuedResults: [
          const AdRewardClaimSsvPending(retryAfterSeconds: 2),
          const AdRewardClaimSuccess(
            type: 'coins',
            placement: AdPlacement.storeCoins,
            granted: true,
            alreadyProcessed: false,
            coins: 120,
            coinsAdded: 20,
            energy: EnergyState(enabled: true, current: 6, max: 6),
            remainingEnergy: 4,
            remainingCoins: 7,
          ),
        ],
      );

      final containerA = ProviderContainer(
        overrides: [
          legalConsentProvider.overrideWith(
            () => LegalConsentNotifier(
              initialStateOverride: LegalConsentState.accepted(),
            ),
          ),
          currentUserIdProvider.overrideWithValue('uid_1'),
          adServiceProvider.overrideWithValue(fakeAd),
          adRewardsApiClientProvider.overrideWithValue(apiA),
          pendingAdClaimStoreProvider.overrideWithValue(pendingStore),
          profileRepositoryProvider.overrideWithValue(_FakeProfileRepository()),
          networkStatusProvider.overrideWith(_FakeNetworkNotifier.new),
          profileProvider.overrideWith(
            () => _FakeProfileNotifier(
              ProfileState(
                isLoaded: true,
                coins: 100,
                adRewards: _eligibleAdRewards(),
              ),
            ),
          ),
          adRewardControllerProvider.overrideWith(
            () => AdRewardController(
              isAdsEnabledOverride: () => true,
              wait: (d) async => waits.add(d),
            ),
          ),
        ],
      );
      addTearDown(containerA.dispose);

      final outA = await containerA
          .read(adRewardControllerProvider.notifier)
          .watchAndClaimPlacement(AdPlacement.storeCoins);
      expect(outA.status, RewardedClaimOutcomeStatus.granted);
      expect(apiA.tokenClaimCalls.length, 2);
      expect(waits, [const Duration(seconds: 2)]);
      expect(containerA.read(profileProvider).coins, 120);
      expect(pendingStore.saved, isNull);

      // Case B: 5 consecutive ssv_pending (initial + 4 retries) -> preserves pendingStore, returns pending info
      waits.clear();
      final apiB = _QueuedAdRewardsApiClient(
        queuedResults: [
          const AdRewardClaimSsvPending(retryAfterSeconds: 2),
          const AdRewardClaimSsvPending(retryAfterSeconds: 2),
          const AdRewardClaimSsvPending(retryAfterSeconds: 2),
          const AdRewardClaimSsvPending(retryAfterSeconds: 2),
          const AdRewardClaimSsvPending(retryAfterSeconds: 2),
          const AdRewardClaimSuccess(
            type: 'coins',
            placement: AdPlacement.storeCoins,
            granted: true,
            alreadyProcessed: false,
            coins: 140,
            coinsAdded: 20,
            energy: EnergyState(enabled: true, current: 6, max: 6),
            remainingEnergy: 4,
            remainingCoins: 6,
          ),
        ],
      );

      final containerB = ProviderContainer(
        overrides: [
          legalConsentProvider.overrideWith(
            () => LegalConsentNotifier(
              initialStateOverride: LegalConsentState.accepted(),
            ),
          ),
          currentUserIdProvider.overrideWithValue('uid_1'),
          adServiceProvider.overrideWithValue(fakeAd),
          adRewardsApiClientProvider.overrideWithValue(apiB),
          pendingAdClaimStoreProvider.overrideWithValue(pendingStore),
          profileRepositoryProvider.overrideWithValue(_FakeProfileRepository()),
          networkStatusProvider.overrideWith(_FakeNetworkNotifier.new),
          profileProvider.overrideWith(
            () => _FakeProfileNotifier(
              ProfileState(
                isLoaded: true,
                coins: 120,
                adRewards: _eligibleAdRewards(),
              ),
            ),
          ),
          adRewardControllerProvider.overrideWith(
            () => AdRewardController(
              isAdsEnabledOverride: () => true,
              wait: (d) async => waits.add(d),
            ),
          ),
        ],
      );
      addTearDown(containerB.dispose);

      final outB = await containerB
          .read(adRewardControllerProvider.notifier)
          .watchAndClaimPlacement(AdPlacement.storeCoins);
      expect(outB.status, RewardedClaimOutcomeStatus.pending);
      expect(outB.message, AppStrings.adRewardVerifyingPendingInfo);
      expect(apiB.tokenClaimCalls.length, 5);
      expect(waits.length, 4);
      expect(pendingStore.saved, isNotNull);
      expect(pendingStore.saved!.token, 'ad_ssv_tok_1');

      // Completes via retryPendingClaim
      await containerB
          .read(adRewardControllerProvider.notifier)
          .retryPendingClaim();
      expect(containerB.read(profileProvider).coins, 140);
      expect(pendingStore.saved, isNull);
    });

    test('too_early + ssv_pending combine cleanly, and legacy_flow_deprecated does not fall back to legacy', () async {
      final fakeAd = FakeAdService();
      final pendingStore = _InMemoryPendingStore();
      final api = _QueuedAdRewardsApiClient(
        queuedResults: [
          const AdRewardClaimTooEarly(retryAfterSeconds: 3),
          const AdRewardClaimSsvPending(retryAfterSeconds: 2),
          const AdRewardClaimSuccess(
            type: 'coins',
            placement: AdPlacement.storeCoins,
            granted: true,
            alreadyProcessed: false,
            coins: 120,
            coinsAdded: 20,
            energy: EnergyState(enabled: true, current: 6, max: 6),
            remainingEnergy: 4,
            remainingCoins: 7,
          ),
        ],
      );
      final waits = <Duration>[];

      final container = ProviderContainer(
        overrides: [
          legalConsentProvider.overrideWith(
            () => LegalConsentNotifier(
              initialStateOverride: LegalConsentState.accepted(),
            ),
          ),
          currentUserIdProvider.overrideWithValue('uid_combo'),
          adServiceProvider.overrideWithValue(fakeAd),
          adRewardsApiClientProvider.overrideWithValue(api),
          pendingAdClaimStoreProvider.overrideWithValue(pendingStore),
          profileRepositoryProvider.overrideWithValue(_FakeProfileRepository()),
          networkStatusProvider.overrideWith(_FakeNetworkNotifier.new),
          profileProvider.overrideWith(
            () => _FakeProfileNotifier(
              ProfileState(
                isLoaded: true,
                coins: 100,
                adRewards: _eligibleAdRewards(),
              ),
            ),
          ),
          adRewardControllerProvider.overrideWith(
            () => AdRewardController(
              isAdsEnabledOverride: () => true,
              wait: (d) async => waits.add(d),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      final ok = await container
          .read(adRewardControllerProvider.notifier)
          .watchAndClaimPlacement(AdPlacement.storeCoins);
      expect(ok.status, RewardedClaimOutcomeStatus.granted);
      expect(waits, [const Duration(seconds: 3), const Duration(seconds: 2)]);

      // legacy_flow_deprecated never triggers legacy claimReward
      api.queuedResults.add(
        const AdRewardClaimPermanentError(
          'legacy_flow_deprecated',
          'Eski reklam ödül akışı artık desteklenmiyor',
        ),
      );
      final legacyErr = await container
          .read(adRewardControllerProvider.notifier)
          .watchAndClaimPlacement(AdPlacement.storeCoins);
      expect(legacyErr.status, RewardedClaimOutcomeStatus.error);
      expect(api.legacyCalls, 0);
    });

    testWidgets('button shows Doğrulanıyor... during ssv_pending and blocks double tap', (tester) async {
      final fakeAd = FakeAdService();
      final waitCompleter = Completer<void>();
      final api = _QueuedAdRewardsApiClient(
        queuedResults: [
          const AdRewardClaimSsvPending(retryAfterSeconds: 2),
          const AdRewardClaimSuccess(
            type: 'coins',
            placement: AdPlacement.storeCoins,
            granted: true,
            alreadyProcessed: false,
            coins: 120,
            coinsAdded: 20,
            energy: EnergyState(enabled: true, current: 6, max: 6),
            remainingEnergy: 4,
            remainingCoins: 7,
          ),
        ],
      );

      late ProviderContainer container;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
          legalConsentProvider.overrideWith(
            () => LegalConsentNotifier(
              initialStateOverride: LegalConsentState.accepted(),
            ),
          ),
            currentUserIdProvider.overrideWithValue('uid_btn'),
            adServiceProvider.overrideWithValue(fakeAd),
            adRewardsApiClientProvider.overrideWithValue(api),
            pendingAdClaimStoreProvider.overrideWithValue(_InMemoryPendingStore()),
            profileRepositoryProvider.overrideWithValue(_FakeProfileRepository()),
            networkStatusProvider.overrideWith(_FakeNetworkNotifier.new),
            storeNotifierProvider.overrideWith(_FakeStoreNotifier.new),
            profileProvider.overrideWith(
              () => _FakeProfileNotifier(
                ProfileState(
                  isLoaded: true,
                  coins: 100,
                  adRewards: _eligibleAdRewards(),
                ),
              ),
            ),
            adRewardControllerProvider.overrideWith(
              () => AdRewardController(
                isAdsEnabledOverride: () => true,
                wait: (_) => waitCompleter.future,
              ),
            ),
          ],
          child: MaterialApp(
            home: Consumer(
              builder: (context, ref, _) {
                container = ProviderScope.containerOf(context);
                final adState = ref.watch(adRewardControllerProvider);
                return Scaffold(
                  body: RewardedAdActionButton(
                    buttonKey: const Key('test_ssv_ad_btn'),
                    label: 'Reklam İzle',
                    remaining: 8,
                    cap: 8,
                    loadStatus: AdRewardedLoadStatus.ready,
                    isOnline: true,
                    isClaiming: adState.isClaiming,
                    onPressed: () {
                      unawaited(
                        ref
                            .read(adRewardControllerProvider.notifier)
                            .watchAndClaimPlacement(AdPlacement.storeCoins),
                      );
                    },
                  ),
                );
              },
            ),
          ),
        ),
      );

      await tester.tap(find.byKey(const Key('test_ssv_ad_btn')));
      await tester.pump(const Duration(milliseconds: 120));
      await tester.pump();

      expect(find.text(AppStrings.adRewardVerifying), findsOneWidget);
      expect(fakeAd.showRewardedCallCount, 1);

      // Double tap while verifying -> blocked
      await tester.tap(find.byKey(const Key('test_ssv_ad_btn')));
      await tester.pump(const Duration(milliseconds: 120));
      await tester.pump();
      expect(fakeAd.showRewardedCallCount, 1);

      waitCompleter.complete();
      await tester.pumpAndSettle();
      expect(container.read(profileProvider).coins, 120);
    });
  });
}
