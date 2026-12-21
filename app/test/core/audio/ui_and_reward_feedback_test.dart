import 'package:flutter/foundation.dart';

import 'package:app/core/ads/ad_providers.dart';
import 'package:app/core/ads/ad_rewards_api_client.dart';
import 'package:app/core/ads/ad_rewards_state.dart';
import 'package:app/core/ads/ad_service.dart';
import 'package:app/core/legal/legal_consent_provider.dart';
import 'package:app/core/legal/legal_consent_state.dart';
import 'package:app/core/ads/pending_ad_claim_store.dart';
import 'package:app/core/audio/feedback_provider.dart';
import 'package:app/core/audio/feedback_service.dart';
import 'package:app/core/icons/app_icons.dart';
import 'package:app/core/rewards/reward_flight_overlay.dart';
import 'package:app/core/rewards/reward_target_registry.dart';
import 'package:app/core/strings/app_strings.dart';
import 'package:app/core/widgets/answer_input_bar.dart';
import 'package:app/core/widgets/app_icon_button.dart';
import 'package:app/core/widgets/app_pressable.dart';
import 'package:app/features/profile/application/profile_notifier.dart';
import 'package:app/features/profile/application/public_profile_provider.dart';
import 'package:app/features/profile/data/profile_api_client.dart';
import 'package:app/features/profile/domain/energy_state.dart';
import 'package:app/features/profile/presentation/daily_calendar_dialog.dart';
import 'package:app/features/settings/presentation/settings_screen.dart';
import 'package:app/features/store/application/store_notifier.dart';
import 'package:app/features/store/data/store_api_client.dart';
import 'package:app/features/store/domain/models/store_item.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _RecordingFeedbackService implements FeedbackService {
  final List<GameSoundEvent> events = [];

  @override
  Future<void> play(GameSoundEvent event, {HapticPattern? hapticOverride}) async {
    events.add(event);
  }

  @override
  Future<void> playHapticOnly(GameSoundEvent event) async {}

  @override
  Future<void> preload() async {}

  @override
  void dispose() {}
}

class _FakeStoreApiClient implements StoreApiClient {
  bool failPurchase = false;
  bool failEquip = false;

  @override
  Future<StoreState?> getStore() async => null;

  @override
  Future<StorePurchaseResult> purchaseItem(String itemId) async {
    if (failPurchase) {
      return const StorePurchaseNotEnoughCoins('Yetersiz jeton');
    }
    return StorePurchaseSuccess(coins: 100, itemId: itemId);
  }

  @override
  Future<StorePurchaseEnergyResult> purchaseEnergy(String pack) async {
    if (failPurchase) {
      return const StorePurchaseEnergyNotEnoughCoins('Yetersiz jeton');
    }
    return StorePurchaseEnergySuccess(
      coins: 80,
      energy: 5,
      max: 5,
      nextEnergyAtMs: null,
      serverNowMs: 1000,
      pack: pack,
    );
  }

  @override
  Future<StoreEquipResult> equipFrame(String frameId) async {
    if (failEquip) {
      return const StoreEquipNetworkError('Hata');
    }
    return StoreEquipSuccess(frameId);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeProfileApiClient implements ProfileApiClient {
  bool allowRequestsSuccess = true;
  bool claimSuccess = true;

  static final _calendar = DailyCalendarInfo(
    enabled: true,
    dayIndex: 0,
    canClaimToday: true,
    claimedToday: false,
    todayReward: const DailyCalendarReward(coins: 25, energy: 1),
    rewards: List.filled(7, const DailyCalendarReward(coins: 25, energy: 1)),
  );

  @override
  Future<UserProfileModel?> getProfile() async {
    return UserProfileModel.fromJson({
      'uid': 'u1',
      'nickname': 'TestOyuncu',
      'coins': 100,
      'dailyCalendar': {
        'enabled': true,
        'dayIndex': 0,
        'canClaimToday': true,
        'claimedToday': false,
        'todayReward': {'coins': 25, 'energy': 1},
        'rewards': List.generate(7, (_) => {'coins': 25, 'energy': 1}),
      },
    });
  }

  @override
  Future<bool> updateAllowMatchRequests(bool allow) async =>
      allowRequestsSuccess;

  @override
  Future<DailyCalendarClaimResult> claimDailyCalendar() async {
    if (!claimSuccess) {
      return const DailyCalendarClaimNetworkError('Hata');
    }
    return DailyCalendarClaimSuccess(
      coins: 25,
      energy: 1,
      dayIndexAfter: 1,
      balance: 125,
      energyState: const EnergyState(current: 5, max: 5, enabled: true),
      dailyCalendar: DailyCalendarInfo(
        enabled: true,
        dayIndex: 1,
        canClaimToday: false,
        claimedToday: true,
        todayReward: const DailyCalendarReward(coins: 25, energy: 1),
        rewards: List.filled(7, const DailyCalendarReward(coins: 25, energy: 1)),
      ),
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeAdService implements AdService {
  final bool rewardEarnedOnShow;
  final ValueNotifier<AdRewardedLoadStatus> _status =
      ValueNotifier(AdRewardedLoadStatus.ready);

  _FakeAdService(this.rewardEarnedOnShow);

  @override
  ValueListenable<AdRewardedLoadStatus> get rewardedStatusListenable => _status;

  @override
  Future<AdConsentState> initialize() async => const AdConsentState(
        isConsentChecked: true,
        canRequestAds: true,
        isSdkInitialized: true,
      );

  @override
  Future<bool> showRewarded({String? userId, String? customData}) async =>
      rewardEarnedOnShow;

  @override
  Future<void> preloadRewarded({String? adUnitId}) async {}

  AdPersonalizationPreference _adPreference =
      AdPersonalizationPreference.personalized;

  @override
  AdPersonalizationPreference get adPersonalizationPreference => _adPreference;

  @override
  void setAdPersonalizationPreference(AdPersonalizationPreference preference) {
    _adPreference = preference;
  }

  @override
  bool get isBannerLoading => false;

  @override
  bool get isInMatchBannerLoading => false;

  @override
  bool get isInMatchBannerReady => false;

  @override
  Future<void> retryBannerIfNeeded({
    required String adUnitId,
    int? width,
  }) async {}

  @override
  Future<void> resetCachedAds() async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeAdRewardsApiClient implements AdRewardsApiClient {
  final AdRewardClaimResult claimResult;
  _FakeAdRewardsApiClient(this.claimResult);

  @override
  Future<AdStartSessionResult> startSession({
    required AdPlacement placement,
    String? matchId,
    AdRewardKind? rewardKind,
  }) async {
    return AdStartSessionSuccess(
      token: 'tok-1',
      expiresAtMs: 9999999999999,
      placement: placement,
    );
  }

  @override
  Future<AdRewardClaimResult> claimWithToken({
    required String token,
    AdRewardKind? rewardKind,
  }) async {
    return claimResult;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeProfileNotifier extends ProfileNotifier {
  final ProfileState _initialState;
  _FakeProfileNotifier(this._initialState);

  @override
  ProfileState build() => _initialState;
}

class _InMemoryPendingAdClaimStore implements PendingAdClaimStore {
  PendingAdClaim? _stored;
  @override
  Future<void> save(PendingAdClaim claim) async => _stored = claim;
  @override
  Future<PendingAdClaim?> load() async => _stored;
  @override
  Future<void> clear() async => _stored = null;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('UI & Ödül Ses/Titreşim Entegrasyonu', () {
    testWidgets('(a) AppPressable varsayılan tap çalar, feedbackEvent: null sessizdir',
        (tester) async {
      final feedback = _RecordingFeedbackService();
      var tappedDefault = 0;
      var tappedSilent = 0;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [feedbackServiceProvider.overrideWithValue(feedback)],
          child: MaterialApp(
            home: Scaffold(
              body: Column(
                children: [
                  AppPressable(
                    key: const Key('default_pressable'),
                    actionDelay: Duration.zero,
                    onTap: () => tappedDefault++,
                    builder: (_, _) => const Text('Varsayılan'),
                  ),
                  AppPressable(
                    key: const Key('silent_pressable'),
                    actionDelay: Duration.zero,
                    feedbackEvent: null,
                    onTap: () => tappedSilent++,
                    builder: (_, _) => const Text('Sessiz'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.byKey(const Key('default_pressable')));
      await tester.pumpAndSettle();
      expect(tappedDefault, 1);
      expect(feedback.events, [GameSoundEvent.tap]);

      await tester.tap(find.byKey(const Key('silent_pressable')));
      await tester.pumpAndSettle();
      expect(tappedSilent, 1);
      expect(feedback.events, [GameSoundEvent.tap]);
    });

    testWidgets('(b) AnswerInputBar gönderme ve AppIconButton kapatma tap sesi çalmaz',
        (tester) async {
      final feedback = _RecordingFeedbackService();
      final controller = TextEditingController(text: 'elma');

      await tester.pumpWidget(
        ProviderScope(
          overrides: [feedbackServiceProvider.overrideWithValue(feedback)],
          child: MaterialApp(
            home: Scaffold(
              body: Column(
                children: [
                  AppIconButton(
                    key: const Key('close_btn'),
                    icon: AppIcons.back,
                    onTap: () {},
                  ),
                  AnswerInputBar(
                    isMyTurn: true,
                    controller: controller,
                    onSubmitted: (_) {},
                  ),
                ],
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.byKey(const Key('close_btn')));
      await tester.tap(find.bySemanticsLabel(AppStrings.send));
      await tester.pumpAndSettle();

      expect(feedback.events, isEmpty);
    });

    testWidgets('(c) Settings maç isteği switch ve StoreNotifier.equip toggle sesi çalar',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      final feedback = _RecordingFeedbackService();
      final fakeProfileApi = _FakeProfileApiClient();
      final fakeStoreApi = _FakeStoreApiClient();

      final container = ProviderContainer(
        overrides: [
          legalConsentProvider.overrideWith(
            () => LegalConsentNotifier(
              initialStateOverride: LegalConsentState.accepted(),
            ),
          ),
          feedbackServiceProvider.overrideWithValue(feedback),
          profileApiClientProvider.overrideWithValue(fakeProfileApi),
          storeApiClientProvider.overrideWithValue(fakeStoreApi),
          packageInfoProvider.overrideWith(
            (ref) async => PackageInfo(
              appName: 'KelimeVS',
              packageName: 'com.riestudio.kelimevs',
              version: '1.0.0',
              buildNumber: '1',
              buildSignature: '',
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: SettingsScreen(isDebug: false),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(const Key('settings_allow_match_requests_switch')),
      );
      await tester.pumpAndSettle();
      expect(feedback.events, [GameSoundEvent.toggle]);

      final sub = container.listen(storeNotifierProvider, (_, _) {});
      addTearDown(sub.close);

      // Equip başarılı -> 1 toggle
      await container.read(storeNotifierProvider.notifier).equip('gold');
      expect(feedback.events, [GameSoundEvent.toggle, GameSoundEvent.toggle]);

      // Equip başarısız -> ek ses yok
      fakeStoreApi.failEquip = true;
      await container.read(storeNotifierProvider.notifier).equip('neon');
      expect(feedback.events.length, 2);
    });

    testWidgets('(d) RewardFlightOverlay parçacık başına ses ve üst sınır (6 coin / 4 energy)',
        (tester) async {
      final feedback = _RecordingFeedbackService();
      final registry = RewardTargetRegistry();
      final coinKey = GlobalKey();
      final energyKey = GlobalKey();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [feedbackServiceProvider.overrideWithValue(feedback)],
          child: MaterialApp(
            home: Scaffold(
              body: Stack(
                children: [
                  Positioned(
                    top: 20,
                    right: 20,
                    child: Row(
                      children: [
                        SizedBox(key: coinKey, width: 40, height: 24),
                        SizedBox(key: energyKey, width: 40, height: 24),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );

      final ctx = tester.element(find.byType(Scaffold));
      final pendingNotifier = ProviderScope.containerOf(ctx)
          .read(pendingVisualRewardProvider.notifier);
      registry.register(
        token: 'test',
        coinKey: coinKey,
        energyKey: energyKey,
        isActive: () => true,
      );

      final launched = RewardFlightOverlay.launch(
        context: ctx,
        pendingNotifier: pendingNotifier,
        targetRegistry: registry,
        coins: 100,
        energy: 2,
        fallbackSourceOffset: const Offset(100, 400),
        fallbackCoinTargetKey: coinKey,
        fallbackEnergyTargetKey: energyKey,
        duration: const Duration(milliseconds: 500),
        feedbackService: feedback,
      );
      expect(launched, isTrue);

      await tester.pumpAndSettle();

      final coinSounds =
          feedback.events.where((e) => e == GameSoundEvent.coin).length;
      final energySounds =
          feedback.events.where((e) => e == GameSoundEvent.energy).length;
      expect(coinSounds, 5);
      expect(energySounds, 1);
    });

    testWidgets('(e) animasyonlar kapalıyken (disableAnimations) tek coin/energy sesi çalar',
        (tester) async {
      final feedback = _RecordingFeedbackService();
      final registry = RewardTargetRegistry();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [feedbackServiceProvider.overrideWithValue(feedback)],
          child: const MaterialApp(home: Scaffold(body: SizedBox())),
        ),
      );
      final ctx = tester.element(find.byType(Scaffold));
      final pendingNotifier = ProviderScope.containerOf(ctx)
          .read(pendingVisualRewardProvider.notifier);

      final launched = RewardFlightOverlay.launch(
        context: ctx,
        pendingNotifier: pendingNotifier,
        targetRegistry: registry,
        coins: 50,
        energy: 2,
        disableAnimations: true,
        feedbackService: feedback,
      );
      expect(launched, isFalse);
      expect(feedback.events, [GameSoundEvent.coin, GameSoundEvent.energy]);
    });

    testWidgets('(i) uçuş arka plana gidip iptal edilirse (clearAll) ses çalmaz',
        (tester) async {
      final feedback = _RecordingFeedbackService();
      final registry = RewardTargetRegistry();
      final coinKey = GlobalKey();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [feedbackServiceProvider.overrideWithValue(feedback)],
          child: MaterialApp(
            home: Scaffold(
              body: Align(
                alignment: Alignment.topRight,
                child: SizedBox(key: coinKey, width: 40, height: 24),
              ),
            ),
          ),
        ),
      );
      final ctx = tester.element(find.byType(Scaffold));
      final pendingNotifier = ProviderScope.containerOf(ctx)
          .read(pendingVisualRewardProvider.notifier);
      registry.register(token: 't', coinKey: coinKey, isActive: () => true);

      RewardFlightOverlay.launch(
        context: ctx,
        pendingNotifier: pendingNotifier,
        targetRegistry: registry,
        coins: 30,
        energy: 0,
        fallbackSourceOffset: const Offset(100, 400),
        fallbackCoinTargetKey: coinKey,
        duration: const Duration(milliseconds: 600),
        feedbackService: feedback,
      );

      await tester.pump(const Duration(milliseconds: 50));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pumpAndSettle();

      expect(feedback.events, isEmpty);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    });

    testWidgets('(f) günlük ödül talebi başarıda rewardClaim, başarısızda ses yok',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      final feedback = _RecordingFeedbackService();
      final fakeProfileApi = _FakeProfileApiClient();

      final container = ProviderContainer(
        overrides: [
          legalConsentProvider.overrideWith(
            () => LegalConsentNotifier(
              initialStateOverride: LegalConsentState.accepted(),
            ),
          ),
          feedbackServiceProvider.overrideWithValue(feedback),
          profileApiClientProvider.overrideWithValue(fakeProfileApi),
          profileProvider.overrideWith(
            () => _FakeProfileNotifier(
              ProfileState(
                isLoaded: true,
                dailyCalendar: _FakeProfileApiClient._calendar,
              ),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: Scaffold(body: DailyCalendarDialog()),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 50));

      // Başarısız talep -> rewardClaim çalmamalı
      fakeProfileApi.claimSuccess = false;
      final claimFinder = find.byWidgetPredicate(
        (w) => w.runtimeType.toString() == '_DailyCalendarCtaButton',
      );
      await tester.ensureVisible(claimFinder);
      await tester.tap(claimFinder);
      await tester.pump(const Duration(milliseconds: 50));
      expect(feedback.events, isEmpty);

      // Başarılı talep -> 1 kez rewardClaim
      fakeProfileApi.claimSuccess = true;
      await tester.tap(claimFinder);
      await tester.pump(const Duration(milliseconds: 50));
      expect(feedback.events, [GameSoundEvent.rewardClaim]);
    });

    test('(g) reklam ödülü başarıda rewardClaim, hata/iptalde yok', () async {
      SharedPreferences.setMockInitialValues({});
      final feedback = _RecordingFeedbackService();

      // 1. İptal durumu
      final cancelContainer = ProviderContainer(
        overrides: [
          legalConsentProvider.overrideWith(
            () => LegalConsentNotifier(
              initialStateOverride: LegalConsentState.accepted(),
            ),
          ),
          feedbackServiceProvider.overrideWithValue(feedback),
          currentUserIdProvider.overrideWithValue('u1'),
          profileProvider.overrideWith(
            () => _FakeProfileNotifier(
              const ProfileState(
                isLoaded: true,
                adRewards: AdRewardsInfo(
                  enabled: true,
                  energy: AdRewardQuota(remaining: 3, cap: 5),
                  coins: AdRewardQuota(remaining: 3, cap: 5),
                ),
              ),
            ),
          ),
          adServiceProvider.overrideWithValue(_FakeAdService(false)),
          adConsentProvider.overrideWith(
            () => AdConsentNotifier(isAdsEnabledOverride: () => true),
          ),
          adRewardControllerProvider.overrideWith(
            () => AdRewardController(isAdsEnabledOverride: () => true),
          ),
          adRewardsApiClientProvider.overrideWithValue(
            _FakeAdRewardsApiClient(
              const AdRewardClaimSuccess(
                type: 'coins',
                granted: true,
                alreadyProcessed: false,
                coins: 100,
                coinsAdded: 20,
                energy: EnergyState(current: 5, max: 5, enabled: true),
                remainingEnergy: 3,
                remainingCoins: 2,
              ),
            ),
          ),
          pendingAdClaimStoreProvider
              .overrideWithValue(_InMemoryPendingAdClaimStore()),
        ],
      );
      addTearDown(cancelContainer.dispose);
      await cancelContainer.read(adConsentProvider.notifier).initialize();
      cancelContainer.read(profileProvider.notifier).updateAdRewards(
            const AdRewardsInfo(
              enabled: true,
              energy: AdRewardQuota(remaining: 3, cap: 5),
              coins: AdRewardQuota(remaining: 3, cap: 5),
            ),
          );

      await cancelContainer
          .read(adRewardControllerProvider.notifier)
          .watchAndClaimPlacement(AdPlacement.storeCoins);
      expect(feedback.events, isEmpty);

      // 2. Başarı durumu
      final okContainer = ProviderContainer(
        overrides: [
          legalConsentProvider.overrideWith(
            () => LegalConsentNotifier(
              initialStateOverride: LegalConsentState.accepted(),
            ),
          ),
          feedbackServiceProvider.overrideWithValue(feedback),
          currentUserIdProvider.overrideWithValue('u1'),
          profileProvider.overrideWith(
            () => _FakeProfileNotifier(
              const ProfileState(
                isLoaded: true,
                adRewards: AdRewardsInfo(
                  enabled: true,
                  energy: AdRewardQuota(remaining: 3, cap: 5),
                  coins: AdRewardQuota(remaining: 3, cap: 5),
                ),
              ),
            ),
          ),
          adServiceProvider.overrideWithValue(_FakeAdService(true)),
          adConsentProvider.overrideWith(
            () => AdConsentNotifier(isAdsEnabledOverride: () => true),
          ),
          adRewardControllerProvider.overrideWith(
            () => AdRewardController(isAdsEnabledOverride: () => true),
          ),
          adRewardsApiClientProvider.overrideWithValue(
            _FakeAdRewardsApiClient(
              const AdRewardClaimSuccess(
                type: 'coins',
                granted: true,
                alreadyProcessed: false,
                coins: 120,
                coinsAdded: 20,
                energy: EnergyState(current: 5, max: 5, enabled: true),
                remainingEnergy: 3,
                remainingCoins: 2,
              ),
            ),
          ),
          pendingAdClaimStoreProvider
              .overrideWithValue(_InMemoryPendingAdClaimStore()),
        ],
      );
      addTearDown(okContainer.dispose);
      await okContainer.read(adConsentProvider.notifier).initialize();
      okContainer.read(profileProvider.notifier).updateAdRewards(
            const AdRewardsInfo(
              enabled: true,
              energy: AdRewardQuota(remaining: 3, cap: 5),
              coins: AdRewardQuota(remaining: 3, cap: 5),
            ),
          );

      await okContainer
          .read(adRewardControllerProvider.notifier)
          .watchAndClaimPlacement(AdPlacement.storeCoins);
      expect(feedback.events, [GameSoundEvent.rewardClaim]);
    });

    test('(h) mağaza satın alma başarıda purchase, başarısızda ses yok',
        () async {
      SharedPreferences.setMockInitialValues({});
      final feedback = _RecordingFeedbackService();
      final fakeStoreApi = _FakeStoreApiClient();

      final container = ProviderContainer(
        overrides: [
          legalConsentProvider.overrideWith(
            () => LegalConsentNotifier(
              initialStateOverride: LegalConsentState.accepted(),
            ),
          ),
          feedbackServiceProvider.overrideWithValue(feedback),
          storeApiClientProvider.overrideWithValue(fakeStoreApi),
        ],
      );
      addTearDown(container.dispose);

      // Başarısız satın almalar
      fakeStoreApi.failPurchase = true;
      await container.read(storeNotifierProvider.notifier).purchase('gold');
      await container
          .read(storeNotifierProvider.notifier)
          .purchaseEnergy('one');
      expect(feedback.events, isEmpty);

      // Başarılı satın almalar
      fakeStoreApi.failPurchase = false;
      await container.read(storeNotifierProvider.notifier).purchase('gold');
      await container
          .read(storeNotifierProvider.notifier)
          .purchaseEnergy('one');
      expect(feedback.events, [
        GameSoundEvent.purchase,
        GameSoundEvent.purchase,
      ]);
    });
  });
}
