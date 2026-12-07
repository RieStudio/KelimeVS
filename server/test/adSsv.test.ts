import { DatabaseSync } from 'node:sqlite';
import { afterEach, describe, expect, it, vi } from 'vitest';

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

import worker, { Leaderboard, UserProfile, type Env } from '../src/index';
import {
  ADMOB_KEY_CACHE_TTL_MS,
  ADMOB_UNKNOWN_KEY_REFRESH_COOLDOWN_MS,
  derToP1363,
  resetAdMobKeyCacheForTests,
  verifyAdMobSsvRequest,
} from '../src/adSsv';

function createMockCtx() {
  const db = new DatabaseSync(':memory:');
  const sql = {
    exec: <T = Record<string, unknown>>(query: string, ...bindings: unknown[]) => {
      const trimmed = query.trim();
      const firstToken = trimmed.split(/\s+/)[0]?.toUpperCase();
      if (firstToken === 'SELECT' || firstToken === 'PRAGMA') {
        const stmt = db.prepare(query);
        const rows = stmt.all(...(bindings as any[])) as T[];
        return {
          toArray: () => rows,
          one: () => rows[0],
          [Symbol.iterator]: () => rows[Symbol.iterator](),
        };
      }
      if (bindings.length === 0) {
        db.exec(query);
      } else {
        const stmt = db.prepare(query);
        stmt.run(...(bindings as any[]));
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

function createWorkerEnv(
  profile: UserProfile,
  leaderboard: Leaderboard,
  overrides: Partial<Env> = {}
): Env {
  return {
    MATCHMAKER: {} as any,
    MATCH_ROOM: {} as any,
    USER_PROFILE: {
      get: () => profile,
      idFromName: () => ({}) as any,
    } as any,
    LEADERBOARD: {
      get: () => leaderboard,
      idFromName: () => ({}) as any,
    } as any,
    FIREBASE_PROJECT_ID: 'kelimegov2',
    ALLOW_DEV_AUTH: 'true',
    ENERGY_ENABLED: 'true',
    ENERGY_MAX: '6',
    AD_REWARDS_ENABLED: 'true',
    AD_REWARD_MIN_INTERVAL_SECONDS: '0',
    AD_STORE_COINS_COOLDOWN_SECONDS: '0',
    AD_SSV_ENABLED: 'true',
    AD_SSV_REQUIRE: 'false',
    AD_LEGACY_CLAIM_ENABLED: 'false',
    AD_SSV_TIMESTAMP_TOLERANCE_SECONDS: '900',
    ...overrides,
  } as unknown as Env;
}

function encodeBase64Url(bytes: Uint8Array): string {
  let bin = '';
  for (let i = 0; i < bytes.length; i++) {
    bin += String.fromCharCode(bytes[i]);
  }
  return btoa(bin).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
}

function encodeStandardBase64(bytes: Uint8Array): string {
  let bin = '';
  for (let i = 0; i < bytes.length; i++) {
    bin += String.fromCharCode(bytes[i]);
  }
  return btoa(bin);
}

function derEncodeInt(bytes: Uint8Array): Uint8Array {
  let start = 0;
  while (start < bytes.length - 1 && bytes[start] === 0x00) {
    start++;
  }
  let trimmed = bytes.subarray(start);
  if (trimmed[0] >= 0x80) {
    const withSign = new Uint8Array(trimmed.length + 1);
    withSign[0] = 0x00;
    withSign.set(trimmed, 1);
    trimmed = withSign;
  }
  const out = new Uint8Array(2 + trimmed.length);
  out[0] = 0x02;
  out[1] = trimmed.length;
  out.set(trimmed, 2);
  return out;
}

function p1363ToDer(p1363: Uint8Array): Uint8Array {
  const rDer = derEncodeInt(p1363.subarray(0, 32));
  const sDer = derEncodeInt(p1363.subarray(32, 64));
  const seqLen = rDer.length + sDer.length;
  const der = new Uint8Array(2 + seqLen);
  der[0] = 0x30;
  der[1] = seqLen;
  der.set(rDer, 2);
  der.set(sDer, 2 + rDer.length);
  return der;
}

async function createEphemeralAdMobSigner(keyId = '1054217791') {
  const keyPair = (await crypto.subtle.generateKey(
    { name: 'ECDSA', namedCurve: 'P-256' },
    true,
    ['sign', 'verify']
  )) as CryptoKeyPair;

  const spkiBuffer = (await crypto.subtle.exportKey(
    'spki',
    keyPair.publicKey
  )) as ArrayBuffer;
  const base64 = encodeStandardBase64(new Uint8Array(spkiBuffer));
  const pem = `-----BEGIN PUBLIC KEY-----\n${base64}\n-----END PUBLIC KEY-----`;

  async function signUrl(params: {
    baseUrl?: string;
    adNetwork?: string;
    adUnit?: string;
    customData?: string;
    rewardAmount?: number;
    rewardItem?: string;
    timestampMs: number;
    transactionId: string;
    userId?: string;
    keyIdOverride?: string;
  }): Promise<string> {
    const baseUrl = params.baseUrl ?? 'https://api.riestudio.com.tr/ads/ssv';
    const pairs: string[] = [
      `ad_network=${encodeURIComponent(params.adNetwork ?? '5450213213286189855')}`,
      `ad_unit=${encodeURIComponent(params.adUnit ?? '1234567890')}`,
    ];
    if (params.customData !== undefined) {
      pairs.push(`custom_data=${encodeURIComponent(params.customData)}`);
    }
    pairs.push(`reward_amount=${params.rewardAmount ?? 1}`);
    pairs.push(`reward_item=${encodeURIComponent(params.rewardItem ?? 'Reward')}`);
    pairs.push(`timestamp=${params.timestampMs}`);
    pairs.push(`transaction_id=${encodeURIComponent(params.transactionId)}`);
    if (params.userId !== undefined) {
      pairs.push(`user_id=${encodeURIComponent(params.userId)}`);
    }
    pairs.push(`key_id=${encodeURIComponent(params.keyIdOverride ?? keyId)}`);

    const message = pairs.join('&');
    const rawSig = new Uint8Array(
      await crypto.subtle.sign(
        { name: 'ECDSA', hash: 'SHA-256' },
        keyPair.privateKey,
        new TextEncoder().encode(message)
      )
    );
    const derSig = p1363ToDer(rawSig);
    return `${baseUrl}?${message}&signature=${encodeBase64Url(derSig)}`;
  }

  return { keyId, base64, pem, signUrl };
}

describe('AdMob SSV (Server-Side Verification)', () => {
  afterEach(() => {
    resetAdMobKeyCacheForTests();
    vi.restoreAllMocks();
  });

  it('derToP1363: baştaki 0x00 işaret baytını atar ve 32 bayttan kısa r/s değerlerini sola pad eder', () => {
    // r: 33 bayt (baştaki 0x00 + 0x81..), s: 30 bayt (kısa)
    const r33 = new Uint8Array(33);
    r33[0] = 0x00;
    r33[1] = 0x81;
    r33[32] = 0xaa;

    const s30 = new Uint8Array(30);
    s30[0] = 0x55;
    s30[29] = 0x77;

    const der = new Uint8Array(2 + 2 + r33.length + 2 + s30.length);
    let idx = 0;
    der[idx++] = 0x30;
    der[idx++] = 2 + r33.length + 2 + s30.length;
    der[idx++] = 0x02;
    der[idx++] = r33.length;
    der.set(r33, idx);
    idx += r33.length;
    der[idx++] = 0x02;
    der[idx++] = s30.length;
    der.set(s30, idx);

    const p1363 = derToP1363(der);
    expect(p1363).not.toBeNull();
    expect(p1363!.length).toBe(64);
    expect(p1363![0]).toBe(0x81);
    expect(p1363![31]).toBe(0xaa);
    expect(p1363![32]).toBe(0x00);
    expect(p1363![33]).toBe(0x00);
    expect(p1363![34]).toBe(0x55);
    expect(p1363![63]).toBe(0x77);
  });

  it('imza doğrulama: geçerli imza 200, değiştirilmiş parametre (tamper) 403, bilinmeyen key_id 403', async () => {
    const signer = await createEphemeralAdMobSigner('990011');
    const mockFetch: typeof fetch = async () =>
      new Response(
        JSON.stringify({ keys: [{ keyId: Number(signer.keyId), pem: signer.pem, base64: signer.base64 }] }),
        { status: 200 }
      );

    const validUrl = await signer.signUrl({
      userId: 'u_ssv_1',
      customData: 'ad_tok12345678',
      transactionId: 'tx_valid_1',
      timestampMs: 1_795_600_000_000,
    });

    const okRes = await verifyAdMobSsvRequest(validUrl, { fetchFn: mockFetch });
    expect(okRes.ok).toBe(true);

    // Parametre değiştirme (tamper): reward_amount=1 -> reward_amount=999
    const tamperedUrl = validUrl.replace('reward_amount=1', 'reward_amount=999');
    const tamperRes = await verifyAdMobSsvRequest(tamperedUrl, { fetchFn: mockFetch });
    expect(tamperRes).toEqual({
      ok: false,
      status: 403,
      error: 'invalid_signature',
    });

    // Bilinmeyen key_id
    const unknownKeyUrl = await signer.signUrl({
      userId: 'u_ssv_1',
      customData: 'ad_tok12345678',
      transactionId: 'tx_unknown_key',
      timestampMs: 1_795_600_000_000,
      keyIdOverride: '777777',
    });
    const unknownRes = await verifyAdMobSsvRequest(unknownKeyUrl, { fetchFn: mockFetch });
    expect(unknownRes).toEqual({
      ok: false,
      status: 403,
      error: 'unknown_key_id',
    });
  });

  it('anahtar önbelleği: TTL içinde tekrar fetch atmaz, bilinmeyen key_id için 5 dk cooldown uygular, ağ hatasında son önbellekle devam eder', async () => {
    const signer1 = await createEphemeralAdMobSigner('111');
    const signer2 = await createEphemeralAdMobSigner('222');
    let fetchCount = 0;
    let shouldFailFetch = false;
    let returnBothKeys = false;

    const mockFetch: typeof fetch = async () => {
      fetchCount++;
      if (shouldFailFetch) {
        throw new Error('network_down');
      }
      const keys = returnBothKeys
        ? [
            { keyId: 111, pem: signer1.pem },
            { keyId: 222, pem: signer2.pem },
          ]
        : [{ keyId: 111, pem: signer1.pem }];
      return new Response(JSON.stringify({ keys }), { status: 200 });
    };

    const t0 = 1_795_600_000_000;
    const url1 = await signer1.signUrl({
      userId: 'u1',
      customData: 'ad_12345678',
      transactionId: 'tx1',
      timestampMs: t0,
    });
    const url2 = await signer2.signUrl({
      userId: 'u1',
      customData: 'ad_12345678',
      transactionId: 'tx2',
      timestampMs: t0,
    });

    expect((await verifyAdMobSsvRequest(url1, { fetchFn: mockFetch, nowMs: t0 })).ok).toBe(true);
    expect(fetchCount).toBe(1);

    // TTL içinde: cache hit
    expect((await verifyAdMobSsvRequest(url1, { fetchFn: mockFetch, nowMs: t0 + 60_000 })).ok).toBe(true);
    expect(fetchCount).toBe(1);

    // Bilinmeyen key_id ilk kez: 5 dk cooldown dolmuşsa zorla yeniler
    returnBothKeys = true;
    expect(
      (await verifyAdMobSsvRequest(url2, { fetchFn: mockFetch, nowMs: t0 + ADMOB_UNKNOWN_KEY_REFRESH_COOLDOWN_MS })).ok
    ).toBe(true);
    expect(fetchCount).toBe(2);

    // TTL dolduktan sonra ağ hatası gelirse son geçerli önbellekle doğrulamaya devam eder
    shouldFailFetch = true;
    expect(
      (
        await verifyAdMobSsvRequest(url1, {
          fetchFn: mockFetch,
          nowMs: t0 + ADMOB_UNKNOWN_KEY_REFRESH_COOLDOWN_MS + ADMOB_KEY_CACHE_TTL_MS + 1000,
        })
      ).ok
    ).toBe(true);
  });

  it('yarış durumu (AD_SSV_REQUIRE=true): reward önce gelirse 409 ssv_pending ve oturum tüketilmez; callback gelince reward başarılı olur', async () => {
    const signer = await createEphemeralAdMobSigner('555111');
    vi.spyOn(globalThis, 'fetch').mockImplementation(async () =>
      new Response(JSON.stringify({ keys: [{ keyId: 555111, pem: signer.pem }] }), { status: 200 })
    );

    const { ctx, db } = createMockCtx();
    const { ctx: lbCtx } = createMockCtx();
    const profile = new UserProfile(ctx, {} as any);
    const lb = new Leaderboard(lbCtx, {} as any);
    const env = createWorkerEnv(profile, lb, { AD_SSV_REQUIRE: 'true' });
    (profile as any).env = env;

    const uid = 'u_race_req';
    // GET /me -> adRewards.ssvRequired: true
    const meRes = await worker.fetch(
      new Request('http://127.0.0.1/me', {
        headers: { Authorization: `Bearer dev:${uid}` },
      }),
      env
    );
    const meJson = (await meRes.json()) as any;
    expect(meJson.adRewards.ssvRequired).toBe(true);

    // 1. /ads/start
    const startRes = await worker.fetch(
      new Request('http://127.0.0.1/ads/start', {
        method: 'POST',
        headers: {
          'Content-Type': 'application/json',
          Authorization: `Bearer dev:${uid}`,
        },
        body: JSON.stringify({ placement: 'store_coins' }),
      }),
      env
    );
    expect(startRes.status).toBe(200);
    const { token } = (await startRes.json()) as { token: string };

    // 2. Callback henüz gelmeden POST /ads/reward -> 409 ssv_pending
    const pendingRes = await worker.fetch(
      new Request('http://127.0.0.1/ads/reward', {
        method: 'POST',
        headers: {
          'Content-Type': 'application/json',
          Authorization: `Bearer dev:${uid}`,
        },
        body: JSON.stringify({ token }),
      }),
      env
    );
    expect(pendingRes.status).toBe(409);
    const pendingJson = (await pendingRes.json()) as any;
    expect(pendingJson).toEqual({
      ok: false,
      error: 'ssv_pending',
      retryAfterSeconds: 2,
    });

    // Oturum tüketilmemiş (used=0) ve bakiye değişmemiş olmalı
    const sessRow = db
      .prepare('SELECT used, ssv_verified FROM ad_sessions WHERE token = ?')
      .get(token) as { used: number; ssv_verified: number };
    expect(sessRow.used).toBe(0);
    expect(sessRow.ssv_verified).toBe(0);
    expect((await profile.getProfile(uid)).coins).toBe(100);

    // 3. AdMob SSV callback gelir (reward_amount=9999 olsa bile yok sayılır)
    const ssvUrl = await signer.signUrl({
      baseUrl: 'http://127.0.0.1/ads/ssv',
      userId: uid,
      customData: token,
      transactionId: 'tx_race_1',
      timestampMs: Date.now(),
      rewardAmount: 9999,
    });
    const ssvRes = await worker.fetch(new Request(ssvUrl, { method: 'GET' }), env);
    expect(ssvRes.status).toBe(200);

    // 4. Tekrar POST /ads/reward (minViewSeconds geçtikten sonra) -> 200 granted: true (+20 jeton, 9999 değil!)
    const claimOk = await profile.claimAdReward({
      token,
      uid,
      nowMs: Date.now() + 15_000,
    });
    expect(claimOk.ok).toBe(true);
    if (claimOk.ok) {
      expect(claimOk.granted).toBe(true);
      expect(claimOk.reward.coins).toBe(20);
      expect(claimOk.coins).toBe(120);
    }
  });

  it('gölge mod (AD_SSV_REQUIRE=false): callback gelmese de reward çalışır, callback gelince ssv_verified=1 işaretlenir', async () => {
    const signer = await createEphemeralAdMobSigner('555222');
    vi.spyOn(globalThis, 'fetch').mockImplementation(async () =>
      new Response(JSON.stringify({ keys: [{ keyId: 555222, pem: signer.pem }] }), { status: 200 })
    );

    const { ctx, db } = createMockCtx();
    const { ctx: lbCtx } = createMockCtx();
    const profile = new UserProfile(ctx, {} as any);
    const lb = new Leaderboard(lbCtx, {} as any);
    const env = createWorkerEnv(profile, lb, { AD_SSV_REQUIRE: 'false' });
    (profile as any).env = env;

    const uid = 'u_shadow';
    const meRes = await worker.fetch(
      new Request('http://127.0.0.1/me', {
        headers: { Authorization: `Bearer dev:${uid}` },
      }),
      env
    );
    expect(((await meRes.json()) as any).adRewards.ssvRequired).toBe(false);

    // Callback önce gelir -> ssv_verified = 1
    const s1 = await profile.startAdSession({ placement: 'store_coins', uid, nowMs: Date.now() });
    if (!s1.ok) throw new Error('start failed');
    const ssvUrl = await signer.signUrl({
      baseUrl: 'http://127.0.0.1/ads/ssv',
      userId: uid,
      customData: s1.token,
      transactionId: 'tx_shadow_1',
      timestampMs: Date.now(),
    });
    expect((await worker.fetch(new Request(ssvUrl), env)).status).toBe(200);
    const row1 = db
      .prepare('SELECT ssv_verified, ssv_transaction_id FROM ad_sessions WHERE token = ?')
      .get(s1.token) as { ssv_verified: number; ssv_transaction_id: string };
    expect(row1.ssv_verified).toBe(1);
    expect(row1.ssv_transaction_id).toBe('tx_shadow_1');

    // Callback gelmeden de reward başarılı olur
    const s2 = await profile.startAdSession({ placement: 'store_coins', uid, nowMs: Date.now() });
    if (!s2.ok) throw new Error('start2 failed');
    const r2 = await profile.claimAdReward({ token: s2.token, uid, nowMs: Date.now() + 15_000 });
    expect(r2.ok).toBe(true);
  });

  it('idempotency, uid uyuşmazlığı, süresi geçmiş token, timestamp tolerans dışı ve bilinmeyen token 200 döner ve yan etki yapmaz', async () => {
    const signer = await createEphemeralAdMobSigner('555333');
    vi.spyOn(globalThis, 'fetch').mockImplementation(async () =>
      new Response(JSON.stringify({ keys: [{ keyId: 555333, pem: signer.pem }] }), { status: 200 })
    );

    const { ctx, db } = createMockCtx();
    const { ctx: lbCtx } = createMockCtx();
    const profile = new UserProfile(ctx, {} as any);
    const lb = new Leaderboard(lbCtx, {} as any);
    const env = createWorkerEnv(profile, lb, { AD_SSV_REQUIRE: 'true' });
    (profile as any).env = env;

    const uid = 'u_edge_cases';
    const nowMs = Date.now();
    const s1 = await profile.startAdSession({ placement: 'store_coins', uid, nowMs });
    if (!s1.ok) throw new Error('start failed');

    // 1) Bilinmeyen token -> 200
    const unknownTokUrl = await signer.signUrl({
      baseUrl: 'http://127.0.0.1/ads/ssv',
      userId: uid,
      customData: 'ad_does_not_exist_123',
      transactionId: 'tx_unk_tok',
      timestampMs: nowMs,
    });
    expect((await worker.fetch(new Request(unknownTokUrl), env)).status).toBe(200);

    // 2) UID uyuşmazlığı -> 200, ssv_verified=0 kalır
    const uidMismatchRes = await profile.markAdSessionSsvVerified({
      token: s1.token,
      uid: 'other_user',
      transactionId: 'tx_mismatch',
      timestampMs: nowMs,
      nowMs,
    });
    expect(uidMismatchRes.status).toBe('uid_mismatch');
    expect(
      (db.prepare('SELECT ssv_verified FROM ad_sessions WHERE token = ?').get(s1.token) as any)
        .ssv_verified
    ).toBe(0);

    // 3) Timestamp tolerans dışı (> 900 sn) -> 200, ssv_verified=0 kalır
    const oldTsUrl = await signer.signUrl({
      baseUrl: 'http://127.0.0.1/ads/ssv',
      userId: uid,
      customData: s1.token,
      transactionId: 'tx_old_ts',
      timestampMs: nowMs - 1_200_000,
    });
    expect((await worker.fetch(new Request(oldTsUrl), env)).status).toBe(200);
    expect(
      (db.prepare('SELECT ssv_verified FROM ad_sessions WHERE token = ?').get(s1.token) as any)
        .ssv_verified
    ).toBe(0);

    // 4) Süresi geçmiş token -> 200, ssv_verified=0 kalır
    const expiredRes = await profile.markAdSessionSsvVerified({
      token: s1.token,
      uid,
      transactionId: 'tx_expired_tok',
      timestampMs: nowMs + 700_000,
      nowMs: nowMs + 700_000,
    });
    expect(expiredRes.status).toBe('token_expired');

    // 5) Aynı transaction_id ikinci kez -> duplicate_tx, 200 ve yan etki yok
    const okMark = await profile.markAdSessionSsvVerified({
      token: s1.token,
      uid,
      transactionId: 'tx_idem_1',
      timestampMs: nowMs,
      nowMs,
    });
    expect(okMark.status).toBe('verified');

    const s2 = await profile.startAdSession({ placement: 'store_coins', uid, nowMs });
    if (!s2.ok) throw new Error('start2 failed');
    const dupUrl = await signer.signUrl({
      baseUrl: 'http://127.0.0.1/ads/ssv',
      userId: uid,
      customData: s2.token,
      transactionId: 'tx_idem_1',
      timestampMs: nowMs,
    });
    expect((await worker.fetch(new Request(dupUrl), env)).status).toBe(200);
    expect(
      (db.prepare('SELECT ssv_verified FROM ad_sessions WHERE token = ?').get(s2.token) as any)
        .ssv_verified
    ).toBe(0);
  });

  it('eski { type, claimId } yolu AD_LEGACY_CLAIM_ENABLED=false iken 400 legacy_flow_deprecated, true iken 200 döner', async () => {
    const { ctx } = createMockCtx();
    const { ctx: lbCtx } = createMockCtx();
    const profile = new UserProfile(ctx, {} as any);
    const lb = new Leaderboard(lbCtx, {} as any);
    const envOff = createWorkerEnv(profile, lb, { AD_LEGACY_CLAIM_ENABLED: 'false' });
    (profile as any).env = envOff;

    const uid = 'u_legacy_toggle';
    const resOff = await worker.fetch(
      new Request('http://127.0.0.1/ads/reward', {
        method: 'POST',
        headers: {
          'Content-Type': 'application/json',
          Authorization: `Bearer dev:${uid}`,
        },
        body: JSON.stringify({ type: 'coins', claimId: 'legacy_test_123' }),
      }),
      envOff
    );
    expect(resOff.status).toBe(400);
    expect(((await resOff.json()) as any).error).toBe('legacy_flow_deprecated');

    const envOn = createWorkerEnv(profile, lb, { AD_LEGACY_CLAIM_ENABLED: 'true' });
    (profile as any).env = envOn;
    const resOn = await worker.fetch(
      new Request('http://127.0.0.1/ads/reward', {
        method: 'POST',
        headers: {
          'Content-Type': 'application/json',
          Authorization: `Bearer dev:${uid}`,
        },
        body: JSON.stringify({ type: 'coins', claimId: 'legacy_test_123' }),
      }),
      envOn
    );
    expect(resOn.status).toBe(200);
    expect(((await resOn.json()) as any).granted).toBe(true);
  });

  it('AD_SSV_ENABLED=false iken GET /ads/ssv 200 döner ama işlem yapmaz; 7 gün budama ve deleteProfile temizliği çalışır', async () => {
    const { ctx, db } = createMockCtx();
    const { ctx: lbCtx } = createMockCtx();
    const profile = new UserProfile(ctx, {} as any);
    const lb = new Leaderboard(lbCtx, {} as any);
    const envDisabled = createWorkerEnv(profile, lb, { AD_SSV_ENABLED: 'false' });
    (profile as any).env = envDisabled;

    const resDisabled = await worker.fetch(
      new Request('http://127.0.0.1/ads/ssv?user_id=u1&custom_data=ad_12345678', {
        method: 'GET',
      }),
      envDisabled
    );
    expect(resDisabled.status).toBe(200);

    // 7 gün budama testi
    const envOn = createWorkerEnv(profile, lb, { AD_SSV_ENABLED: 'true' });
    (profile as any).env = envOn;
    const t0 = 1_795_600_000_000;
    const s1 = await profile.startAdSession({ placement: 'store_coins', uid: 'u_prune', nowMs: t0 });
    if (!s1.ok) throw new Error('start1 failed');
    await profile.markAdSessionSsvVerified({
      token: s1.token,
      uid: 'u_prune',
      transactionId: 'tx_old_prune',
      timestampMs: t0,
      nowMs: t0,
    });

    const t8Days = t0 + 8 * 24 * 60 * 60 * 1000;
    const s2 = await profile.startAdSession({ placement: 'store_coins', uid: 'u_prune', nowMs: t8Days });
    if (!s2.ok) throw new Error('start2 failed');
    await profile.markAdSessionSsvVerified({
      token: s2.token,
      uid: 'u_prune',
      transactionId: 'tx_new_keep',
      timestampMs: t8Days,
      nowMs: t8Days,
    });

    const txRows = db
      .prepare('SELECT transaction_id FROM processed_ssv_transactions')
      .all() as Array<{ transaction_id: string }>;
    expect(txRows.map((r) => r.transaction_id)).toEqual(['tx_new_keep']);

    // Hesap silme temizliği
    await profile.deleteProfile('u_prune');
    const afterDeleteCount = (
      db.prepare('SELECT COUNT(*) AS cnt FROM processed_ssv_transactions').get() as { cnt: number }
    ).cnt;
    expect(afterDeleteCount).toBe(0);
  });
});
