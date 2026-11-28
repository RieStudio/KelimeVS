import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:app/core/ads/ad_providers.dart';
import 'package:app/core/ads/ad_rewards_api_client.dart';
import 'package:app/core/ads/ad_rewards_state.dart';
import 'package:app/core/ads/ad_service.dart';
import 'package:app/core/ads/pending_ad_claim_store.dart';
import 'package:app/core/network/network_status_provider.dart';
import 'package:app/core/theme/app_colors.dart';
import 'package:app/core/widgets/energy_icon.dart';
import 'package:app/core/widgets/primary_button.dart';
import 'package:app/features/profile/application/profile_notifier.dart';
import 'package:app/features/profile/domain/energy_state.dart';
import 'package:app/features/store/presentation/widgets/energy_depleted_bottom_sheet.dart';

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

void main() {
  group('EnergyDepletedBottomSheet Widget Tests', () {
    testWidgets(
        'başlık, sayaç kartı, 1 Enerji butonu ve Vazgeç butonunu gösterir; açıklama metni ve Botla Oyna butonu bulunmaz',
        (tester) async {
      final now = DateTime.now().millisecondsSinceEpoch;
      final nextAt = now + (18 * 60 + 40) * 1000;

      final energy = EnergyState(
        enabled: true,
        current: 0,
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
              body: EnergyDepletedBottomSheet(
                energy: energy,
                userCoins: 50,
                serverNowMs: now,
              ),
            ),
          ),
        ),
      );

      // Kalan / beklenen öğeler
      expect(find.text('Enerjin bitti'), findsOneWidget);
      expect(find.textContaining('18:40'), findsOneWidget);
      expect(find.text('1 Enerji  ·  20 Jeton'), findsOneWidget);
      expect(find.text('Vazgeç'), findsOneWidget);
      expect(find.byKey(const Key('energy_sheet_buy_button')), findsOneWidget);
      expect(find.byKey(const Key('energy_sheet_cancel_button')), findsOneWidget);
      expect(find.byType(EnergyIcon), findsNWidgets(2));

      // Kaldırılan öğeler (açıklama metni ve Botla Oyna butonu)
      expect(
        find.text('Sıralı online maç oynamak için en az 1 enerjiye ihtiyacın var.'),
        findsNothing,
      );
      expect(find.text('Botla Oyna'), findsNothing);
      expect(find.byKey(const Key('energy_sheet_bot_button')), findsNothing);

      // Sayaç kartının arka plan renginin kaldırıldığı (şeffaf/dolgusuz zemin) doğrulanır
      final countdownRowFinder = find.ancestor(
        of: find.textContaining('18:40'),
        matching: find.byType(Container),
      );
      final containerWidget = tester.widget<Container>(countdownRowFinder.first);
      final decoration = containerWidget.decoration as BoxDecoration?;
      expect(decoration, isNotNull);
      expect(decoration!.color, isNull); // Dolgusuz / şeffaf zemin
      expect(decoration.border, isNotNull); // Kenarlık korunur
      expect(decoration.border!.top.color, AppColors.mint);
    });

    testWidgets(
        'enerji dolu değilken (current < max) ve hak varken Enerji başlığı ile aktif reklam butonu gösterir',
        (tester) async {
      final now = DateTime.now().millisecondsSinceEpoch;
      final energy = EnergyState(
        enabled: true,
        current: 3,
        max: 5,
        nextEnergyAtMs: now + 600000,
        packs: const [EnergyPack(id: 'one', cost: 20, energy: 1)],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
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
                    energy: AdRewardQuota(remaining: 2, cap: 3),
                    coins: AdRewardQuota(remaining: 10, cap: 10),
                  ),
                ),
              ),
            ),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: EnergyPanelBottomSheet(
                energy: energy,
                userCoins: 100,
                serverNowMs: now,
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Enerji'), findsOneWidget);
      expect(find.text('Enerjin bitti'), findsNothing);
      expect(find.textContaining('Mevcut enerjin: 3/5'), findsOneWidget);
      expect(find.byKey(const Key('energy_sheet_watch_ad_button')), findsOneWidget);
      expect(find.text('Reklam İzle · +1 Enerji'), findsOneWidget);
      expect(find.text('Bugün kalan: 2/3'), findsOneWidget);
      expect(find.byKey(const Key('energy_sheet_ad_full_button')), findsNothing);
    });

    testWidgets(
        'enerji doluyken (current == max) reklam alanı pasif "Enerjin dolu" gösterir ve satın alma butonu pasiftir',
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
                    energy: AdRewardQuota(remaining: 3, cap: 3),
                    coins: AdRewardQuota(remaining: 10, cap: 10),
                  ),
                ),
              ),
            ),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: EnergyPanelBottomSheet(
                energy: energy,
                userCoins: 100,
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Enerji'), findsOneWidget);
      expect(find.text('Enerjin dolu (5/5).'), findsOneWidget);
      expect(find.byKey(const Key('energy_sheet_ad_full_button')), findsOneWidget);
      expect(find.text('Enerjin dolu'), findsOneWidget);
      expect(find.byKey(const Key('energy_sheet_watch_ad_button')), findsNothing);

      final buyButton = tester.widget<PrimaryButton>(
        find.byKey(const Key('energy_sheet_buy_button')),
      );
      expect(buyButton.onPressed, isNull);
    });

    testWidgets(
        'günlük enerji reklamı hakkı bittiğinde "Yarın tekrar" ve 0/3 gösterir',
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
                    energy: AdRewardQuota(remaining: 0, cap: 3),
                    coins: AdRewardQuota(remaining: 10, cap: 10),
                  ),
                ),
              ),
            ),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: EnergyPanelBottomSheet(
                energy: energy,
                userCoins: 100,
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.byKey(const Key('energy_sheet_watch_ad_button')), findsOneWidget);
      expect(find.text('Yarın tekrar'), findsOneWidget);
      expect(find.text('Bugün kalan: 0/3'), findsOneWidget);
    });

    testWidgets(
        '409 energy_full dönüşünde hata göstermeden buton pasife ("Enerjin dolu") döner',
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
                    energy: AdRewardQuota(remaining: 3, cap: 3),
                    coins: AdRewardQuota(remaining: 10, cap: 10),
                  ),
                ),
              ),
            ),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: EnergyPanelBottomSheet(
                energy: energy,
                userCoins: 100,
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      await tester.tap(find.byKey(const Key('energy_sheet_watch_ad_button')));
      await tester.pumpAndSettle();

      // Hata SnackBar'ı gösterilmemeli
      expect(find.text('Enerjin zaten dolu.'), findsNothing);
      // Buton pasife dönmeli
      expect(find.byKey(const Key('energy_sheet_ad_full_button')), findsOneWidget);
      expect(find.text('Enerjin dolu'), findsOneWidget);
      expect(find.byKey(const Key('energy_sheet_watch_ad_button')), findsNothing);
    });
  });
}

