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
import { Leaderboard } from '../src/leaderboard';
import { ReportStore } from '../src/reportStore';
import { filterStateForPlayer, buildFinalMessage } from '../src/storage';
import { MatchEngine, type MatchConfig, type Question } from '../src/engine';

function createMockCtx() {
  const db = new DatabaseSync(':memory:');
  let alarmTime: number | null = null;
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
      async getAlarm() {
        return alarmTime;
      },
      async setAlarm(time: number) {
        alarmTime = time;
      },
      async deleteAlarm() {
        alarmTime = null;
      },
      transactionSync: <T>(fn: () => T): T => fn(),
    },
    getWebSockets: () => [],
    db,
  } as unknown as DurableObjectState & { db: DatabaseSync };
}

function createEnv(overrides?: Partial<Env>) {
  const profilesMap = new Map<string, UserProfile>();
  const profileCtxMap = new Map<string, ReturnType<typeof createMockCtx>>();
  let leaderboardInstance: Leaderboard | null = null;
  let reportStoreInstance: ReportStore | null = null;
  const lbCtx = createMockCtx();
  const rsCtx = createMockCtx();

  const userProfileNamespace = {
    idFromName(name: string) {
      return { toString: () => `id_${name}`, name };
    },
    get(id: { toString: () => string; name?: string }) {
      const name = id.name ?? id.toString();
      let inst = profilesMap.get(name);
      if (!inst) {
        const ctx = createMockCtx();
        profileCtxMap.set(name, ctx);
        inst = new UserProfile(ctx, fullEnv);
        profilesMap.set(name, inst);
      }
      return inst;
    },
  } as unknown as DurableObjectNamespace<UserProfile>;

  const leaderboardNamespace = {
    idFromName(name: string) {
      return { toString: () => `id_${name}`, name };
    },
    get() {
      if (!leaderboardInstance) {
        leaderboardInstance = new Leaderboard(lbCtx, fullEnv);
      }
      return leaderboardInstance;
    },
  } as unknown as DurableObjectNamespace<Leaderboard>;

  const reportStoreNamespace = {
    idFromName(name: string) {
      return { toString: () => `id_${name}`, name };
    },
    get() {
      if (!reportStoreInstance) {
        reportStoreInstance = new ReportStore(rsCtx, fullEnv);
      }
      return reportStoreInstance;
    },
  } as unknown as DurableObjectNamespace<ReportStore>;

  const fullEnv: Env = {
    MATCHMAKER: {} as any,
    MATCH_ROOM: {} as any,
    USER_PROFILE: userProfileNamespace,
    LEADERBOARD: leaderboardNamespace,
    REPORT_STORE: reportStoreNamespace,
    ALLOW_DEV_AUTH: 'true',
    ADMIN_TOKEN: 'secret_admin_token',
    START_COINS: '100',
    PHOTO_AUTO_BLOCK_REPORTS: '3',
    ...overrides,
  };

  return {
    env: fullEnv,
    profileCtxMap,
    getProfile: (uid: string) =>
      userProfileNamespace.get(userProfileNamespace.idFromName(uid)),
    getLeaderboard: () =>
      leaderboardNamespace.get(leaderboardNamespace.idFromName('global')),
  };
}

describe('Google Profil Fotoğrafı (Sunucu)', () => {
  it('1. getProfile token senkronu: ilk ekleme, değişim, kaldırılma ve değişmediğinde yazmama', async () => {
    const { env, profileCtxMap } = createEnv();
    const up = env.USER_PROFILE.get(env.USER_PROFILE.idFromName('g_user_1'));

    // İlk oluşturmada google.com picture senkronlanır
    const p1 = await up.getProfile(
      'g_user_1',
      22,
      false,
      Date.now(),
      'https://lh3.googleusercontent.com/a/img1=s96-c',
      true
    );
    expect(p1.photoUrl).toBe('https://lh3.googleusercontent.com/a/img1=s128-c');
    expect(p1.hasGooglePhoto).toBe(true);
    expect(p1.useGooglePhoto).toBe(true);
    expect(p1.photoBlocked).toBe(false);
    expect(p1.photoNoticeSeen).toBe(false);

    // Aynı URL ile tekrar çağrıldığında UPDATE google_photo_url çalışmaz
    const ctx = profileCtxMap.get('g_user_1')!;
    let updateCount = 0;
    const origExec = ctx.storage.sql.exec.bind(ctx.storage.sql);
    ctx.storage.sql.exec = ((query: string, ...bindings: any[]) => {
      if (query.includes('UPDATE profiles SET google_photo_url')) {
        updateCount++;
      }
      return origExec(query, ...bindings);
    }) as any;

    await up.getProfile(
      'g_user_1',
      22,
      false,
      Date.now(),
      'https://lh3.googleusercontent.com/a/img1=s400',
      true
    );
    expect(updateCount).toBe(0);

    // Farklı URL gelince günceller
    const p2 = await up.getProfile(
      'g_user_1',
      22,
      false,
      Date.now(),
      'https://lh3.googleusercontent.com/a/img2=s96-c',
      true
    );
    expect(updateCount).toBe(1);
    expect(p2.photoUrl).toBe('https://lh3.googleusercontent.com/a/img2=s128-c');

    // Token picture kaldırılınca (undefined) null'a çeker
    const p3 = await up.getProfile('g_user_1', 22, false, Date.now(), undefined, true);
    expect(updateCount).toBe(2);
    expect(p3.photoUrl).toBeNull();
    expect(p3.hasGooglePhoto).toBe(false);
  });

  it('2. Misafir kullanıcıda fotoğraf senkronlanmaz ve photo-setting enabled 403 döner', async () => {
    const { env } = createEnv();
    const guestStub = env.USER_PROFILE.get(env.USER_PROFILE.idFromName('guest_1'));
    const p = await guestStub.getProfile(
      'guest_1',
      22,
      true,
      Date.now(),
      'https://lh3.googleusercontent.com/a/should_ignore=s96-c',
      true
    );
    expect(p.isGuest).toBe(true);
    expect(p.photoUrl).toBeNull();
    expect(p.hasGooglePhoto).toBe(false);

    // Misafir enabled gönderirse 403
    const res403 = await worker.fetch(
      new Request('http://127.0.0.1/me/photo-setting', {
        method: 'POST',
        headers: {
          Authorization: 'Bearer dev:guest:guest_1',
          'Content-Type': 'application/json',
        },
        body: JSON.stringify({ enabled: true }),
      }),
      env
    );
    expect(res403.status).toBe(403);
    expect(((await res403.json()) as any).error).toBe('guest_photo_unavailable');

    // Misafir yalnızca noticeSeen gönderirse 200
    const res200 = await worker.fetch(
      new Request('http://127.0.0.1/me/photo-setting', {
        method: 'POST',
        headers: {
          Authorization: 'Bearer dev:guest:guest_1',
          'Content-Type': 'application/json',
        },
        body: JSON.stringify({ noticeSeen: true }),
      }),
      env
    );
    expect(res200.status).toBe(200);
    expect(((await res200.json()) as any).photoNoticeSeen).toBe(true);
  });

  it('3. POST /me/photo-setting ve POST /me/avatar davranışı + boş gövde 400', async () => {
    const { env, getLeaderboard } = createEnv();
    const up = env.USER_PROFILE.get(env.USER_PROFILE.idFromName('u_photo_1'));
    await up.getProfile(
      'u_photo_1',
      22,
      false,
      Date.now(),
      'https://lh3.googleusercontent.com/a/p1=s96-c',
      true
    );

    const lb = getLeaderboard();
    await lb.recordMatchResult({
      matchId: 'm_1',
      winnerUid: 'u_photo_1',
      winnerNickname: 'Ali',
      winnerPhotoUrl: 'https://lh3.googleusercontent.com/a/p1=s128-c',
      loserUid: 'u_other',
      loserNickname: 'Veli',
    });
    expect((await lb.getLeaderboard()).top[0].photoUrl).toBe(
      'https://lh3.googleusercontent.com/a/p1=s128-c'
    );

    // Boş gövde 400
    const badRes = await worker.fetch(
      new Request('http://127.0.0.1/me/photo-setting', {
        method: 'POST',
        headers: {
          Authorization: 'Bearer dev:u_photo_1',
          'Content-Type': 'application/json',
        },
        body: JSON.stringify({}),
      }),
      env
    );
    expect(badRes.status).toBe(400);

    // POST /me/avatar fotoğrafı kapatır ve liderlik tablosundan temizler
    const avatarRes = await worker.fetch(
      new Request('http://127.0.0.1/me/avatar', {
        method: 'POST',
        headers: {
          Authorization: 'Bearer dev:u_photo_1',
          'Content-Type': 'application/json',
        },
        body: JSON.stringify({ avatarId: 'f2' }),
      }),
      env
    );
    expect(avatarRes.status).toBe(200);
    const avatarJson = (await avatarRes.json()) as any;
    expect(avatarJson).toEqual({
      ok: true,
      avatarId: 'f2',
      useGooglePhoto: false,
      photoUrl: null,
    });
    expect((await lb.getLeaderboard()).top[0].photoUrl).toBeNull();

    // Tekrar açma
    const enableRes = await worker.fetch(
      new Request('http://127.0.0.1/me/photo-setting', {
        method: 'POST',
        headers: {
          Authorization: 'Bearer dev:u_photo_1',
          'Content-Type': 'application/json',
        },
        body: JSON.stringify({ enabled: true, noticeSeen: true }),
      }),
      env
    );
    expect(enableRes.status).toBe(200);
    expect((await enableRes.json()) as any).toEqual({
      ok: true,
      useGooglePhoto: true,
      photoNoticeSeen: true,
      photoUrl: 'https://lh3.googleusercontent.com/a/p1=s128-c',
    });
    expect((await lb.getLeaderboard()).top[0].photoUrl).toBe(
      'https://lh3.googleusercontent.com/a/p1=s128-c'
    );
  });

  it('4. Public profil ve MatchRoom state/final payloadlarında photoUrl taşınır', async () => {
    const { env } = createEnv();
    const up = env.USER_PROFILE.get(env.USER_PROFILE.idFromName('u_pub_1'));
    await up.getProfile(
      'u_pub_1',
      22,
      false,
      Date.now(),
      'https://lh3.googleusercontent.com/a/pub=s96-c',
      true
    );

    const pubRes = await worker.fetch(
      new Request('http://127.0.0.1/users/u_pub_1/public', {
        method: 'GET',
        headers: { Authorization: 'Bearer dev:caller_1' },
      }),
      env
    );
    expect(pubRes.status).toBe(200);
    expect(((await pubRes.json()) as any).photoUrl).toBe(
      'https://lh3.googleusercontent.com/a/pub=s128-c'
    );

    const question: Question = {
      id: 'q1',
      categoryId: 'c1',
      text: 'Soru',
      answers: [{ id: 'a', display: 'A', aliases: ['a'] }],
    };
    const config: MatchConfig = {
      roundsToWin: 2,
      answerSeconds: 20,
      graceMs: 0,
      nearMissPerRound: 1,
      minAnswersPerQuestion: 0,
      minSubmitIntervalMs: 600,
      maxAttemptsPerTurn: 25,
    };
    const { state } = MatchEngine.start({
      config,
      playerIds: ['p1', 'p2'],
      questions: [question],
      nowMs: Date.now(),
      questionOrder: ['q1'],
    });

    const sMsg = filterStateForPlayer({
      state,
      playerUid: 'p1',
      opponentUid: 'p2',
      opponentName: 'Rakip',
      opponentPhotoUrl: 'https://lh3.googleusercontent.com/a/opp=s96-c',
      opponentConnected: true,
      serverNowMs: Date.now(),
    });
    expect(sMsg.opponentPhotoUrl).toBe('https://lh3.googleusercontent.com/a/opp=s128-c');

    const fMsg = buildFinalMessage({
      state,
      playerUid: 'p1',
      opponentUid: 'p2',
      opponentName: 'Rakip',
      opponentPhotoUrl: 'https://evil.com/bad.jpg',
    });
    expect(fMsg.opponentPhotoUrl).toBeUndefined();
  });

  it('5. profile_photo şikayeti çakışmaz, 3 farklı şikayetçide otomatik gizler ve admin aç/kapat yapar', async () => {
    const { env } = createEnv();
    const target = env.USER_PROFILE.get(env.USER_PROFILE.idFromName('u_target'));
    await target.getProfile(
      'u_target',
      22,
      false,
      Date.now(),
      'https://lh3.googleusercontent.com/a/target=s96-c',
      true
    );

    // rep_1 önce cheating, sonra profile_photo şikayeti yapabilmeli (çakışma yok)
    const rCheat = await worker.fetch(
      new Request('http://127.0.0.1/users/u_target/report', {
        method: 'POST',
        headers: {
          Authorization: 'Bearer dev:rep_1',
          'Content-Type': 'application/json',
        },
        body: JSON.stringify({ reason: 'cheating' }),
      }),
      env
    );
    expect(rCheat.status).toBe(200);

    const rPhoto1 = await worker.fetch(
      new Request('http://127.0.0.1/users/u_target/report', {
        method: 'POST',
        headers: {
          Authorization: 'Bearer dev:rep_1',
          'Content-Type': 'application/json',
        },
        body: JSON.stringify({ reason: 'profile_photo' }),
      }),
      env
    );
    expect(rPhoto1.status).toBe(200);

    // Aynı şikayetçi (rep_1) tekrar ederse 409 döner ve eşiği artırmaz
    const rPhoto1Dup = await worker.fetch(
      new Request('http://127.0.0.1/users/u_target/report', {
        method: 'POST',
        headers: {
          Authorization: 'Bearer dev:rep_1',
          'Content-Type': 'application/json',
        },
        body: JSON.stringify({ reason: 'profile_photo' }),
      }),
      env
    );
    expect(rPhoto1Dup.status).toBe(409);

    // 2. şikayetçi: henüz gizlenmedi
    await worker.fetch(
      new Request('http://127.0.0.1/users/u_target/report', {
        method: 'POST',
        headers: {
          Authorization: 'Bearer dev:rep_2',
          'Content-Type': 'application/json',
        },
        body: JSON.stringify({ reason: 'profile_photo' }),
      }),
      env
    );
    expect((await target.getProfile('u_target')).photoBlocked).toBe(false);

    // 3. farklı şikayetçi: otomatik photo_blocked = true
    await worker.fetch(
      new Request('http://127.0.0.1/users/u_target/report', {
        method: 'POST',
        headers: {
          Authorization: 'Bearer dev:rep_3',
          'Content-Type': 'application/json',
        },
        body: JSON.stringify({ reason: 'profile_photo' }),
      }),
      env
    );
    const blockedProfile = await target.getProfile('u_target');
    expect(blockedProfile.photoBlocked).toBe(true);
    expect(blockedProfile.photoUrl).toBeNull();

    // Admin photo-block false ile tekrar açabilir
    const adminUnblock = await worker.fetch(
      new Request('http://127.0.0.1/admin/users/u_target/photo-block', {
        method: 'POST',
        headers: {
          Authorization: 'Bearer secret_admin_token',
          'Content-Type': 'application/json',
        },
        body: JSON.stringify({ blocked: false }),
      }),
      env
    );
    expect(adminUnblock.status).toBe(200);
    expect((await adminUnblock.json()) as any).toEqual({
      ok: true,
      photoBlocked: false,
    });
    expect((await target.getProfile('u_target')).photoUrl).toBe(
      'https://lh3.googleusercontent.com/a/target=s128-c'
    );

    // Hesap silmede google_photo_url ve leaderboard temizlenir
    const delRes = await worker.fetch(
      new Request('http://127.0.0.1/me', {
        method: 'DELETE',
        headers: { Authorization: 'Bearer dev:u_target' },
      }),
      env
    );
    expect(delRes.status).toBe(200);
  });
});
