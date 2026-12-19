import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:app/core/ads/ad_providers.dart';
import 'package:app/core/ads/ad_rewards_api_client.dart';
import 'package:app/core/ads/ad_rewards_state.dart';
import 'package:app/core/ads/ad_service.dart';
import 'package:app/core/legal/legal_consent_provider.dart';
import 'package:app/core/legal/legal_consent_state.dart';
import 'package:app/core/ads/pending_ad_claim_store.dart';
import 'package:app/core/network/network_status_provider.dart';
import 'package:app/core/strings/app_strings.dart';
import 'package:app/core/widgets/app_pressable.dart';
import 'package:app/core/widgets/energy_pill.dart';
import 'package:app/features/profile/application/profile_notifier.dart';
import 'package:app/features/profile/application/public_profile_provider.dart';
import 'package:app/features/profile/data/profile_repository.dart';
import 'package:app/features/profile/domain/energy_state.dart';
import 'package:app/features/store/application/store_notifier.dart';
import 'package:app/features/store/data/store_api_client.dart';
import 'package:app/features/store/domain/models/store_item.dart';
import 'package:app/features/store/presentation/widgets/energy_depleted_bottom_sheet.dart';
import 'package:app/features/store/presentation/widgets/energy_tab_view.dart';

class _TestProfileNotifier extends ProfileNotifier {
  final ProfileState initialState;
  _TestProfileNotifier(this.initialState);

  @override
  ProfileState build() => initialState;
}

class _TestNetworkNotifier extends NetworkStatusNotifier {
  @override
  NetworkState build() => const NetworkState(status: NetworkStatus.online);
}

class _EnergyFullAdRewardsApiClient implements AdRewardsApiClient {
  @override
  Future<AdStartSessionResult> startSession({
    required AdPlacement placement,
    String? matchId,
    AdRewardKind? rewardKind,
  }) async {
    return const AdStartSessionEnergyFull();
  }

  @override
  Future<AdRewardClaimResult> claimWithToken({
    required String token,
    AdRewardKind? rewardKind,
  }) async {
    return const AdRewardClaimEnergyFull();
  }

  @override
  Future<AdRewardClaimResult> claimReward({
    required String type,
    required String claimId,
  }) async {
    return const AdRewardClaimEnergyFull();
  }
}

class _InMemoryPendingClaimStore implements PendingAdClaimStore {
  PendingAdClaim? _claim;
  @override
  Future<void> clear() async => _claim = null;
  @override
  Future<PendingAdClaim?> load() async => _claim;
  @override
  Future<void> save(PendingAdClaim claim) async => _claim = claim;
}

class _MockStoreNotifier extends StoreNotifier {
  @override
  StoreState build() => const StoreState(isLoading: false);

  @override
  Future<StorePurchaseEnergyResult> purchaseEnergy(String packId) async {
    return const StorePurchaseEnergySuccess(
      coins: 80,
      energy: 3,
      max: 5,
      nextEnergyAtMs: null,
      serverNowMs: 0,
      pack: 'one',
    );
  }
}

void main() {
  group('EnergyTabView Widget Tests', () {
    testWidgets('3/5 enerji durumunu, hücreleri ve canlı mm:ss sayacını gösterir, sabit yenilenme açıklamasını göstermez',
        (tester) async {
      final now = DateTime.now().millisecondsSinceEpoch;
      // 14 dakika 25 saniye sonrası
      final nextAt = now + (14 * 60 + 25) * 1000;

      final energy = EnergyState(
        enabled: true,
        current: 3,
        max: 5,
        nextEnergyAtMs: nextAt,
        packs: const [
          EnergyPack(id: 'one', cost: 20, energy: 1),
          EnergyPack(id: 'full', cost: 80, energy: 5),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: EnergyTabView(
                energy: energy,
                userCoins: 100,
                serverNowMs: now,
              ),
            ),
          ),
        ),
      );

      expect(find.text('3 / 5'), findsOneWidget);
      // mm:ss formatında (14:25) geri sayım metni aranır
      expect(find.textContaining('14:25'), findsOneWidget);

      // Sabit yenilenme cümlesi eksik enerjide de gösterilmemelidir
      expect(find.textContaining('Her 20 dakikada 1 enerji yenilenir'), findsNothing);

      // Paket kartları (3/5 iken missing=2, birim=20 -> Tam Doldur 40 jeton)
      expect(find.text('+1 Enerji'), findsOneWidget);
      expect(find.text('Tam Doldur'), findsOneWidget);
      expect(find.text(AppStrings.energyPackFullDesc(2)), findsOneWidget);
      expect(find.text('20'), findsOneWidget);
      expect(find.text('40'), findsOneWidget);
    });

    testWidgets('tam enerji (5/5) durumunda "Tüm enerjin doldu" ve "Enerjin dolu" yazar, sabit yenilenme açıklamasını göstermez',
        (tester) async {
      final energy = const EnergyState(
        enabled: true,
        current: 5,
        max: 5,
        nextEnergyAtMs: null,
        packs: [
          EnergyPack(id: 'one', cost: 20, energy: 1),
          EnergyPack(id: 'full', cost: 80, energy: 5),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: EnergyTabView(
                energy: energy,
                userCoins: 100,
              ),
            ),
          ),
        ),
      );

      expect(find.text('5 / 5'), findsOneWidget);
      expect(find.text(AppStrings.energyFull), findsOneWidget);
      expect(find.text(AppStrings.energyFullButton), findsOneWidget);
      expect(find.text(AppStrings.energyPackFullTitle), findsNothing);
      expect(find.textContaining('Her 20 dakikada 1 enerji yenilenir'), findsNothing);
    });

    testWidgets('yeterli jeton varken +1 Enerji ve Tam Doldur butonlarında basma efekti (2 px kayma ve gölge kalkması) çalışır, bırakınca eski haline döner',
        (tester) async {
      const energy = EnergyState(
        enabled: true,
        current: 2,
        max: 5,
        packs: [
          EnergyPack(id: 'one', cost: 20, energy: 1),
          EnergyPack(id: 'full', cost: 80, energy: 5),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          key: const ValueKey('scope_sheet'),
          overrides: [
            legalConsentProvider.overrideWith(
              () => LegalConsentNotifier(
                initialStateOverride: LegalConsentState.accepted(),
              ),
            ),
            storeNotifierProvider.overrideWith(() => _MockStoreNotifier()),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: EnergyTabView(
                energy: energy,
                userCoins: 100,
              ),
            ),
          ),
        ),
      );

      final buyOneFinder = find.byKey(const ValueKey('buy_energy_pack_one'));
      final buyFullFinder = find.byKey(const ValueKey('buy_energy_pack_full'));
      expect(buyOneFinder, findsOneWidget);
      expect(buyFullFinder, findsOneWidget);

      // 1. "+1 Enerji" Butonu Basma Efekti
      final buyOneContainer = find.descendant(
        of: buyOneFinder,
        matching: find.byType(Container),
      ).first;

      final initialOneTop = tester.getTopLeft(buyOneContainer).dy;
      var oneDec =
          tester.widget<Container>(buyOneContainer).decoration as BoxDecoration;
      expect(oneDec.boxShadow, isNotEmpty);
      expect(oneDec.boxShadow!.first.offset, const Offset(0, 2));

      var gesture = await tester.startGesture(tester.getCenter(buyOneFinder));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 90));

      expect(tester.getTopLeft(buyOneContainer).dy,
          closeTo(initialOneTop + 2.0, 0.01));
      oneDec =
          tester.widget<Container>(buyOneContainer).decoration as BoxDecoration;
      expect(oneDec.boxShadow, isNull);

      await gesture.cancel();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 90));

      expect(tester.getTopLeft(buyOneContainer).dy, closeTo(initialOneTop, 0.01));
      oneDec =
          tester.widget<Container>(buyOneContainer).decoration as BoxDecoration;
      expect(oneDec.boxShadow, isNotEmpty);

      // 2. "Tam Doldur" Butonu Basma Efekti
      final buyFullContainer = find.descendant(
        of: buyFullFinder,
        matching: find.byType(Container),
      ).first;

      final initialFullTop = tester.getTopLeft(buyFullContainer).dy;
      var fullDec =
          tester.widget<Container>(buyFullContainer).decoration as BoxDecoration;
      expect(fullDec.boxShadow, isNotEmpty);
      expect(fullDec.boxShadow!.first.offset, const Offset(0, 2));

      gesture = await tester.startGesture(tester.getCenter(buyFullFinder));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 90));

      expect(tester.getTopLeft(buyFullContainer).dy,
          closeTo(initialFullTop + 2.0, 0.01));
      fullDec =
          tester.widget<Container>(buyFullContainer).decoration as BoxDecoration;
      expect(fullDec.boxShadow, isNull);

      await gesture.cancel();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 90));

      expect(tester.getTopLeft(buyFullContainer).dy, closeTo(initialFullTop, 0.01));
      fullDec =
          tester.widget<Container>(buyFullContainer).decoration as BoxDecoration;
      expect(fullDec.boxShadow, isNotEmpty);
    });

    testWidgets('yetersiz jeton durumunda basma efekti çalışmaz ancak tıklanınca yetersiz jeton uyarısı verilir',
        (tester) async {
      const energy = EnergyState(
        enabled: true,
        current: 2,
        max: 5,
        packs: [
          EnergyPack(id: 'one', cost: 20, energy: 1),
          EnergyPack(id: 'full', cost: 80, energy: 5),
        ],
      );

      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: EnergyTabView(
                energy: energy,
                userCoins: 10, // 20'den az
              ),
            ),
          ),
        ),
      );

      final buyOneFinder = find.byKey(const ValueKey('buy_energy_pack_one'));
      final buyOneContainer = find.descendant(
        of: buyOneFinder,
        matching: find.byType(Container),
      ).first;

      final initialTop = tester.getTopLeft(buyOneContainer).dy;
      final dec =
          tester.widget<Container>(buyOneContainer).decoration as BoxDecoration;
      // Yetersiz jetonda başlangıçta da gölge yoktur (soluk/pasif görünüm)
      expect(dec.boxShadow, isNull);

      // Dokunulduğunda basma hareketi oluşmaz
      final gesture = await tester.startGesture(tester.getCenter(buyOneFinder));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 90));

      expect(tester.getTopLeft(buyOneContainer).dy, closeTo(initialTop, 0.01));

      // Bırakılınca yetersiz jeton SnackBar'ı görünür
      await gesture.up();
      await tester.pump();

      expect(find.text(AppStrings.insufficientCoins), findsOneWidget);
    });

    testWidgets('enerji tam dolu iken basma efekti çalışmaz ve tıklanınca "enerjin dolu" uyarısı verilir',
        (tester) async {
      const energy = EnergyState(
        enabled: true,
        current: 5,
        max: 5,
        packs: [
          EnergyPack(id: 'one', cost: 20, energy: 1),
          EnergyPack(id: 'full', cost: 80, energy: 5),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          key: const ValueKey('scope_sheet'),
          overrides: [
            legalConsentProvider.overrideWith(
              () => LegalConsentNotifier(
                initialStateOverride: LegalConsentState.accepted(),
              ),
            ),
            storeNotifierProvider.overrideWith(() => _MockStoreNotifier()),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: EnergyTabView(
                energy: energy,
                userCoins: 100,
              ),
            ),
          ),
        ),
      );

      final buyOneFinder = find.byKey(const ValueKey('buy_energy_pack_one'));
      final buyOneContainer = find.descendant(
        of: buyOneFinder,
        matching: find.byType(Container),
      ).first;

      final initialTop = tester.getTopLeft(buyOneContainer).dy;
      final dec =
          tester.widget<Container>(buyOneContainer).decoration as BoxDecoration;
      expect(dec.boxShadow, isNull);

      final gesture = await tester.startGesture(tester.getCenter(buyOneFinder));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 90));

      expect(tester.getTopLeft(buyOneContainer).dy, closeTo(initialTop, 0.01));

      await gesture.up();
      await tester.pump();

      expect(find.text(AppStrings.energyAlreadyFull), findsOneWidget);
    });

    testWidgets('hızlı dokunuşta (tester.tap) enerji butonunda basma efekti ilk karelerde görünür ve en az 110 ms korunur',
        (tester) async {
      const energy = EnergyState(
        enabled: true,
        current: 2,
        max: 5,
        packs: [
          EnergyPack(id: 'one', cost: 20, energy: 1),
          EnergyPack(id: 'full', cost: 80, energy: 5),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          key: const ValueKey('scope_sheet'),
          overrides: [
            legalConsentProvider.overrideWith(
              () => LegalConsentNotifier(
                initialStateOverride: LegalConsentState.accepted(),
              ),
            ),
            storeNotifierProvider.overrideWith(() => _MockStoreNotifier()),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: EnergyTabView(
                energy: energy,
                userCoins: 100,
              ),
            ),
          ),
        ),
      );

      final buyOneFinder = find.byKey(const ValueKey('buy_energy_pack_one'));
      final buyOneContainer = find.descendant(
        of: buyOneFinder,
        matching: find.byType(Container),
      ).first;

      final initialTop = tester.getTopLeft(buyOneContainer).dy;

      // Hızlı dokun (tap down ve up aynı anda)
      await tester.tap(buyOneFinder);
      await tester.pump();

      // Listener sayesinde hemen basılı duruma geçer
      final state = tester.state<AppPressableState>(buyOneFinder);
      expect(state.isPressed, isTrue);

      // 90 ms animasyon sonunda tam basılı kayma
      await tester.pump(const Duration(milliseconds: 90));
      expect(tester.getTopLeft(buyOneContainer).dy, closeTo(initialTop + 2.0, 0.01));
      expect(state.isPressed, isTrue);

      // 110 ms minPressedDuration dolduğunda (toplam 120 ms) bırakılır
      await tester.pump(const Duration(milliseconds: 30));
      expect(state.isPressed, isFalse);

      await tester.pumpAndSettle();
      expect(tester.getTopLeft(buyOneContainer).dy, closeTo(initialTop, 0.01));
    });

    testWidgets(
        'enerji dolu değilken (current < max) ve hak varken aktif ödüllü reklam butonu gösterir',
        (tester) async {
      const energy = EnergyState(
        enabled: true,
        current: 3,
        max: 5,
        packs: [EnergyPack(id: 'one', cost: 20, energy: 1)],
      );

      await tester.pumpWidget(
        ProviderScope(
          key: const ValueKey('scope_sheet'),
          overrides: [
            legalConsentProvider.overrideWith(
              () => LegalConsentNotifier(
                initialStateOverride: LegalConsentState.accepted(),
              ),
            ),
            currentUserIdProvider.overrideWithValue('test_uid'),
            adServiceProvider.overrideWithValue(FakeAdService()),
            networkStatusProvider.overrideWith(_TestNetworkNotifier.new),
            profileProvider.overrideWith(
              () => _TestProfileNotifier(
                const ProfileState(
                  isLoaded: true,
                  coins: 100,
                  energy: energy,
                  adRewards: AdRewardsInfo(
                    enabled: true,
                    energy: AdRewardQuota(remaining: 2, cap: 10),
                    coins: AdRewardQuota(remaining: 10, cap: 10),
                  ),
                ),
              ),
            ),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: EnergyTabView(
                energy: energy,
                userCoins: 100,
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.byKey(const Key('energy_tab_watch_ad_button')), findsOneWidget);
      expect(find.text('Reklamla +1 enerji'), findsOneWidget);
      expect(find.text('Bugün 2/10'), findsOneWidget);

      // Reklam butonu enerji kartının üstünde konumlanmalı
      final adBtnTop = tester
          .getTopLeft(find.byKey(const Key('energy_tab_watch_ad_button')))
          .dy;
      final energyCardTop = tester.getTopLeft(find.text('3 / 5')).dy;
      expect(adBtnTop, lessThan(energyCardTop));
    });

    testWidgets(
        'enerji doluyken (current == max) reklam butonu gösterilmez',
        (tester) async {
      const energy = EnergyState(
        enabled: true,
        current: 5,
        max: 5,
        packs: [EnergyPack(id: 'one', cost: 20, energy: 1)],
      );

      await tester.pumpWidget(
        ProviderScope(
          key: const ValueKey('scope_sheet'),
          overrides: [
            legalConsentProvider.overrideWith(
              () => LegalConsentNotifier(
                initialStateOverride: LegalConsentState.accepted(),
              ),
            ),
            currentUserIdProvider.overrideWithValue('test_uid'),
            adServiceProvider.overrideWithValue(FakeAdService()),
            networkStatusProvider.overrideWith(_TestNetworkNotifier.new),
            profileProvider.overrideWith(
              () => _TestProfileNotifier(
                const ProfileState(
                  isLoaded: true,
                  coins: 100,
                  energy: energy,
                  adRewards: AdRewardsInfo(
                    enabled: true,
                    energy: AdRewardQuota(remaining: 10, cap: 10),
                    coins: AdRewardQuota(remaining: 10, cap: 10),
                  ),
                ),
              ),
            ),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: EnergyTabView(
                energy: energy,
                userCoins: 100,
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.byKey(const Key('energy_tab_watch_ad_button')), findsNothing);
      expect(find.text('Reklam İzle +1 Enerji'), findsNothing);
      expect(find.text(AppStrings.energyFullButton), findsOneWidget);
    });

    testWidgets(
        'günlük enerji reklamı hakkı bittiğinde buton soluk/dokunulabilir kalır ve dokununca limit mesajı gösterir',
        (tester) async {
      const energy = EnergyState(
        enabled: true,
        current: 2,
        max: 5,
        packs: [EnergyPack(id: 'one', cost: 20, energy: 1)],
      );

      await tester.pumpWidget(
        ProviderScope(
          key: const ValueKey('scope_sheet'),
          overrides: [
            legalConsentProvider.overrideWith(
              () => LegalConsentNotifier(
                initialStateOverride: LegalConsentState.accepted(),
              ),
            ),
            currentUserIdProvider.overrideWithValue('test_uid'),
            adServiceProvider.overrideWithValue(FakeAdService()),
            networkStatusProvider.overrideWith(_TestNetworkNotifier.new),
            profileProvider.overrideWith(
              () => _TestProfileNotifier(
                const ProfileState(
                  isLoaded: true,
                  coins: 100,
                  energy: energy,
                  adRewards: AdRewardsInfo(
                    enabled: true,
                    energy: AdRewardQuota(remaining: 0, cap: 10),
                    coins: AdRewardQuota(remaining: 10, cap: 10),
                  ),
                ),
              ),
            ),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: EnergyTabView(
                energy: energy,
                userCoins: 100,
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.byKey(const Key('energy_tab_watch_ad_button')), findsOneWidget);
      expect(find.text('Reklamla +1 enerji'), findsOneWidget);
      expect(find.text('Bugün 0/10'), findsOneWidget);

      await tester.tap(find.byKey(const Key('energy_tab_watch_ad_button')));
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.adRewardEnergyLimitToast), findsOneWidget);
    });

    testWidgets(
        '409 energy_full dönüşünde hata göstermeden reklam butonu gizlenir',
        (tester) async {
      const energy = EnergyState(
        enabled: true,
        current: 4,
        max: 5,
        packs: [EnergyPack(id: 'one', cost: 20, energy: 1)],
      );

      await tester.pumpWidget(
        ProviderScope(
          key: const ValueKey('scope_sheet'),
          overrides: [
            legalConsentProvider.overrideWith(
              () => LegalConsentNotifier(
                initialStateOverride: LegalConsentState.accepted(),
              ),
            ),
            currentUserIdProvider.overrideWithValue('test_uid'),
            adServiceProvider.overrideWithValue(FakeAdService()),
            adRewardsApiClientProvider
                .overrideWithValue(_EnergyFullAdRewardsApiClient()),
            pendingAdClaimStoreProvider
                .overrideWithValue(_InMemoryPendingClaimStore()),
            networkStatusProvider.overrideWith(_TestNetworkNotifier.new),
            profileProvider.overrideWith(
              () => _TestProfileNotifier(
                const ProfileState(
                  isLoaded: true,
                  coins: 100,
                  energy: energy,
                  adRewards: AdRewardsInfo(
                    enabled: true,
                    energy: AdRewardQuota(remaining: 10, cap: 10),
                    coins: AdRewardQuota(remaining: 10, cap: 10),
                  ),
                ),
              ),
            ),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: EnergyTabView(
                energy: energy,
                userCoins: 100,
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      await tester.tap(find.byKey(const Key('energy_tab_watch_ad_button')));
      await tester.pumpAndSettle();

      // Hata SnackBar'ı gösterilmemeli
      expect(find.text('Enerjin zaten dolu.'), findsNothing);
      // Reklam butonu gizlenmeli
      expect(find.byKey(const Key('energy_tab_watch_ad_button')), findsNothing);
    });
  });

  group('Tam Doldur dinamik hesaplama ve yenileme testleri', () {
    testWidgets(
        '(a) enerji 0, 1, 4, 5, max(6) için Tam Doldur metni, N ve fiyatı dinamik türetilir',
        (tester) async {
      Future<void> pumpEnergy(int current, {int max = 6}) async {
        final energy = EnergyState(
          enabled: true,
          current: current,
          max: max,
          packs: const [
            EnergyPack(id: 'one', cost: 30, energy: 1),
            EnergyPack(id: 'full', cost: 30, energy: 1), // bayat değer bilerek 1
          ],
          coinPurchaseRemaining: 6,
          coinPurchaseCap: 6,
        );
        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              home: Scaffold(
                body: EnergyTabView(energy: energy, userCoins: 500),
              ),
            ),
          ),
        );
      }

      // current = 0 -> missing = 6, cost = 180
      await pumpEnergy(0);
      expect(find.text(AppStrings.energyPackFullTitle), findsOneWidget);
      expect(find.text(AppStrings.energyPackFullDesc(6)), findsOneWidget);
      expect(find.text('180'), findsOneWidget);

      // current = 1 -> missing = 5, cost = 150
      await pumpEnergy(1);
      expect(find.text(AppStrings.energyPackFullTitle), findsOneWidget);
      expect(find.text(AppStrings.energyPackFullDesc(5)), findsOneWidget);
      expect(find.text('150'), findsOneWidget);

      // current = 4 -> missing = 2, cost = 60
      await pumpEnergy(4);
      expect(find.text(AppStrings.energyPackFullTitle), findsOneWidget);
      expect(find.text(AppStrings.energyPackFullDesc(2)), findsOneWidget);
      expect(find.text('60'), findsOneWidget);

      // current = 5 -> missing = 1, cost = 30
      await pumpEnergy(5);
      expect(find.text(AppStrings.energyPackFullTitle), findsOneWidget);
      expect(find.text(AppStrings.energyPackFullDesc(1)), findsOneWidget);
      expect(find.text('30'), findsNWidgets(2)); // +1 ve Tam Doldur ikisi de 30

      // current = 6 (max) -> Tam Doldur gizli, +1 Enerji pasif ("Enerjin dolu")
      await pumpEnergy(6);
      expect(find.text(AppStrings.energyPackFullTitle), findsNothing);
      expect(find.text(AppStrings.energyFullButton), findsOneWidget);
    });

    testWidgets(
        '(b & f) remainingPurchase < missing iken Kalan Hakkını Doldur gösterir, 0 iken full kartını gizler',
        (tester) async {
      const cappedEnergy = EnergyState(
        enabled: true,
        current: 1,
        max: 6,
        packs: [
          EnergyPack(id: 'one', cost: 30, energy: 1),
          EnergyPack(id: 'full', cost: 150, energy: 5),
        ],
        coinPurchaseRemaining: 2,
        coinPurchaseCap: 6,
      );

      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: EnergyTabView(energy: cappedEnergy, userCoins: 500),
            ),
          ),
        ),
      );

      expect(find.text(AppStrings.energyPackRemainingCapTitle), findsOneWidget);
      expect(find.text(AppStrings.energyPackRemainingCapDesc(2)), findsOneWidget);
      expect(find.text('60'), findsOneWidget);

      // Günlük hak 0 iken full kartı gizlenir, +1 Enerji butonu "Bugünkü hakkın doldu" gösterir
      const exhaustedEnergy = EnergyState(
        enabled: true,
        current: 1,
        max: 6,
        packs: [
          EnergyPack(id: 'one', cost: 30, energy: 1),
          EnergyPack(id: 'full', cost: 30, energy: 1),
        ],
        coinPurchaseRemaining: 0,
        coinPurchaseCap: 6,
      );

      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: EnergyTabView(energy: exhaustedEnergy, userCoins: 500),
            ),
          ),
        ),
      );

      expect(find.text(AppStrings.energyPackRemainingCapTitle), findsNothing);
      expect(find.text(AppStrings.energyPackFullTitle), findsNothing);
      expect(find.text(AppStrings.energyDailyPurchaseLimitReached), findsOneWidget);
    });

    testWidgets(
        '(c) satın alma sonrası kart yeni enerjiye göre güncellenir ve bayat +1 kalmaz',
        (tester) async {
      final fakeApi = _FakeStoreApiClient(
        initialStore: const StoreState(
          coins: 300,
          isLoading: false,
          energy: EnergyState(
            enabled: true,
            current: 5,
            max: 6,
            packs: [
              EnergyPack(id: 'one', cost: 30, energy: 1),
              EnergyPack(id: 'full', cost: 30, energy: 1),
            ],
            coinPurchaseRemaining: 6,
            coinPurchaseCap: 6,
          ),
        ),
        purchaseResult: const StorePurchaseEnergySuccess(
          coins: 270,
          energy: 3, // sunucu örneğin güncel 3/6 döndü
          max: 6,
          nextEnergyAtMs: null,
          serverNowMs: 1000,
          pack: 'one',
          coinPurchaseRemaining: 5,
          coinPurchaseCap: 6,
        ),
        refreshedStore: const StoreState(
          coins: 270,
          isLoading: false,
          energy: EnergyState(
            enabled: true,
            current: 3,
            max: 6,
            packs: [
              EnergyPack(id: 'one', cost: 30, energy: 1),
              EnergyPack(id: 'full', cost: 90, energy: 3),
            ],
            coinPurchaseRemaining: 5,
            coinPurchaseCap: 6,
          ),
        ),
      );

      await tester.pumpWidget(
        ProviderScope(
          key: const ValueKey('scope_sheet'),
          overrides: [
            legalConsentProvider.overrideWith(
              () => LegalConsentNotifier(
                initialStateOverride: LegalConsentState.accepted(),
              ),
            ),
            storeApiClientProvider.overrideWithValue(fakeApi),
            profileRepositoryProvider.overrideWithValue(_FakeProfileRepository()),
            networkStatusProvider.overrideWith(_TestNetworkNotifier.new),
            profileProvider.overrideWith(
              () => _TestProfileNotifier(
                const ProfileState(
                  isLoaded: true,
                  coins: 300,
                  energy: EnergyState(
                    enabled: true,
                    current: 5,
                    max: 6,
                    packs: [
                      EnergyPack(id: 'one', cost: 30, energy: 1),
                      EnergyPack(id: 'full', cost: 30, energy: 1),
                    ],
                    coinPurchaseRemaining: 6,
                    coinPurchaseCap: 6,
                  ),
                ),
              ),
            ),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: Consumer(
                builder: (context, ref, _) {
                  final store = ref.watch(storeNotifierProvider);
                  final energy = store.energy ??
                      const EnergyState(enabled: true, current: 5, max: 6);
                  return EnergyTabView(
                    energy: energy,
                    userCoins: store.coins,
                    serverNowMs: store.serverNowMs,
                  );
                },
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.energyPackFullDesc(1)), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('buy_energy_pack_one')));
      await tester.pump(const Duration(milliseconds: 150));
      await tester.pumpAndSettle();

      // Yeni enerji 3/6 -> eksik 3 -> (+3) ve 90 jeton (bayat +1 kalmaz)
      expect(find.text(AppStrings.energyPackFullDesc(3)), findsOneWidget);
      expect(find.text('90'), findsOneWidget);
      expect(find.text(AppStrings.energyPackFullDesc(1)), findsNothing);
      expect(fakeApi.getStoreCalls, greaterThanOrEqualTo(2));
    });

    testWidgets(
        '(d) reklam enerji ödülü sonrası mağaza yenilenir ve kart güncellenir',
        (tester) async {
      final fakeApi = _FakeStoreApiClient(
        initialStore: const StoreState(
          coins: 100,
          isLoading: false,
          energy: EnergyState(
            enabled: true,
            current: 2,
            max: 6,
            packs: [
              EnergyPack(id: 'one', cost: 30, energy: 1),
              EnergyPack(id: 'full', cost: 120, energy: 4),
            ],
            coinPurchaseRemaining: 6,
            coinPurchaseCap: 6,
          ),
        ),
        refreshedStore: const StoreState(
          coins: 100,
          isLoading: false,
          energy: EnergyState(
            enabled: true,
            current: 4,
            max: 6,
            packs: [
              EnergyPack(id: 'one', cost: 30, energy: 1),
              EnergyPack(id: 'full', cost: 60, energy: 2),
            ],
            coinPurchaseRemaining: 6,
            coinPurchaseCap: 6,
          ),
        ),
      );

      final container = ProviderContainer(
        overrides: [
            legalConsentProvider.overrideWith(
              () => LegalConsentNotifier(
                initialStateOverride: LegalConsentState.accepted(),
              ),
            ),
          currentUserIdProvider.overrideWithValue('uid_ad_energy'),
          adServiceProvider.overrideWithValue(FakeAdService()),
          adRewardsApiClientProvider.overrideWithValue(_EnergyGrantAdRewardsApiClient()),
          pendingAdClaimStoreProvider.overrideWithValue(_InMemoryPendingClaimStore()),
          networkStatusProvider.overrideWith(_TestNetworkNotifier.new),
          storeApiClientProvider.overrideWithValue(fakeApi),
          profileRepositoryProvider.overrideWithValue(_FakeProfileRepository()),
          profileProvider.overrideWith(
            () => _TestProfileNotifier(
              const ProfileState(
                isLoaded: true,
                coins: 100,
                energy: EnergyState(
                  enabled: true,
                  current: 2,
                  max: 6,
                  packs: [
                    EnergyPack(id: 'one', cost: 30, energy: 1),
                    EnergyPack(id: 'full', cost: 120, energy: 4),
                  ],
                  coinPurchaseRemaining: 6,
                  coinPurchaseCap: 6,
                ),
                adRewards: AdRewardsInfo(
                  enabled: true,
                  energy: AdRewardQuota(remaining: 4, cap: 4),
                  coins: AdRewardQuota(remaining: 8, cap: 8),
                ),
              ),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      // StoreNotifier'ı canlı tut ve başlat
      final sub = container.listen(storeNotifierProvider, (_, _) {});
      addTearDown(sub.close);
      await tester.pump();
      expect(fakeApi.getStoreCalls, 1);

      final outcome = await container
          .read(adRewardControllerProvider.notifier)
          .watchAndClaimPlacement(AdPlacement.wallEnergy);
      expect(outcome.status, RewardedClaimOutcomeStatus.granted);
      await tester.pump();

      expect(fakeApi.getStoreCalls, 2);
      expect(container.read(storeNotifierProvider).energy?.current, 4);
      expect(
        container
            .read(storeNotifierProvider)
            .energy
            ?.packs
            .firstWhere((p) => p.id == 'full')
            .energy,
        2,
      );
    });

    testWidgets(
        '(e) geri sayım 00:00 olduğunda yenileme tetiklenir ve in-flight guard çift istek atmaz',
        (tester) async {
      final getStoreCompleter = Completer<StoreState?>();
      final fakeApi = _FakeStoreApiClient(
        initialStore: const StoreState(coins: 100, isLoading: false),
        pendingGetStore: getStoreCompleter,
      );
      final now = DateTime.now().millisecondsSinceEpoch;
      final expiredNextAt = now - 1000;

      final energy = EnergyState(
        enabled: true,
        current: 4,
        max: 6,
        nextEnergyAtMs: expiredNextAt,
        packs: const [
          EnergyPack(id: 'one', cost: 30, energy: 1),
          EnergyPack(id: 'full', cost: 60, energy: 2),
        ],
        coinPurchaseRemaining: 6,
        coinPurchaseCap: 6,
      );

      final container = ProviderContainer(
        overrides: [
            legalConsentProvider.overrideWith(
              () => LegalConsentNotifier(
                initialStateOverride: LegalConsentState.accepted(),
              ),
            ),
          storeApiClientProvider.overrideWithValue(fakeApi),
          profileRepositoryProvider.overrideWithValue(_FakeProfileRepository()),
          networkStatusProvider.overrideWith(_TestNetworkNotifier.new),
          profileProvider.overrideWith(
            () => _TestProfileNotifier(
              ProfileState(isLoaded: true, coins: 100, energy: energy),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      // İlk build'deki getStore'u tamamla ve provider'ı canlı tut
      final sub = container.listen(storeNotifierProvider, (_, _) {});
      addTearDown(sub.close);
      expect(fakeApi.getStoreCalls, 1);
      getStoreCompleter.complete(
        StoreState(coins: 100, isLoading: false, energy: energy, serverNowMs: now),
      );
      await tester.pump();

      // İkinci aşama: yeni istek beklemeye alınsın -> aynı anda iki çağrı tek istek atmalı
      final secondCompleter = Completer<StoreState?>();
      fakeApi.pendingGetStore = secondCompleter;

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            home: Scaffold(
              body: EnergyTabView(
                energy: energy,
                userCoins: 100,
                serverNowMs: now,
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      // 1 sn daha geçse de aynı nextEnergyAtMs için tekrar atmamalı ve in-flight guard korumalı
      await tester.pump(const Duration(seconds: 1));
      unawaited(container.read(storeNotifierProvider.notifier).refreshEnergySilently());

      expect(fakeApi.getStoreCalls, 2); // 1 (init) + 1 (00:00 refresh)

      secondCompleter.complete(
        StoreState(
          coins: 100,
          isLoading: false,
          energy: energy.copyWith(current: 5, clearNextEnergyAtMs: true),
          serverNowMs: now + 1000,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('5 / 6'), findsOneWidget);
      expect(find.text(AppStrings.energyPackFullDesc(1)), findsOneWidget);
    });

    testWidgets(
        '(c & d) reklam butonu current 4,5,6,7,8 için wall_energy kuralına uyar; 7/6 bonus satırı ve EnergyPill korunur',
        (tester) async {
      Future<void> pumpTabWithCurrent(int current) async {
        final energy = EnergyState(
          enabled: true,
          current: current,
          max: 6,
          packs: const [
            EnergyPack(id: 'one', cost: 30, energy: 1),
          ],
        );
        await tester.pumpWidget(
          ProviderScope(
            key: ValueKey('scope_$current'),
            overrides: [
            legalConsentProvider.overrideWith(
              () => LegalConsentNotifier(
                initialStateOverride: LegalConsentState.accepted(),
              ),
            ),
              adServiceProvider.overrideWithValue(FakeAdService()),
              networkStatusProvider.overrideWith(_TestNetworkNotifier.new),
              profileProvider.overrideWith(
                () => _TestProfileNotifier(
                  ProfileState(
                    isLoaded: true,
                    coins: 100,
                    energy: energy,
                    adRewards: const AdRewardsInfo(
                      enabled: true,
                      energy: AdRewardQuota(remaining: 4, cap: 4),
                      coins: AdRewardQuota(remaining: 8, cap: 8),
                      amounts: AdRewardAmounts(wallEnergy: 2),
                      placements: {
                        AdPlacement.wallEnergy: AdRewardQuota(remaining: 4, cap: 4),
                      },
                    ),
                  ),
                ),
              ),
            ],
            child: MaterialApp(
              home: Scaffold(
                body: EnergyTabView(energy: energy, userCoins: 100),
              ),
            ),
          ),
        );
        await tester.pump();
      }

      // current = 4 -> max - 4 = 2 -> "Reklamla +2 enerji"
      await pumpTabWithCurrent(4);
      expect(find.text(AppStrings.adWallEnergyButton(2)), findsOneWidget);

      // current = 5 -> max - 5 = 1 -> "Reklamla +1 enerji"
      await pumpTabWithCurrent(5);
      expect(find.text(AppStrings.adWallEnergyButton(1)), findsOneWidget);

      // current = 6, 7, 8 -> sunucu energy_full kuralı gereği reklam butonu gizli
      await pumpTabWithCurrent(6);
      expect(find.byKey(const Key('energy_tab_watch_ad_button')), findsNothing);

      // 7/6 iken "+1 bonus enerji" satırı korunur
      await pumpTabWithCurrent(7);
      expect(find.byKey(const Key('energy_tab_watch_ad_button')), findsNothing);
      expect(find.text('7 / 6'), findsOneWidget);
      expect(find.text(AppStrings.energyOverflowBonusLabel(1)), findsOneWidget);

      await pumpTabWithCurrent(8);
      expect(find.byKey(const Key('energy_tab_watch_ad_button')), findsNothing);
      expect(find.text('8 / 6'), findsOneWidget);
      expect(find.text(AppStrings.energyOverflowBonusLabel(2)), findsOneWidget);

      // EnergyPill 7/6 gösterimi korunur
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: EnergyPill(current: 7, max: 6),
          ),
        ),
      );
      expect(find.text('7/6'), findsOneWidget);

      // EnergyDepletedBottomSheet de current=5 iken +1 enerji gösterir
      const sheetEnergy = EnergyState(
        enabled: true,
        current: 5,
        max: 6,
        packs: [EnergyPack(id: 'one', cost: 30, energy: 1)],
      );
      await tester.pumpWidget(
        ProviderScope(
          key: const ValueKey('scope_sheet'),
          overrides: [
            legalConsentProvider.overrideWith(
              () => LegalConsentNotifier(
                initialStateOverride: LegalConsentState.accepted(),
              ),
            ),
            adServiceProvider.overrideWithValue(FakeAdService()),
            networkStatusProvider.overrideWith(_TestNetworkNotifier.new),
            profileProvider.overrideWith(
              () => _TestProfileNotifier(
                const ProfileState(
                  isLoaded: true,
                  coins: 100,
                  energy: sheetEnergy,
                  adRewards: AdRewardsInfo(
                    enabled: true,
                    energy: AdRewardQuota(remaining: 4, cap: 4),
                    coins: AdRewardQuota(remaining: 8, cap: 8),
                    amounts: AdRewardAmounts(wallEnergy: 2),
                    placements: {
                      AdPlacement.wallEnergy: AdRewardQuota(remaining: 4, cap: 4),
                    },
                  ),
                ),
              ),
            ),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: EnergyDepletedBottomSheet(
                energy: sheetEnergy,
                userCoins: 100,
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.text(AppStrings.adWallEnergyButton(1)), findsOneWidget);
    });
  });
}

class _FakeProfileRepository implements ProfileRepository {
  int _coins = 100;
  @override
  Future<int> getCoins({int defaultCoins = 100}) async => _coins;
  @override
  Future<void> setCoins(int coins) async => _coins = coins;
  @override
  Future<void> setEquippedFrame(String frameId) async {}
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _EnergyGrantAdRewardsApiClient implements AdRewardsApiClient {
  @override
  Future<AdStartSessionResult> startSession({
    required AdPlacement placement,
    String? matchId,
    AdRewardKind? rewardKind,
  }) async {
    return AdStartSessionSuccess(
      token: 'tok_energy_grant',
      expiresAtMs: DateTime.now().millisecondsSinceEpoch + 600000,
      placement: placement,
    );
  }

  @override
  Future<AdRewardClaimResult> claimWithToken({
    required String token,
    AdRewardKind? rewardKind,
  }) async {
    return const AdRewardClaimSuccess(
      type: 'energy',
      placement: AdPlacement.wallEnergy,
      granted: true,
      alreadyProcessed: false,
      coins: 100,
      energyAdded: 2,
      energy: EnergyState(
        enabled: true,
        current: 4,
        max: 6,
        packs: [
          EnergyPack(id: 'one', cost: 30, energy: 1),
          EnergyPack(id: 'full', cost: 60, energy: 2),
        ],
      ),
      remainingEnergy: 3,
      remainingCoins: 8,
    );
  }

  @override
  Future<AdRewardClaimResult> claimReward({
    required String type,
    required String claimId,
  }) async {
    throw UnimplementedError();
  }
}

class _FakeStoreApiClient implements StoreApiClient {
  final StoreState initialStore;
  final StoreState? refreshedStore;
  final StorePurchaseEnergyResult? purchaseResult;
  Completer<StoreState?>? pendingGetStore;
  int getStoreCalls = 0;

  _FakeStoreApiClient({
    required this.initialStore,
    this.refreshedStore,
    this.purchaseResult,
    this.pendingGetStore,
  });

  @override
  Future<StoreState?> getStore() async {
    getStoreCalls++;
    if (pendingGetStore != null) {
      final c = pendingGetStore!;
      pendingGetStore = null;
      return c.future;
    }
    if (getStoreCalls == 1) return initialStore;
    return refreshedStore ?? initialStore;
  }

  @override
  Future<StorePurchaseEnergyResult> purchaseEnergy(String pack) async {
    return purchaseResult ??
        const StorePurchaseEnergyNetworkError('not configured');
  }

  @override
  Future<StorePurchaseResult> purchaseItem(String itemId) async {
    throw UnimplementedError();
  }

  @override
  Future<StoreEquipResult> equipFrame(String frameId) async {
    throw UnimplementedError();
  }
}
