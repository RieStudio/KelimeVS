import { describe, expect, it, vi } from 'vitest';
import { DatabaseSync } from 'node:sqlite';

vi.mock('cloudflare:workers', () => ({
  DurableObject: class {
    ctx: unknown;
    env: unknown;
    constructor(ctx: unknown, env: unknown) {
      this.ctx = ctx;
      this.env = env;
    }
  },
}));

import { ECONOMY_CONFIG_DEFAULTS } from '../src/economyConfig';
import { computeMatchReward, type RewardBreakdown } from '../src/matchReward';
import { buildFinalMessage } from '../src/storage';
import { UserProfile } from '../src/userProfile';
import type { Env } from '../src/index';
import type { MatchState } from '../src/engine';

const DEFAULT_COINS = ECONOMY_CONFIG_DEFAULTS.coins;

function createMockCtx() {
  const db = new DatabaseSync(':memory:');
  const sql = {
    exec<T extends Record<string, any>>(query: string, ...bindings: any[]) {
      const trimmed = query.trim();
      if (
        trimmed.toUpperCase().startsWith('SELECT') ||
        trimmed.toUpperCase().startsWith('PRAGMA')
      ) {
        const stmt = db.prepare(trimmed);
        const rows = stmt.all(...bindings) as T[];
        return {
          toArray: () => rows,
          one: () => rows[0],
          [Symbol.iterator]: () => rows[Symbol.iterator](),
        };
      }
      if (bindings.length > 0) {
        const stmt = db.prepare(trimmed);
        stmt.run(...bindings);
      } else {
        db.exec(trimmed);
      }
      return {
        toArray: () => [],
        one: () => undefined as any,
        [Symbol.iterator]: () => [][Symbol.iterator](),
      };
    },
  };

  return {
    rawDb: db,
    ctx: {
      storage: {
        sql,
        transactionSync<T>(closure: () => T): T {
          db.exec('BEGIN TRANSACTION');
          try {
            const res = closure();
            db.exec('COMMIT');
            return res;
          } catch (err) {
            try {
              db.exec('ROLLBACK');
            } catch {}
            throw err;
          }
        },
        setAlarm: vi.fn(),
        getAlarm: vi.fn().mockResolvedValue(null),
        deleteAlarm: vi.fn(),
        deleteAll: vi.fn(),
      },
    } as unknown as DurableObjectState,
  };
}

function createEnv(overrides?: Partial<Env>): Env {
  return {
    MATCHMAKER: {} as any,
    MATCH_ROOM: {} as any,
    USER_PROFILE: {} as any,
    ENERGY_ENABLED: 'false',
    ...overrides,
  };
}

describe('computeMatchReward (Saf Ekonomi v2 Hesaplama)', () => {
  it('1. günün ilk galibiyeti (24 + 20 = 44), 2. galibiyet (24), 3. seri (+10 = 34), 5. seri (+15 = 39)', () => {
    const r1 = computeMatchReward({
      outcome: 'win',
      coinsConfig: DEFAULT_COINS,
      matchesCountedTodayBefore: 0,
      firstWinClaimedToday: false,
      streakBonusCoinsToday: 0,
      comebackCountToday: 0,
      newCurrentStreak: 1,
      previousLossStreak: 0,
      earnedTodayInDailyCoins: 0,
    });
    expect(r1.total).toBe(44);
    expect(r1.breakdown).toEqual({
      base: 24,
      firstWin: 20,
      streak: 0,
      comeback: 0,
      tempoPercent: 100,
      matchIndexToday: 1,
    });
    expect(r1.claimedFirstWin).toBe(true);
    expect(r1.countsTowardDailyTempo).toBe(true);

    const r2 = computeMatchReward({
      outcome: 'win',
      coinsConfig: DEFAULT_COINS,
      matchesCountedTodayBefore: 1,
      firstWinClaimedToday: true,
      streakBonusCoinsToday: 0,
      comebackCountToday: 0,
      newCurrentStreak: 2,
      previousLossStreak: 0,
      earnedTodayInDailyCoins: 44,
    });
    expect(r2.total).toBe(24);
    expect(r2.breakdown.firstWin).toBe(0);

    const r3 = computeMatchReward({
      outcome: 'win',
      coinsConfig: DEFAULT_COINS,
      matchesCountedTodayBefore: 2,
      firstWinClaimedToday: true,
      streakBonusCoinsToday: 0,
      comebackCountToday: 0,
      newCurrentStreak: 3,
      previousLossStreak: 0,
      earnedTodayInDailyCoins: 68,
    });
    expect(r3.total).toBe(34);
    expect(r3.breakdown.streak).toBe(10);

    const r5 = computeMatchReward({
      outcome: 'win',
      coinsConfig: DEFAULT_COINS,
      matchesCountedTodayBefore: 4,
      firstWinClaimedToday: true,
      streakBonusCoinsToday: 10,
      comebackCountToday: 0,
      newCurrentStreak: 5,
      previousLossStreak: 0,
      earnedTodayInDailyCoins: 126,
    });
    expect(r5.total).toBe(39);
    expect(r5.breakdown.streak).toBe(15);
  });

  it('2. günlük seri bonus tavanı 25 aşılamaz (seri bozulup tekrar kurulsa bile)', () => {
    const capped = computeMatchReward({
      outcome: 'win',
      coinsConfig: DEFAULT_COINS,
      matchesCountedTodayBefore: 8,
      firstWinClaimedToday: true,
      streakBonusCoinsToday: 25,
      comebackCountToday: 0,
      newCurrentStreak: 3,
      previousLossStreak: 0,
      earnedTodayInDailyCoins: 250,
    });
    expect(capped.breakdown.streak).toBe(0);
    expect(capped.total).toBe(24);

    // Kısmi kalan tavan (örn. 20 kazanılmış, 5 kalmış -> 5. seri 15 yerine 5 verir)
    const partial = computeMatchReward({
      outcome: 'win',
      coinsConfig: DEFAULT_COINS,
      matchesCountedTodayBefore: 8,
      firstWinClaimedToday: true,
      streakBonusCoinsToday: 20,
      comebackCountToday: 0,
      newCurrentStreak: 5,
      previousLossStreak: 0,
      earnedTodayInDailyCoins: 250,
    });
    expect(partial.breakdown.streak).toBe(5);
    expect(partial.total).toBe(29);
  });

  it('3. geri dönüş (comeback) bonusu: >= 2 yenilgi sonrası galibiyette +8, günde en fazla 2 kez', () => {
    // 1 yenilgi yetmez
    const oneLoss = computeMatchReward({
      outcome: 'win',
      coinsConfig: DEFAULT_COINS,
      matchesCountedTodayBefore: 1,
      firstWinClaimedToday: true,
      streakBonusCoinsToday: 0,
      comebackCountToday: 0,
      newCurrentStreak: 1,
      previousLossStreak: 1,
      earnedTodayInDailyCoins: 44,
    });
    expect(oneLoss.breakdown.comeback).toBe(0);
    expect(oneLoss.usedComeback).toBe(false);

    // 2 yenilgi sonrası galibiyet -> +8
    const twoLosses = computeMatchReward({
      outcome: 'win',
      coinsConfig: DEFAULT_COINS,
      matchesCountedTodayBefore: 2,
      firstWinClaimedToday: true,
      streakBonusCoinsToday: 0,
      comebackCountToday: 0,
      newCurrentStreak: 1,
      previousLossStreak: 2,
      earnedTodayInDailyCoins: 56,
    });
    expect(twoLosses.breakdown.comeback).toBe(8);
    expect(twoLosses.total).toBe(32);
    expect(twoLosses.usedComeback).toBe(true);

    // Günlük limit (2) dolunca 0
    const capReached = computeMatchReward({
      outcome: 'win',
      coinsConfig: DEFAULT_COINS,
      matchesCountedTodayBefore: 6,
      firstWinClaimedToday: true,
      streakBonusCoinsToday: 0,
      comebackCountToday: 2,
      newCurrentStreak: 1,
      previousLossStreak: 3,
      earnedTodayInDailyCoins: 100,
    });
    expect(capReached.breakdown.comeback).toBe(0);
    expect(capReached.usedComeback).toBe(false);
  });

  it('4. tempo ölçeklemesi: 15. maç %100, 16. maç %70 (Math.round), 31. maç %40', () => {
    // 15. maç -> %100
    const m15Win = computeMatchReward({
      outcome: 'win',
      coinsConfig: DEFAULT_COINS,
      matchesCountedTodayBefore: 14,
      firstWinClaimedToday: true,
      streakBonusCoinsToday: 0,
      comebackCountToday: 0,
      newCurrentStreak: 1,
      previousLossStreak: 0,
      earnedTodayInDailyCoins: 300,
    });
    expect(m15Win.breakdown.matchIndexToday).toBe(15);
    expect(m15Win.breakdown.tempoPercent).toBe(100);
    expect(m15Win.breakdown.base).toBe(24);

    // 16. maç -> %70: win = Math.round(24 * 0.7) = 17, loss = Math.round(12 * 0.7) = 8
    const m16Win = computeMatchReward({
      outcome: 'win',
      coinsConfig: DEFAULT_COINS,
      matchesCountedTodayBefore: 15,
      firstWinClaimedToday: true,
      streakBonusCoinsToday: 0,
      comebackCountToday: 0,
      newCurrentStreak: 3,
      previousLossStreak: 2,
      earnedTodayInDailyCoins: 324,
    });
    expect(m16Win.breakdown.matchIndexToday).toBe(16);
    expect(m16Win.breakdown.tempoPercent).toBe(70);
    expect(m16Win.breakdown.base).toBe(17);
    expect(m16Win.breakdown.streak).toBe(7); // Math.round(10 * 0.7)
    expect(m16Win.breakdown.comeback).toBe(6); // Math.round(8 * 0.7)

    const m16Loss = computeMatchReward({
      outcome: 'loss',
      coinsConfig: DEFAULT_COINS,
      matchesCountedTodayBefore: 15,
      firstWinClaimedToday: true,
      streakBonusCoinsToday: 0,
      comebackCountToday: 0,
      newCurrentStreak: 0,
      previousLossStreak: 0,
      earnedTodayInDailyCoins: 324,
    });
    expect(m16Loss.breakdown.base).toBe(8);

    // 31. maç -> %40: win = Math.round(24 * 0.4) = 10, loss = Math.round(12 * 0.4) = 5
    const m31Win = computeMatchReward({
      outcome: 'win',
      coinsConfig: DEFAULT_COINS,
      matchesCountedTodayBefore: 30,
      firstWinClaimedToday: true,
      streakBonusCoinsToday: 0,
      comebackCountToday: 0,
      newCurrentStreak: 1,
      previousLossStreak: 0,
      earnedTodayInDailyCoins: 500,
    });
    expect(m31Win.breakdown.tempoPercent).toBe(40);
    expect(m31Win.breakdown.base).toBe(10);

    const m31Loss = computeMatchReward({
      outcome: 'loss',
      coinsConfig: DEFAULT_COINS,
      matchesCountedTodayBefore: 30,
      firstWinClaimedToday: true,
      streakBonusCoinsToday: 0,
      comebackCountToday: 0,
      newCurrentStreak: 0,
      previousLossStreak: 0,
      earnedTodayInDailyCoins: 500,
    });
    expect(m31Loss.breakdown.base).toBe(5);
  });

  it('5. yenilgi (12), kopma galibiyeti (24), kopma yenilgisi/forfeit/kısa solo (0 ve tempoya sayılmaz)', () => {
    const loss = computeMatchReward({
      outcome: 'loss',
      coinsConfig: DEFAULT_COINS,
      matchesCountedTodayBefore: 0,
      firstWinClaimedToday: false,
      streakBonusCoinsToday: 0,
      comebackCountToday: 0,
      newCurrentStreak: 0,
      previousLossStreak: 0,
      earnedTodayInDailyCoins: 0,
    });
    expect(loss.total).toBe(12);
    expect(loss.countsTowardDailyTempo).toBe(true);

    const discWin = computeMatchReward({
      outcome: 'win_by_opponent_disconnect',
      coinsConfig: DEFAULT_COINS,
      matchesCountedTodayBefore: 0,
      firstWinClaimedToday: false,
      streakBonusCoinsToday: 0,
      comebackCountToday: 0,
      newCurrentStreak: 1,
      previousLossStreak: 0,
      earnedTodayInDailyCoins: 0,
    });
    expect(discWin.total).toBe(44); // 24 + 20 ilk galibiyet

    for (const zeroCase of [
      { outcome: 'loss_by_disconnect' as const, isShortSoloLoss: false },
      { outcome: 'forfeit' as const, isShortSoloLoss: false },
      { outcome: 'loss' as const, isShortSoloLoss: true },
    ]) {
      const res = computeMatchReward({
        outcome: zeroCase.outcome,
        isShortSoloLoss: zeroCase.isShortSoloLoss,
        coinsConfig: DEFAULT_COINS,
        matchesCountedTodayBefore: 5,
        firstWinClaimedToday: true,
        streakBonusCoinsToday: 0,
        comebackCountToday: 0,
        newCurrentStreak: 0,
        previousLossStreak: 0,
        earnedTodayInDailyCoins: 100,
      });
      expect(res.total).toBe(0);
      expect(res.countsTowardDailyTempo).toBe(false);
    }
  });
});

describe('UserProfile DO - Ekonomi v2 Entegrasyon, Parite, İdempotency ve Defter', () => {
  it('1. Ranked (applyMatchReward) ve Solo (applyBotMatchReward) aynı geçmişle birebir aynı ödül ve breakdown döner', async () => {
    const rankedCtx = createMockCtx();
    const soloCtx = createMockCtx();
    const env = createEnv();
    const rankedProfile = new UserProfile(rankedCtx.ctx, env);
    const soloProfile = new UserProfile(soloCtx.ctx, env);

    const baseMs = 1_700_000_000_000;
    await rankedProfile.getProfile('u_ranked', 12, false, baseMs);
    await soloProfile.getProfile('u_solo', 12, false, baseMs);

    // 2 yenilgi ardından 1 galibiyet (firstWin + comeback), sonra 2 galibiyet daha (3. seri +10)
    const outcomes: Array<'loss' | 'win'> = ['loss', 'loss', 'win', 'win', 'win'];

    for (let i = 0; i < outcomes.length; i++) {
      const outcome = outcomes[i];
      const tMs = baseMs + (i + 1) * 30_000;
      const rRes = await rankedProfile.applyMatchReward({
        uid: 'u_ranked',
        matchId: `ranked_${i}`,
        outcome,
      });

      const ticket = await soloProfile.issueSoloTicket('u_solo', tMs - 25_000);
      const sRes = await soloProfile.applyBotMatchReward({
        uid: 'u_solo',
        ticketId: ticket.ticketId!,
        matchId: ticket.matchId!,
        outcome,
        myScore: outcome === 'win' ? 2 : 1,
        oppScore: outcome === 'win' ? 1 : 2,
        correctAnswers: 4,
        endedBy: 'normal',
        nowMs: tMs,
      });

      expect(sRes.coinsAwarded).toBe(rRes.coinsAwarded);
      expect(sRes.coins).toBe(rRes.coins);
      expect(sRes.rewardBreakdown).toEqual(rRes.rewardBreakdown);
    }

    // 3. maç (2 yenilgi sonrası ilk galibiyet): 24 base + 20 firstWin + 8 comeback = 52
    // 5. maç (3. galibiyet serisi): 24 base + 10 streak = 34
    const ledgerRows = rankedCtx.rawDb
      .prepare(
        "SELECT reason, delta, balance_after, ref_id FROM economy_ledger WHERE ref_id = 'ranked_2' ORDER BY id ASC"
      )
      .all() as Array<{ reason: string; delta: number; balance_after: number; ref_id: string }>;

    expect(ledgerRows).toEqual([
      { reason: 'match_win', delta: 24, balance_after: 148, ref_id: 'ranked_2' },
      { reason: 'first_win_bonus', delta: 20, balance_after: 168, ref_id: 'ranked_2' },
      { reason: 'comeback_bonus', delta: 8, balance_after: 176, ref_id: 'ranked_2' },
    ]);

    const streakRows = rankedCtx.rawDb
      .prepare(
        "SELECT reason, delta, ref_id FROM economy_ledger WHERE ref_id = 'ranked_4' ORDER BY id ASC"
      )
      .all() as Array<{ reason: string; delta: number; ref_id: string }>;
    expect(streakRows).toEqual([
      { reason: 'match_win', delta: 24, ref_id: 'ranked_4' },
      { reason: 'streak_bonus', delta: 10, ref_id: 'ranked_4' },
    ]);
  });

  it('2. İdempotency: aynı matchId iki kez gönderilince daily_progress ve bonuslar çift yazılmaz', async () => {
    const { ctx, rawDb } = createMockCtx();
    const profileDO = new UserProfile(ctx, createEnv());
    const t0 = 1_700_000_000_000;

    const first = await profileDO.applyMatchReward({
      uid: 'u_idem',
      matchId: 'm_idem_v2',
      outcome: 'win',
    });
    expect(first.coinsAwarded).toBe(44);

    const second = await profileDO.applyMatchReward({
      uid: 'u_idem',
      matchId: 'm_idem_v2',
      outcome: 'win',
    });
    expect(second.alreadyProcessed).toBe(true);
    expect(second.coinsAwarded).toBe(44);
    expect(second.coins).toBe(144);

    const progress = rawDb
      .prepare('SELECT matches_counted, first_win_claimed FROM daily_progress')
      .all() as Array<{ matches_counted: number; first_win_claimed: number }>;
    expect(progress).toEqual([{ matches_counted: 1, first_win_claimed: 1 }]);
  });

  it('3. Europe/Istanbul 00:00 (UTC 20:59 -> 21:00) sınırında firstWin ve daily_progress sıfırlanır', async () => {
    const { ctx, rawDb } = createMockCtx();
    const profileDO = new UserProfile(ctx, createEnv());

    const utc2059 = Date.UTC(2026, 2, 10, 20, 59, 0); // Istanbul 23:59 (2026-03-10)
    const utc2100 = Date.UTC(2026, 2, 10, 21, 0, 0);  // Istanbul 00:00 (2026-03-11)

    vi.useFakeTimers();
    try {
      vi.setSystemTime(utc2059);
      const day1 = await profileDO.applyMatchReward({
        uid: 'u_ist',
        matchId: 'm_ist_1',
        outcome: 'win',
      });
      expect(day1.coinsAwarded).toBe(44);
      expect(day1.rewardBreakdown?.firstWin).toBe(20);
      expect(day1.rewardBreakdown?.matchIndexToday).toBe(1);

      vi.setSystemTime(utc2100);
      const day2 = await profileDO.applyMatchReward({
        uid: 'u_ist',
        matchId: 'm_ist_2',
        outcome: 'win',
      });
      expect(day2.coinsAwarded).toBe(44);
      expect(day2.rewardBreakdown?.firstWin).toBe(20);
      expect(day2.rewardBreakdown?.matchIndexToday).toBe(1);
    } finally {
      vi.useRealTimers();
    }

    const rows = rawDb
      .prepare('SELECT day_key, matches_counted, first_win_claimed FROM daily_progress ORDER BY day_key ASC')
      .all() as Array<{ day_key: string; matches_counted: number; first_win_claimed: number }>;
    expect(rows).toEqual([
      { day_key: '2026-03-10', matches_counted: 1, first_win_claimed: 1 },
      { day_key: '2026-03-11', matches_counted: 1, first_win_claimed: 1 },
    ]);
  });

  it('4. buildFinalMessage ranked final mesajına rewardBreakdown alanını additive ekler', () => {
    const breakdown: RewardBreakdown = {
      base: 24,
      firstWin: 20,
      streak: 0,
      comeback: 0,
      tempoPercent: 100,
      matchIndexToday: 1,
    };
    const fakeState = {
      phase: 'finished',
      matchId: 'm_final_test',
      mode: 'ranked',
      winnerId: 'p1',
      endedBy: 'score',
      scores: { p1: 2, p2: 0 },
      roundHistory: [],
    } as unknown as MatchState;

    const msg = buildFinalMessage({
      state: fakeState,
      playerUid: 'p1',
      opponentUid: 'p2',
      coinsAwarded: 44,
      coins: 144,
      rewardBreakdown: breakdown,
    });
    expect(msg.coinsAwarded).toBe(44);
    expect(msg.coins).toBe(144);
    expect(msg.rewardBreakdown).toEqual(breakdown);
  });

  it('5. streakAfter ve lossStreakAfter: galibiyet sıfırlar, yenilgi/forfeit/kısa solo/kopma 0 jetonlu maçlarda da döner ve parite korunur', async () => {
    const rankedCtx = createMockCtx();
    const soloCtx = createMockCtx();
    const env = createEnv();
    const rankedProfile = new UserProfile(rankedCtx.ctx, env);
    const soloProfile = new UserProfile(soloCtx.ctx, env);
    const baseMs = 1_700_000_000_000;

    await rankedProfile.getProfile('u_r', 12, false, baseMs);
    await soloProfile.getProfile('u_s', 12, false, baseMs);

    // 1. yenilgi -> streakAfter: 0, lossStreakAfter: 1
    const rLoss1 = await rankedProfile.applyMatchReward({
      uid: 'u_r',
      matchId: 'r_l1',
      outcome: 'loss',
    });
    const t1 = await soloProfile.issueSoloTicket('u_s', baseMs + 1000);
    const sLoss1 = await soloProfile.applyBotMatchReward({
      uid: 'u_s',
      ticketId: t1.ticketId!,
      matchId: t1.matchId!,
      outcome: 'loss',
      myScore: 1,
      oppScore: 2,
      correctAnswers: 2,
      endedBy: 'normal',
      nowMs: baseMs + 30_000,
    });
    expect(rLoss1.rewardBreakdown?.streakAfter).toBe(0);
    expect(rLoss1.rewardBreakdown?.lossStreakAfter).toBe(1);
    expect(sLoss1.rewardBreakdown).toEqual(rLoss1.rewardBreakdown);

    // 2. 0 jetonlu kayıp: ranked loss_by_disconnect vs solo forfeit -> her ikisi de lossStreakAfter: 2 döner
    const rDisc = await rankedProfile.applyMatchReward({
      uid: 'u_r',
      matchId: 'r_disc',
      outcome: 'loss_by_disconnect',
    });
    const t2 = await soloProfile.issueSoloTicket('u_s', baseMs + 40_000);
    const sForfeit = await soloProfile.applyBotMatchReward({
      uid: 'u_s',
      ticketId: t2.ticketId!,
      matchId: t2.matchId!,
      outcome: 'forfeit',
      myScore: 0,
      oppScore: 0,
      correctAnswers: 0,
      endedBy: 'forfeit',
      nowMs: baseMs + 45_000,
    });
    expect(rDisc.coinsAwarded).toBe(0);
    expect(rDisc.rewardBreakdown).toEqual({
      base: 0,
      firstWin: 0,
      streak: 0,
      comeback: 0,
      tempoPercent: 100,
      matchIndexToday: 1,
      streakAfter: 0,
      lossStreakAfter: 2,
    });
    expect(sForfeit.coinsAwarded).toBe(0);
    expect(sForfeit.rewardBreakdown).toEqual(rDisc.rewardBreakdown);

    // 3. kısa solo yenilgisi (0 jeton) -> lossStreakAfter: 3
    const t3 = await soloProfile.issueSoloTicket('u_s', baseMs + 50_000);
    const sShort = await soloProfile.applyBotMatchReward({
      uid: 'u_s',
      ticketId: t3.ticketId!,
      matchId: t3.matchId!,
      outcome: 'loss',
      myScore: 0,
      oppScore: 2,
      correctAnswers: 0,
      endedBy: 'normal',
      nowMs: baseMs + 55_000,
    });
    expect(sShort.coinsAwarded).toBe(0);
    expect(sShort.rewardBreakdown?.streakAfter).toBe(0);
    expect(sShort.rewardBreakdown?.lossStreakAfter).toBe(3);

    // 4. galibiyet -> streakAfter: 1, lossStreakAfter: 0 sıfırlanır
    const rWin = await rankedProfile.applyMatchReward({
      uid: 'u_r',
      matchId: 'r_w1',
      outcome: 'win',
    });
    const t4 = await soloProfile.issueSoloTicket('u_s', baseMs + 60_000);
    const sWin = await soloProfile.applyBotMatchReward({
      uid: 'u_s',
      ticketId: t4.ticketId!,
      matchId: t4.matchId!,
      outcome: 'win',
      myScore: 2,
      oppScore: 0,
      correctAnswers: 5,
      endedBy: 'normal',
      nowMs: baseMs + 90_000,
    });
    expect(rWin.rewardBreakdown?.streakAfter).toBe(1);
    expect(rWin.rewardBreakdown?.lossStreakAfter).toBe(0);
    expect(sWin.rewardBreakdown).toEqual(rWin.rewardBreakdown);
  });
});
