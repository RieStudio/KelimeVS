import type { EconomyConfig } from './economyConfig';

export type MatchCoinOutcome =
  | 'win'
  | 'loss'
  | 'win_by_opponent_disconnect'
  | 'loss_by_disconnect'
  | 'forfeit';

export interface RewardBreakdown {
  readonly base: number;
  readonly firstWin: number;
  readonly streak: number;
  readonly comeback: number;
  readonly tempoPercent: number;
  readonly matchIndexToday: number;
  readonly streakAfter?: number;
  readonly lossStreakAfter?: number;
}

export interface ComputeMatchRewardInput {
  readonly outcome: MatchCoinOutcome;
  readonly isShortSoloLoss?: boolean;
  readonly coinsConfig: EconomyConfig['coins'];
  readonly matchesCountedTodayBefore: number;
  readonly firstWinClaimedToday: boolean;
  readonly streakBonusCoinsToday: number;
  readonly comebackCountToday: number;
  readonly newCurrentStreak: number;
  readonly previousLossStreak: number;
  readonly earnedTodayInDailyCoins: number;
}

export interface ComputeMatchRewardOutput {
  readonly breakdown: RewardBreakdown;
  readonly total: number;
  readonly countsTowardDailyTempo: boolean;
  readonly claimedFirstWin: boolean;
  readonly usedComeback: boolean;
}

function getTempoPercent(
  matchIndexToday: number,
  tempo: EconomyConfig['coins']['tempo']
): number {
  if (matchIndexToday <= tempo.fullMatches) {
    return 100;
  }
  if (matchIndexToday <= tempo.reducedMatches) {
    return tempo.reducedPercent;
  }
  return tempo.floorPercent;
}

function applyTempo(amount: number, tempoPercent: number): number {
  if (amount <= 0) return 0;
  return Math.round((amount * tempoPercent) / 100);
}

/**
 * Ranked (online) ve Solo (bot) maç sonu jeton ödüllerini tek merkezden hesaplayan saf fonksiyon.
 */
export function computeMatchReward(
  input: ComputeMatchRewardInput
): ComputeMatchRewardOutput {
  const {
    outcome,
    isShortSoloLoss = false,
    coinsConfig,
    matchesCountedTodayBefore,
    firstWinClaimedToday,
    streakBonusCoinsToday,
    comebackCountToday,
    newCurrentStreak,
    previousLossStreak,
    earnedTodayInDailyCoins,
  } = input;

  if (
    outcome === 'loss_by_disconnect' ||
    outcome === 'forfeit' ||
    isShortSoloLoss
  ) {
    return {
      breakdown: {
        base: 0,
        firstWin: 0,
        streak: 0,
        comeback: 0,
        tempoPercent: 100,
        matchIndexToday: matchesCountedTodayBefore,
      },
      total: 0,
      countsTowardDailyTempo: false,
      claimedFirstWin: false,
      usedComeback: false,
    };
  }

  const matchIndexToday = matchesCountedTodayBefore + 1;
  const tempoPercent = getTempoPercent(matchIndexToday, coinsConfig.tempo);

  const rawBase =
    outcome === 'win'
      ? coinsConfig.winCoins
      : outcome === 'win_by_opponent_disconnect'
        ? coinsConfig.disconnectWinCoins
        : coinsConfig.lossCoins;

  let base = applyTempo(rawBase, tempoPercent);

  const isVerifiedWin =
    outcome === 'win' || outcome === 'win_by_opponent_disconnect';

  let firstWin = 0;
  let claimedFirstWin = false;
  let streak = 0;
  let comeback = 0;
  let usedComeback = false;

  if (isVerifiedWin) {
    if (!firstWinClaimedToday && coinsConfig.firstWinBonus > 0) {
      firstWin = coinsConfig.firstWinBonus;
      claimedFirstWin = true;
    }

    const rawStreakBonus =
      newCurrentStreak === 3
        ? coinsConfig.streak3Bonus
        : newCurrentStreak === 5
          ? coinsConfig.streak5Bonus
          : 0;
    if (rawStreakBonus > 0) {
      const scaledStreak = applyTempo(rawStreakBonus, tempoPercent);
      const remainingStreakCap = Math.max(
        0,
        coinsConfig.streakBonusDailyCap - streakBonusCoinsToday
      );
      streak = Math.min(scaledStreak, remainingStreakCap);
    }

    if (
      previousLossStreak >= coinsConfig.comebackMinLosses &&
      comebackCountToday < coinsConfig.comebackDailyCap &&
      coinsConfig.comebackBonus > 0
    ) {
      comeback = applyTempo(coinsConfig.comebackBonus, tempoPercent);
      usedComeback = comeback > 0;
    }
  }

  let total = base + firstWin + streak + comeback;

  if (coinsConfig.dailyMatchCap !== null) {
    let remaining = Math.max(0, coinsConfig.dailyMatchCap - earnedTodayInDailyCoins);
    base = Math.min(base, remaining);
    remaining -= base;
    firstWin = Math.min(firstWin, remaining);
    remaining -= firstWin;
    streak = Math.min(streak, remaining);
    remaining -= streak;
    comeback = Math.min(comeback, remaining);
    claimedFirstWin = firstWin > 0;
    usedComeback = comeback > 0;
    total = base + firstWin + streak + comeback;
  }

  return {
    breakdown: {
      base,
      firstWin,
      streak,
      comeback,
      tempoPercent,
      matchIndexToday,
    },
    total,
    countsTowardDailyTempo: true,
    claimedFirstWin,
    usedComeback,
  };
}
