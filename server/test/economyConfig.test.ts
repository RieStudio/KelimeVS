import { describe, expect, it } from 'vitest';
import {
  ECONOMY_CONFIG_DEFAULTS,
  getEconomyConfig,
  toPublicEconomyConfig,
} from '../src/economyConfig';

describe('economyConfig', () => {
  it('env verilmediğinde varsayılanlar bugünkü değerlerle birebir aynıdır (snapshot)', () => {
    const cfg = getEconomyConfig({});

    expect(cfg).toEqual({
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
    });
    expect(cfg).toEqual(ECONOMY_CONFIG_DEFAULTS);
  });

  it('geçersiz env değerlerinde varsayılana düşer', () => {
    const cfg = getEconomyConfig({
      START_COINS: '-10',
      WIN_COINS: 'abc',
      LOSS_COINS: '',
      ENERGY_ENABLED: 'false',
      ENERGY_MAX: '0',
      ENERGY_REGEN_MINUTES: '-5',
      ENERGY_COST_PER_MATCH: 'NaN',
      ENERGY_PACK_ONE_COST: '-1',
      ENERGY_PACK_FULL_COST: 'bad',
      AD_REWARDS_ENABLED: 'nope',
      AD_REWARD_ENERGY_AMOUNT: '0',
      AD_REWARD_ENERGY_DAILY_CAP: '-2',
      AD_REWARD_COINS_AMOUNT: '-5',
      AD_REWARD_COINS_DAILY_CAP: 'xyz',
      AD_REWARD_MIN_INTERVAL_SECONDS: '-1',
      EXTRA_TIME_COST: '-3',
      EXTRA_TIME_SECONDS: '0',
      GIVE_ANSWER_COST: 'bad',
      LEADERBOARD_PAIR_WIN_CAP: 'not_a_number',
    });

    expect(cfg.coins.startCoins).toBe(100);
    expect(cfg.coins.winCoins).toBe(24);
    expect(cfg.coins.lossCoins).toBe(12);
    expect(cfg.energy).toEqual({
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
    });
    expect(cfg.ads).toEqual({
      enabled: false,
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
    });
    expect(cfg.powerups).toEqual({
      extraTimeCost: 30,
      extraTimeSeconds: 5,
      extraTimeMaxUses: 1,
      giveAnswerCost: 60,
      giveAnswerMaxUses: 1,
    });
    expect(cfg.leaderboard.pairWinCap).toBe(60);
    expect(cfg.dailyCalendar).toEqual(ECONOMY_CONFIG_DEFAULTS.dailyCalendar);
  });

  it("dailyMatchCap 'unlimited', boş, <=0 ve geçersiz değerlerde null; pozitif tam sayıda sayı döner", () => {
    expect(getEconomyConfig({ DAILY_MATCH_COIN_CAP: 'unlimited' }).coins.dailyMatchCap).toBeNull();
    expect(getEconomyConfig({ DAILY_MATCH_COIN_CAP: '  UNLIMITED ' }).coins.dailyMatchCap).toBeNull();
    expect(getEconomyConfig({ DAILY_MATCH_COIN_CAP: '' }).coins.dailyMatchCap).toBeNull();
    expect(getEconomyConfig({ DAILY_MATCH_COIN_CAP: '0' }).coins.dailyMatchCap).toBeNull();
    expect(getEconomyConfig({ DAILY_MATCH_COIN_CAP: '-50' }).coins.dailyMatchCap).toBeNull();
    expect(getEconomyConfig({ DAILY_MATCH_COIN_CAP: 'abc' }).coins.dailyMatchCap).toBeNull();
    expect(getEconomyConfig({ DAILY_MATCH_COIN_CAP: '300' }).coins.dailyMatchCap).toBe(300);
  });

  it('env override değerleri config alanlarına yansır ve toPublicEconomyConfig iç/güvenlik sabitlerini sızdırmaz', () => {
    const cfg = getEconomyConfig({
      START_COINS: '150',
      WIN_COINS: '24',
      LOSS_COINS: '12',
      DISCONNECT_WIN_COINS: '24',
      DISCONNECT_LOSS_COINS: '0',
      DAILY_MATCH_COIN_CAP: '500',
      ENERGY_ENABLED: 'true',
      ENERGY_MAX: '6',
      ENERGY_REGEN_MINUTES: '15',
      ENERGY_COST_PER_MATCH: '2',
      ENERGY_PACK_ONE_COST: '25',
      ENERGY_PACK_FULL_COST: '90',
      AD_REWARDS_ENABLED: 'true',
      AD_REWARD_ENERGY_AMOUNT: '2',
      AD_REWARD_ENERGY_DAILY_CAP: '8',
      AD_REWARD_COINS_AMOUNT: '20',
      AD_REWARD_COINS_DAILY_CAP: '5',
      AD_REWARD_MIN_INTERVAL_SECONDS: '30',
      EXTRA_TIME_COST: '40',
      EXTRA_TIME_SECONDS: '7',
      GIVE_ANSWER_COST: '60',
      LEADERBOARD_PAIR_WIN_CAP: '45',
    });

    expect(cfg.coins.startCoins).toBe(150);
    expect(cfg.coins.dailyMatchCap).toBe(500);
    expect(cfg.leaderboard.pairWinCap).toBe(45);

    const pub = toPublicEconomyConfig(cfg);
    expect(pub).toEqual({
      version: 1,
      coins: {
        win: 24,
        loss: 12,
        disconnectWin: 24,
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
      },
      energy: {
        max: 6,
        overflowMax: 8,
        regenSeconds: 900,
        costPerMatch: 2,
        perEnergyCost: 25,
        packOneCost: 25,
        packFullCost: 150,
        coinPurchaseDailyCap: 6,
        winRefundDailyCap: 12,
        lossBreathStreak: 3,
      },
      ads: {
        enabled: true,
        minIntervalSeconds: 30,
        totalDailyCap: 16,
        placements: {
          win_double: 4,
          loss_breath: 3,
          wall_energy: 8,
          store_coins: 5,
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
        energyDailyCap: 8,
        coinsAmount: 20,
        coinsDailyCap: 5,
      },
      powerups: {
        extraTimeCost: 40,
        extraTimeSeconds: 7,
        extraTimeMaxUses: 1,
        giveAnswerCost: 60,
        giveAnswerMaxUses: 1,
      },
      dailyCalendar: ECONOMY_CONFIG_DEFAULTS.dailyCalendar,
    });
    expect((pub as unknown as Record<string, unknown>).solo).toBeUndefined();
    expect((pub as unknown as Record<string, unknown>).leaderboard).toBeUndefined();
    expect((pub.coins as Record<string, unknown>).startCoins).toBeUndefined();
    expect((pub.coins as Record<string, unknown>).dailyMatchCap).toBeUndefined();
  });
});
