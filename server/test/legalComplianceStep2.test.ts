import { afterEach, describe, expect, it, vi } from 'vitest';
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
import { FriendDirectory } from '../src/friendDirectory';
import { Leaderboard } from '../src/leaderboard';
import { ReportStore } from '../src/reportStore';
import { Matchmaker } from '../src/matchmaker';
import { hashUidForLog, sanitizeErrorForLog } from '../src/logSanitizer';
import {
  deleteFirebaseAuthUser,
  setDeleteFirebaseAuthUserForTest,
} from '../src/firebaseAuthAdmin';

function createMockCtx() {
  const db = new DatabaseSync(':memory:');
  const kv = new Map<string, unknown>();
  let alarmTime: number | null = null;
  const webSockets: Array<{ ws: WebSocket; tags: string[] }> = [];

  const sql = {
    exec<T extends Record<string, unknown>>(query: string, ...bindings: unknown[]) {
      const trimmed = query.trim();
      const upper = trimmed.toUpperCase();
      if (upper.startsWith('SELECT') || upper.startsWith('PRAGMA')) {
        const stmt = db.prepare(trimmed);
        const rows = stmt.all(...(bindings as never[])) as T[];
        return {
          toArray: () => rows,
          one: () => rows[0],
          [Symbol.iterator]: () => rows[Symbol.iterator](),
        };
      } else {
        if (bindings.length > 0) {
          const stmt = db.prepare(trimmed);
          stmt.run(...(bindings as never[]));
        } else {
          db.exec(trimmed);
        }
        return {
          toArray: () => [] as T[],
          one: () => undefined as unknown as T,
          [Symbol.iterator]: () => [][Symbol.iterator]() as IterableIterator<T>,
        };
      }
    },
  };

  return {
    storage: {
      sql,
      get: async <T = unknown>(key: string) => kv.get(key) as T | undefined,
      put: async (key: string, val: unknown) => {
        kv.set(key, val);
      },
      delete: async (key: string) => kv.delete(key),
      deleteAll: async () => {
        kv.clear();
        alarmTime = null;
      },
      getAlarm: async () => alarmTime,
      setAlarm: async (ts: number) => {
        alarmTime = ts;
      },
      deleteAlarm: async () => {
        alarmTime = null;
      },
      transactionSync: <T>(fn: () => T): T => fn(),
    },
    acceptWebSocket: (ws: WebSocket, tags: string[] = []) => {
      webSockets.push({ ws, tags });
    },
    getWebSockets: (tag?: string) => {
      if (!tag) return webSockets.map((w) => w.ws);
      return webSockets.filter((w) => w.tags.includes(tag)).map((w) => w.ws);
    },
    getTags: (ws: WebSocket) => webSockets.find((w) => w.ws === ws)?.tags ?? [],
    blockConcurrencyWhile: async <T>(fn: () => Promise<T>): Promise<T> => fn(),
  } as unknown as DurableObjectState;
}

function createMockWebSocket(): WebSocket {
  return {
    send: vi.fn(),
    close: vi.fn(),
    readyState: 1,
  } as unknown as WebSocket;
}

function createFullEnv() {
  const profiles = new Map<string, InstanceType<typeof UserProfile>>();
  const profileCtxs = new Map<string, DurableObjectState>();

  const fdCtx = createMockCtx();
  const fdInstance = new FriendDirectory(fdCtx, {} as Env);

  const lbCtx = createMockCtx();
  const lbInstance = new Leaderboard(lbCtx, {} as Env);

  const rsCtx = createMockCtx();
  const rsInstance = new ReportStore(rsCtx, {} as Env);

  let mmInstance: InstanceType<typeof Matchmaker> | null = null;
  const mmCtx = createMockCtx();

  const env: Env = {
    ALLOW_DEV_AUTH: 'true',
    CONTENT_SOURCE: 'dev',
    ADMIN_TOKEN: 'admin-legal-step2',
    USER_PROFILE: {
      idFromName: (name: string) => ({ toString: () => name }) as unknown as DurableObjectId,
      get: (id: DurableObjectId) => {
        const key = id.toString();
        let inst = profiles.get(key);
        if (!inst) {
          const ctx = createMockCtx();
          profileCtxs.set(key, ctx);
          inst = new UserProfile(ctx, env);
          profiles.set(key, inst);
        }
        return inst as unknown as DurableObjectStub<UserProfile>;
      },
    } as unknown as DurableObjectNamespace<UserProfile>,
    FRIEND_DIRECTORY: {
      idFromName: () => ({ toString: () => 'fd_global' }) as unknown as DurableObjectId,
      get: () => fdInstance as unknown as DurableObjectStub<FriendDirectory>,
    } as unknown as DurableObjectNamespace<FriendDirectory>,
    LEADERBOARD: {
      idFromName: () => ({ toString: () => 'lb_global' }) as unknown as DurableObjectId,
      get: () => lbInstance as unknown as DurableObjectStub<Leaderboard>,
    } as unknown as DurableObjectNamespace<Leaderboard>,
    REPORT_STORE: {
      idFromName: () => ({ toString: () => 'rs_global' }) as unknown as DurableObjectId,
      get: () => rsInstance as unknown as DurableObjectStub<ReportStore>,
    } as unknown as DurableObjectNamespace<ReportStore>,
    MATCHMAKER: {
      idFromName: () => ({ toString: () => 'mm_global' }) as unknown as DurableObjectId,
      get: () => {
        if (!mmInstance) {
          mmInstance = new Matchmaker(mmCtx, env);
        }
        return mmInstance as unknown as DurableObjectStub<Matchmaker>;
      },
    } as unknown as DurableObjectNamespace<Matchmaker>,
    MATCH_ROOM: {} as Env['MATCH_ROOM'],
  };

  return { env, profiles, profileCtxs, fdInstance, lbInstance, rsInstance };
}

describe('ADIM 2: UID Log Temizliği & DELETE /me Uçtan Uca Uyum Testleri', () => {
  afterEach(() => {
    setDeleteFirebaseAuthUserForTest(null);
    vi.restoreAllMocks();
  });

  it('1. hashUidForLog ve sanitizeErrorForLog ham UID değerini gizler', async () => {
    const rawUid = 'secret_user_uid_987654';
    const hashed = await hashUidForLog(rawUid);
    expect(hashed).toMatch(/^[0-9a-f]{8}$/);
    expect(hashed).not.toContain('secret');
    expect(hashed).not.toContain(rawUid);

    const safe = sanitizeErrorForLog(
      new Error(`DO failure for ${rawUid} during refund`),
      [rawUid]
    );
    expect(safe).not.toContain(rawUid);
    expect(safe).toContain('[redacted]');
  });

  it('2. Matchmaker hata yollarında console.error çıktısında ham UID bulunmaz', async () => {
    const rawUid = 'raw_uid_leak_check_alpha';
    const errSpy = vi.spyOn(console, 'error').mockImplementation(() => {});
    const mmCtx = createMockCtx();

    const env = {
      ALLOW_DEV_AUTH: 'true',
      CONTENT_SOURCE: 'dev',
      USER_PROFILE: {
        idFromName: (name: string) => ({ toString: () => name }),
        get: () => ({
          issueSoloTicket: vi.fn().mockRejectedValue(new Error(`boom for ${rawUid}`)),
          refundEnergy: vi.fn().mockRejectedValue(new Error(`refund err ${rawUid}`)),
        }),
      },
    } as unknown as Env;

    await mmCtx.storage.put('pending_energy_refunds', [
      { uid: rawUid, matchId: 'm_123', amount: 1, attempts: 10, nextRetryAt: 0 },
    ]);
    await mmCtx.storage.put('queue', [
      {
        uid: rawUid,
        name: 'Oyuncu',
        frame: 'classic',
        avatarId: 'm1',
        photoUrl: null,
        joinedAt: 0,
        blockedUids: [],
        supportsSoloTicket: true,
        soloTicketDeadline: 0,
      },
    ]);
    const ws = createMockWebSocket();
    mmCtx.acceptWebSocket(ws, [rawUid]);

    const mm = new Matchmaker(mmCtx, env);
    await mm.alarm();

    expect(errSpy).toHaveBeenCalled();
    const serialized = errSpy.mock.calls.map((c) => JSON.stringify(c)).join('\n');
    expect(serialized).not.toContain(rawUid);
  });

  it('3. deleteFirebaseAuthUser idempotenttir (USER_NOT_FOUND=ok) ve hata logunda ham UID sızdırmaz', async () => {
    const rawUid = 'firebase_uid_secret_42';
    const errSpy = vi.spyOn(console, 'error').mockImplementation(() => {});

    const okRes = await deleteFirebaseAuthUser(
      rawUid,
      { FIREBASE_PROJECT_ID: 'proj-test' },
      {
        tokenProvider: { getAccessToken: async () => 'fake-access-token' },
        fetchFn: async () => new Response(JSON.stringify({}), { status: 200 }),
      }
    );
    expect(okRes).toEqual({ ok: true, status: 'deleted' });

    const notFoundRes = await deleteFirebaseAuthUser(
      rawUid,
      { FIREBASE_PROJECT_ID: 'proj-test' },
      {
        tokenProvider: { getAccessToken: async () => 'fake-access-token' },
        fetchFn: async () =>
          new Response(JSON.stringify({ error: { message: 'USER_NOT_FOUND' } }), {
            status: 400,
          }),
      }
    );
    expect(notFoundRes).toEqual({ ok: true, status: 'already_deleted' });

    const failRes = await deleteFirebaseAuthUser(
      rawUid,
      { FIREBASE_PROJECT_ID: 'proj-test' },
      {
        tokenProvider: { getAccessToken: async () => 'fake-access-token' },
        fetchFn: async () =>
          new Response(
            JSON.stringify({ error: { message: `PERMISSION_DENIED for ${rawUid}` } }),
            { status: 403 }
          ),
      }
    );
    expect(failRes.ok).toBe(false);
    expect(errSpy).toHaveBeenCalled();
    const logged = errSpy.mock.calls.map((c) => JSON.stringify(c)).join('\n');
    expect(logged).not.toContain(rawUid);
  });

  it('4. DELETE /me uçtan uca: 3 kullanıcıyla şikayet, ters blok, arkadaşlık/istek, liderlik, idempotency ve Auth hata dayanıklılığı', async () => {
    const { env, profiles, profileCtxs, lbInstance, fdInstance } = createFullEnv();

    // Firebase Auth silme adımının başarısız olmasını simüle et (sunucu verisi yine silinmeli!)
    const authDeleteSpy = vi.fn().mockResolvedValue({
      ok: false,
      status: 'failed',
      reason: 'PERMISSION_DENIED',
    });
    setDeleteFirebaseAuthUserForTest(authDeleteSpy);

    const aliceUid = 'alice_uid_001';
    const bobUid = 'bob_uid_002';
    const charlieUid = 'charlie_uid_003';

    const aliceStub = env.USER_PROFILE.get(env.USER_PROFILE.idFromName(aliceUid));
    const bobStub = env.USER_PROFILE.get(env.USER_PROFILE.idFromName(bobUid));
    const charlieStub = env.USER_PROFILE.get(env.USER_PROFILE.idFromName(charlieUid));
    await aliceStub.getProfile(aliceUid);
    await aliceStub.setNickname('AliceNick');
    await bobStub.getProfile(bobUid);
    await bobStub.setNickname('BobNick');
    await charlieStub.getProfile(charlieUid);
    await charlieStub.setNickname('CharlieNick');

    // Liderlik tablosuna Alice ve Charlie ekle
    await lbInstance.recordMatchResult({
      matchId: 'm_lb_1',
      winnerUid: aliceUid,
      winnerNickname: 'AliceNick',
      loserUid: charlieUid,
      loserNickname: 'CharlieNick',
      winnerFrame: 'classic',
      winnerAvatarId: 'm1',
      winnerPhotoUrl: null,
    });

    // Arkadaş kodu ata (FriendDirectory)
    const aliceCode = await fdInstance.getOrCreateCode(aliceUid);
    expect(aliceCode).toMatch(/^KV-/);

    // Charlie Alice'e arkadaşlık isteği göndersin ve Alice kabul etsin
    const sendReq = await worker.fetch(
      new Request('http://127.0.0.1/friends/requests', {
        method: 'POST',
        headers: {
          Authorization: `Bearer dev:${charlieUid}`,
          'Content-Type': 'application/json',
        },
        body: JSON.stringify({ friendCode: aliceCode }),
      }),
      env
    );
    expect(sendReq.status).toBe(201);
    const sendBody = (await sendReq.json()) as {
      requestId?: string;
      request?: { id: string };
      id?: string;
    };
    const reqId = sendBody.requestId ?? sendBody.request?.id ?? sendBody.id;
    expect(reqId).toBeDefined();
    const acceptReq = await worker.fetch(
      new Request(`http://127.0.0.1/friends/requests/${reqId}/accept`, {
        method: 'POST',
        headers: { Authorization: `Bearer dev:${aliceUid}` },
      }),
      env
    );
    expect(acceptReq.status).toBe(200);

    // Bob Alice'i engellesin (ters blok testi)
    const blockRes = await worker.fetch(
      new Request(`http://127.0.0.1/users/${aliceUid}/block`, {
        method: 'POST',
        headers: { Authorization: `Bearer dev:${bobUid}` },
      }),
      env
    );
    expect(blockRes.status).toBe(200);
    expect(await bobStub.getBlockedUids()).toContain(aliceUid);

    // Alice Bob'u şikayet etsin (other + details) ve Charlie Alice'i şikayet etsin
    const repAliceToBob = await worker.fetch(
      new Request(`http://127.0.0.1/users/${bobUid}/report`, {
        method: 'POST',
        headers: {
          Authorization: `Bearer dev:${aliceUid}`,
          'Content-Type': 'application/json',
        },
        body: JSON.stringify({ reason: 'other', details: 'Alice ozel aciklama' }),
      }),
      env
    );
    expect(repAliceToBob.status).toBe(200);

    const repCharlieToAlice = await worker.fetch(
      new Request(`http://127.0.0.1/users/${aliceUid}/report`, {
        method: 'POST',
        headers: {
          Authorization: `Bearer dev:${charlieUid}`,
          'Content-Type': 'application/json',
        },
        body: JSON.stringify({ reason: 'inappropriate_nickname' }),
      }),
      env
    );
    expect(repCharlieToAlice.status).toBe(200);

    // ALICE HESABINI SİLER (Auth silme mock'u hata dönse bile 200 dönmeli)
    const delRes1 = await worker.fetch(
      new Request('http://127.0.0.1/me', {
        method: 'DELETE',
        headers: { Authorization: `Bearer dev:${aliceUid}` },
      }),
      env
    );
    expect(delRes1.status).toBe(200);
    expect(await delRes1.json()).toEqual({ ok: true, deleted: true });
    expect(authDeleteSpy).toHaveBeenCalledWith(aliceUid, env);

    // İdempotent: ikinci DELETE /me çağrısı da hata vermeden 200 döner
    const delRes2 = await worker.fetch(
      new Request('http://127.0.0.1/me', {
        method: 'DELETE',
        headers: { Authorization: `Bearer dev:${aliceUid}` },
      }),
      env
    );
    expect(delRes2.status).toBe(200);
    expect(await delRes2.json()).toEqual({ ok: true, deleted: true });

    // Eski token ile GET /me -> 410, hayalet profil oluşmaz
    const afterMe = await worker.fetch(
      new Request('http://127.0.0.1/me', {
        method: 'GET',
        headers: { Authorization: `Bearer dev:${aliceUid}` },
      }),
      env
    );
    expect(afterMe.status).toBe(410);
    expect(profiles.get(aliceUid)?.isDeleted()).toBe(true);

    // 1. Bob'un blocked_users tablosunda Alice artık kalmamış olmalı
    expect(await bobStub.getBlockedUids()).not.toContain(aliceUid);

    // 2. Charlie'nin friends, friend_requests_in, friend_requests_out tablolarında Alice satırı kalmamış olmalı
    const charlieCtx = profileCtxs.get(charlieUid)!;
    expect(
      charlieCtx.storage.sql
        .exec<{ cnt: number }>('SELECT COUNT(*) as cnt FROM friends WHERE friend_uid = ?', aliceUid)
        .toArray()[0].cnt
    ).toBe(0);
    expect(
      charlieCtx.storage.sql
        .exec<{ cnt: number }>(
          'SELECT COUNT(*) as cnt FROM friend_requests_out WHERE to_uid = ?',
          aliceUid
        )
        .toArray()[0].cnt
    ).toBe(0);
    expect(
      charlieCtx.storage.sql
        .exec<{ cnt: number }>(
          'SELECT COUNT(*) as cnt FROM friend_requests_in WHERE from_uid = ?',
          aliceUid
        )
        .toArray()[0].cnt
    ).toBe(0);

    // 3. FriendDirectory'de Alice'in kodu silinmiş olmalı
    expect(await fdInstance.resolve(aliceCode)).toBeNull();

    // 4. Leaderboard'da Alice kalmamış olmalı
    const lbData = await lbInstance.getLeaderboard(charlieUid);
    expect(lbData.top.find((e) => e.uid === aliceUid)).toBeUndefined();

    // 5. ReportStore: Alice'in Bob'a gönderdiği şikayette reporterUid anonim ve details=null
    const adminBobReports = await worker.fetch(
      new Request(`http://127.0.0.1/admin/reports?reportedUid=${bobUid}`, {
        headers: { Authorization: 'Bearer admin-legal-step2' },
      }),
      env
    );
    const bobReportsJson = (await adminBobReports.json()) as {
      reports: Array<{ id: string; reporterUid: string; details: string | null }>;
    };
    expect(bobReportsJson.reports).toHaveLength(1);
    expect(bobReportsJson.reports[0].reporterUid).toBe(
      `deleted:${bobReportsJson.reports[0].id}`
    );
    expect(bobReportsJson.reports[0].details).toBeNull();

    // 6. ReportStore: Charlie'nin Alice hakkındaki şikayeti 90 gün moderasyon için kalır ama reportedNickname temizlenmiştir
    const adminAliceReports = await worker.fetch(
      new Request(`http://127.0.0.1/admin/reports?reportedUid=${aliceUid}`, {
        headers: { Authorization: 'Bearer admin-legal-step2' },
      }),
      env
    );
    const aliceReportsJson = (await adminAliceReports.json()) as {
      reports: Array<{ reporterUid: string; reportedNickname: string }>;
    };
    expect(aliceReportsJson.reports).toHaveLength(1);
    expect(aliceReportsJson.reports[0].reporterUid).toBe(charlieUid);
    expect(aliceReportsJson.reports[0].reportedNickname).toBe('');
  });
});
