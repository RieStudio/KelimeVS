import { getEconomyConfig } from './economyConfig';

export interface PowerupEnv {
  readonly EXTRA_TIME_COST?: string;
  readonly EXTRA_TIME_SECONDS?: string;
  readonly GIVE_ANSWER_COST?: string;
}

export interface ExtraTimeConfig {
  readonly cost: number;
  readonly seconds: number;
}

export interface GiveAnswerConfig {
  readonly cost: number;
}

export const BOT_MATCH_ID_REGEX = /^bot:[A-Za-z0-9_-]{8,64}$/;

export function isValidBotMatchId(matchId: unknown): matchId is string {
  return typeof matchId === 'string' && BOT_MATCH_ID_REGEX.test(matchId);
}

export type PowerupType = 'extra_time' | 'give_answer';

export function isSupportedPowerup(powerup: unknown): powerup is PowerupType {
  return powerup === 'extra_time' || powerup === 'give_answer';
}

export function getExtraTimeConfig(env: PowerupEnv): ExtraTimeConfig {
  const { extraTimeCost, extraTimeSeconds } = getEconomyConfig(env).powerups;
  return {
    cost: extraTimeCost,
    seconds: extraTimeSeconds,
  };
}

export function getGiveAnswerConfig(env: PowerupEnv): GiveAnswerConfig {
  return {
    cost: getEconomyConfig(env).powerups.giveAnswerCost,
  };
}
