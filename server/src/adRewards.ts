import { getEconomyConfig, type EconomyEnv } from './economyConfig';
import { getIstanbulDayKey } from './weekInfo';

export type AdRewardType = 'energy' | 'coins';
export type AdPlacement =
  | 'win_double'
  | 'loss_breath'
  | 'wall_energy'
  | 'store_coins';
export type AdRewardKind = 'coins' | 'energy';

export const AD_PLACEMENTS: readonly AdPlacement[] = [
  'win_double',
  'loss_breath',
  'wall_energy',
  'store_coins',
];

export function isValidAdPlacement(value: unknown): value is AdPlacement {
  return (
    value === 'win_double' ||
    value === 'loss_breath' ||
    value === 'wall_energy' ||
    value === 'store_coins'
  );
}

export type AdRewardsEnv = EconomyEnv;

export interface AdPlacementQuota {
  readonly remaining: number;
  readonly cap: number;
}

export interface AdPlacementStatus extends AdPlacementQuota {
  readonly nextClaimAtMs: number | null;
}

export interface AdRewardsStatus {
  readonly enabled: boolean;
  readonly energy: AdPlacementQuota;
  readonly coins: AdPlacementQuota;
  readonly nextClaimAtMs: number | null;
  readonly energyAmount: number;
  readonly coinsAmount: number;
  readonly totalRemaining: number;
  readonly totalCap: number;
  readonly placements: {
    readonly win_double: AdPlacementStatus;
    readonly loss_breath: AdPlacementStatus;
    readonly wall_energy: AdPlacementStatus;
    readonly store_coins: AdPlacementStatus;
  };
  readonly amounts: {
    readonly wallEnergy: number;
    readonly storeCoins: number;
    readonly lossBreathCoins: number;
    readonly lossBreathEnergy: number;
  };
  readonly minViewSeconds: number;
}

export function isAdRewardsEnabled(env: AdRewardsEnv): boolean {
  return getEconomyConfig(env).ads.enabled;
}

export function getAdRewardEnergyAmount(env: AdRewardsEnv): number {
  return getEconomyConfig(env).ads.amounts.wallEnergy;
}

export function getAdRewardEnergyDailyCap(env: AdRewardsEnv): number {
  return getEconomyConfig(env).ads.placements.wall_energy;
}

export function getAdRewardCoinsAmount(env: AdRewardsEnv): number {
  return getEconomyConfig(env).ads.amounts.storeCoins;
}

export function getAdRewardCoinsDailyCap(env: AdRewardsEnv): number {
  return getEconomyConfig(env).ads.placements.store_coins;
}

export function getAdRewardMinIntervalSeconds(env: AdRewardsEnv): number {
  return getEconomyConfig(env).ads.minIntervalSeconds;
}

export function isValidAdClaimId(claimId: unknown): claimId is string {
  return typeof claimId === 'string' && /^[A-Za-z0-9_-]{8,64}$/.test(claimId);
}

export function isValidAdToken(token: unknown): token is string {
  return typeof token === 'string' && /^[A-Za-z0-9_-]{8,96}$/.test(token);
}

/**
 * Günlük reklam ödülü ve günlük jeton limitleri için ortak Europe/Istanbul gün anahtarı (`YYYY-MM-DD`).
 */
export function getAdRewardDayKey(nowMs: number): string {
  return getIstanbulDayKey(nowMs);
}
