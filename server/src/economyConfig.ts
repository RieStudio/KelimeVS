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
  readonly ENERGY_OVERFLOW_MAX?: string;
  readonly ENERGY_REGEN_MINUTES?: string;
  readonly ENERGY_COST_PER_MATCH?: string;
  readonly PER_ENERGY_COST?: string;
  readonly ENERGY_PACK_ONE_COST?: string;
  readonly ENERGY_PACK_FULL_COST?: string;
  readonly ENERGY_COIN_PURCHASE_DAILY_CAP?: string;
  readonly ENERGY_WIN_REFUND_DAILY_CAP?: string;
  readonly ENERGY_LOSS_BREATH_STREAK?: string;
  readonly AD_REWARDS_ENABLED?: string;
  readonly AD_REWARD_ENERGY_AMOUNT?: string;
  readonly AD_REWARD_ENERGY_DAILY_CAP?: string;
  readonly AD_REWARD_COINS_AMOUNT?: string;
  readonly AD_REWARD_COINS_DAILY_CAP?: string;
  readonly AD_REWARD_MIN_INTERVAL_SECONDS?: string;
  readonly AD_REWARD_TOTAL_DAILY_CAP?: string;
  readonly AD_WIN_DOUBLE_DAILY_CAP?: string;
  readonly AD_LOSS_BREATH_DAILY_CAP?: string;
  readonly AD_WALL_ENERGY_DAILY_CAP?: string;
  readonly AD_STORE_COINS_DAILY_CAP?: string;
  readonly AD_WALL_ENERGY_AMOUNT?: string;
  readonly AD_STORE_COINS_AMOUNT?: string;
  readonly AD_LOSS_BREATH_COINS?: string;
  readonly AD_LOSS_BREATH_ENERGY?: string;
  readonly AD_WIN_DOUBLE_MAX_COINS?: string;
  readonly AD_STORE_COINS_COOLDOWN_SECONDS?: string;
  readonly AD_MIN_VIEW_SECONDS?: string;
  readonly AD_TOKEN_TTL_SECONDS?: string;
  readonly AD_MATCH_WINDOW_SECONDS?: string;
  readonly DAILY_CALENDAR_ENABLED?: string;
  readonly DAILY_CALENDAR_REWARDS_JSON?: string;
  readonly LEADERBOARD_PAIR_WIN_CAP?: string;
}

export interface DailyCalendarReward {
  readonly coins: number;
  readonly energy: number;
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
    readonly overflowMax: number;
    readonly regenMinutes: number;
    readonly costPerMatch: number;
    readonly perEnergyCost: number;
    readonly packOneCost: number;
    readonly packFullCost: number;
    readonly coinPurchaseDailyCap: number;
    readonly winRefundDailyCap: number;
    readonly lossBreathStreak: number;
  };
  readonly ads: {
    readonly enabled: boolean;
    readonly minIntervalSeconds: number;
    readonly totalDailyCap: number;
    readonly placements: {
      readonly win_double: number;
      readonly loss_breath: number;
      readonly wall_energy: number;
      readonly store_coins: number;
    };
    readonly placementCooldownSeconds: {
      readonly store_coins: number;
    };
    readonly amounts: {
      readonly wallEnergy: number;
      readonly storeCoins: number;
      readonly lossBreathCoins: number;
      readonly lossBreathEnergy: number;
      readonly winDoubleMaxCoins: number;
    };
    readonly minViewSeconds: number;
    readonly tokenTtlSeconds: number;
    readonly matchWindowSeconds: number;
    readonly energyAmount: number;
    readonly energyDailyCap: number;
    readonly coinsAmount: number;
    readonly coinsDailyCap: number;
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
  readonly dailyCalendar: {
    readonly enabled: boolean;
    readonly rewards: readonly DailyCalendarReward[];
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
    readonly overflowMax: number;
    readonly regenSeconds: number;
    readonly costPerMatch: number;
    readonly perEnergyCost: number;
    readonly packOneCost: number;
    readonly packFullCost: number;
    readonly coinPurchaseDailyCap: number;
    readonly winRefundDailyCap: number;
    readonly lossBreathStreak: number;
  };
  readonly ads: {
    readonly enabled: boolean;
    readonly minIntervalSeconds: number;
    readonly totalDailyCap: number;
    readonly placements: {
      readonly win_double: number;
      readonly loss_breath: number;
      readonly wall_energy: number;
      readonly store_coins: number;
    };
    readonly placementCooldownSeconds: {
      readonly store_coins: number;
    };
    readonly amounts: {
      readonly wallEnergy: number;
      readonly storeCoins: number;
      readonly lossBreathCoins: number;
      readonly lossBreathEnergy: number;
      readonly winDoubleMaxCoins: number;
    };
    readonly minViewSeconds: number;
    readonly tokenTtlSeconds: number;
    readonly matchWindowSeconds: number;
    readonly energyAmount: number;
    readonly energyDailyCap: number;
    readonly coinsAmount: number;
    readonly coinsDailyCap: number;
  };
  readonly powerups: {
    readonly extraTimeCost: number;
    readonly extraTimeSeconds: number;
    readonly extraTimeMaxUses: number;
    readonly giveAnswerCost: number;
    readonly giveAnswerMaxUses: number;
  };
  readonly dailyCalendar: {
    readonly enabled: boolean;
    readonly rewards: readonly DailyCalendarReward[];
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
    max: 6,
    overflowMax: 8,
    regenMinutes: 20,
    costPerMatch: 1,
    perEnergyCost: 30,
    packOneCost: 30,
    packFullCost: 180,
    coinPurchaseDailyCap: 6,
    winRefundDailyCap: 12,
    lossBreathStreak: 3,
  },
  ads: {
    enabled: true,
    minIntervalSeconds: 45,
    totalDailyCap: 16,
    placements: {
      win_double: 4,
      loss_breath: 3,
      wall_energy: 4,
      store_coins: 8,
    },
    placementCooldownSeconds: {
      store_coins: 300,
    },
    amounts: {
      wallEnergy: 2,
      storeCoins: 20,
      lossBreathCoins: 10,
      lossBreathEnergy: 1,
      winDoubleMaxCoins: 24,
    },
    minViewSeconds: 12,
    tokenTtlSeconds: 600,
    matchWindowSeconds: 600,
    energyAmount: 2,
    energyDailyCap: 4,
    coinsAmount: 20,
    coinsDailyCap: 8,
  },
  powerups: {
    extraTimeCost: 30,
    extraTimeSeconds: 5,
    extraTimeMaxUses: 1,
    giveAnswerCost: 60,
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
  dailyCalendar: {
    enabled: true,
    rewards: [
      { coins: 20, energy: 0 },
      { coins: 25, energy: 0 },
      { coins: 30, energy: 0 },
      { coins: 15, energy: 1 },
      { coins: 40, energy: 0 },
      { coins: 20, energy: 0 },
      { coins: 60, energy: 1 },
    ],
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

function parseDailyCalendarRewards(
  raw: string | undefined,
  fallback: readonly DailyCalendarReward[]
): readonly DailyCalendarReward[] {
  if (raw === undefined || raw.trim() === '') return fallback;
  try {
    const parsed = JSON.parse(raw);
    if (!Array.isArray(parsed) || parsed.length !== 7) return fallback;
    const out: DailyCalendarReward[] = [];
    for (const item of parsed) {
      if (!item || typeof item !== 'object') return fallback;
      const coins = Number((item as Record<string, unknown>).coins);
      const energy = Number((item as Record<string, unknown>).energy);
      if (
        !Number.isInteger(coins) ||
        coins < 0 ||
        !Number.isInteger(energy) ||
        energy < 0
      ) {
        return fallback;
      }
      out.push({ coins, energy });
    }
    return out;
  } catch {
    return fallback;
  }
}

export function getEconomyConfig(env: EconomyEnv = {}): EconomyConfig {
  const energyMax = parsePositiveInt(env.ENERGY_MAX, ECONOMY_CONFIG_DEFAULTS.energy.max);
  const energyOverflowMax = Math.max(
    energyMax,
    parsePositiveInt(env.ENERGY_OVERFLOW_MAX, ECONOMY_CONFIG_DEFAULTS.energy.overflowMax)
  );
  const perEnergyCost = parseNonNegativeInt(
    env.PER_ENERGY_COST ?? env.ENERGY_PACK_ONE_COST,
    ECONOMY_CONFIG_DEFAULTS.energy.perEnergyCost
  );
  const packOneCost = parseNonNegativeInt(
    env.ENERGY_PACK_ONE_COST,
    perEnergyCost
  );
  const packFullCost = parseNonNegativeInt(
    env.ENERGY_PACK_FULL_COST,
    perEnergyCost * energyMax
  );
  const wallEnergyAmount = parsePositiveInt(
    env.AD_WALL_ENERGY_AMOUNT ?? env.AD_REWARD_ENERGY_AMOUNT,
    ECONOMY_CONFIG_DEFAULTS.ads.amounts.wallEnergy
  );
  const storeCoinsAmount = parsePositiveInt(
    env.AD_STORE_COINS_AMOUNT ?? env.AD_REWARD_COINS_AMOUNT,
    ECONOMY_CONFIG_DEFAULTS.ads.amounts.storeCoins
  );
  const wallEnergyDailyCap = parseNonNegativeInt(
    env.AD_WALL_ENERGY_DAILY_CAP ?? env.AD_REWARD_ENERGY_DAILY_CAP,
    ECONOMY_CONFIG_DEFAULTS.ads.placements.wall_energy
  );
  const storeCoinsDailyCap = parseNonNegativeInt(
    env.AD_STORE_COINS_DAILY_CAP ?? env.AD_REWARD_COINS_DAILY_CAP,
    ECONOMY_CONFIG_DEFAULTS.ads.placements.store_coins
  );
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
      max: energyMax,
      overflowMax: energyOverflowMax,
      regenMinutes: parsePositiveInt(
        env.ENERGY_REGEN_MINUTES,
        ECONOMY_CONFIG_DEFAULTS.energy.regenMinutes
      ),
      costPerMatch: parsePositiveInt(
        env.ENERGY_COST_PER_MATCH,
        ECONOMY_CONFIG_DEFAULTS.energy.costPerMatch
      ),
      perEnergyCost,
      packOneCost,
      packFullCost,
      coinPurchaseDailyCap: parseNonNegativeInt(
        env.ENERGY_COIN_PURCHASE_DAILY_CAP,
        ECONOMY_CONFIG_DEFAULTS.energy.coinPurchaseDailyCap
      ),
      winRefundDailyCap: parseNonNegativeInt(
        env.ENERGY_WIN_REFUND_DAILY_CAP,
        ECONOMY_CONFIG_DEFAULTS.energy.winRefundDailyCap
      ),
      lossBreathStreak: parsePositiveInt(
        env.ENERGY_LOSS_BREATH_STREAK,
        ECONOMY_CONFIG_DEFAULTS.energy.lossBreathStreak
      ),
    },
    ads: {
      enabled: parseAdsEnabled(env.AD_REWARDS_ENABLED),
      minIntervalSeconds: parseNonNegativeInt(
        env.AD_REWARD_MIN_INTERVAL_SECONDS,
        ECONOMY_CONFIG_DEFAULTS.ads.minIntervalSeconds
      ),
      totalDailyCap: parseNonNegativeInt(
        env.AD_REWARD_TOTAL_DAILY_CAP,
        ECONOMY_CONFIG_DEFAULTS.ads.totalDailyCap
      ),
      placements: {
        win_double: parseNonNegativeInt(
          env.AD_WIN_DOUBLE_DAILY_CAP,
          ECONOMY_CONFIG_DEFAULTS.ads.placements.win_double
        ),
        loss_breath: parseNonNegativeInt(
          env.AD_LOSS_BREATH_DAILY_CAP,
          ECONOMY_CONFIG_DEFAULTS.ads.placements.loss_breath
        ),
        wall_energy: wallEnergyDailyCap,
        store_coins: storeCoinsDailyCap,
      },
      placementCooldownSeconds: {
        store_coins: parseNonNegativeInt(
          env.AD_STORE_COINS_COOLDOWN_SECONDS,
          ECONOMY_CONFIG_DEFAULTS.ads.placementCooldownSeconds.store_coins
        ),
      },
      amounts: {
        wallEnergy: wallEnergyAmount,
        storeCoins: storeCoinsAmount,
        lossBreathCoins: parsePositiveInt(
          env.AD_LOSS_BREATH_COINS,
          ECONOMY_CONFIG_DEFAULTS.ads.amounts.lossBreathCoins
        ),
        lossBreathEnergy: parsePositiveInt(
          env.AD_LOSS_BREATH_ENERGY,
          ECONOMY_CONFIG_DEFAULTS.ads.amounts.lossBreathEnergy
        ),
        winDoubleMaxCoins: parsePositiveInt(
          env.AD_WIN_DOUBLE_MAX_COINS,
          ECONOMY_CONFIG_DEFAULTS.ads.amounts.winDoubleMaxCoins
        ),
      },
      minViewSeconds: parseNonNegativeInt(
        env.AD_MIN_VIEW_SECONDS,
        ECONOMY_CONFIG_DEFAULTS.ads.minViewSeconds
      ),
      tokenTtlSeconds: parsePositiveInt(
        env.AD_TOKEN_TTL_SECONDS,
        ECONOMY_CONFIG_DEFAULTS.ads.tokenTtlSeconds
      ),
      matchWindowSeconds: parsePositiveInt(
        env.AD_MATCH_WINDOW_SECONDS,
        ECONOMY_CONFIG_DEFAULTS.ads.matchWindowSeconds
      ),
      energyAmount: wallEnergyAmount,
      energyDailyCap: wallEnergyDailyCap,
      coinsAmount: storeCoinsAmount,
      coinsDailyCap: storeCoinsDailyCap,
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
    dailyCalendar: {
      enabled: parseAdsEnabled(env.DAILY_CALENDAR_ENABLED),
      rewards: parseDailyCalendarRewards(
        env.DAILY_CALENDAR_REWARDS_JSON,
        ECONOMY_CONFIG_DEFAULTS.dailyCalendar.rewards
      ),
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
      overflowMax: config.energy.overflowMax,
      regenSeconds: config.energy.regenMinutes * 60,
      costPerMatch: config.energy.costPerMatch,
      perEnergyCost: config.energy.perEnergyCost,
      packOneCost: config.energy.perEnergyCost,
      packFullCost: config.energy.perEnergyCost * config.energy.max,
      coinPurchaseDailyCap: config.energy.coinPurchaseDailyCap,
      winRefundDailyCap: config.energy.winRefundDailyCap,
      lossBreathStreak: config.energy.lossBreathStreak,
    },
    ads: {
      enabled: config.ads.enabled,
      minIntervalSeconds: config.ads.minIntervalSeconds,
      totalDailyCap: config.ads.totalDailyCap,
      placements: config.ads.placements,
      placementCooldownSeconds: config.ads.placementCooldownSeconds,
      amounts: config.ads.amounts,
      minViewSeconds: config.ads.minViewSeconds,
      tokenTtlSeconds: config.ads.tokenTtlSeconds,
      matchWindowSeconds: config.ads.matchWindowSeconds,
      energyAmount: config.ads.amounts.wallEnergy,
      energyDailyCap: config.ads.placements.wall_energy,
      coinsAmount: config.ads.amounts.storeCoins,
      coinsDailyCap: config.ads.placements.store_coins,
    },
    powerups: {
      extraTimeCost: config.powerups.extraTimeCost,
      extraTimeSeconds: config.powerups.extraTimeSeconds,
      extraTimeMaxUses: config.powerups.extraTimeMaxUses,
      giveAnswerCost: config.powerups.giveAnswerCost,
      giveAnswerMaxUses: config.powerups.giveAnswerMaxUses,
    },
    dailyCalendar: config.dailyCalendar,
  };
}
