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
import { GOOGLE_JWK_URL, resetDefaultKeyCache, type JwkKey } from '../src/auth';

function uint8ArrayToBase64Url(bytes: Uint8Array): string {
  let binary = '';
  for (let i = 0; i < bytes.length; i++) {
    binary += String.fromCharCode(bytes[i]);
  }
  return btoa(binary).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
}

function utf8ToBase64Url(str: string): string {
  return uint8ArrayToBase64Url(new TextEncoder().encode(str));
}

async function generateTestKeyPair(kid = 'key-ad-placements') {
  const keyPair = (await crypto.subtle.generateKey(
    {
      name: 'RSASSA-PKCS1-v1_5',
      modulusLength: 2048,
      publicExponent: new Uint8Array([1, 0, 1]),
      hash: 'SHA-256',
    },
    true,
    ['sign', 'verify']
  )) as CryptoKeyPair;

  const exported = (await crypto.subtle.exportKey('jwk', keyPair.publicKey)) as JwkKey;
  const jwk: JwkKey = { ...exported, kid, alg: 'RS256', use: 'sig' };
  return { keyPair, jwk };
}

async function signJwt(header: object, payload: object, privateKey: CryptoKey): Promise<string> {
  const h = utf8ToBase64Url(JSON.stringify(header));
  const p = utf8ToBase64Url(JSON.stringify(payload));
  const data = new TextEncoder().encode(`${h}.${p}`);
  const sig = await crypto.subtle.sign('RSASSA-PKCS1-v1_5', privateKey, data);
  return `${h}.${p}.${uint8ArrayToBase64Url(new Uint8Array(sig))}`;
}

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
    ENERGY_ENABLED: 'true',
    ENERGY_MAX: '6',
    ENERGY_REGEN_MINUTES: '20',
    AD_REWARDS_ENABLED: 'true',
    ...overrides,
  } as unknown as Env;
}

async function playSoloMatch(
  profile: UserProfile,
  uid: string,
  outcome: 'win' | 'loss' | 'forfeit',
  nowMs: number,
  options: { durationSeconds?: number; endedBy?: 'normal' | 'forfeit' } = {}
): Promise<{ matchId: string; coinsAwarded: number; endedAtMs: number }> {
  const durationSeconds = options.durationSeconds ?? 35;
  const ticket = await profile.issueSoloTicket(uid, nowMs);
  if (!ticket.ok || !ticket.ticketId || !ticket.matchId) {
    throw new Error(`Failed to issue solo ticket: ${JSON.stringify(ticket)}`);
  }
  const endedAtMs = nowMs + durationSeconds * 1_000;
  const res = await profile.applyBotMatchReward({
    ticketId: ticket.ticketId,
    matchId: ticket.matchId,
    outcome,
    durationSeconds,
    endedBy: options.endedBy ?? (outcome === 'forfeit' ? 'forfeit' : 'normal'),
    uid,
    nowMs: endedAtMs,
  });
  return {
    matchId: ticket.matchId,
    coinsAwarded: res.coinsAwarded ?? 0,
    endedAtMs,
  };
}

describe('Placement-based Rewarded Ads (/ads/start & /ads/reward)', () => {
  it('/ads/start: ads_disabled (HTTP 503) ve geçersiz placement (HTTP 400) döner', async () => {
    const { ctx } = createMockCtx();
    const disabledEnv = createTestEnv({ AD_REWARDS_ENABLED: 'false', ALLOW_DEV_AUTH: 'true' });
    const disabledProfile = new UserProfile(ctx, disabledEnv);
    const fullDisabledEnv = {
      ...disabledEnv,
      USER_PROFILE: {
        idFromName: () => 'do-id' as unknown as DurableObjectId,
        get: () => disabledProfile as unknown as DurableObjectStub<UserProfile>,
      },
    } as unknown as Env;

    const disabledRes = await worker.fetch(
      new Request('https://example.com/ads/start', {
        method: 'POST',
        headers: { Authorization: 'Bearer dev:u_http_1', 'Content-Type': 'application/json' },
        body: JSON.stringify({ placement: 'store_coins' }),
      }),
      fullDisabledEnv
    );
    expect(disabledRes.status).toBe(503);
    expect(await disabledRes.json()).toMatchObject({ error: 'ads_disabled' });

    const enabledEnv = createTestEnv({ AD_REWARDS_ENABLED: 'true', ALLOW_DEV_AUTH: 'true' });
    const enabledProfile = new UserProfile(ctx, enabledEnv);
    const enabledFullEnv = {
      ...enabledEnv,
      USER_PROFILE: {
        idFromName: () => 'do-id' as unknown as DurableObjectId,
        get: () => enabledProfile as unknown as DurableObjectStub<UserProfile>,
      },
    } as unknown as Env;

    const invalidPlacementRes = await worker.fetch(
      new Request('https://example.com/ads/start', {
        method: 'POST',
        headers: { Authorization: 'Bearer dev:u_http_1', 'Content-Type': 'application/json' },
        body: JSON.stringify({ placement: 'unknown_spot' }),
      }),
      enabledFullEnv
    );
    expect(invalidPlacementRes.status).toBe(400);
    expect(await invalidPlacementRes.json()).toMatchObject({ error: 'invalid_placement' });
  });

  it('/ads/start & /ads/reward: token TTL, minViewSeconds (too_early), idempotency ve UID bağlama', async () => {
    const { ctx, db } = createMockCtx();
    const env = createTestEnv();
    const profile = new UserProfile(ctx, env);
    const nowMs = Date.UTC(2026, 10, 25, 10, 0, 0);

    await profile.getProfile('u1', 0, false, nowMs);
    const { ctx: ctx2 } = createMockCtx();
    const profile2 = new UserProfile(ctx2, env);
    await profile2.getProfile('u2', 0, false, nowMs);

    const startRes = await profile.startAdSession({
      placement: 'store_coins',
      uid: 'u1',
      nowMs,
    });
    expect(startRes.ok).toBe(true);
    if (!startRes.ok) throw new Error('Expected ok');
    expect(startRes.token).toMatch(/^ad_[A-Za-z0-9_-]+$/);
    expect(startRes.expiresAtMs).toBe(nowMs + 600_000);
    expect(startRes.placement).toBe('store_coins');

    // UID binding check: another user's DO cannot redeem u1's token
    const wrongUid = await profile2.claimAdReward({
      token: startRes.token,
      uid: 'u2',
      nowMs: nowMs + 15_000,
    });
    expect(wrongUid).toEqual({ ok: false, error: 'invalid_token' });

    // minViewSeconds (12s) check -> too_early
    const tooEarly = await profile.claimAdReward({
      token: startRes.token,
      uid: 'u1',
      nowMs: nowMs + 5_000,
    });
    expect(tooEarly).toEqual({ ok: false, error: 'too_early', retryAfterSeconds: 7 });

    // Valid claim at +12s
    const claimOk = await profile.claimAdReward({
      token: startRes.token,
      uid: 'u1',
      nowMs: nowMs + 12_000,
    });
    expect(claimOk).toMatchObject({
      ok: true,
      placement: 'store_coins',
      granted: true,
      reward: { coins: 20, energy: 0 },
    });

    // Idempotency: second claim with same token returns alreadyProcessed: true without granting again
    const claimAgain = await profile.claimAdReward({
      token: startRes.token,
      uid: 'u1',
      nowMs: nowMs + 100_000,
    });
    expect(claimAgain).toMatchObject({
      ok: true,
      alreadyProcessed: true,
      granted: false,
      coins: 120,
      reward: { coins: 20, energy: 0 },
    });

    // Token TTL (> 600s) -> token_expired
    const start2 = await profile.startAdSession({
      placement: 'store_coins',
      uid: 'u1',
      nowMs: nowMs + 312_000,
    });
    expect(start2.ok).toBe(true);
    if (!start2.ok) throw new Error('Expected ok');
    const expiredRes = await profile.claimAdReward({
      token: start2.token,
      uid: 'u1',
      nowMs: nowMs + 312_000 + 601_000,
    });
    expect(expiredRes).toEqual({ ok: false, error: 'token_expired' });

    // Check ledger has exactly one ad_store_coins entry
    const ledger = db
      .prepare('SELECT reason, delta, ref_id FROM economy_ledger WHERE reason = ?')
      .all('ad_store_coins') as Array<{ reason: string; delta: number; ref_id: string }>;
    expect(ledger).toEqual([{ reason: 'ad_store_coins', delta: 20, ref_id: startRes.token }]);
  });

  it('win_double: sadece kazanan maçı kabul eder, 24 ile sınırlar, tempo yüzdesini uygular (bonusları ikiye katlamaz) ve çift talebi reddeder', async () => {
    const { ctx, db } = createMockCtx();
    const env = createTestEnv();
    const profile = new UserProfile(ctx, env);
    const dayStart = Date.UTC(2026, 10, 25, 8, 0, 0);

    await profile.getProfile('u1', 0, false, dayStart);
    // Grant plenty of energy so we can play 16 matches
    db.prepare('UPDATE profiles SET energy = 20, energy_updated_at = ?').run(dayStart);

    // Missing matchId -> match_required
    const missingMatch = await profile.startAdSession({
      placement: 'win_double',
      uid: 'u1',
      nowMs: dayStart,
    });
    expect(missingMatch).toMatchObject({ ok: false, error: 'match_required' });

    // Play 15 matches (wins + losses) so match #16 is at tempo 70% (base 24 * 0.7 = 17)
    for (let i = 0; i < 15; i++) {
      await playSoloMatch(profile, 'u1', i % 2 === 0 ? 'win' : 'loss', dayStart + i * 60_000);
    }

    // 16th match is a win: base = round(24 * 0.7) = 17, plus any streak/comeback
    const match16Time = dayStart + 16 * 60_000;
    const m16 = await playSoloMatch(profile, 'u1', 'win', match16Time);
    expect(m16.coinsAwarded).toBeGreaterThanOrEqual(17);

    // Expired window (> 600s) -> match_window_expired
    const expiredStart = await profile.startAdSession({
      placement: 'win_double',
      matchId: m16.matchId,
      uid: 'u1',
      nowMs: m16.endedAtMs + 602_000,
    });
    expect(expiredStart).toMatchObject({ ok: false, error: 'match_window_expired' });

    // Within window -> start & claim win_double
    const startOk = await profile.startAdSession({
      placement: 'win_double',
      matchId: m16.matchId,
      uid: 'u1',
      nowMs: m16.endedAtMs + 10_000,
    });
    expect(startOk.ok).toBe(true);
    if (!startOk.ok) throw new Error('Expected ok');

    const claimOk = await profile.claimAdReward({
      token: startOk.token,
      uid: 'u1',
      nowMs: m16.endedAtMs + 25_000,
    });
    // Tempo 70% of 24 = 17 (rounded); streak/comeback bonuses are NOT doubled
    expect(claimOk).toMatchObject({
      ok: true,
      placement: 'win_double',
      granted: true,
      reward: { coins: 17, energy: 0 },
    });

    // Second claim for same match -> already_claimed
    const secondStart = await profile.startAdSession({
      placement: 'win_double',
      matchId: m16.matchId,
      uid: 'u1',
      nowMs: m16.endedAtMs + 80_000,
    });
    expect(secondStart).toMatchObject({ ok: false, error: 'already_claimed' });

    // Ledger ref_id is token:matchId
    const row = db
      .prepare('SELECT delta, ref_id FROM economy_ledger WHERE reason = ?')
      .get('ad_win_double') as { delta: number; ref_id: string };
    expect(row).toEqual({ delta: 17, ref_id: `${startOk.token}:${m16.matchId}` });

    // Loss match cannot use win_double
    const lossMatch = await playSoloMatch(profile, 'u1', 'loss', m16.endedAtMs + 130_000);
    const wrongOutcome = await profile.startAdSession({
      placement: 'win_double',
      matchId: lossMatch.matchId,
      uid: 'u1',
      nowMs: lossMatch.endedAtMs + 5_000,
    });
    expect(wrongOutcome).toMatchObject({ ok: false, error: 'match_not_eligible' });
  });

  it('loss_breath: sadece normal yenilgiyi kabul eder (forfeit/kısa yenilgi red), coins (+10) ve energy (+1) seçimi çalışır', async () => {
    const { ctx, db } = createMockCtx();
    const env = createTestEnv();
    const profile = new UserProfile(ctx, env);
    const nowMs = Date.UTC(2026, 10, 25, 10, 0, 0);

    await profile.getProfile('u1', 0, false, nowMs);
    db.prepare('UPDATE profiles SET energy = 6, energy_updated_at = ?').run(nowMs);

    // Forfeit solo match -> not eligible
    const forfeitMatch = await playSoloMatch(profile, 'u1', 'forfeit', nowMs, {
      durationSeconds: 30,
      endedBy: 'forfeit',
    });
    const forfeitStart = await profile.startAdSession({
      placement: 'loss_breath',
      matchId: forfeitMatch.matchId,
      rewardKind: 'coins',
      uid: 'u1',
      nowMs: nowMs + 5_000,
    });
    expect(forfeitStart).toMatchObject({ ok: false, error: 'match_not_eligible' });

    // Short solo loss (<20s -> 0 coins) -> not eligible
    const shortLoss = await playSoloMatch(profile, 'u1', 'loss', nowMs + 60_000, {
      durationSeconds: 10,
      endedBy: 'normal',
    });
    const shortStart = await profile.startAdSession({
      placement: 'loss_breath',
      matchId: shortLoss.matchId,
      rewardKind: 'coins',
      uid: 'u1',
      nowMs: nowMs + 65_000,
    });
    expect(shortStart).toMatchObject({ ok: false, error: 'match_not_eligible' });

    // Valid loss #1 -> coins (+10)
    const loss1 = await playSoloMatch(profile, 'u1', 'loss', nowMs + 120_000, {
      durationSeconds: 30,
    });
    const startCoins = await profile.startAdSession({
      placement: 'loss_breath',
      matchId: loss1.matchId,
      rewardKind: 'coins',
      uid: 'u1',
      nowMs: loss1.endedAtMs + 5_000,
    });
    expect(startCoins.ok).toBe(true);
    if (!startCoins.ok) throw new Error('Expected ok');
    const claimCoins = await profile.claimAdReward({
      token: startCoins.token,
      rewardKind: 'coins',
      uid: 'u1',
      nowMs: loss1.endedAtMs + 20_000,
    });
    expect(claimCoins).toMatchObject({
      ok: true,
      placement: 'loss_breath',
      granted: true,
      reward: { coins: 10, energy: 0 },
    });

    // Valid loss #2 -> energy (+1), currently energy is < 6 after 4 matches played
    const loss2 = await playSoloMatch(profile, 'u1', 'loss', nowMs + 200_000, {
      durationSeconds: 30,
    });
    const startEnergy = await profile.startAdSession({
      placement: 'loss_breath',
      matchId: loss2.matchId,
      rewardKind: 'energy',
      uid: 'u1',
      nowMs: loss2.endedAtMs + 5_000,
    });
    expect(startEnergy.ok).toBe(true);
    if (!startEnergy.ok) throw new Error('Expected ok');
    const claimEnergy = await profile.claimAdReward({
      token: startEnergy.token,
      rewardKind: 'energy',
      uid: 'u1',
      nowMs: loss2.endedAtMs + 20_000,
    });
    expect(claimEnergy).toMatchObject({
      ok: true,
      placement: 'loss_breath',
      granted: true,
      reward: { coins: 0, energy: 1 },
    });

    // If energy is full (6), rewardKind: 'energy' returns energy_full
    const loss3 = await playSoloMatch(profile, 'u1', 'loss', nowMs + 280_000, {
      durationSeconds: 30,
    });
    db.prepare('UPDATE profiles SET energy = 6, energy_updated_at = ?').run(loss3.endedAtMs);
    const fullEnergyStart = await profile.startAdSession({
      placement: 'loss_breath',
      matchId: loss3.matchId,
      rewardKind: 'energy',
      uid: 'u1',
      nowMs: loss3.endedAtMs + 5_000,
    });
    expect(fullEnergyStart).toMatchObject({ ok: false, error: 'energy_full' });
  });

  it('wall_energy: +2 enerji verir, max (6) üstüne taşmaz; doluyken energy_full döner', async () => {
    const { ctx, db } = createMockCtx();
    const env = createTestEnv();
    const profile = new UserProfile(ctx, env);
    const nowMs = Date.UTC(2026, 10, 25, 10, 0, 0);

    await profile.getProfile('u1', 0, false, nowMs);

    // At max (6) -> energy_full on /ads/start
    const fullStart = await profile.startAdSession({
      placement: 'wall_energy',
      uid: 'u1',
      nowMs,
    });
    expect(fullStart).toMatchObject({ ok: false, error: 'energy_full' });

    // Set energy to 5 -> +2 caps at 6 (delta = 1)
    db.prepare('UPDATE profiles SET energy = 5, energy_updated_at = ?').run(nowMs);
    const s1 = await profile.startAdSession({
      placement: 'wall_energy',
      uid: 'u1',
      nowMs,
    });
    expect(s1.ok).toBe(true);
    if (!s1.ok) throw new Error('Expected ok');
    const c1 = await profile.claimAdReward({
      token: s1.token,
      uid: 'u1',
      nowMs: nowMs + 15_000,
    });
    expect(c1).toMatchObject({
      ok: true,
      placement: 'wall_energy',
      granted: true,
      reward: { coins: 0, energy: 1 },
      energy: { current: 6, max: 6 },
    });

    // Set energy to 2 -> +2 gives 4
    db.prepare('UPDATE profiles SET energy = 2, energy_updated_at = ?').run(nowMs + 70_000);
    const s2 = await profile.startAdSession({
      placement: 'wall_energy',
      uid: 'u1',
      nowMs: nowMs + 70_000,
    });
    expect(s2.ok).toBe(true);
    if (!s2.ok) throw new Error('Expected ok');
    const c2 = await profile.claimAdReward({
      token: s2.token,
      uid: 'u1',
      nowMs: nowMs + 85_000,
    });
    expect(c2).toMatchObject({
      ok: true,
      placement: 'wall_energy',
      granted: true,
      reward: { coins: 0, energy: 2 },
      energy: { current: 4, max: 6 },
    });
  });

  it('günlük limitler (toplam 16, placement cap 4/3/4/8), 45s ortak bekleme, eski format paylaşımı ve Europe/Istanbul gece sıfırlaması', async () => {
    const { ctx, db } = createMockCtx();
    const env = createTestEnv({ AD_LEGACY_CLAIM_ENABLED: 'true' });
    const profile = new UserProfile(ctx, env);
    // 10:00 UTC = 13:00 Europe/Istanbul (2026-11-25)
    let nowMs = Date.UTC(2026, 10, 25, 10, 0, 0);

    await profile.getProfile('u1', 0, false, nowMs);

    // 1) store_coins cap is 8: claim #1 via legacy { type: 'coins', claimId }, #2..#8 via token, #9 -> daily_limit_reached
    const legacy1 = await profile.claimAdReward({
      type: 'coins',
      claimId: 'legacy_coins_1',
      uid: 'u1',
      nowMs,
    });
    expect(legacy1).toMatchObject({
      ok: true,
      granted: true,
      reward: { coins: 20, energy: 0 },
    });

    // Cooldown 45s / 300s check on /ads/start
    const tooSoonStart = await profile.startAdSession({
      placement: 'store_coins',
      uid: 'u1',
      nowMs: nowMs + 20_000,
    });
    expect(tooSoonStart).toMatchObject({
      ok: false,
      error: 'too_soon',
      nextClaimAtMs: nowMs + 300_000,
    });

    for (let i = 2; i <= 8; i++) {
      nowMs += 300_000;
      const s = await profile.startAdSession({ placement: 'store_coins', uid: 'u1', nowMs });
      expect(s.ok).toBe(true);
      if (!s.ok) throw new Error(`store_coins #${i} failed`);
      const c = await profile.claimAdReward({ token: s.token, uid: 'u1', nowMs: nowMs + 12_000 });
      expect(c).toMatchObject({
        ok: true,
        granted: true,
        reward: { coins: 20, energy: 0 },
      });
      nowMs += 12_000;
    }

    nowMs += 300_000;
    const capHit = await profile.startAdSession({ placement: 'store_coins', uid: 'u1', nowMs });
    expect(capHit).toMatchObject({ ok: false, error: 'daily_limit_reached' });

    // Check GET /me adRewards structure & backward-compat fields
    const me = await profile.getProfile('u1', 0, false, nowMs);
    expect(me.adRewards).toMatchObject({
      enabled: true,
      totalRemaining: 8,
      totalCap: 16,
      minViewSeconds: 12,
      placements: {
        win_double: { remaining: 4, cap: 4, nextClaimAtMs: null },
        loss_breath: { remaining: 3, cap: 3, nextClaimAtMs: null },
        wall_energy: { remaining: 4, cap: 4, nextClaimAtMs: null },
        store_coins: { remaining: 0, cap: 8, nextClaimAtMs: null },
      },
      amounts: {
        wallEnergy: 2,
        storeCoins: 20,
        lossBreathCoins: 10,
        lossBreathEnergy: 1,
      },
      energy: { remaining: 4, cap: 4 },
      coins: { remaining: 0, cap: 8 },
      energyAmount: 2,
      coinsAmount: 20,
    });

    // 2) Exhaust remaining 8 out of totalCap=16 using wall_energy (4) + win_double (4)
    db.prepare('UPDATE profiles SET energy = 10, energy_updated_at = ?').run(nowMs);
    for (let i = 0; i < 4; i++) {
      nowMs += 60_000;
      db.prepare('UPDATE profiles SET energy = 0, energy_updated_at = ?').run(nowMs);
      const s = await profile.startAdSession({ placement: 'wall_energy', uid: 'u1', nowMs });
      if (!s.ok) throw new Error(`wall_energy #${i} failed: ${JSON.stringify(s)}`);
      const c = await profile.claimAdReward({ token: s.token, uid: 'u1', nowMs: nowMs + 12_000 });
      expect(c.ok).toBe(true);
    }

    db.prepare('UPDATE profiles SET energy = 10, energy_updated_at = ?').run(nowMs);
    for (let i = 0; i < 4; i++) {
      nowMs += 60_000;
      const m = await playSoloMatch(profile, 'u1', 'win', nowMs);
      nowMs = m.endedAtMs;
      const s = await profile.startAdSession({
        placement: 'win_double',
        matchId: m.matchId,
        uid: 'u1',
        nowMs: nowMs + 2_000,
      });
      if (!s.ok) throw new Error(`win_double #${i} failed: ${JSON.stringify(s)}`);
      const c = await profile.claimAdReward({ token: s.token, uid: 'u1', nowMs: nowMs + 15_000 });
      expect(c.ok).toBe(true);
      nowMs += 15_000;
    }

    // Now totalRemaining = 0 -> even loss_breath (cap 3, used 0) hits totalCap=16
    nowMs += 60_000;
    const lossMatch = await playSoloMatch(profile, 'u1', 'loss', nowMs);
    const totalCapHit = await profile.startAdSession({
      placement: 'loss_breath',
      matchId: lossMatch.matchId,
      rewardKind: 'coins',
      uid: 'u1',
      nowMs: lossMatch.endedAtMs + 2_000,
    });
    expect(totalCapHit).toMatchObject({
      ok: false,
      error: 'daily_limit_reached',
      adRewards: { totalRemaining: 0 },
    });

    // Cross Europe/Istanbul midnight (UTC 21:00+ next day) -> limits reset!
    const nextIstanbulDayMs = Date.UTC(2026, 10, 25, 21, 5, 0);
    const meNextDay = await profile.getProfile('u1', 0, false, nextIstanbulDayMs);
    expect(meNextDay.adRewards?.totalRemaining).toBe(16);
    expect(meNextDay.adRewards?.placements.store_coins).toEqual({
      remaining: 8,
      cap: 8,
      nextClaimAtMs: null,
    });
  });

  it('store_coins 300 sn bekleme kuralı: 5 dk dolmadan token ve eski format reddedilir, wall_energy etkilenmez/tetiklemez', async () => {
    const { ctx, db } = createMockCtx();
    const env = createTestEnv({ AD_LEGACY_CLAIM_ENABLED: 'true' });
    const profile = new UserProfile(ctx, env);
    const t0 = Date.UTC(2026, 10, 25, 12, 0, 0);

    await profile.getProfile('u1', 0, false, t0);
    db.prepare('UPDATE profiles SET energy = 1, energy_updated_at = ?').run(t0);

    // 1) wall_energy izlemek store_coins 300 sn beklemesini tetiklemez (yalnız 45 sn ortak bekleme)
    const wallStart1 = await profile.startAdSession({
      placement: 'wall_energy',
      uid: 'u1',
      nowMs: t0,
    });
    expect(wallStart1.ok).toBe(true);
    if (!wallStart1.ok) throw new Error('Expected ok');
    const wallClaim1 = await profile.claimAdReward({
      token: wallStart1.token,
      uid: 'u1',
      nowMs: t0 + 12_000,
    });
    expect(wallClaim1.ok).toBe(true);

    // 45 sn sonra store_coins açık olmalı (wall_energy 5 dk bekleme başlatmaz)
    const storeStart1At = t0 + 12_000 + 45_000;
    const meBeforeStore = await profile.getProfile('u1', 0, false, storeStart1At);
    expect(meBeforeStore.adRewards?.placements.store_coins.nextClaimAtMs).toBeNull();

    const storeStart1 = await profile.startAdSession({
      placement: 'store_coins',
      uid: 'u1',
      nowMs: storeStart1At,
    });
    expect(storeStart1.ok).toBe(true);
    if (!storeStart1.ok) throw new Error('Expected ok');

    const storeClaim1At = storeStart1At + 12_000;
    const storeClaim1 = await profile.claimAdReward({
      token: storeStart1.token,
      uid: 'u1',
      nowMs: storeClaim1At,
    });
    expect(storeClaim1).toMatchObject({
      ok: true,
      adRewards: {
        placements: {
          store_coins: { nextClaimAtMs: storeClaim1At + 300_000 },
          wall_energy: { nextClaimAtMs: null },
        },
      },
    });

    // GET /me placements.store_coins.nextClaimAtMs doğru
    const meDuringCooldown = await profile.getProfile('u1', 0, false, storeClaim1At + 50_000);
    expect(meDuringCooldown.adRewards?.nextClaimAtMs).toBeNull();
    expect(meDuringCooldown.adRewards?.placements.store_coins.nextClaimAtMs).toBe(
      storeClaim1At + 300_000
    );

    // 50 sn sonra (ortak 45 sn bitmişken) wall_energy engellenmez
    db.prepare('UPDATE profiles SET energy = 1, energy_updated_at = ?').run(storeClaim1At + 50_000);
    const wallStart2 = await profile.startAdSession({
      placement: 'wall_energy',
      uid: 'u1',
      nowMs: storeClaim1At + 50_000,
    });
    expect(wallStart2.ok).toBe(true);

    // 5 dk dolmadan ikinci store_coins /ads/start -> too_soon ve doğru nextClaimAtMs
    const rejectedStart = await profile.startAdSession({
      placement: 'store_coins',
      uid: 'u1',
      nowMs: storeClaim1At + 120_000,
    });
    expect(rejectedStart).toMatchObject({
      ok: false,
      error: 'too_soon',
      retryAfterSeconds: 180,
      nextClaimAtMs: storeClaim1At + 300_000,
    });

    // Eski { type: 'coins', claimId } yolu da 5 dk kuralına tabi
    const rejectedLegacy = await profile.claimAdReward({
      type: 'coins',
      claimId: 'legacy_coins_blocked',
      uid: 'u1',
      nowMs: storeClaim1At + 200_000,
    });
    expect(rejectedLegacy).toMatchObject({
      ok: false,
      error: 'too_soon',
      retryAfterSeconds: 100,
      nextClaimAtMs: storeClaim1At + 300_000,
    });

    // Önceden alınmış token bile 5 dk dolmadan /ads/reward ile kullanılamaz
    // (ör. 300 sn dolunca yeni bir oturum açıp claim edilir)
    const allowedAt = storeClaim1At + 300_000;
    const storeStart2 = await profile.startAdSession({
      placement: 'store_coins',
      uid: 'u1',
      nowMs: allowedAt,
    });
    expect(storeStart2.ok).toBe(true);
    if (!storeStart2.ok) throw new Error('Expected ok');
    const storeClaim2 = await profile.claimAdReward({
      token: storeStart2.token,
      uid: 'u1',
      nowMs: allowedAt + 12_000,
    });
    expect(storeClaim2).toMatchObject({
      ok: true,
      granted: true,
      reward: { coins: 20, energy: 0 },
    });
  });
});
