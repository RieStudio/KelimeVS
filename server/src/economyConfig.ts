export interface EconomyEnv {
  readonly START_COINS?: string;
  readonly WIN_COINS?: string;
  readonly LOSS_COINS?: string;
  readonly DISCONNECT_WIN_COINS?: string;
  readonly DISCONNECT_LOSS_COINS?: string;
  readonly DRAW_COINS?: string;
  readonly FIRST_WIN_BONUS?: string;
  readonly STREAK3_BONUS?: string;
  readonly STREAK5_BONUS?: string;
  readonly STREAK_BONUS_DAILY_CAP?: string;
  readonly COMEBACK_BONUS?: string;
  readonly COMEBACK_DAILY_CAP?: string;
  readonly COMEBACK_MIN_LOSSES?: string;
  readonly TEMPO_FULL_MATCHES?: string;
  readonly TEMPO_REDUCED_MATCHES?: string;
  readonly TEMPO_REDUCED_PERCENT?: string;
  readonly TEMPO_FLOOR_PERCENT?: string;
  readonly DAILY_MATCH_COIN_CAP?: string;
  readonly EXTRA_TIME_COST?: string;
  readonly EXTRA_TIME_SECONDS?: string;
  readonly GIVE_ANSWER_COST?: string;
  readonly ENERGY_ENABLED?: string;
  readonly ENERGY_TEST_UIDS?: string;
  readonly ENERGY_MAX?: string;
  readonly ENERGY_REGEN_MINUTES?: string;
  readonly ENERGY_COST_PER_MATCH?: string;
  readonly ENERGY_PACK_ONE_COST?: string;
  readonly ENERGY_PACK_FULL_COST?: string;
  readonly AD_REWARDS_ENABLED?: string;
  readonly AD_REWARD_ENERGY_AMOUNT?: string;
  readonly AD_REWARD_ENERGY_DAILY_CAP?: string;
  readonly AD_REWARD_COINS_AMOUNT?: string;
  readonly AD_REWARD_COINS_DAILY_CAP?: string;
  readonly AD_REWARD_MIN_INTERVAL_SECONDS?: string;
  readonly LEADERBOARD_PAIR_WIN_CAP?: string;
}

export interface EconomyConfig {
  readonly version: number;
  readonly timezone: 'Europe/Istanbul';
  readonly coins: {
    readonly startCoins: number;
    readonly winCoins: number;
    readonly lossCoins: number;
    readonly disconnectWinCoins: number;
    readonly disconnectLossCoins: number;
    readonly drawCoins: number;
    readonly firstWinBonus: number;
    readonly streak3Bonus: number;
    readonly streak5Bonus: number;
    readonly streakBonusDailyCap: number;
    readonly comebackBonus: number;
    readonly comebackDailyCap: number;
    readonly comebackMinLosses: number;
    readonly tempo: {
      readonly fullMatches: number;
      readonly reducedMatches: number;
      readonly reducedPercent: number;
      readonly floorPercent: number;
    };
    readonly dailyMatchCap: number | null;
  };
  readonly energy: {
    readonly enabled: boolean;
    readonly max: number;
    readonly regenMinutes: number;
    readonly costPerMatch: number;
    readonly packOneCost: number;
    readonly packFullCost: number;
  };
  readonly ads: {
    readonly enabled: boolean;
    readonly energyAmount: number;
    readonly energyDailyCap: number;
    readonly coinsAmount: number;
    readonly coinsDailyCap: number;
    readonly minIntervalSeconds: number;
  };
  readonly powerups: {
    readonly extraTimeCost: number;
    readonly extraTimeSeconds: number;
    readonly extraTimeMaxUses: number;
    readonly giveAnswerCost: number;
    readonly giveAnswerMaxUses: number;
  };
  readonly solo: {
    readonly minWinSeconds: number;
    readonly minLossSeconds: number;
    readonly dailySafetyCap: number;
    readonly voidDailyRefundCap: number;
  };
  readonly leaderboard: {
    readonly pairWinCap: number;
  };
}

export interface PublicEconomyConfig {
  readonly version: number;
  readonly coins: {
    readonly win: number;
    readonly loss: number;
    readonly disconnectWin: number;
    readonly drawCoins: number;
    readonly firstWinBonus: number;
    readonly streak3Bonus: number;
    readonly streak5Bonus: number;
    readonly streakBonusDailyCap: number;
    readonly comebackBonus: number;
    readonly comebackDailyCap: number;
    readonly comebackMinLosses: number;
    readonly tempo: {
      readonly fullMatches: number;
      readonly reducedMatches: number;
      readonly reducedPercent: number;
      readonly floorPercent: number;
    };
  };
  readonly energy: {
    readonly max: number;
    readonly regenSeconds: number;
    readonly costPerMatch: number;
    readonly packOneCost: number;
    readonly packFullCost: number;
  };
  readonly ads: {
    readonly enabled: boolean;
    readonly energyAmount: number;
    readonly energyDailyCap: number;
    readonly coinsAmount: number;
    readonly coinsDailyCap: number;
    readonly minIntervalSeconds: number;
  };
  readonly powerups: {
    readonly extraTimeCost: number;
    readonly extraTimeSeconds: number;
    readonly extraTimeMaxUses: number;
    readonly giveAnswerCost: number;
    readonly giveAnswerMaxUses: number;
  };
}

export const ECONOMY_CONFIG_DEFAULTS: EconomyConfig = {
  version: 1,
  timezone: 'Europe/Istanbul',
  coins: {
    startCoins: 100,
    winCoins: 24,
    lossCoins: 12,
    disconnectWinCoins: 24,
    disconnectLossCoins: 0,
    drawCoins: 6,
    firstWinBonus: 20,
    streak3Bonus: 10,
    streak5Bonus: 15,
    streakBonusDailyCap: 25,
    comebackBonus: 8,
    comebackDailyCap: 2,
    comebackMinLosses: 2,
    tempo: {
      fullMatches: 15,
      reducedMatches: 30,
      reducedPercent: 70,
      floorPercent: 40,
    },
    dailyMatchCap: null,
  },
  energy: {
    enabled: false,
    max: 5,
    regenMinutes: 20,
    costPerMatch: 1,
    packOneCost: 20,
    packFullCost: 80,
  },
  ads: {
    enabled: true,
    energyAmount: 1,
    energyDailyCap: 10,
    coinsAmount: 15,
    coinsDailyCap: 10,
    minIntervalSeconds: 60,
  },
  powerups: {
    extraTimeCost: 30,
    extraTimeSeconds: 5,
    extraTimeMaxUses: 1,
    giveAnswerCost: 50,
    giveAnswerMaxUses: 1,
  },
  solo: {
    minWinSeconds: 20,
    minLossSeconds: 20,
    dailySafetyCap: 1000,
    voidDailyRefundCap: 5,
  },
  leaderboard: {
    pairWinCap: 60,
  },
};

function parsePositiveInt(raw: string | undefined, fallback: number): number {
  if (raw === undefined) return fallback;
  const parsed = parseInt(raw, 10);
  return Number.isFinite(parsed) && parsed > 0 ? parsed : fallback;
}

function parseNonNegativeInt(raw: string | undefined, fallback: number): number {
  if (raw === undefined) return fallback;
  const parsed = parseInt(raw, 10);
  return Number.isFinite(parsed) && parsed >= 0 ? parsed : fallback;
}

function parseDailyMatchCap(raw: string | undefined): number | null {
  const normalized = raw?.trim().toLowerCase();
  if (!normalized || normalized === 'unlimited') {
    return null;
  }
  const parsed = parseInt(normalized, 10);
  return Number.isFinite(parsed) && parsed > 0 ? parsed : null;
}

function parseAdsEnabled(raw: string | undefined): boolean {
  if (raw === undefined) return ECONOMY_CONFIG_DEFAULTS.ads.enabled;
  return raw.trim().toLowerCase() === 'true';
}

function parseLeaderboardPairWinCap(raw: string | undefined): number {
  if (raw === undefined || raw === null || raw.trim() === '') {
    return ECONOMY_CONFIG_DEFAULTS.leaderboard.pairWinCap;
  }
  const parsed = parseInt(raw, 10);
  return Number.isFinite(parsed) ? parsed : ECONOMY_CONFIG_DEFAULTS.leaderboard.pairWinCap;
}

export function getEconomyConfig(env: EconomyEnv = {}): EconomyConfig {
  return {
    version: ECONOMY_CONFIG_DEFAULTS.version,
    timezone: ECONOMY_CONFIG_DEFAULTS.timezone,
    coins: {
      startCoins: parseNonNegativeInt(env.START_COINS, ECONOMY_CONFIG_DEFAULTS.coins.startCoins),
      winCoins: parseNonNegativeInt(env.WIN_COINS, ECONOMY_CONFIG_DEFAULTS.coins.winCoins),
      lossCoins: parseNonNegativeInt(env.LOSS_COINS, ECONOMY_CONFIG_DEFAULTS.coins.lossCoins),
      disconnectWinCoins: parseNonNegativeInt(
        env.DISCONNECT_WIN_COINS,
        ECONOMY_CONFIG_DEFAULTS.coins.disconnectWinCoins
      ),
      disconnectLossCoins: parseNonNegativeInt(
        env.DISCONNECT_LOSS_COINS,
        ECONOMY_CONFIG_DEFAULTS.coins.disconnectLossCoins
      ),
      drawCoins: parseNonNegativeInt(
        env.DRAW_COINS,
        ECONOMY_CONFIG_DEFAULTS.coins.drawCoins
      ),
      firstWinBonus: parseNonNegativeInt(
        env.FIRST_WIN_BONUS,
        ECONOMY_CONFIG_DEFAULTS.coins.firstWinBonus
      ),
      streak3Bonus: parseNonNegativeInt(
        env.STREAK3_BONUS,
        ECONOMY_CONFIG_DEFAULTS.coins.streak3Bonus
      ),
      streak5Bonus: parseNonNegativeInt(
        env.STREAK5_BONUS,
        ECONOMY_CONFIG_DEFAULTS.coins.streak5Bonus
      ),
      streakBonusDailyCap: parseNonNegativeInt(
        env.STREAK_BONUS_DAILY_CAP,
        ECONOMY_CONFIG_DEFAULTS.coins.streakBonusDailyCap
      ),
      comebackBonus: parseNonNegativeInt(
        env.COMEBACK_BONUS,
        ECONOMY_CONFIG_DEFAULTS.coins.comebackBonus
      ),
      comebackDailyCap: parseNonNegativeInt(
        env.COMEBACK_DAILY_CAP,
        ECONOMY_CONFIG_DEFAULTS.coins.comebackDailyCap
      ),
      comebackMinLosses: parsePositiveInt(
        env.COMEBACK_MIN_LOSSES,
        ECONOMY_CONFIG_DEFAULTS.coins.comebackMinLosses
      ),
      tempo: {
        fullMatches: parsePositiveInt(
          env.TEMPO_FULL_MATCHES,
          ECONOMY_CONFIG_DEFAULTS.coins.tempo.fullMatches
        ),
        reducedMatches: parsePositiveInt(
          env.TEMPO_REDUCED_MATCHES,
          ECONOMY_CONFIG_DEFAULTS.coins.tempo.reducedMatches
        ),
        reducedPercent: parsePositiveInt(
          env.TEMPO_REDUCED_PERCENT,
          ECONOMY_CONFIG_DEFAULTS.coins.tempo.reducedPercent
        ),
        floorPercent: parsePositiveInt(
          env.TEMPO_FLOOR_PERCENT,
          ECONOMY_CONFIG_DEFAULTS.coins.tempo.floorPercent
        ),
      },
      dailyMatchCap: parseDailyMatchCap(env.DAILY_MATCH_COIN_CAP),
    },
    energy: {
      enabled: env.ENERGY_ENABLED === 'true',
      max: parsePositiveInt(env.ENERGY_MAX, ECONOMY_CONFIG_DEFAULTS.energy.max),
      regenMinutes: parsePositiveInt(
        env.ENERGY_REGEN_MINUTES,
        ECONOMY_CONFIG_DEFAULTS.energy.regenMinutes
      ),
      costPerMatch: parsePositiveInt(
        env.ENERGY_COST_PER_MATCH,
        ECONOMY_CONFIG_DEFAULTS.energy.costPerMatch
      ),
      packOneCost: parseNonNegativeInt(
        env.ENERGY_PACK_ONE_COST,
        ECONOMY_CONFIG_DEFAULTS.energy.packOneCost
      ),
      packFullCost: parseNonNegativeInt(
        env.ENERGY_PACK_FULL_COST,
        ECONOMY_CONFIG_DEFAULTS.energy.packFullCost
      ),
    },
    ads: {
      enabled: parseAdsEnabled(env.AD_REWARDS_ENABLED),
      energyAmount: parsePositiveInt(
        env.AD_REWARD_ENERGY_AMOUNT,
        ECONOMY_CONFIG_DEFAULTS.ads.energyAmount
      ),
      energyDailyCap: parseNonNegativeInt(
        env.AD_REWARD_ENERGY_DAILY_CAP,
        ECONOMY_CONFIG_DEFAULTS.ads.energyDailyCap
      ),
      coinsAmount: parsePositiveInt(
        env.AD_REWARD_COINS_AMOUNT,
        ECONOMY_CONFIG_DEFAULTS.ads.coinsAmount
      ),
      coinsDailyCap: parseNonNegativeInt(
        env.AD_REWARD_COINS_DAILY_CAP,
        ECONOMY_CONFIG_DEFAULTS.ads.coinsDailyCap
      ),
      minIntervalSeconds: parseNonNegativeInt(
        env.AD_REWARD_MIN_INTERVAL_SECONDS,
        ECONOMY_CONFIG_DEFAULTS.ads.minIntervalSeconds
      ),
    },
    powerups: {
      extraTimeCost: parseNonNegativeInt(
        env.EXTRA_TIME_COST,
        ECONOMY_CONFIG_DEFAULTS.powerups.extraTimeCost
      ),
      extraTimeSeconds: parsePositiveInt(
        env.EXTRA_TIME_SECONDS,
        ECONOMY_CONFIG_DEFAULTS.powerups.extraTimeSeconds
      ),
      extraTimeMaxUses: ECONOMY_CONFIG_DEFAULTS.powerups.extraTimeMaxUses,
      giveAnswerCost: parseNonNegativeInt(
        env.GIVE_ANSWER_COST,
        ECONOMY_CONFIG_DEFAULTS.powerups.giveAnswerCost
      ),
      giveAnswerMaxUses: ECONOMY_CONFIG_DEFAULTS.powerups.giveAnswerMaxUses,
    },
    solo: { ...ECONOMY_CONFIG_DEFAULTS.solo },
    leaderboard: {
      pairWinCap: parseLeaderboardPairWinCap(env.LEADERBOARD_PAIR_WIN_CAP),
    },
  };
}

export function toPublicEconomyConfig(config: EconomyConfig): PublicEconomyConfig {
  return {
    version: config.version,
    coins: {
      win: config.coins.winCoins,
      loss: config.coins.lossCoins,
      disconnectWin: config.coins.disconnectWinCoins,
      drawCoins: config.coins.drawCoins,
      firstWinBonus: config.coins.firstWinBonus,
      streak3Bonus: config.coins.streak3Bonus,
      streak5Bonus: config.coins.streak5Bonus,
      streakBonusDailyCap: config.coins.streakBonusDailyCap,
      comebackBonus: config.coins.comebackBonus,
      comebackDailyCap: config.coins.comebackDailyCap,
      comebackMinLosses: config.coins.comebackMinLosses,
      tempo: config.coins.tempo,
    },
    energy: {
      max: config.energy.max,
      regenSeconds: config.energy.regenMinutes * 60,
      costPerMatch: config.energy.costPerMatch,
      packOneCost: config.energy.packOneCost,
      packFullCost: config.energy.packFullCost,
    },
    ads: {
      enabled: config.ads.enabled,
      energyAmount: config.ads.energyAmount,
      energyDailyCap: config.ads.energyDailyCap,
      coinsAmount: config.ads.coinsAmount,
      coinsDailyCap: config.ads.coinsDailyCap,
      minIntervalSeconds: config.ads.minIntervalSeconds,
    },
    powerups: {
      extraTimeCost: config.powerups.extraTimeCost,
      extraTimeSeconds: config.powerups.extraTimeSeconds,
      extraTimeMaxUses: config.powerups.extraTimeMaxUses,
      giveAnswerCost: config.powerups.giveAnswerCost,
      giveAnswerMaxUses: config.powerups.giveAnswerMaxUses,
    },
  };
}
