import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:app/core/strings/app_strings.dart';
import 'package:app/core/widgets/coin_pill.dart';
import 'package:app/core/widgets/energy_icon.dart';
import 'package:app/core/widgets/energy_pill.dart';
import 'package:app/features/game/data/powerup_api_client.dart';
import 'package:app/features/game/domain/energy_breakdown.dart';
import 'package:app/features/online/domain/models/online_match_state.dart';
import 'package:app/features/profile/domain/economy_config.dart';
import 'package:app/features/profile/domain/energy_state.dart';
import 'package:app/features/store/presentation/widgets/energy_tab_view.dart';

void main() {
  group('Ekonomi v2 Enerji Modelleri', () {
    test('EconomyEnergyConfig yeni alanları ayrıştırır ve eksiklerde yedeklere düşer', () {
      final fallback = EconomyEnergyConfig.fromJson(const {'max': 6});
      expect(fallback.max, 6);
      expect(fallback.overflowMax, 8);
      expect(fallback.perEnergyCost, 30);
      expect(fallback.coinPurchaseDailyCap, 6);
      expect(fallback.winRefundMatches, [1, 4]);
      expect(fallback.lossBreathStreak, 3);

      final custom = EconomyEnergyConfig.fromJson(const {
        'max': 6,
        'overflowMax': 9,
        'regenSeconds': 900,
        'costPerMatch': 1,
        'perEnergyCost': 35,
        'packOneCost': 35,
        'packFullCost': 210,
        'coinPurchaseDailyCap': 8,
        'winRefundMatches': [1, 3, 5],
        'lossBreathStreak': 4,
      });
      expect(custom.overflowMax, 9);
      expect(custom.perEnergyCost, 35);
      expect(custom.coinPurchaseDailyCap, 8);
      expect(custom.winRefundMatches, [1, 3, 5]);
      expect(custom.lossBreathStreak, 4);
    });

    test('EnergyState coinPurchase alanını okur ve eski sunucuda null bırakır', () {
      final withCap = EnergyState.fromJson(const {
        'enabled': true,
        'current': 8,
        'max': 6,
        'nextEnergyAtMs': null,
        'coinPurchase': {'remainingToday': 4, 'cap': 6},
      });
      expect(withCap.current, 8);
      expect(withCap.max, 6);
      expect(withCap.hasOverflow, isTrue);
      expect(withCap.coinPurchaseRemaining, 4);
      expect(withCap.coinPurchaseCap, 6);

      final legacy = EnergyState.fromJson(const {
        'enabled': true,
        'current': 5,
        'max': 5,
      });
      expect(legacy.coinPurchaseRemaining, isNull);
      expect(legacy.coinPurchaseCap, isNull);
    });

    test('EnergyBreakdown.tryParse tam, eksik, bozuk ve null durumları', () {
      expect(
        EnergyBreakdown.tryParse({
          'winRefund': 1,
          'breath': 0,
          'winsToday': 4,
        }),
        const EnergyBreakdown(winRefund: 1, breath: 0, winsToday: 4),
      );
      expect(EnergyBreakdown.tryParse(null), isNull);
      expect(EnergyBreakdown.tryParse({'winRefund': 1}), isNull);
      expect(
        EnergyBreakdown.tryParse({
          'winRefund': 'bir',
          'breath': 0,
          'winsToday': 1,
        }),
        isNull,
      );
    });

    test('Cevap Ver güçlendirici varsayılan fiyatı 60 olarak gelir', () {
      expect(PowerupConstants.defaultGiveAnswerCost, 60);
      expect(const EconomyPowerupsConfig.fallback().giveAnswerCost, 60);
      expect(OnlineGiveAnswerPowerupConfig.fromJson(const {}).cost, 60);
    });
  });

  group('Enerji 8/6 Taşma & Mağaza Sekmesi UI', () {
    testWidgets('EnergyPill ve CoinPill 8/6 taşma ve bonus enerji Semantics gösterir', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                EnergyPill(current: 8, max: 6),
                CoinPill(amount: 250, energyCurrent: 8, energyMax: 6),
              ],
            ),
          ),
        ),
      );

      expect(find.text('8/6'), findsNWidgets(2));
      expect(
        find.bySemanticsLabel(RegExp('8 / 6 Enerji \\(2 bonus enerji\\)')),
        findsNWidgets(2),
      );
    });

    testWidgets('EnergyTabView 8/6 iken geri sayım göstermez, 360dp + 2.0 textScale taşmaz', (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      const energy86 = EnergyState(
        enabled: true,
        current: 8,
        max: 6,
        nextEnergyAtMs: null,
        packs: [
          EnergyPack(id: 'one', cost: 30, energy: 1),
          EnergyPack(id: 'full', cost: 0, energy: 0),
        ],
        coinPurchaseRemaining: 5,
        coinPurchaseCap: 6,
      );

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: MediaQuery(
              data: const MediaQueryData(
                size: Size(360, 640),
                textScaler: TextScaler.linear(2.0),
              ),
              child: const Scaffold(
                body: EnergyTabView(energy: energy86, userCoins: 300),
              ),
            ),
          ),
        ),
      );

      expect(tester.takeException(), isNull);
      expect(find.text('8 / 6'), findsOneWidget);
      expect(find.text('+2 bonus enerji'), findsOneWidget);
      expect(find.text(AppStrings.energyFull), findsOneWidget);
      expect(find.textContaining(AppStrings.nextEnergyPrefix), findsNothing);
      expect(find.textContaining('enerji alabilirsin'), findsNothing);
      expect(find.byKey(const ValueKey('buy_energy_pack_full')), findsNothing);

      // 8 ikonun tamamı tek satırda (aynı dy) dizilir
      final iconYs = tester
          .widgetList(find.byType(EnergyIcon))
          .take(8)
          .toList();
      expect(iconYs.length, 8);
      final centers = List.generate(
        8,
        (i) => tester.getCenter(find.byType(EnergyIcon).at(i)).dy,
      );
      expect(centers.toSet().length, 1);
    });

    testWidgets('EnergyTabView 6 ve 8 ikonla hem 360dp hem geniş ekranda tek satır çizer', (tester) async {
      const energy66 = EnergyState(
        enabled: true,
        current: 6,
        max: 6,
        packs: [EnergyPack(id: 'one', cost: 30, energy: 1)],
      );

      for (final width in [360.0, 540.0]) {
        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              home: MediaQuery(
                data: MediaQueryData(
                  size: Size(width, 720),
                  textScaler: const TextScaler.linear(1.5),
                ),
                child: const Scaffold(
                  body: EnergyTabView(energy: energy66, userCoins: 100),
                ),
              ),
            ),
          ),
        );
        expect(tester.takeException(), isNull);
        final ySet = List.generate(
          6,
          (i) => tester.getCenter(find.byType(EnergyIcon).at(i)).dy,
        ).toSet();
        expect(ySet.length, 1);
      }
    });

    testWidgets('EnergyTabView eski sunucu (coinPurchase yok) ile de hatasız çalışır', (tester) async {
      const legacyEnergy = EnergyState(
        enabled: true,
        current: 3,
        max: 5,
        packs: [
          EnergyPack(id: 'one', cost: 20, energy: 1),
          EnergyPack(id: 'full', cost: 80, energy: 2),
        ],
      );

      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: EnergyTabView(energy: legacyEnergy, userCoins: 100),
            ),
          ),
        ),
      );

      expect(find.text('3 / 5'), findsOneWidget);
      expect(find.textContaining('enerji alabilirsin'), findsNothing);
      expect(find.text(AppStrings.energyPackFullDesc(2)), findsOneWidget);
    });
  });
}
