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
import {
  FriendDirectory,
  generatePermanentFriendCode,
  normalizeFriendCode,
} from '../src/friendDirectory';

function createMockCtx() {
  const db = new DatabaseSync(':memory:');
  let alarmTime: number | null = null;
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
      } else {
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
      }
    },
  };

  return {
    storage: {
      sql,
      transactionSync<T>(fn: () => T): T {
        db.exec('BEGIN TRANSACTION');
        try {
          const res = fn();
          db.exec('COMMIT');
          return res;
        } catch (err) {
          try {
            db.exec('ROLLBACK');
          } catch {}
          throw err;
        }
      },
      async getAlarm() {
        return alarmTime;
      },
      async setAlarm(time: number) {
        alarmTime = time;
      },
      async deleteAlarm() {
        alarmTime = null;
      },
      async deleteAll() {
        alarmTime = null;
      },
    },
    getWebSockets: () => [],
    rawDb: db,
  } as unknown as DurableObjectState & { rawDb: DatabaseSync };
}

function createEnv(overrides?: Partial<Env>) {
  const profilesMap = new Map<string, UserProfile>();
  const ctxMap = new Map<string, ReturnType<typeof createMockCtx>>();
  const dirCtx = createMockCtx();
  let friendDirInstance: FriendDirectory | null = null;

  const userProfileNamespace = {
    idFromName(name: string) {
      return { toString: () => `id_${name}`, name };
    },
    get(id: { toString: () => string; name?: string }) {
      const name = id.name ?? id.toString().replace(/^id_/, '');
      let inst = profilesMap.get(name);
      if (!inst) {
        const ctx = createMockCtx();
        ctxMap.set(name, ctx);
        inst = new UserProfile(ctx, fullEnv);
        profilesMap.set(name, inst);
      }
      return inst;
    },
  } as unknown as DurableObjectNamespace<UserProfile>;

  const friendDirectoryNamespace = {
    idFromName(name: string) {
      return { toString: () => `dir_${name}`, name };
    },
    get() {
      if (!friendDirInstance) {
        friendDirInstance = new FriendDirectory(dirCtx, fullEnv);
      }
      return friendDirInstance;
    },
  } as unknown as DurableObjectNamespace<FriendDirectory>;

  const fullEnv: Env = {
    MATCHMAKER: {
      idFromName: () => ({ toString: () => 'mm' }),
      get: () => ({ removeFromQueue: vi.fn().mockResolvedValue(undefined) }),
    } as any,
    MATCH_ROOM: {} as any,
    USER_PROFILE: userProfileNamespace,
    LEADERBOARD: {
      idFromName: () => ({ toString: () => 'lb' }),
      get: () => ({ deleteUserData: vi.fn().mockResolvedValue(undefined) }),
    } as any,
    FRIEND_DIRECTORY: friendDirectoryNamespace,
    ALLOW_DEV_AUTH: 'true',
    ...overrides,
  };

  const seedPermanentUser = async (uid: string, nickname: string, won = 0) => {
    const stub = userProfileNamespace.get(userProfileNamespace.idFromName(uid));
    await stub.getProfile(uid, 20, false);
    await stub.setNickname(nickname, uid, Date.now(), false);
    if (won > 0) {
      const ctx = ctxMap.get(uid)!;
      ctx.rawDb.prepare('UPDATE profiles SET won = ?, played = ? WHERE uid = ?').run(won, won + 2, uid);
    }
    return stub;
  };

  const seedGuestUser = async (uid: string) => {
    const stub = userProfileNamespace.get(userProfileNamespace.idFromName(uid));
    await stub.getProfile(uid, 20, true);
    return stub;
  };

  return {
    env: fullEnv,
    profilesMap,
    ctxMap,
    dirCtx,
    getDir: () => friendDirectoryNamespace.get(friendDirectoryNamespace.idFromName('global')),
    getProfileStub: (uid: string) =>
      userProfileNamespace.get(userProfileNamespace.idFromName(uid)),
    seedPermanentUser,
    seedGuestUser,
  };
}

function authHeader(uid: string) {
  return {
    Authorization: `Bearer dev:${uid}`,
    'Content-Type': 'application/json',
  };
}

describe('FriendDirectory - Kod Üretimi, Normalizasyon ve Çözümleme', () => {
  it('1. normalizeFriendCode büyük/küçük harf, boşluk, tire ve isteğe bağlı KV önekini destekler', () => {
    expect(normalizeFriendCode('kv-k7m9p2')).toBe('KV-K7M9P2');
    expect(normalizeFriendCode('  K7M9P2  ')).toBe('KV-K7M9P2');
    expect(normalizeFriendCode('KV K7M-9P2')).toBe('KV-K7M9P2');
    expect(normalizeFriendCode('kvk7m9p2')).toBe('KV-K7M9P2');
    // Yasaklı karakterler (0, 1, A, E, I, O, U, L) ve yanlış uzunluk
    expect(normalizeFriendCode('KV-000000')).toBeNull();
    expect(normalizeFriendCode('KV-ABCDEF')).toBeNull();
    expect(normalizeFriendCode('KV-K7M9')).toBeNull();
    expect(normalizeFriendCode('')).toBeNull();
    expect(normalizeFriendCode(123456)).toBeNull();
  });

  it('2. getOrCreateCode idempotenttir, resolve ve deleteByUid doğru çalışır', async () => {
    const { getDir } = createEnv();
    const dir = getDir();

    const c1 = await dir.getOrCreateCode('u1');
    const c2 = await dir.getOrCreateCode('u1');
    expect(c1).toBe(c2);
    expect(c1.startsWith('KV-')).toBe(true);
    expect(normalizeFriendCode(c1)).toBe(c1);

    expect(await dir.resolve(c1)).toBe('u1');
    expect(await dir.resolve(c1.slice(3).toLowerCase())).toBe('u1');
    expect(await dir.resolve('KV-999999')).toBeNull();

    await dir.deleteByUid('u1');
    expect(await dir.resolve(c1)).toBeNull();
  });

  it('3. 30 çakışma denemesinde boş kod bulunamazsa mevcut kodu ezmez ve hata fırlatır', async () => {
    const { getDir, dirCtx } = createEnv();
    const dir = getDir();

    // crypto.getRandomValues sabit sıfır dönsün -> hep KV-222222 üretilir
    const spy = vi.spyOn(crypto, 'getRandomValues').mockImplementation((arr: any) => {
      arr.fill(0);
      return arr;
    });

    try {
      const first = await dir.getOrCreateCode('u1');
      expect(first).toBe('KV-222222');
      await expect(dir.getOrCreateCode('u2')).rejects.toThrow('friend_code_generation_failed');
      // u1'in kodu korunmuş olmalı
      expect(await dir.resolve('KV-222222')).toBe('u1');
      const count = (dirCtx.rawDb.prepare('SELECT COUNT(*) as c FROM friend_codes').get() as any).c;
      expect(count).toBe(1);
    } finally {
      spy.mockRestore();
    }
  });

  it('4. generatePermanentFriendCode daima geçerli KV-XXXXXX üretir', () => {
    for (let i = 0; i < 30; i++) {
      const code = generatePermanentFriendCode();
      expect(code).toMatch(/^KV-[2-9BCDFGHJKMNPQRSTVWXYZ]{6}$/);
    }
  });
});

describe('Arkadaşlık API Uçları ve İş Kuralları', () => {
  it('5. Misafir hesaplar tüm arkadaşlık uçlarında 403 guest_friends_unavailable alır', async () => {
    const { env, seedGuestUser, seedPermanentUser } = createEnv();
    await seedGuestUser('guest-g1');
    await seedPermanentUser('u1', 'KaliciBir');

    const getRes = await worker.fetch(
      new Request('http://127.0.0.1/friends', { headers: authHeader('guest-g1') }),
      env
    );
    expect(getRes.status).toBe(403);
    expect(((await getRes.json()) as any).error).toBe('guest_friends_unavailable');

    const postRes = await worker.fetch(
      new Request('http://127.0.0.1/friends/requests', {
        method: 'POST',
        headers: authHeader('guest-g1'),
        body: JSON.stringify({ toUid: 'u1' }),
      }),
      env
    );
    expect(postRes.status).toBe(403);

    // Kalıcı hesap misafir hesaba istek atarsa da 403 guest_friends_unavailable alır
    const toGuestRes = await worker.fetch(
      new Request('http://127.0.0.1/friends/requests', {
        method: 'POST',
        headers: authHeader('u1'),
        body: JSON.stringify({ toUid: 'guest-g1' }),
      }),
      env
    );
    expect(toGuestRes.status).toBe(403);
    expect(((await toGuestRes.json()) as any).error).toBe('guest_friends_unavailable');
  });

  it('6. Arkadaş kodu ile istek gönder -> kabul -> GET /friends gizlilik ve alanlar -> silme akışı', async () => {
    const { env, seedPermanentUser } = createEnv();
    await seedPermanentUser('u1', 'Ahmet', 7);
    await seedPermanentUser('u2', 'Zeynep', 12);

    // u2 ilk GET /friends çağrısında tembel olarak friendCode üretir
    const u2FriendsRes = await worker.fetch(
      new Request('http://127.0.0.1/friends', { headers: authHeader('u2') }),
      env
    );
    expect(u2FriendsRes.status).toBe(200);
    const u2Data = (await u2FriendsRes.json()) as any;
    expect(u2Data.friendCode).toMatch(/^KV-/);

    // u1 arkadaş kodunun KV ön eksiz/küçük harfli haliyle istek gönderir
    const sendRes = await worker.fetch(
      new Request('http://127.0.0.1/friends/requests', {
        method: 'POST',
        headers: authHeader('u1'),
        body: JSON.stringify({ friendCode: u2Data.friendCode.slice(3).toLowerCase() }),
      }),
      env
    );
    expect(sendRes.status).toBe(201);
    const sendBody = (await sendRes.json()) as any;
    expect(sendBody.status).toBe('pending');
    expect(sendBody.id).toBeTruthy();

    // u2 kabul eder
    const accRes = await worker.fetch(
      new Request(`http://127.0.0.1/friends/requests/${sendBody.id}/accept`, {
        method: 'POST',
        headers: authHeader('u2'),
      }),
      env
    );
    expect(accRes.status).toBe(200);
    const accBody = (await accRes.json()) as any;
    expect(accBody.ok).toBe(true);
    expect(accBody.friend.uid).toBe('u1');
    expect(accBody.friend.nickname).toBe('Ahmet');
    expect(accBody.friend.wins).toBe(7);
    // Gizlilik: email, coins, lost, played gibi alanlar sızmaz
    expect(Object.keys(accBody.friend).sort()).toEqual([
      'avatarId',
      'frame',
      'nickname',
      'photoUrl',
      'uid',
      'wins',
    ]);

    // Her iki tarafta da arkadaş listesinde görünür
    const u1After = (await (
      await worker.fetch(new Request('http://127.0.0.1/friends', { headers: authHeader('u1') }), env)
    ).json()) as any;
    expect(u1After.friends).toHaveLength(1);
    expect(u1After.friends[0].uid).toBe('u2');
    expect(u1After.friends[0].wins).toBe(12);
    expect(u1After.outgoingRequests).toHaveLength(0);

    // u1 arkadaşlıktan çıkarır
    const delRes = await worker.fetch(
      new Request('http://127.0.0.1/friends/u2', {
        method: 'DELETE',
        headers: authHeader('u1'),
      }),
      env
    );
    expect(delRes.status).toBe(200);

    const u2AfterDel = (await (
      await worker.fetch(new Request('http://127.0.0.1/friends', { headers: authHeader('u2') }), env)
    ).json()) as any;
    expect(u2AfterDel.friends).toHaveLength(0);
  });

  it('7. Karşılıklı istek gönderildiğinde otomatik kabul (200 status: accepted) olur', async () => {
    const { env, seedPermanentUser } = createEnv();
    await seedPermanentUser('u1', 'Ali', 3);
    await seedPermanentUser('u2', 'Veli', 5);

    const r1 = await worker.fetch(
      new Request('http://127.0.0.1/friends/requests', {
        method: 'POST',
        headers: authHeader('u1'),
        body: JSON.stringify({ toUid: 'u2' }),
      }),
      env
    );
    expect(r1.status).toBe(201);

    const r2 = await worker.fetch(
      new Request('http://127.0.0.1/friends/requests', {
        method: 'POST',
        headers: authHeader('u2'),
        body: JSON.stringify({ toUid: 'u1' }),
      }),
      env
    );
    expect(r2.status).toBe(200);
    const b2 = (await r2.json()) as any;
    expect(b2.status).toBe('accepted');
    expect(b2.friend.uid).toBe('u1');
    expect(b2.friend.wins).toBe(3);
  });

  it('8. Reddetme 24 saat cooldown başlatır ve gönderene declined bilgisi sızdırmaz; iptal cooldown başlatmaz', async () => {
    const { env, seedPermanentUser } = createEnv();
    await seedPermanentUser('u1', 'Gonderen');
    await seedPermanentUser('u2', 'Alici');

    // Gönder -> iptal -> tekrar gönder (cooldown yok!)
    const s1 = (await (
      await worker.fetch(
        new Request('http://127.0.0.1/friends/requests', {
          method: 'POST',
          headers: authHeader('u1'),
          body: JSON.stringify({ toUid: 'u2' }),
        }),
        env
      )
    ).json()) as any;

    const cancelRes = await worker.fetch(
      new Request(`http://127.0.0.1/friends/requests/${s1.id}`, {
        method: 'DELETE',
        headers: authHeader('u1'),
      }),
      env
    );
    expect(cancelRes.status).toBe(200);

    // Tekrar gönderilebilir
    const s2Res = await worker.fetch(
      new Request('http://127.0.0.1/friends/requests', {
        method: 'POST',
        headers: authHeader('u1'),
        body: JSON.stringify({ toUid: 'u2' }),
      }),
      env
    );
    expect(s2Res.status).toBe(201);
    const s2 = (await s2Res.json()) as any;

    // u2 reddeder
    const decRes = await worker.fetch(
      new Request(`http://127.0.0.1/friends/requests/${s2.id}/decline`, {
        method: 'POST',
        headers: authHeader('u2'),
      }),
      env
    );
    expect(decRes.status).toBe(200);

    // u1'in outgoingRequests listesinde 'declined' bilgisi görünmez
    const u1List = (await (
      await worker.fetch(new Request('http://127.0.0.1/friends', { headers: authHeader('u1') }), env)
    ).json()) as any;
    expect(u1List.outgoingRequests.some((r: any) => r.id === s2.id)).toBe(true);

    // u1 isteği iptal edip yeniden atmaya çalışırsa u2'deki 24 saat cooldown devreye girer
    await worker.fetch(
      new Request(`http://127.0.0.1/friends/requests/${s2.id}`, {
        method: 'DELETE',
        headers: authHeader('u1'),
      }),
      env
    );

    const retryRes = await worker.fetch(
      new Request('http://127.0.0.1/friends/requests', {
        method: 'POST',
        headers: authHeader('u1'),
        body: JSON.stringify({ toUid: 'u2' }),
      }),
      env
    );
    expect(retryRes.status).toBe(429);
    const retryBody = (await retryRes.json()) as any;
    expect(retryBody.error).toBe('request_cooldown');
    expect(retryBody.retryAfterSeconds).toBeGreaterThan(0);
  });

  it('9. Limitler: arkadaş üst sınırı, günlük istek, bekleyen giden/gelen ve kod deneme limiti', async () => {
    const { env, seedPermanentUser } = createEnv({
      MAX_FRIENDS_PER_USER: '1',
      MAX_FRIEND_REQUESTS_PER_DAY: '2',
      MAX_PENDING_OUTGOING_FRIEND_REQUESTS: '2',
      MAX_PENDING_INCOMING_FRIEND_REQUESTS: '1',
      MAX_FRIEND_CODE_ATTEMPTS_PER_HOUR: '2',
    });
    await seedPermanentUser('u1', 'Oyuncu1');
    await seedPermanentUser('u2', 'Oyuncu2');
    await seedPermanentUser('u3', 'Oyuncu3');
    await seedPermanentUser('u4', 'Oyuncu4');

    // Kod deneme limiti (2/saat)
    for (let i = 0; i < 2; i++) {
      const r = await worker.fetch(
        new Request('http://127.0.0.1/friends/requests', {
          method: 'POST',
          headers: authHeader('u4'),
          body: JSON.stringify({ friendCode: 'KV-999999' }),
        }),
        env
      );
      expect(r.status).toBe(404);
      expect(((await r.json()) as any).error).toBe('friend_code_not_found');
    }
    const codeRl = await worker.fetch(
      new Request('http://127.0.0.1/friends/requests', {
        method: 'POST',
        headers: authHeader('u4'),
        body: JSON.stringify({ friendCode: 'KV-999999' }),
      }),
      env
    );
    expect(codeRl.status).toBe(429);
    expect(((await codeRl.json()) as any).error).toBe('friend_code_rate_limited');

    // u1 -> u2 gönder (1/1 incoming u2)
    const r1 = await worker.fetch(
      new Request('http://127.0.0.1/friends/requests', {
        method: 'POST',
        headers: authHeader('u1'),
        body: JSON.stringify({ toUid: 'u2' }),
      }),
      env
    );
    expect(r1.status).toBe(201);
    const req1 = (await r1.json()) as any;

    // u3 -> u2 incoming limit (1) aşımı
    const incLimit = await worker.fetch(
      new Request('http://127.0.0.1/friends/requests', {
        method: 'POST',
        headers: authHeader('u3'),
        body: JSON.stringify({ toUid: 'u2' }),
      }),
      env
    );
    expect(incLimit.status).toBe(409);
    expect(((await incLimit.json()) as any).error).toBe('incoming_request_limit_reached');

    // u2 kabul eder -> artık u1 ve u2'nin arkadaş limiti (1) doldu
    await worker.fetch(
      new Request(`http://127.0.0.1/friends/requests/${req1.id}/accept`, {
        method: 'POST',
        headers: authHeader('u2'),
      }),
      env
    );

    const friendLimitRes = await worker.fetch(
      new Request('http://127.0.0.1/friends/requests', {
        method: 'POST',
        headers: authHeader('u1'),
        body: JSON.stringify({ toUid: 'u3' }),
      }),
      env
    );
    expect(friendLimitRes.status).toBe(409);
    expect(((await friendLimitRes.json()) as any).error).toBe('friend_limit_reached');

    // Günlük istek limiti (2/gün): u3 iki istek atar (u4'e atıp iptal, sonra tekrar), 3. istek 429
    const s1 = (await (
      await worker.fetch(
        new Request('http://127.0.0.1/friends/requests', {
          method: 'POST',
          headers: authHeader('u3'),
          body: JSON.stringify({ toUid: 'u4' }),
        }),
        env
      )
    ).json()) as any;
    await worker.fetch(
      new Request(`http://127.0.0.1/friends/requests/${s1.id}`, {
        method: 'DELETE',
        headers: authHeader('u3'),
      }),
      env
    );
    const s2 = (await (
      await worker.fetch(
        new Request('http://127.0.0.1/friends/requests', {
          method: 'POST',
          headers: authHeader('u3'),
          body: JSON.stringify({ toUid: 'u4' }),
        }),
        env
      )
    ).json()) as any;
    await worker.fetch(
      new Request(`http://127.0.0.1/friends/requests/${s2.id}`, {
        method: 'DELETE',
        headers: authHeader('u3'),
      }),
      env
    );
    const dailyRl = await worker.fetch(
      new Request('http://127.0.0.1/friends/requests', {
        method: 'POST',
        headers: authHeader('u3'),
        body: JSON.stringify({ toUid: 'u4' }),
      }),
      env
    );
    expect(dailyRl.status).toBe(429);
    expect(((await dailyRl.json()) as any).error).toBe('friend_request_rate_limited');
  });

  it('10. Engelleme iki yönlü arkadaşlık ve bekleyen istekleri temizler; engelli kullanıcı nötr hata alır', async () => {
    const { env, seedPermanentUser } = createEnv();
    await seedPermanentUser('u1', 'Bir');
    await seedPermanentUser('u2', 'Iki');

    const req = (await (
      await worker.fetch(
        new Request('http://127.0.0.1/friends/requests', {
          method: 'POST',
          headers: authHeader('u1'),
          body: JSON.stringify({ toUid: 'u2' }),
        }),
        env
      )
    ).json()) as any;
    await worker.fetch(
      new Request(`http://127.0.0.1/friends/requests/${req.id}/accept`, {
        method: 'POST',
        headers: authHeader('u2'),
      }),
      env
    );

    // u1, u2'yi engeller
    const blockRes = await worker.fetch(
      new Request('http://127.0.0.1/users/u2/block', {
        method: 'POST',
        headers: authHeader('u1'),
      }),
      env
    );
    expect(blockRes.status).toBe(200);

    // Her iki tarafta da arkadaşlık temizlenmiş olmalı
    const u1F = (await (
      await worker.fetch(new Request('http://127.0.0.1/friends', { headers: authHeader('u1') }), env)
    ).json()) as any;
    const u2F = (await (
      await worker.fetch(new Request('http://127.0.0.1/friends', { headers: authHeader('u2') }), env)
    ).json()) as any;
    expect(u1F.friends).toHaveLength(0);
    expect(u2F.friends).toHaveLength(0);

    // u2, u1'e istek atarsa bilgi sızdırmayan nötr hata alır
    const blockedReq = await worker.fetch(
      new Request('http://127.0.0.1/friends/requests', {
        method: 'POST',
        headers: authHeader('u2'),
        body: JSON.stringify({ toUid: 'u1' }),
      }),
      env
    );
    expect(blockedReq.status).toBe(400);
    expect(((await blockedReq.json()) as any).error).toBe('friend_request_unavailable');
  });

  it('11. Kabul sırasında karşı DO hata verirse yerel durum pending kalır; tekrar denemede idempotent tamamlanır', async () => {
    const { env, seedPermanentUser, getProfileStub } = createEnv();
    await seedPermanentUser('u1', 'Gonderen', 4);
    await seedPermanentUser('u2', 'KabulEden', 9);

    const req = (await (
      await worker.fetch(
        new Request('http://127.0.0.1/friends/requests', {
          method: 'POST',
          headers: authHeader('u1'),
          body: JSON.stringify({ toUid: 'u2' }),
        }),
        env
      )
    ).json()) as any;

    const u1Stub = getProfileStub('u1');
    const orig = u1Stub.completeOutgoingFriendAccept.bind(u1Stub);
    const spy = vi
      .spyOn(u1Stub, 'completeOutgoingFriendAccept')
      .mockRejectedValueOnce(new Error('transient_rpc_error'))
      .mockImplementation(orig);

    try {
      const failAcc = await worker.fetch(
        new Request(`http://127.0.0.1/friends/requests/${req.id}/accept`, {
          method: 'POST',
          headers: authHeader('u2'),
        }),
        env
      );
      expect(failAcc.status).toBe(503);

      // u2'de istek hâlâ pending olmalı, friends boş olmalı
      const mid = (await (
        await worker.fetch(new Request('http://127.0.0.1/friends', { headers: authHeader('u2') }), env)
      ).json()) as any;
      expect(mid.friends).toHaveLength(0);
      expect(mid.incomingRequests).toHaveLength(1);

      // Tekrar denemede başarıyla tamamlanır
      const okAcc = await worker.fetch(
        new Request(`http://127.0.0.1/friends/requests/${req.id}/accept`, {
          method: 'POST',
          headers: authHeader('u2'),
        }),
        env
      );
      expect(okAcc.status).toBe(200);

      // İkinci kez çağrılsa bile idempotent 200 döner
      const idemAcc = await worker.fetch(
        new Request(`http://127.0.0.1/friends/requests/${req.id}/accept`, {
          method: 'POST',
          headers: authHeader('u2'),
        }),
        env
      );
      expect(idemAcc.status).toBe(200);
    } finally {
      spy.mockRestore();
    }
  });

  it('12. GET /friends 1 saatten eski kaydı tazeler ve karşı taraf arkadaşı silmişse yerel kaydı onarır', async () => {
    const { env, seedPermanentUser, ctxMap, getProfileStub } = createEnv();
    await seedPermanentUser('u1', 'Kullanici1', 2);
    await seedPermanentUser('u2', 'EskiAd', 3);
    await seedPermanentUser('u3', 'SilinenArkadas', 1);

    // u1 <-> u2 ve u1 <-> u3 arkadaş yap
    for (const target of ['u2', 'u3']) {
      const r = (await (
        await worker.fetch(
          new Request('http://127.0.0.1/friends/requests', {
            method: 'POST',
            headers: authHeader('u1'),
            body: JSON.stringify({ toUid: target }),
          }),
          env
        )
      ).json()) as any;
      await worker.fetch(
        new Request(`http://127.0.0.1/friends/requests/${r.id}/accept`, {
          method: 'POST',
          headers: authHeader(target),
        }),
        env
      );
    }

    // u2 adını ve galibiyetini günceller; u3 sadece kendi tarafında u1'i siler (RPC kaybı simülasyonu)
    const u2Stub = getProfileStub('u2');
    await u2Stub.setNickname('YeniAd', 'u2', Date.now(), false);
    ctxMap.get('u2')!.rawDb.prepare('UPDATE profiles SET won = 25 WHERE uid = ?').run('u2');

    const u3Stub = getProfileStub('u3');
    await u3Stub.removeFriendLocal('u1');

    // u1'in friends.updated_at değerlerini 2 saat geriye al
    const twoHoursAgo = Date.now() - 2 * 60 * 60 * 1000;
    ctxMap.get('u1')!.rawDb.prepare('UPDATE friends SET updated_at = ?').run(twoHoursAgo);

    const refreshed = (await (
      await worker.fetch(new Request('http://127.0.0.1/friends', { headers: authHeader('u1') }), env)
    ).json()) as any;

    expect(refreshed.friends).toHaveLength(1);
    expect(refreshed.friends[0].uid).toBe('u2');
    expect(refreshed.friends[0].nickname).toBe('YeniAd');
    expect(refreshed.friends[0].wins).toBe(25);
  });

  it('13. GET /users/:uid/public friendshipStatus ve requestId alanlarını doğru döndürür', async () => {
    const { env, seedPermanentUser, seedGuestUser } = createEnv();
    await seedPermanentUser('u1', 'Izleyici');
    await seedPermanentUser('u2', 'Hedef');
    await seedGuestUser('guest:g1');

    // Başlangıçta 'none'
    const pNone = (await (
      await worker.fetch(new Request('http://127.0.0.1/users/u2/public', { headers: authHeader('u1') }), env)
    ).json()) as any;
    expect(pNone.friendshipStatus).toBe('none');
    expect(pNone.requestId).toBeUndefined();

    // Misafir izleyici -> 'unavailable'
    const pGuestViewer = (await (
      await worker.fetch(
        new Request('http://127.0.0.1/users/u2/public', { headers: authHeader('guest:g1') }),
        env
      )
    ).json()) as any;
    expect(pGuestViewer.friendshipStatus).toBe('unavailable');

    // İstek gönderince u1->'pending_out', u2->'pending_in'
    const req = (await (
      await worker.fetch(
        new Request('http://127.0.0.1/friends/requests', {
          method: 'POST',
          headers: authHeader('u1'),
          body: JSON.stringify({ toUid: 'u2' }),
        }),
        env
      )
    ).json()) as any;

    const pOut = (await (
      await worker.fetch(new Request('http://127.0.0.1/users/u2/public', { headers: authHeader('u1') }), env)
    ).json()) as any;
    expect(pOut.friendshipStatus).toBe('pending_out');
    expect(pOut.requestId).toBe(req.id);

    const pIn = (await (
      await worker.fetch(new Request('http://127.0.0.1/users/u1/public', { headers: authHeader('u2') }), env)
    ).json()) as any;
    expect(pIn.friendshipStatus).toBe('pending_in');
    expect(pIn.requestId).toBe(req.id);

    // Kabul sonrası 'friends'
    await worker.fetch(
      new Request(`http://127.0.0.1/friends/requests/${req.id}/accept`, {
        method: 'POST',
        headers: authHeader('u2'),
      }),
      env
    );
    const pFriends = (await (
      await worker.fetch(new Request('http://127.0.0.1/users/u2/public', { headers: authHeader('u1') }), env)
    ).json()) as any;
    expect(pFriends.friendshipStatus).toBe('friends');
    expect(pFriends.requestId).toBeUndefined();
  });

  it('14. DELETE /me arkadaşları ve FriendDirectory kodunu temizler; karşı RPC hatası silmeyi engellemez', async () => {
    const { env, seedPermanentUser, getProfileStub, getDir } = createEnv();
    await seedPermanentUser('u1', 'Silinecek');
    await seedPermanentUser('u2', 'SaglamArkadas');
    await seedPermanentUser('u3', 'HataliRpcArkadas');

    // u1 arkadaş kodu üretir
    const u1Before = (await (
      await worker.fetch(new Request('http://127.0.0.1/friends', { headers: authHeader('u1') }), env)
    ).json()) as any;
    const code = u1Before.friendCode;

    for (const target of ['u2', 'u3']) {
      const r = (await (
        await worker.fetch(
          new Request('http://127.0.0.1/friends/requests', {
            method: 'POST',
            headers: authHeader('u1'),
            body: JSON.stringify({ toUid: target }),
          }),
          env
        )
      ).json()) as any;
      await worker.fetch(
        new Request(`http://127.0.0.1/friends/requests/${r.id}/accept`, {
          method: 'POST',
          headers: authHeader(target),
        }),
        env
      );
    }

    // u3'ün clearRelationshipWith RPC'si hata fırlatsın
    const u3Stub = getProfileStub('u3');
    const spy = vi
      .spyOn(u3Stub, 'clearRelationshipWith')
      .mockRejectedValueOnce(new Error('remote_do_down'));

    try {
      const delRes = await worker.fetch(
        new Request('http://127.0.0.1/me', {
          method: 'DELETE',
          headers: authHeader('u1'),
        }),
        env
      );
      expect(delRes.status).toBe(200);

      // FriendDirectory kodu silinmiş olmalı
      expect(await getDir().resolve(code)).toBeNull();

      // u2'nin arkadaş listesi temizlenmiş olmalı
      const u2After = (await (
        await worker.fetch(new Request('http://127.0.0.1/friends', { headers: authHeader('u2') }), env)
      ).json()) as any;
      expect(u2After.friends).toHaveLength(0);
    } finally {
      spy.mockRestore();
    }
  });
});
