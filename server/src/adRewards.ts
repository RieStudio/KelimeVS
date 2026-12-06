import { getEconomyConfig } from './economyConfig';
import { getIstanbulDayKey } from './weekInfo';

export type AdRewardType = 'energy' | 'coins';

export interface AdRewardsEnv {
  readonly AD_REWARDS_ENABLED?: string;
  readonly AD_REWARD_ENERGY_AMOUNT?: string;
  readonly AD_REWARD_ENERGY_DAILY_CAP?: string;
  readonly AD_REWARD_COINS_AMOUNT?: string;
  readonly AD_REWARD_COINS_DAILY_CAP?: string;
  readonly AD_REWARD_MIN_INTERVAL_SECONDS?: string;
}

export interface AdRewardsStatus {
  readonly enabled: boolean;
  readonly energy: { readonly remaining: number; readonly cap: number };
  readonly coins: { readonly remaining: number; readonly cap: number };
  readonly nextClaimAtMs: number | null;
  readonly energyAmount: number;
  readonly coinsAmount: number;
}

export function isAdRewardsEnabled(env: AdRewardsEnv): boolean {
  return getEconomyConfig(env).ads.enabled;
}

export function getAdRewardEnergyAmount(env: AdRewardsEnv): number {
  return getEconomyConfig(env).ads.energyAmount;
}

export function getAdRewardEnergyDailyCap(env: AdRewardsEnv): number {
  return getEconomyConfig(env).ads.energyDailyCap;
}

export function getAdRewardCoinsAmount(env: AdRewardsEnv): number {
  return getEconomyConfig(env).ads.coinsAmount;
}

export function getAdRewardCoinsDailyCap(env: AdRewardsEnv): number {
  return getEconomyConfig(env).ads.coinsDailyCap;
}

export function getAdRewardMinIntervalSeconds(env: AdRewardsEnv): number {
  return getEconomyConfig(env).ads.minIntervalSeconds;
}

export function isValidAdClaimId(claimId: unknown): claimId is string {
  return typeof claimId === 'string' && /^[A-Za-z0-9_-]{8,64}$/.test(claimId);
}

/**
 * Günlük reklam ödülü ve günlük jeton limitleri için ortak Europe/Istanbul gün anahtarı (`YYYY-MM-DD`).
 */
export function getAdRewardDayKey(nowMs: number): string {
  return getIstanbulDayKey(nowMs);
}
