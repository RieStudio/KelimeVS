import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:app/core/ads/ad_providers.dart';
import 'package:app/core/ads/ad_rewards_api_client.dart';
import 'package:app/core/ads/ad_rewards_state.dart';
import 'package:app/core/ads/ad_service.dart';
import 'package:app/core/ads/pending_ad_claim_store.dart';
import 'package:app/core/network/network_status_provider.dart';
import 'package:app/core/strings/app_strings.dart';
import 'package:app/core/widgets/app_pressable.dart';
import 'package:app/features/profile/application/profile_notifier.dart';
import 'package:app/features/profile/application/public_profile_provider.dart';
import 'package:app/features/profile/domain/energy_state.dart';
import 'package:app/features/store/application/store_notifier.dart';
import 'package:app/features/store/data/store_api_client.dart';
import 'package:app/features/store/domain/models/store_item.dart';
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

      // Paket kartları
      expect(find.text('+1 Enerji'), findsOneWidget);
      expect(find.text('Tam Doldur'), findsOneWidget);
      expect(find.text('20'), findsOneWidget);
      expect(find.text('80'), findsOneWidget);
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
      expect(find.text(AppStrings.energyFullButton), findsNWidgets(2));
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
          overrides: [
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
          overrides: [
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
          overrides: [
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
          overrides: [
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
          overrides: [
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
          overrides: [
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
          overrides: [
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
}
