import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:app/features/profile/data/profile_repository.dart';
import 'package:app/features/profile/domain/economy_config.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('EconomyConfig', () {
    test('fromJson tam alanlarla tüm sunucu değerlerini doğru ayrıştırır', () {
      final cfg = EconomyConfig.fromJson({
        'version': 2,
        'coins': {'win': 24, 'loss': 12, 'disconnectWin': 24},
        'energy': {
          'max': 6,
          'regenSeconds': 900,
          'costPerMatch': 2,
          'packOneCost': 25,
          'packFullCost': 95,
        },
        'ads': {
          'enabled': false,
          'energyAmount': 2,
          'energyDailyCap': 8,
          'coinsAmount': 20,
          'coinsDailyCap': 6,
          'minIntervalSeconds': 45,
        },
        'powerups': {
          'extraTimeCost': 40,
          'extraTimeSeconds': 7,
          'extraTimeMaxUses': 2,
          'giveAnswerCost': 60,
          'giveAnswerMaxUses': 2,
        },
      });

      expect(cfg.version, 2);
      expect(cfg.coins.win, 24);
      expect(cfg.coins.loss, 12);
      expect(cfg.coins.disconnectWin, 24);
      expect(cfg.energy.max, 6);
      expect(cfg.energy.regenSeconds, 900);
      expect(cfg.energy.regenMinutes, 15);
      expect(cfg.energy.costPerMatch, 2);
      expect(cfg.energy.packOneCost, 25);
      expect(cfg.energy.packFullCost, 95);
      expect(cfg.ads.enabled, isFalse);
      expect(cfg.ads.energyAmount, 2);
      expect(cfg.ads.energyDailyCap, 8);
      expect(cfg.ads.coinsAmount, 20);
      expect(cfg.ads.coinsDailyCap, 6);
      expect(cfg.ads.minIntervalSeconds, 45);
      expect(cfg.powerups.extraTimeCost, 40);
      expect(cfg.powerups.extraTimeSeconds, 7);
      expect(cfg.powerups.extraTimeMaxUses, 2);
      expect(cfg.powerups.giveAnswerCost, 60);
      expect(cfg.powerups.giveAnswerMaxUses, 2);
    });

    test('fromJson null ise fallback değerlerini üretir', () {
      expect(EconomyConfig.fromJson(null), const EconomyConfig.fallback());
    });

    test('fromJson eksik veya hatalı tipli alanlarda ilgili alan için fallback kullanır', () {
      final cfg = EconomyConfig.fromJson({
        'version': 'bad',
        'coins': {'win': 'otuz', 'loss': -5},
        'energy': {'max': 0, 'regenSeconds': null, 'packOneCost': 'yirmi'},
        'ads': {'enabled': 'true', 'coinsAmount': -1},
        'powerups': {'extraTimeCost': -10, 'giveAnswerCost': 'elli'},
      });

      const fb = EconomyConfig.fallback();
      expect(cfg.version, fb.version);
      expect(cfg.coins.win, fb.coins.win);
      expect(cfg.coins.loss, fb.coins.loss);
      expect(cfg.coins.disconnectWin, fb.coins.disconnectWin);
      expect(cfg.energy.max, fb.energy.max);
      expect(cfg.energy.regenSeconds, fb.energy.regenSeconds);
      expect(cfg.energy.packOneCost, fb.energy.packOneCost);
      expect(cfg.ads.enabled, fb.ads.enabled);
      expect(cfg.ads.coinsAmount, fb.ads.coinsAmount);
      expect(cfg.powerups.extraTimeCost, fb.powerups.extraTimeCost);
      expect(cfg.powerups.giveAnswerCost, fb.powerups.giveAnswerCost);
    });
  });

  group('LocalProfileRepository EconomyConfig cache', () {
    test('kaydet ve oku roundtrip çalışır', () async {
      SharedPreferences.setMockInitialValues({});
      const repo = LocalProfileRepository();
      final custom = EconomyConfig.fromJson({
        'version': 3,
        'coins': {'win': 24, 'loss': 12, 'disconnectWin': 24},
        'energy': {
          'max': 6,
          'regenSeconds': 1200,
          'costPerMatch': 1,
          'packOneCost': 20,
          'packFullCost': 80,
        },
        'ads': {
          'enabled': true,
          'energyAmount': 1,
          'energyDailyCap': 10,
          'coinsAmount': 15,
          'coinsDailyCap': 10,
          'minIntervalSeconds': 60,
        },
        'powerups': {
          'extraTimeCost': 35,
          'extraTimeSeconds': 5,
          'extraTimeMaxUses': 1,
          'giveAnswerCost': 60,
          'giveAnswerMaxUses': 1,
        },
      });

      await repo.setEconomyConfig(custom);
      final loaded = await repo.getEconomyConfig();
      expect(loaded, equals(custom));
    });

    test('bozuk önbellek verisi sessizce null döner (fallback kullanılır)', () async {
      SharedPreferences.setMockInitialValues({
        LocalProfileRepository.keyEconomyConfig: '{not-valid-json',
      });
      const repo = LocalProfileRepository();
      expect(await repo.getEconomyConfig(), isNull);
    });
  });
}
