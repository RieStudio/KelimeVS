import 'package:flutter/foundation.dart';

/// Sunucu tarafından desteklenen ödüllü reklam yerleri.
enum AdPlacement {
  winDouble('win_double'),
  lossBreath('loss_breath'),
  wallEnergy('wall_energy'),
  storeCoins('store_coins');

  final String wireName;
  const AdPlacement(this.wireName);

  static AdPlacement? fromWire(String? value) {
    if (value == null) return null;
    for (final p in AdPlacement.values) {
      if (p.wireName == value) return p;
    }
    return null;
  }
}

/// `loss_breath` gibi çoklu ödül seçeneği sunan yerler için ödül türü.
enum AdRewardKind {
  coins('coins'),
  energy('energy');

  final String wireName;
  const AdRewardKind(this.wireName);

  static AdRewardKind? fromWire(String? value) {
    if (value == null) return null;
    for (final k in AdRewardKind.values) {
      if (k.wireName == value) return k;
    }
    return null;
  }
}

@immutable
class AdRewardQuota {
  final int remaining;
  final int cap;
  final int? nextClaimAtMs;

  const AdRewardQuota({
    required this.remaining,
    required this.cap,
    this.nextClaimAtMs,
  });

  factory AdRewardQuota.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const AdRewardQuota(remaining: 0, cap: 0);
    return AdRewardQuota(
      remaining: (json['remaining'] as num?)?.toInt() ?? 0,
      cap: (json['cap'] as num?)?.toInt() ?? 0,
      nextClaimAtMs: (json['nextClaimAtMs'] as num?)?.toInt(),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AdRewardQuota &&
          runtimeType == other.runtimeType &&
          remaining == other.remaining &&
          cap == other.cap &&
          nextClaimAtMs == other.nextClaimAtMs;

  @override
  int get hashCode => Object.hash(remaining, cap, nextClaimAtMs);
}

@immutable
class AdRewardAmounts {
  static const int defaultWallEnergy = 2;
  static const int defaultStoreCoins = 20;
  static const int defaultLossBreathCoins = 10;
  static const int defaultLossBreathEnergy = 1;
  static const int defaultWinDoubleMaxCoins = 24;

  final int wallEnergy;
  final int storeCoins;
  final int lossBreathCoins;
  final int lossBreathEnergy;
  final int winDoubleMaxCoins;

  const AdRewardAmounts({
    this.wallEnergy = defaultWallEnergy,
    this.storeCoins = defaultStoreCoins,
    this.lossBreathCoins = defaultLossBreathCoins,
    this.lossBreathEnergy = defaultLossBreathEnergy,
    this.winDoubleMaxCoins = defaultWinDoubleMaxCoins,
  });

  factory AdRewardAmounts.fromJson(
    Map<String, dynamic>? json, {
    int? fallbackWallEnergy,
    int? fallbackStoreCoins,
  }) {
    if (json == null) {
      return AdRewardAmounts(
        wallEnergy: fallbackWallEnergy ?? defaultWallEnergy,
        storeCoins: fallbackStoreCoins ?? defaultStoreCoins,
      );
    }
    return AdRewardAmounts(
      wallEnergy: (json['wallEnergy'] as num?)?.toInt() ??
          fallbackWallEnergy ??
          defaultWallEnergy,
      storeCoins: (json['storeCoins'] as num?)?.toInt() ??
          fallbackStoreCoins ??
          defaultStoreCoins,
      lossBreathCoins: (json['lossBreathCoins'] as num?)?.toInt() ??
          defaultLossBreathCoins,
      lossBreathEnergy: (json['lossBreathEnergy'] as num?)?.toInt() ??
          defaultLossBreathEnergy,
      winDoubleMaxCoins: (json['winDoubleMaxCoins'] as num?)?.toInt() ??
          defaultWinDoubleMaxCoins,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AdRewardAmounts &&
          runtimeType == other.runtimeType &&
          wallEnergy == other.wallEnergy &&
          storeCoins == other.storeCoins &&
          lossBreathCoins == other.lossBreathCoins &&
          lossBreathEnergy == other.lossBreathEnergy &&
          winDoubleMaxCoins == other.winDoubleMaxCoins;

  @override
  int get hashCode => Object.hash(
        wallEnergy,
        storeCoins,
        lossBreathCoins,
        lossBreathEnergy,
        winDoubleMaxCoins,
      );
}

/// `GET /me` yanıtındaki `adRewards` alanı.
@immutable
class AdRewardsInfo {
  static const int defaultEnergyAmount = 1;
  static const int defaultCoinsAmount = 15;

  final bool enabled;
  final AdRewardQuota energy;
  final AdRewardQuota coins;
  final int? nextClaimAtMs;
  final int energyAmount;
  final int coinsAmount;

  /// Yer bazlı yeni alanlar (eski sunucuda null).
  final int? totalRemaining;
  final int? totalCap;
  final int? minViewSeconds;
  final Map<AdPlacement, AdRewardQuota>? placements;
  final AdRewardAmounts amounts;
  final bool ssvRequired;

  const AdRewardsInfo({
    required this.enabled,
    required this.energy,
    required this.coins,
    this.nextClaimAtMs,
    this.energyAmount = defaultEnergyAmount,
    this.coinsAmount = defaultCoinsAmount,
    this.totalRemaining,
    this.totalCap,
    this.minViewSeconds,
    this.placements,
    this.amounts = const AdRewardAmounts(),
    this.ssvRequired = false,
  });

  const AdRewardsInfo.disabled()
      : enabled = false,
        energy = const AdRewardQuota(remaining: 0, cap: 0),
        coins = const AdRewardQuota(remaining: 0, cap: 0),
        nextClaimAtMs = null,
        energyAmount = defaultEnergyAmount,
        coinsAmount = defaultCoinsAmount,
        totalRemaining = null,
        totalCap = null,
        minViewSeconds = null,
        placements = null,
        amounts = const AdRewardAmounts(),
        ssvRequired = false;

  /// Sunucu `placements` alanını döndürdüyse `true` (eski sunucuda `false`).
  bool get isPlacementAware => placements != null;

  AdRewardQuota? quotaFor(AdPlacement placement) => placements?[placement];

  int remainingFor(AdPlacement placement) {
    final map = placements;
    if (map != null) {
      final raw = map[placement]?.remaining ?? 0;
      if (totalRemaining != null && totalRemaining! < raw) {
        return totalRemaining! < 0 ? 0 : totalRemaining!;
      }
      return raw < 0 ? 0 : raw;
    }
    return switch (placement) {
      AdPlacement.wallEnergy => energy.remaining,
      AdPlacement.storeCoins => coins.remaining,
      AdPlacement.winDouble || AdPlacement.lossBreath => 0,
    };
  }

  int capFor(AdPlacement placement) {
    final map = placements;
    if (map != null) {
      return map[placement]?.cap ?? 0;
    }
    return switch (placement) {
      AdPlacement.wallEnergy => energy.cap,
      AdPlacement.storeCoins => coins.cap,
      AdPlacement.winDouble || AdPlacement.lossBreath => 0,
    };
  }

  bool canClaimPlacement(AdPlacement placement) {
    if (!enabled) return false;
    if (totalRemaining != null && totalRemaining! <= 0) return false;
    return remainingFor(placement) > 0;
  }

  factory AdRewardsInfo.fromJson(
    Map<String, dynamic>? json, {
    int? fallbackEnergyAmount,
    int? fallbackCoinsAmount,
  }) {
    final fbEnergy = fallbackEnergyAmount ?? defaultEnergyAmount;
    final fbCoins = fallbackCoinsAmount ?? defaultCoinsAmount;
    if (json == null) {
      return AdRewardsInfo(
        enabled: false,
        energy: const AdRewardQuota(remaining: 0, cap: 0),
        coins: const AdRewardQuota(remaining: 0, cap: 0),
        energyAmount: fbEnergy,
        coinsAmount: fbCoins,
      );
    }
    final enabledRaw = json['enabled'];
    final enabled = enabledRaw is bool ? enabledRaw : false;
    final energyMap = json['energy'] is Map
        ? Map<String, dynamic>.from(json['energy'] as Map)
        : null;
    final coinsMap = json['coins'] is Map
        ? Map<String, dynamic>.from(json['coins'] as Map)
        : null;
    final parsedEnergyAmount =
        (json['energyAmount'] as num?)?.toInt() ?? fbEnergy;
    final parsedCoinsAmount =
        (json['coinsAmount'] as num?)?.toInt() ?? fbCoins;

    Map<AdPlacement, AdRewardQuota>? placements;
    final rawPlacements = json['placements'];
    if (rawPlacements is Map) {
      final parsed = <AdPlacement, AdRewardQuota>{};
      for (final entry in rawPlacements.entries) {
        final placement = AdPlacement.fromWire(entry.key?.toString());
        if (placement != null && entry.value is Map) {
          parsed[placement] = AdRewardQuota.fromJson(
            Map<String, dynamic>.from(entry.value as Map),
          );
        }
      }
      placements = Map<AdPlacement, AdRewardQuota>.unmodifiable(parsed);
    }

    final rawAmounts = json['amounts'] is Map
        ? Map<String, dynamic>.from(json['amounts'] as Map)
        : null;

    return AdRewardsInfo(
      enabled: enabled,
      energy: AdRewardQuota.fromJson(energyMap),
      coins: AdRewardQuota.fromJson(coinsMap),
      nextClaimAtMs: (json['nextClaimAtMs'] as num?)?.toInt(),
      energyAmount: parsedEnergyAmount,
      coinsAmount: parsedCoinsAmount,
      totalRemaining: (json['totalRemaining'] as num?)?.toInt(),
      totalCap: (json['totalCap'] as num?)?.toInt(),
      minViewSeconds: (json['minViewSeconds'] as num?)?.toInt(),
      placements: placements,
      amounts: AdRewardAmounts.fromJson(
        rawAmounts,
        fallbackWallEnergy: parsedEnergyAmount,
        fallbackStoreCoins: parsedCoinsAmount,
      ),
      ssvRequired: json['ssvRequired'] is bool
          ? json['ssvRequired'] as bool
          : false,
    );
  }

  AdRewardsInfo copyWith({
    bool? enabled,
    AdRewardQuota? energy,
    AdRewardQuota? coins,
    int? nextClaimAtMs,
    bool clearNextClaimAtMs = false,
    int? energyAmount,
    int? coinsAmount,
    int? totalRemaining,
    int? totalCap,
    int? minViewSeconds,
    Map<AdPlacement, AdRewardQuota>? placements,
    bool clearPlacements = false,
    AdRewardAmounts? amounts,
    bool? ssvRequired,
  }) {
    return AdRewardsInfo(
      enabled: enabled ?? this.enabled,
      energy: energy ?? this.energy,
      coins: coins ?? this.coins,
      nextClaimAtMs:
          clearNextClaimAtMs ? null : (nextClaimAtMs ?? this.nextClaimAtMs),
      energyAmount: energyAmount ?? this.energyAmount,
      coinsAmount: coinsAmount ?? this.coinsAmount,
      totalRemaining: totalRemaining ?? this.totalRemaining,
      totalCap: totalCap ?? this.totalCap,
      minViewSeconds: minViewSeconds ?? this.minViewSeconds,
      placements: clearPlacements ? null : (placements ?? this.placements),
      amounts: amounts ?? this.amounts,
      ssvRequired: ssvRequired ?? this.ssvRequired,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AdRewardsInfo &&
          runtimeType == other.runtimeType &&
          enabled == other.enabled &&
          energy == other.energy &&
          coins == other.coins &&
          nextClaimAtMs == other.nextClaimAtMs &&
          energyAmount == other.energyAmount &&
          coinsAmount == other.coinsAmount &&
          totalRemaining == other.totalRemaining &&
          totalCap == other.totalCap &&
          minViewSeconds == other.minViewSeconds &&
          mapEquals(placements, other.placements) &&
          amounts == other.amounts &&
          ssvRequired == other.ssvRequired;

  @override
  int get hashCode => Object.hash(
        enabled,
        energy,
        coins,
        nextClaimAtMs,
        energyAmount,
        coinsAmount,
        totalRemaining,
        totalCap,
        minViewSeconds,
        placements == null
            ? null
            : Object.hashAll(
                placements!.entries.map((e) => Object.hash(e.key, e.value)),
              ),
        amounts,
        ssvRequired,
      );
}
