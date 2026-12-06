import 'package:flutter/foundation.dart';

import '../../../core/ads/ad_rewards_state.dart';
import '../../../core/config/app_config.dart';
import '../../game/data/powerup_api_client.dart';
import 'energy_state.dart';

Map<String, dynamic>? _asStringMap(dynamic value) {
  if (value is Map<String, dynamic>) return value;
  if (value is Map) return Map<String, dynamic>.from(value);
  return null;
}

int _parseIntWithMin(
  dynamic value, {
  required int fallback,
  required int min,
}) {
  if (value is num) {
    final v = value.toInt();
    if (v >= min) return v;
  }
  return fallback;
}

@immutable
class EconomyTempoConfig {
  final int fullMatches;
  final int reducedMatches;
  final int reducedPercent;
  final int floorPercent;

  const EconomyTempoConfig({
    required this.fullMatches,
    required this.reducedMatches,
    required this.reducedPercent,
    required this.floorPercent,
  });

  const EconomyTempoConfig.fallback()
      : fullMatches = 15,
        reducedMatches = 30,
        reducedPercent = 70,
        floorPercent = 40;

  factory EconomyTempoConfig.fromJson(Map<String, dynamic>? json) {
    const fb = EconomyTempoConfig.fallback();
    if (json == null) return fb;
    return EconomyTempoConfig(
      fullMatches: _parseIntWithMin(
        json['fullMatches'],
        fallback: fb.fullMatches,
        min: 1,
      ),
      reducedMatches: _parseIntWithMin(
        json['reducedMatches'],
        fallback: fb.reducedMatches,
        min: 1,
      ),
      reducedPercent: _parseIntWithMin(
        json['reducedPercent'],
        fallback: fb.reducedPercent,
        min: 1,
      ),
      floorPercent: _parseIntWithMin(
        json['floorPercent'],
        fallback: fb.floorPercent,
        min: 1,
      ),
    );
  }

  Map<String, dynamic> toJson() => {
        'fullMatches': fullMatches,
        'reducedMatches': reducedMatches,
        'reducedPercent': reducedPercent,
        'floorPercent': floorPercent,
      };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is EconomyTempoConfig &&
          runtimeType == other.runtimeType &&
          fullMatches == other.fullMatches &&
          reducedMatches == other.reducedMatches &&
          reducedPercent == other.reducedPercent &&
          floorPercent == other.floorPercent;

  @override
  int get hashCode =>
      Object.hash(fullMatches, reducedMatches, reducedPercent, floorPercent);
}

@immutable
class EconomyCoinsConfig {
  final int win;
  final int loss;
  final int disconnectWin;
  final int firstWinBonus;
  final int streak3Bonus;
  final int streak5Bonus;
  final int comebackBonus;
  final int comebackMinLosses;
  final EconomyTempoConfig tempo;

  const EconomyCoinsConfig({
    required this.win,
    required this.loss,
    required this.disconnectWin,
    this.firstWinBonus = 20,
    this.streak3Bonus = 10,
    this.streak5Bonus = 15,
    this.comebackBonus = 8,
    this.comebackMinLosses = 2,
    this.tempo = const EconomyTempoConfig.fallback(),
  });

  const EconomyCoinsConfig.fallback()
      : win = AppConfig.matchWinCoinReward,
        loss = AppConfig.matchLoseCoinReward,
        disconnectWin = AppConfig.matchWinCoinReward,
        firstWinBonus = 20,
        streak3Bonus = 10,
        streak5Bonus = 15,
        comebackBonus = 8,
        comebackMinLosses = 2,
        tempo = const EconomyTempoConfig.fallback();

  factory EconomyCoinsConfig.fromJson(Map<String, dynamic>? json) {
    const fb = EconomyCoinsConfig.fallback();
    if (json == null) return fb;
    return EconomyCoinsConfig(
      win: _parseIntWithMin(json['win'], fallback: fb.win, min: 0),
      loss: _parseIntWithMin(json['loss'], fallback: fb.loss, min: 0),
      disconnectWin: _parseIntWithMin(
        json['disconnectWin'],
        fallback: fb.disconnectWin,
        min: 0,
      ),
      firstWinBonus: _parseIntWithMin(
        json['firstWinBonus'],
        fallback: fb.firstWinBonus,
        min: 0,
      ),
      streak3Bonus: _parseIntWithMin(
        json['streak3Bonus'],
        fallback: fb.streak3Bonus,
        min: 0,
      ),
      streak5Bonus: _parseIntWithMin(
        json['streak5Bonus'],
        fallback: fb.streak5Bonus,
        min: 0,
      ),
      comebackBonus: _parseIntWithMin(
        json['comebackBonus'],
        fallback: fb.comebackBonus,
        min: 0,
      ),
      comebackMinLosses: _parseIntWithMin(
        json['comebackMinLosses'],
        fallback: fb.comebackMinLosses,
        min: 1,
      ),
      tempo: EconomyTempoConfig.fromJson(_asStringMap(json['tempo'])),
    );
  }

  Map<String, dynamic> toJson() => {
        'win': win,
        'loss': loss,
        'disconnectWin': disconnectWin,
        'firstWinBonus': firstWinBonus,
        'streak3Bonus': streak3Bonus,
        'streak5Bonus': streak5Bonus,
        'comebackBonus': comebackBonus,
        'comebackMinLosses': comebackMinLosses,
        'tempo': tempo.toJson(),
      };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is EconomyCoinsConfig &&
          runtimeType == other.runtimeType &&
          win == other.win &&
          loss == other.loss &&
          disconnectWin == other.disconnectWin &&
          firstWinBonus == other.firstWinBonus &&
          streak3Bonus == other.streak3Bonus &&
          streak5Bonus == other.streak5Bonus &&
          comebackBonus == other.comebackBonus &&
          comebackMinLosses == other.comebackMinLosses &&
          tempo == other.tempo;

  @override
  int get hashCode => Object.hash(
        win,
        loss,
        disconnectWin,
        firstWinBonus,
        streak3Bonus,
        streak5Bonus,
        comebackBonus,
        comebackMinLosses,
        tempo,
      );
}

@immutable
class EconomyEnergyConfig {
  final int max;
  final int overflowMax;
  final int regenSeconds;
  final int costPerMatch;
  final int perEnergyCost;
  final int packOneCost;
  final int packFullCost;
  final int coinPurchaseDailyCap;
  final List<int> winRefundMatches;
  final int lossBreathStreak;

  const EconomyEnergyConfig({
    required this.max,
    this.overflowMax = 8,
    required this.regenSeconds,
    required this.costPerMatch,
    this.perEnergyCost = 30,
    required this.packOneCost,
    required this.packFullCost,
    this.coinPurchaseDailyCap = 6,
    this.winRefundMatches = const [1, 4],
    this.lossBreathStreak = 3,
  });

  const EconomyEnergyConfig.fallback()
      : max = EnergyState.defaultMax,
        overflowMax = 8,
        regenSeconds = EnergyState.defaultRegenSeconds,
        costPerMatch = 1,
        perEnergyCost = 30,
        packOneCost = 20,
        packFullCost = 80,
        coinPurchaseDailyCap = 6,
        winRefundMatches = const [1, 4],
        lossBreathStreak = 3;

  int get regenMinutes => (regenSeconds / 60).round().clamp(1, 1440);

  factory EconomyEnergyConfig.fromJson(Map<String, dynamic>? json) {
    const fb = EconomyEnergyConfig.fallback();
    if (json == null) return fb;
    final rawWinRefunds = json['winRefundMatches'];
    List<int> parsedWinRefunds = fb.winRefundMatches;
    if (rawWinRefunds is List) {
      final list = rawWinRefunds
          .whereType<num>()
          .map((e) => e.toInt())
          .where((e) => e > 0)
          .toList();
      if (list.isNotEmpty) {
        parsedWinRefunds = List<int>.unmodifiable(list);
      }
    }
    final resolvedMax = _parseIntWithMin(json['max'], fallback: fb.max, min: 1);
    return EconomyEnergyConfig(
      max: resolvedMax,
      overflowMax: _parseIntWithMin(
        json['overflowMax'],
        fallback: fb.overflowMax,
        min: resolvedMax,
      ),
      regenSeconds: _parseIntWithMin(
        json['regenSeconds'],
        fallback: fb.regenSeconds,
        min: 1,
      ),
      costPerMatch: _parseIntWithMin(
        json['costPerMatch'],
        fallback: fb.costPerMatch,
        min: 1,
      ),
      perEnergyCost: _parseIntWithMin(
        json['perEnergyCost'],
        fallback: fb.perEnergyCost,
        min: 0,
      ),
      packOneCost: _parseIntWithMin(
        json['packOneCost'],
        fallback: fb.packOneCost,
        min: 0,
      ),
      packFullCost: _parseIntWithMin(
        json['packFullCost'],
        fallback: fb.packFullCost,
        min: 0,
      ),
      coinPurchaseDailyCap: _parseIntWithMin(
        json['coinPurchaseDailyCap'],
        fallback: fb.coinPurchaseDailyCap,
        min: 0,
      ),
      winRefundMatches: parsedWinRefunds,
      lossBreathStreak: _parseIntWithMin(
        json['lossBreathStreak'],
        fallback: fb.lossBreathStreak,
        min: 1,
      ),
    );
  }

  Map<String, dynamic> toJson() => {
        'max': max,
        'overflowMax': overflowMax,
        'regenSeconds': regenSeconds,
        'costPerMatch': costPerMatch,
        'perEnergyCost': perEnergyCost,
        'packOneCost': packOneCost,
        'packFullCost': packFullCost,
        'coinPurchaseDailyCap': coinPurchaseDailyCap,
        'winRefundMatches': winRefundMatches,
        'lossBreathStreak': lossBreathStreak,
      };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is EconomyEnergyConfig &&
          runtimeType == other.runtimeType &&
          max == other.max &&
          overflowMax == other.overflowMax &&
          regenSeconds == other.regenSeconds &&
          costPerMatch == other.costPerMatch &&
          perEnergyCost == other.perEnergyCost &&
          packOneCost == other.packOneCost &&
          packFullCost == other.packFullCost &&
          coinPurchaseDailyCap == other.coinPurchaseDailyCap &&
          listEquals(winRefundMatches, other.winRefundMatches) &&
          lossBreathStreak == other.lossBreathStreak;

  @override
  int get hashCode => Object.hash(
        max,
        overflowMax,
        regenSeconds,
        costPerMatch,
        perEnergyCost,
        packOneCost,
        packFullCost,
        coinPurchaseDailyCap,
        Object.hashAll(winRefundMatches),
        lossBreathStreak,
      );
}

@immutable
class EconomyAdsConfig {
  final bool enabled;
  final int energyAmount;
  final int energyDailyCap;
  final int coinsAmount;
  final int coinsDailyCap;
  final int minIntervalSeconds;

  const EconomyAdsConfig({
    required this.enabled,
    required this.energyAmount,
    required this.energyDailyCap,
    required this.coinsAmount,
    required this.coinsDailyCap,
    required this.minIntervalSeconds,
  });

  const EconomyAdsConfig.fallback()
      : enabled = true,
        energyAmount = AdRewardsInfo.defaultEnergyAmount,
        energyDailyCap = 10,
        coinsAmount = AdRewardsInfo.defaultCoinsAmount,
        coinsDailyCap = 10,
        minIntervalSeconds = 60;

  factory EconomyAdsConfig.fromJson(Map<String, dynamic>? json) {
    const fb = EconomyAdsConfig.fallback();
    if (json == null) return fb;
    final enabledRaw = json['enabled'];
    return EconomyAdsConfig(
      enabled: enabledRaw is bool ? enabledRaw : fb.enabled,
      energyAmount: _parseIntWithMin(
        json['energyAmount'],
        fallback: fb.energyAmount,
        min: 1,
      ),
      energyDailyCap: _parseIntWithMin(
        json['energyDailyCap'],
        fallback: fb.energyDailyCap,
        min: 0,
      ),
      coinsAmount: _parseIntWithMin(
        json['coinsAmount'],
        fallback: fb.coinsAmount,
        min: 1,
      ),
      coinsDailyCap: _parseIntWithMin(
        json['coinsDailyCap'],
        fallback: fb.coinsDailyCap,
        min: 0,
      ),
      minIntervalSeconds: _parseIntWithMin(
        json['minIntervalSeconds'],
        fallback: fb.minIntervalSeconds,
        min: 0,
      ),
    );
  }

  Map<String, dynamic> toJson() => {
        'enabled': enabled,
        'energyAmount': energyAmount,
        'energyDailyCap': energyDailyCap,
        'coinsAmount': coinsAmount,
        'coinsDailyCap': coinsDailyCap,
        'minIntervalSeconds': minIntervalSeconds,
      };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is EconomyAdsConfig &&
          runtimeType == other.runtimeType &&
          enabled == other.enabled &&
          energyAmount == other.energyAmount &&
          energyDailyCap == other.energyDailyCap &&
          coinsAmount == other.coinsAmount &&
          coinsDailyCap == other.coinsDailyCap &&
          minIntervalSeconds == other.minIntervalSeconds;

  @override
  int get hashCode => Object.hash(
        enabled,
        energyAmount,
        energyDailyCap,
        coinsAmount,
        coinsDailyCap,
        minIntervalSeconds,
      );
}

@immutable
class EconomyPowerupsConfig {
  final int extraTimeCost;
  final int extraTimeSeconds;
  final int extraTimeMaxUses;
  final int giveAnswerCost;
  final int giveAnswerMaxUses;

  const EconomyPowerupsConfig({
    required this.extraTimeCost,
    required this.extraTimeSeconds,
    required this.extraTimeMaxUses,
    required this.giveAnswerCost,
    required this.giveAnswerMaxUses,
  });

  const EconomyPowerupsConfig.fallback()
      : extraTimeCost = PowerupConstants.defaultExtraTimeCost,
        extraTimeSeconds = PowerupConstants.defaultExtraTimeSeconds,
        extraTimeMaxUses = PowerupConstants.defaultExtraTimeInitialUses,
        giveAnswerCost = PowerupConstants.defaultGiveAnswerCost,
        giveAnswerMaxUses = PowerupConstants.defaultGiveAnswerInitialUses;

  factory EconomyPowerupsConfig.fromJson(Map<String, dynamic>? json) {
    const fb = EconomyPowerupsConfig.fallback();
    if (json == null) return fb;
    return EconomyPowerupsConfig(
      extraTimeCost: _parseIntWithMin(
        json['extraTimeCost'],
        fallback: fb.extraTimeCost,
        min: 0,
      ),
      extraTimeSeconds: _parseIntWithMin(
        json['extraTimeSeconds'],
        fallback: fb.extraTimeSeconds,
        min: 1,
      ),
      extraTimeMaxUses: _parseIntWithMin(
        json['extraTimeMaxUses'],
        fallback: fb.extraTimeMaxUses,
        min: 0,
      ),
      giveAnswerCost: _parseIntWithMin(
        json['giveAnswerCost'],
        fallback: fb.giveAnswerCost,
        min: 0,
      ),
      giveAnswerMaxUses: _parseIntWithMin(
        json['giveAnswerMaxUses'],
        fallback: fb.giveAnswerMaxUses,
        min: 0,
      ),
    );
  }

  Map<String, dynamic> toJson() => {
        'extraTimeCost': extraTimeCost,
        'extraTimeSeconds': extraTimeSeconds,
        'extraTimeMaxUses': extraTimeMaxUses,
        'giveAnswerCost': giveAnswerCost,
        'giveAnswerMaxUses': giveAnswerMaxUses,
      };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is EconomyPowerupsConfig &&
          runtimeType == other.runtimeType &&
          extraTimeCost == other.extraTimeCost &&
          extraTimeSeconds == other.extraTimeSeconds &&
          extraTimeMaxUses == other.extraTimeMaxUses &&
          giveAnswerCost == other.giveAnswerCost &&
          giveAnswerMaxUses == other.giveAnswerMaxUses;

  @override
  int get hashCode => Object.hash(
        extraTimeCost,
        extraTimeSeconds,
        extraTimeMaxUses,
        giveAnswerCost,
        giveAnswerMaxUses,
      );
}

/// Sunucudan gelen (`GET /me -> economy`) veya önbellekten/yedekten üretilen
/// değişmez istemci ekonomi yapılandırması.
@immutable
class EconomyConfig {
  final int version;
  final EconomyCoinsConfig coins;
  final EconomyEnergyConfig energy;
  final EconomyAdsConfig ads;
  final EconomyPowerupsConfig powerups;

  const EconomyConfig({
    required this.version,
    required this.coins,
    required this.energy,
    required this.ads,
    required this.powerups,
  });

  const EconomyConfig.fallback()
      : version = 1,
        coins = const EconomyCoinsConfig.fallback(),
        energy = const EconomyEnergyConfig.fallback(),
        ads = const EconomyAdsConfig.fallback(),
        powerups = const EconomyPowerupsConfig.fallback();

  factory EconomyConfig.fromJson(Map<String, dynamic>? json) {
    const fb = EconomyConfig.fallback();
    if (json == null) return fb;
    return EconomyConfig(
      version: _parseIntWithMin(json['version'], fallback: fb.version, min: 1),
      coins: EconomyCoinsConfig.fromJson(_asStringMap(json['coins'])),
      energy: EconomyEnergyConfig.fromJson(_asStringMap(json['energy'])),
      ads: EconomyAdsConfig.fromJson(_asStringMap(json['ads'])),
      powerups: EconomyPowerupsConfig.fromJson(_asStringMap(json['powerups'])),
    );
  }

  Map<String, dynamic> toJson() => {
        'version': version,
        'coins': coins.toJson(),
        'energy': energy.toJson(),
        'ads': ads.toJson(),
        'powerups': powerups.toJson(),
      };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is EconomyConfig &&
          runtimeType == other.runtimeType &&
          version == other.version &&
          coins == other.coins &&
          energy == other.energy &&
          ads == other.ads &&
          powerups == other.powerups;

  @override
  int get hashCode => Object.hash(version, coins, energy, ads, powerups);
}
