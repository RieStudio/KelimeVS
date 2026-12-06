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

import { calculateRegeneratedEnergy } from '../src/energy';
import { buildFinalMessage } from '../src/storage';
import { UserProfile } from '../src/userProfile';
import worker, { type Env } from '../src/index';
import type { MatchState } from '../src/engine';

function createMockCtx() {
  const db = new DatabaseSync(':memory:');
  const sql = {
    exec<T extends Record<string, any>>(query: string, ...bindings: any[]) {
      const trimmed = query.trim();
      const upper = trimmed.toUpperCase();
      if (
        upper.startsWith('SELECT') ||
        upper.startsWith('WITH') ||
        upper.startsWith('PRAGMA')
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

function createEnv(overrides: Partial<Env> = {}) {
  const profiles = new Map<string, { profile: UserProfile; rawDb: DatabaseSync }>();
  const env: Env = {
    ALLOW_DEV_AUTH: 'true',
    ENERGY_ENABLED: 'true',
    START_COINS: '500',
    USER_PROFILE: {
      idFromName: (name: string) => ({ toString: () => name } as any),
      get: (id: { toString: () => string }) => {
        const key = id.toString();
        if (!profiles.has(key)) {
          const { ctx, rawDb } = createMockCtx();
          profiles.set(key, { profile: new UserProfile(ctx, env), rawDb });
        }
        return profiles.get(key)!.profile;
      },
    } as any,
    MATCHMAKER: {} as any,
    MATCH_ROOM: {} as any,
    LEADERBOARD: {} as any,
    ...overrides,
  };
  return { env, profiles };
}

describe('Ekonomi v2 Enerji Kuralları', () => {
  it('1. Taşma (overflow): max 6 -> galibiyet iadesi 7, 8 üstüne çıkmaz (0 ledger yok), harcama 8->7->6->5 regen sayacını yalnızca max altına inince başlatır', async () => {
    const { ctx, rawDb } = createMockCtx();
    const { env } = createEnv();
    const profileDO = new UserProfile(ctx, env);
    const t0 = 1_700_000_000_000;

    await profileDO.getProfile('u_ovf', 12, false, t0);

    // Enerji 6 -> 1. galibiyet iadesi -> 7
    const w1 = await profileDO.applyMatchReward({
      uid: 'u_ovf',
      matchId: 'ovf_w1',
      outcome: 'win',
    });
    expect(w1.energyBreakdown).toEqual({ winRefund: 1, breath: 0, winsToday: 1 });
    let state = await profileDO.getEnergyState('u_ovf', t0 + 1000);
    expect(state.current).toBe(7);
    expect(state.max).toBe(6);
    expect(state.nextEnergyAtMs).toBeNull();

    // calculateRegeneratedEnergy taşma değerini (7 ve 8) asla düşürmez
    const regen7 = calculateRegeneratedEnergy(7, t0, t0 + 60 * 60_000, 6, 20);
    expect(regen7).toEqual({
      current: 7,
      updatedAtMs: t0 + 60 * 60_000,
      nextEnergyAtMs: null,
      gained: 0,
    });

    // 2. galibiyet iadesiyle 7 -> 8 (overflowMax)
    const w2 = await profileDO.applyMatchReward({ uid: 'u_ovf', matchId: 'ovf_w2', outcome: 'win' });
    expect(w2.energyBreakdown).toEqual({ winRefund: 1, breath: 0, winsToday: 2 });
    state = await profileDO.getEnergyState('u_ovf', t0 + 2000);
    expect(state.current).toBe(8);

    // 8'de iken bir galibiyet daha -> 8'de kırpılır, ledger'a 0 yazılmaz
    const wCap = await profileDO.applyMatchReward({
      uid: 'u_ovf',
      matchId: 'ovf_w_cap',
      outcome: 'win',
    });
    expect(wCap.energyBreakdown).toEqual({ winRefund: 0, breath: 0, winsToday: 3 });

    const zeroRows = rawDb
      .prepare('SELECT * FROM economy_ledger WHERE delta = 0')
      .all();
    expect(zeroRows).toHaveLength(0);

    // Harcama: 8 -> 7 (regen yok) -> 6 (regen yok) -> 5 (regen BAŞLAR)
    const s1 = await profileDO.spendEnergy({ uid: 'u_ovf', matchId: 'sp1', nowMs: t0 + 10_000 });
    expect(s1.energy).toBe(7);
    expect(s1.nextEnergyAtMs).toBeNull();

    const s2 = await profileDO.spendEnergy({ uid: 'u_ovf', matchId: 'sp2', nowMs: t0 + 20_000 });
    expect(s2.energy).toBe(6);
    expect(s2.nextEnergyAtMs).toBeNull();

    const s3 = await profileDO.spendEnergy({ uid: 'u_ovf', matchId: 'sp3', nowMs: t0 + 30_000 });
    expect(s3.energy).toBe(5);
    expect(s3.nextEnergyAtMs).toBe(t0 + 30_000 + 20 * 60_000);
  });

  it('2. 5->6 geçişi: eski tam dolu (energy=5, updated_at=0) 6 olur; eksik enerjili (3) korunur', async () => {
    const { ctx, rawDb } = createMockCtx();
    const { env } = createEnv();
    const profileDO = new UserProfile(ctx, env);
    const t0 = 1_700_000_000_000;

    await profileDO.getProfile('u_mig', 12, false, t0);
    // Eski tam dolu kullanıcıyı simüle et
    rawDb.prepare('UPDATE profiles SET energy = 5, energy_updated_at = 0').run();
    const fullState = await profileDO.getEnergyState('u_mig', t0 + 1000);
    expect(fullState.current).toBe(6);
    expect(fullState.max).toBe(6);

    // Eski eksik enerjili kullanıcıyı simüle et
    rawDb.prepare('UPDATE profiles SET energy = 3, energy_updated_at = ?').run(t0);
    const partialState = await profileDO.getEnergyState('u_mig', t0 + 5 * 60_000);
    expect(partialState.current).toBe(3);
    expect(partialState.nextEnergyAtMs).toBe(t0 + 20 * 60_000);
  });

  it('3. Galibiyet iadesi (günlük cap 12, 13. vermez), Istanbul gün sıfırlama, idempotency, ranked/solo parite, ledger ve çift iade koruması', async () => {
    const { env, profiles } = createEnv();
    const rankedStub = env.USER_PROFILE.get(env.USER_PROFILE.idFromName('u_r_parity')) as unknown as UserProfile;
    const soloStub = env.USER_PROFILE.get(env.USER_PROFILE.idFromName('u_s_parity')) as unknown as UserProfile;

    const utc2059 = Date.UTC(2026, 2, 10, 20, 59, 0);
    const utc2100 = Date.UTC(2026, 2, 10, 21, 0, 0);

    await rankedStub.getProfile('u_r_parity', 12, false, utc2059);
    await soloStub.getProfile('u_s_parity', 12, false, utc2059);

    vi.useFakeTimers();
    try {
      vi.setSystemTime(utc2059);
      // 1..12. galibiyetler +1 iade verir, 13. galibiyet iade vermez (winsToday = 13)
      for (let i = 0; i < 13; i++) {
        // Önce 1 enerji harca ki 6 -> 5 olsun, taşmaya takılmadan iade net gözüksün
        await rankedStub.spendEnergy({ uid: 'u_r_parity', matchId: `rm_${i}`, nowMs: utc2059 + i });
        const rRes = await rankedStub.applyMatchReward({
          uid: 'u_r_parity',
          matchId: `rm_${i}`,
          outcome: 'win',
        });

        const t = await soloStub.issueSoloTicket('u_s_parity', utc2059 - 25_000 + i);
        const sRes = await soloStub.applyBotMatchReward({
          uid: 'u_s_parity',
          ticketId: t.ticketId!,
          matchId: t.matchId!,
          outcome: 'win',
          myScore: 2,
          oppScore: 0,
          correctAnswers: 4,
          endedBy: 'normal',
          nowMs: utc2059 + i,
        });

        const expectedRefund = i < 12 ? 1 : 0;
        expect(rRes.energyBreakdown).toEqual({
          winRefund: expectedRefund,
          breath: 0,
          winsToday: i + 1,
        });
        expect(sRes.energyBreakdown).toEqual(rRes.energyBreakdown);
      }

      // Ledger'da u_r_parity için tam 12 adet energy_win_refund satırı olmalı
      const rDb = profiles.get('u_r_parity')!.rawDb;
      const winRefundRows = rDb
        .prepare("SELECT delta, ref_id FROM economy_ledger WHERE reason = 'energy_win_refund'")
        .all() as Array<{ delta: number; ref_id: string }>;
      expect(winRefundRows).toHaveLength(12);
      expect(winRefundRows.every((r) => r.delta === 1)).toBe(true);

      // Gün değişimi (21:00 UTC = 00:00 Istanbul) -> 1. galibiyet yeniden +1 verir
      vi.setSystemTime(utc2100);
      const day2Win = await rankedStub.applyMatchReward({
        uid: 'u_r_parity',
        matchId: 'rm_day2',
        outcome: 'win',
      });
      expect(day2Win.energyBreakdown).toEqual({ winRefund: 1, breath: 0, winsToday: 1 });
      // Aynı matchId tekrar gönderilince çoğalmaz
      const dupWin = await rankedStub.applyMatchReward({
        uid: 'u_r_parity',
        matchId: 'rm_day2',
        outcome: 'win',
      });
      expect(dupWin.alreadyProcessed).toBe(true);
      const day2Rows = rDb
        .prepare("SELECT * FROM economy_ledger WHERE reason = 'energy_win_refund' AND ref_id = 'rm_day2'")
        .all();
      expect(day2Rows).toHaveLength(1);
    } finally {
      vi.useRealTimers();
    }

    // Rakip kopması galibiyetinde çift iade koruması:
    // Eğer energy_spends üzerinde zaten iade varsa (refunded_at != null) winRefund: 0 olur, winsToday yine artar
    const { ctx } = createMockCtx();
    const guardDO = new UserProfile(ctx, env);
    const t0 = 1_700_000_000_000;
    await guardDO.getProfile('u_disc_guard', 12, false, t0);
    await guardDO.spendEnergy({ uid: 'u_disc_guard', matchId: 'm_disc_ref', nowMs: t0 });
    await guardDO.refundEnergy({ uid: 'u_disc_guard', matchId: 'm_disc_ref', nowMs: t0 + 1000 });
    const discRes = await guardDO.applyMatchReward({
      uid: 'u_disc_guard',
      matchId: 'm_disc_ref',
      outcome: 'win_by_opponent_disconnect',
    });
    expect(discRes.energyBreakdown).toEqual({ winRefund: 0, breath: 0, winsToday: 1 });
  });

  it('4. Yenilgi nefesi (energy_breath): 3. normal yenilgide +1 (günde 1), forfeit/kısa solo/kopma tetiklemez, galibiyet sıfırlar', async () => {
    const { env } = createEnv();
    const ranked = env.USER_PROFILE.get(env.USER_PROFILE.idFromName('u_breath_r')) as unknown as UserProfile;
    const solo = env.USER_PROFILE.get(env.USER_PROFILE.idFromName('u_breath_s')) as unknown as UserProfile;
    const t0 = 1_700_000_000_000;

    await ranked.getProfile('u_breath_r', 12, false, t0);
    await solo.getProfile('u_breath_s', 12, false, t0);

    // 2 normal yenilgi + 1 kopma yenilgisi -> loss_streak = 3 ama 3. maç loss_by_disconnect olduğu için breath TETİKLENMEZ
    await ranked.applyMatchReward({ uid: 'u_breath_r', matchId: 'b1', outcome: 'loss' });
    await ranked.applyMatchReward({ uid: 'u_breath_r', matchId: 'b2', outcome: 'loss' });
    const discLoss = await ranked.applyMatchReward({
      uid: 'u_breath_r',
      matchId: 'b3',
      outcome: 'loss_by_disconnect',
    });
    expect(discLoss.energyBreakdown).toEqual({ winRefund: 0, breath: 0, winsToday: 0 });

    // Solo: 2 normal yenilgi + 1 forfeit -> breath tetiklenmez; sonra normal yenilgi? (loss_streak=4 != 3)
    // Yeni kullanıcıyla 2 normal yenilgi + 1 galibiyet (sıfırlar) + 3 normal yenilgi -> 3.de breath=1, sonraki 3'te breath=0
    for (let i = 1; i <= 2; i++) {
      const t = await solo.issueSoloTicket('u_breath_s', t0 - 25_000);
      await solo.applyBotMatchReward({
        uid: 'u_breath_s',
        ticketId: t.ticketId!,
        matchId: t.matchId!,
        outcome: 'loss',
        myScore: 1,
        oppScore: 2,
        correctAnswers: 1,
        endedBy: 'normal',
        nowMs: t0 + i * 1000,
      });
    }
    // Galibiyet seriyi sıfırlar
    const tWin = await solo.issueSoloTicket('u_breath_s', t0 - 25_000);
    await solo.applyBotMatchReward({
      uid: 'u_breath_s',
      ticketId: tWin.ticketId!,
      matchId: tWin.matchId!,
      outcome: 'win',
      myScore: 2,
      oppScore: 0,
      correctAnswers: 4,
      endedBy: 'normal',
      nowMs: t0 + 3000,
    });
    // Şimdi art arda 3 normal yenilgi -> 3.de +1 breath!
    let thirdBreath = 0;
    for (let i = 1; i <= 3; i++) {
      const t = await solo.issueSoloTicket('u_breath_s', t0 - 25_000);
      const res = await solo.applyBotMatchReward({
        uid: 'u_breath_s',
        ticketId: t.ticketId!,
        matchId: t.matchId!,
        outcome: 'loss',
        myScore: 1,
        oppScore: 2,
        correctAnswers: 1,
        endedBy: 'normal',
        nowMs: t0 + 3000 + i * 1000,
      });
      if (i === 3) {
        thirdBreath = res.energyBreakdown?.breath ?? 0;
      }
    }
    expect(thirdBreath).toBe(1);

    // Aynı gün içinde tekrar sıfırlayıp 3 yenilgi -> günde 1 kez olduğu için breath: 0
    await solo.adminGrant({ uid: 'u_breath_s', energy: 6 });
    const tWin2 = await solo.issueSoloTicket('u_breath_s', t0 - 25_000);
    await solo.applyBotMatchReward({
      uid: 'u_breath_s',
      ticketId: tWin2.ticketId!,
      matchId: tWin2.matchId!,
      outcome: 'win',
      myScore: 2,
      oppScore: 0,
      correctAnswers: 4,
      endedBy: 'normal',
      nowMs: t0 + 10_000,
    });
    let secondCycleBreath = 0;
    for (let i = 1; i <= 3; i++) {
      const t = await solo.issueSoloTicket('u_breath_s', t0 - 25_000);
      const res = await solo.applyBotMatchReward({
        uid: 'u_breath_s',
        ticketId: t.ticketId!,
        matchId: t.matchId!,
        outcome: 'loss',
        myScore: 1,
        oppScore: 2,
        correctAnswers: 1,
        endedBy: 'normal',
        nowMs: t0 + 10_000 + i * 1000,
      });
      if (i === 3) {
        secondCycleBreath = res.energyBreakdown?.breath ?? 0;
      }
    }
    expect(secondCycleBreath).toBe(0);

    // Kısa solo yenilgisi (5 sn) ve forfeit breath tetiklemez
    const shortSolo = env.USER_PROFILE.get(env.USER_PROFILE.idFromName('u_short_breath')) as unknown as UserProfile;
    await shortSolo.getProfile('u_short_breath', 12, false, t0);
    for (let i = 1; i <= 3; i++) {
      const t = await shortSolo.issueSoloTicket('u_short_breath', t0 + i * 1000);
      const res = await shortSolo.applyBotMatchReward({
        uid: 'u_short_breath',
        ticketId: t.ticketId!,
        matchId: t.matchId!,
        outcome: i === 2 ? 'forfeit' : 'loss',
        myScore: 0,
        oppScore: 0,
        correctAnswers: 0,
        endedBy: i === 2 ? 'forfeit' : 'normal',
        nowMs: t0 + i * 1000 + 3000, // 3 sn < 20 sn
      });
      expect(res.energyBreakdown?.breath).toBe(0);
    }
  });

  it('5. Jetonla enerji satın alma: +1=30, tam doldur=30*eksik, günlük 6 limiti, /store dinamik paket ve 429 daily_limit_reached', async () => {
    const { env, profiles } = createEnv({ START_COINS: '1000' });
    const uid = 'u_buy_cap';
    const profile = env.USER_PROFILE.get(env.USER_PROFILE.idFromName(uid)) as unknown as UserProfile;
    const t0 = Date.now();
    await profile.getProfile(uid, 12, false, t0);

    // 4 enerji harca -> 2/6 kaldı (4 eksik)
    for (let i = 0; i < 4; i++) {
      await profile.spendEnergy({ uid, matchId: `buy_m_${i}`, nowMs: t0 });
    }

    // /store yanıtı: full paketi 4 enerji * 30 = 120 jeton, coinPurchase remainingToday: 6, cap: 6
    const storeRes1 = await worker.fetch(
      new Request('http://127.0.0.1/store', { headers: { Authorization: `Bearer dev:${uid}` } }),
      env
    );
    expect(storeRes1.status).toBe(200);
    const store1 = (await storeRes1.json()) as any;
    expect(store1.energy.packs).toEqual([
      { id: 'one', cost: 30, energy: 1 },
      { id: 'full', cost: 120, energy: 4 },
    ]);
    expect(store1.energy.coinPurchase).toEqual({ remainingToday: 6, cap: 6 });

    // full satın al -> 4 enerji (+120 jeton gider), remainingToday = 2
    const buy1 = await profile.purchaseEnergy({ pack: 'full', uid, nowMs: t0 });
    expect(buy1.success).toBe(true);
    if (buy1.success) {
      expect(buy1.coins).toBe(880);
      expect(buy1.energy).toBe(6);
      expect(buy1.coinPurchase).toEqual({ remainingToday: 2, cap: 6 });
    }

    // 3 enerji harca -> 3/6 kaldı (3 eksik), ama günlük kalan hak 2!
    for (let i = 4; i < 7; i++) {
      await profile.spendEnergy({ uid, matchId: `buy_m_${i}`, nowMs: t0 });
    }

    // full paketi min(3, 2) = 2 enerji ve 60 jeton almalı
    const buy2 = await profile.purchaseEnergy({ pack: 'full', uid, nowMs: t0 });
    expect(buy2.success).toBe(true);
    if (buy2.success) {
      expect(buy2.coins).toBe(820);
      expect(buy2.energy).toBe(5);
      expect(buy2.coinPurchase).toEqual({ remainingToday: 0, cap: 6 });
    }

    // Kalan hak 0 iken POST /store/energy -> 429 daily_limit_reached
    const limitRes = await worker.fetch(
      new Request('http://127.0.0.1/store/energy', {
        method: 'POST',
        headers: {
          Authorization: `Bearer dev:${uid}`,
          'Content-Type': 'application/json',
        },
        body: JSON.stringify({ pack: 'one' }),
      }),
      env
    );
    expect(limitRes.status).toBe(429);
    const limitBody = (await limitRes.json()) as any;
    expect(limitBody.error).toBe('daily_limit_reached');

    // Ledger kontrolü
    const rawDb = profiles.get(uid)!.rawDb;
    const purchaseRows = rawDb
      .prepare("SELECT currency, delta FROM economy_ledger WHERE reason = 'energy_purchase' ORDER BY id ASC")
      .all() as Array<{ currency: string; delta: number }>;
    expect(purchaseRows).toEqual([
      { currency: 'coins', delta: -120 },
      { currency: 'energy', delta: 4 },
      { currency: 'coins', delta: -60 },
      { currency: 'energy', delta: 2 },
    ]);
  });

  it('6. buildFinalMessage energyBreakdown alanını additive olarak taşır', () => {
    const fakeState = {
      phase: 'finished',
      matchId: 'm_eb',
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
      energyBreakdown: { winRefund: 1, breath: 0, winsToday: 1 },
    });
    expect(msg.energyBreakdown).toEqual({ winRefund: 1, breath: 0, winsToday: 1 });
  });
});
