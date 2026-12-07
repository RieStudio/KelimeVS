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

import worker, { type Env } from '../src/index';
import { UserProfile } from '../src/userProfile';
import { getIstanbulDayKey, getNextIstanbulMidnightMs } from '../src/weekInfo';

function createMockCtx() {
  const db = new DatabaseSync(':memory:');
  const sql = {
    exec<T extends Record<string, unknown>>(query: string, ...bindings: unknown[]) {
      const trimmed = query.trim();
      if (
        trimmed.toUpperCase().startsWith('SELECT') ||
        trimmed.toUpperCase().startsWith('PRAGMA')
      ) {
        const stmt = db.prepare(trimmed);
        const rows = stmt.all(...(bindings as never[])) as T[];
        return {
          toArray: () => rows,
          one: () => rows[0],
          [Symbol.iterator]: () => rows[Symbol.iterator](),
        };
      }
      if (bindings.length === 0) {
        db.exec(trimmed);
      } else {
        db.prepare(trimmed).run(...(bindings as never[]));
      }
      return {
        toArray: () => [] as T[],
        one: () => undefined,
        [Symbol.iterator]: () => [][Symbol.iterator](),
      };
    },
  };

  return {
    db,
    ctx: {
      storage: {
        sql,
        transactionSync: <T>(fn: () => T): T => fn(),
        setAlarm: async () => {},
        deleteAll: async () => {},
      },
      getWebSockets: () => [],
    } as unknown as DurableObjectState,
  };
}

function createTestEnv(overrides: Partial<Env> = {}): Env {
  return {
    FIREBASE_PROJECT_ID: 'kelimegov2',
    ALLOW_DEV_AUTH: 'true',
    ENERGY_ENABLED: 'true',
    ENERGY_MAX: '6',
    ENERGY_OVERFLOW_MAX: '8',
    DAILY_CALENDAR_ENABLED: 'true',
    ...overrides,
  } as unknown as Env;
}

describe('Daily Calendar (7-day non-resetting)', () => {
  it('ilk talep gün 1 verir, aynı gün ikinci talep already_claimed döner, ertesi gün gün 2 verir', async () => {
    const { ctx } = createMockCtx();
    const env = createTestEnv();
    const profile = new UserProfile(ctx, env);
    // 2026-11-25 10:00 UTC = 13:00 Istanbul
    const day1Ms = Date.UTC(2026, 10, 25, 10, 0, 0);

    const meBefore = await profile.getProfile('u_cal_1', 0, false, day1Ms);
    expect(meBefore.dailyCalendar).toMatchObject({
      enabled: true,
      dayIndex: 0,
      canClaimToday: true,
      claimedToday: false,
      todayReward: { coins: 20, energy: 0 },
      nextResetAtMs: getNextIstanbulMidnightMs(day1Ms),
    });
    expect(meBefore.dailyCalendar?.rewards).toHaveLength(7);

    // Day 1 claim
    const c1 = await profile.claimDailyCalendar({ uid: 'u_cal_1', nowMs: day1Ms });
    expect(c1).toMatchObject({
      ok: true,
      coins: 20,
      energy: 0,
      dayIndexAfter: 1,
      balance: 120,
      dailyCalendar: {
        dayIndex: 1,
        canClaimToday: false,
        claimedToday: true,
        todayReward: { coins: 25, energy: 0 },
      },
    });

    // Second claim same day -> already_claimed, no double reward
    const c1Dup = await profile.claimDailyCalendar({
      uid: 'u_cal_1',
      nowMs: day1Ms + 3600_000,
    });
    expect(c1Dup).toMatchObject({
      ok: false,
      error: 'already_claimed',
      dailyCalendar: {
        dayIndex: 1,
        canClaimToday: false,
        claimedToday: true,
      },
    });
    const meAfterDup = await profile.getProfile('u_cal_1', 0, false, day1Ms + 3600_000);
    expect(meAfterDup.coins).toBe(120);

    // Next day -> day 2 (+25 coins)
    const day2Ms = day1Ms + 24 * 3600_000;
    const c2 = await profile.claimDailyCalendar({ uid: 'u_cal_1', nowMs: day2Ms });
    expect(c2).toMatchObject({
      ok: true,
      coins: 25,
      energy: 0,
      dayIndexAfter: 2,
      balance: 145,
    });
  });

  it('3 gün atlanınca sıfırlanmaz, kaldığı yerden devam eder ve 7. günden sonra döngü başa döner (4. ve 7. gün +1 enerji)', async () => {
    const { ctx, db } = createMockCtx();
    const env = createTestEnv();
    const profile = new UserProfile(ctx, env);
    let nowMs = Date.UTC(2026, 10, 1, 10, 0, 0);

    await profile.getProfile('u_cal_cycle', 0, false, nowMs);

    // Claim day 1 (index 0) and day 2 (index 1)
    await profile.claimDailyCalendar({ uid: 'u_cal_cycle', nowMs });
    nowMs += 24 * 3600_000;
    await profile.claimDailyCalendar({ uid: 'u_cal_cycle', nowMs });

    // Skip 3 days -> still at index 2 (+30 coins)
    nowMs += 4 * 24 * 3600_000;
    const c3 = await profile.claimDailyCalendar({ uid: 'u_cal_cycle', nowMs });
    expect(c3).toMatchObject({
      ok: true,
      coins: 30,
      energy: 0,
      dayIndexAfter: 3,
    });

    // Day 4 (index 3): +15 coins, +1 energy (6 -> 7)
    nowMs += 24 * 3600_000;
    const c4 = await profile.claimDailyCalendar({ uid: 'u_cal_cycle', nowMs });
    expect(c4).toMatchObject({
      ok: true,
      coins: 15,
      energy: 1,
      dayIndexAfter: 4,
      energyState: { current: 7, max: 6 },
    });

    // Day 5 (index 4): +40 coins
    nowMs += 24 * 3600_000;
    const c5 = await profile.claimDailyCalendar({ uid: 'u_cal_cycle', nowMs });
    expect(c5).toMatchObject({ ok: true, coins: 40, energy: 0, dayIndexAfter: 5 });

    // Day 6 (index 5): +20 coins
    nowMs += 24 * 3600_000;
    const c6 = await profile.claimDailyCalendar({ uid: 'u_cal_cycle', nowMs });
    expect(c6).toMatchObject({ ok: true, coins: 20, energy: 0, dayIndexAfter: 6 });

    // Day 7 (index 6): +60 coins, +1 energy (7 -> 8)
    nowMs += 24 * 3600_000;
    const c7 = await profile.claimDailyCalendar({ uid: 'u_cal_cycle', nowMs });
    expect(c7).toMatchObject({
      ok: true,
      coins: 60,
      energy: 1,
      dayIndexAfter: 0,
      energyState: { current: 8, max: 6 },
    });

    // Day 8 wraps back to index 0 (+20 coins)
    nowMs += 24 * 3600_000;
    const c8 = await profile.claimDailyCalendar({ uid: 'u_cal_cycle', nowMs });
    expect(c8).toMatchObject({
      ok: true,
      coins: 20,
      energy: 0,
      dayIndexAfter: 1,
    });

    const ledgerReasons = db
      .prepare(
        "SELECT reason, delta FROM economy_ledger WHERE reason IN ('calendar_coins', 'calendar_energy') ORDER BY id ASC"
      )
      .all() as Array<{ reason: string; delta: number }>;
    expect(ledgerReasons.filter((r) => r.reason === 'calendar_energy')).toEqual([
      { reason: 'calendar_energy', delta: 1 },
      { reason: 'calendar_energy', delta: 1 },
    ]);
  });

  it('enerji overflowMax (8) iken enerji verilmez ve 0 ledger satırı yazılmaz, ama jeton verilir', async () => {
    const { ctx, db } = createMockCtx();
    const env = createTestEnv();
    const profile = new UserProfile(ctx, env);
    const nowMs = Date.UTC(2026, 10, 10, 10, 0, 0);

    await profile.getProfile('u_ovf_cal', 0, false, nowMs);
    // Set to day 4 (index 3: 15 coins + 1 energy) and energy = 8 (overflowMax)
    db.prepare('UPDATE profiles SET calendar_day_index = 3, energy = 8, energy_updated_at = ?').run(nowMs);

    const res = await profile.claimDailyCalendar({ uid: 'u_ovf_cal', nowMs });
    expect(res).toMatchObject({
      ok: true,
      coins: 15,
      energy: 0,
      dayIndexAfter: 4,
      balance: 115,
      energyState: { current: 8, max: 6 },
    });

    const todayKey = getIstanbulDayKey(nowMs);
    const ledger = db
      .prepare(
        "SELECT currency, delta, reason, ref_id FROM economy_ledger WHERE reason LIKE 'calendar_%'"
      )
      .all();
    expect(ledger).toEqual([
      { currency: 'coins', delta: 15, reason: 'calendar_coins', ref_id: todayKey },
    ]);
  });

  it('Istanbul gün sınırı (UTC 20:59 -> 21:00) doğru çalışır ve eşzamanlı taleplerde tek ödül verir', async () => {
    const { ctx } = createMockCtx();
    const env = createTestEnv();
    const profile = new UserProfile(ctx, env);

    const utc2059 = Date.UTC(2026, 10, 25, 20, 59, 0);
    const utc2100 = Date.UTC(2026, 10, 25, 21, 0, 0);

    await profile.getProfile('u_tz', 0, false, utc2059);

    // Concurrent claims at utc2059 -> only 1 succeeds
    const [r1, r2] = await Promise.all([
      profile.claimDailyCalendar({ uid: 'u_tz', nowMs: utc2059 }),
      profile.claimDailyCalendar({ uid: 'u_tz', nowMs: utc2059 }),
    ]);
    const successes = [r1, r2].filter((r) => r.ok);
    const failures = [r1, r2].filter((r) => !r.ok);
    expect(successes).toHaveLength(1);
    expect(failures).toHaveLength(1);
    expect(failures[0]).toMatchObject({ ok: false, error: 'already_claimed' });

    // At 21:00 UTC (00:00 Istanbul next day) -> next day claim succeeds
    const meAt2100 = await profile.getProfile('u_tz', 0, false, utc2100);
    expect(meAt2100.dailyCalendar).toMatchObject({
      dayIndex: 1,
      canClaimToday: true,
      claimedToday: false,
      nextResetAtMs: utc2100 + 24 * 3600_000,
    });

    const nextClaim = await profile.claimDailyCalendar({ uid: 'u_tz', nowMs: utc2100 });
    expect(nextClaim).toMatchObject({
      ok: true,
      coins: 25,
      dayIndexAfter: 2,
    });
  });

  it('HTTP: GET /me dailyCalendar, POST /calendar/claim (200 / 409 / 503) ve DELETE /me temizliği çalışır', async () => {
    const { ctx } = createMockCtx();
    const baseEnv = createTestEnv();
    const profileStub = new UserProfile(ctx, baseEnv);
    const env = {
      ...baseEnv,
      USER_PROFILE: {
        idFromName: () => 'do-id' as unknown as DurableObjectId,
        get: () => profileStub as unknown as DurableObjectStub<UserProfile>,
      },
    } as unknown as Env;

    // 1) GET /me includes dailyCalendar
    const meRes = await worker.fetch(
      new Request('https://example.com/me', {
        headers: { Authorization: 'Bearer dev:u_http_cal' },
      }),
      env
    );
    expect(meRes.status).toBe(200);
    const meBody = (await meRes.json()) as { dailyCalendar?: { dayIndex: number; canClaimToday: boolean } };
    expect(meBody.dailyCalendar).toMatchObject({
      enabled: true,
      dayIndex: 0,
      canClaimToday: true,
      claimedToday: false,
    });

    // 2) POST /calendar/claim -> 200
    const claimRes = await worker.fetch(
      new Request('https://example.com/calendar/claim', {
        method: 'POST',
        headers: { Authorization: 'Bearer dev:u_http_cal' },
      }),
      env
    );
    expect(claimRes.status).toBe(200);
    expect(await claimRes.json()).toMatchObject({
      ok: true,
      coins: 20,
      energy: 0,
      dayIndexAfter: 1,
      balance: 120,
    });

    // 3) Second POST /calendar/claim same day -> 409 already_claimed
    const dupRes = await worker.fetch(
      new Request('https://example.com/calendar/claim', {
        method: 'POST',
        headers: { Authorization: 'Bearer dev:u_http_cal' },
      }),
      env
    );
    expect(dupRes.status).toBe(409);
    expect(await dupRes.json()).toMatchObject({
      ok: false,
      error: 'already_claimed',
      dailyCalendar: { claimedToday: true, canClaimToday: false },
    });

    // 4) Disabled calendar -> 503 calendar_disabled
    const disabledEnv = createTestEnv({ DAILY_CALENDAR_ENABLED: 'false' });
    const disabledProfile = new UserProfile(createMockCtx().ctx, disabledEnv);
    const fullDisabledEnv = {
      ...disabledEnv,
      USER_PROFILE: {
        idFromName: () => 'do-id-2' as unknown as DurableObjectId,
        get: () => disabledProfile as unknown as DurableObjectStub<UserProfile>,
      },
    } as unknown as Env;
    const disRes = await worker.fetch(
      new Request('https://example.com/calendar/claim', {
        method: 'POST',
        headers: { Authorization: 'Bearer dev:u_http_cal_dis' },
      }),
      fullDisabledEnv
    );
    expect(disRes.status).toBe(503);
    expect(await disRes.json()).toMatchObject({
      ok: false,
      error: 'calendar_disabled',
    });

    // 5) Account deletion clears profile and subsequent claim returns 410
    await profileStub.deleteProfile();
    const afterDelRes = await worker.fetch(
      new Request('https://example.com/calendar/claim', {
        method: 'POST',
        headers: { Authorization: 'Bearer dev:u_http_cal' },
      }),
      env
    );
    expect(afterDelRes.status).toBe(410);
  });
});
