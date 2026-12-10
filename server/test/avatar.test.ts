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
import { VALID_AVATAR_IDS, DEFAULT_AVATAR_ID, normalizeAvatarId, isValidAvatarId } from '../src/avatars';
import { filterStateForPlayer, buildFinalMessage } from '../src/storage';
import { MatchEngine, type MatchConfig, type Question } from '../src/engine';

function createMockCtx() {
  const db = new DatabaseSync(':memory:');
  let alarmTime: number | null = null;
  const sql = {
    exec<T extends Record<string, any>>(query: string, ...bindings: any[]) {
      const trimmed = query.trim();
      if (
        trimmed.toUpperCase().startsWith('SELECT') ||
        trimmed.toUpperCase().startsWith('WITH') ||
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

function createEnv() {
  const profilesMap = new Map<string, UserProfile>();
  const profileCtxMap = new Map<string, ReturnType<typeof createMockCtx>>();
  let leaderboardInstance: Leaderboard | null = null;
  const lbCtx = createMockCtx();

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

  const fullEnv: Env = {
    MATCHMAKER: {} as any,
    MATCH_ROOM: {} as any,
    USER_PROFILE: userProfileNamespace,
    LEADERBOARD: leaderboardNamespace,
    ALLOW_DEV_AUTH: 'true',
    START_COINS: '100',
  };

  return {
    env: fullEnv,
    profilesMap,
    profileCtxMap,
    lbCtx,
    getLeaderboard: () => leaderboardNamespace.get(leaderboardNamespace.idFromName('global')),
  };
}

describe('Avatar Özelliği (Sunucu)', () => {
  it('1. Sabitler ve normalizeAvatarId doğru çalışır', () => {
    expect(VALID_AVATAR_IDS).toEqual(['m1', 'm2', 'm3', 'm4', 'f1', 'f2', 'f3', 'f4']);
    expect(DEFAULT_AVATAR_ID).toBe('m1');
    expect(isValidAvatarId('f4')).toBe(true);
    expect(isValidAvatarId('M1')).toBe(false);
    expect(isValidAvatarId(123)).toBe(false);
    expect(normalizeAvatarId(undefined)).toBe('m1');
    expect(normalizeAvatarId(null)).toBe('m1');
    expect(normalizeAvatarId('unknown_id')).toBe('m1');
    expect(normalizeAvatarId('f2')).toBe('f2');
  });

  it('2. Yeni profil varsayılan olarak m1 alır ve GET /me ile GET /users/:uid/public yanıtında döner', async () => {
    const { env } = createEnv();

    const meRes = await worker.fetch(
      new Request('http://127.0.0.1/me', {
        method: 'GET',
        headers: { Authorization: 'Bearer dev:user_1' },
      }),
      env
    );
    expect(meRes.status).toBe(200);
    const meJson = (await meRes.json()) as any;
    expect(meJson.avatarId).toBe('m1');

    const pubRes = await worker.fetch(
      new Request('http://127.0.0.1/users/user_1/public', {
        method: 'GET',
        headers: { Authorization: 'Bearer dev:caller_2' },
      }),
      env
    );
    expect(pubRes.status).toBe(200);
    const pubJson = (await pubRes.json()) as any;
    expect(pubJson.avatarId).toBe('m1');
  });

  it('3. POST /me/avatar geçerli id ile günceller, geçersiz/string olmayan değerlerde 400 döner', async () => {
    const { env } = createEnv();

    for (const id of VALID_AVATAR_IDS) {
      const res = await worker.fetch(
        new Request('http://127.0.0.1/me/avatar', {
          method: 'POST',
          headers: {
            Authorization: 'Bearer dev:user_2',
            'Content-Type': 'application/json',
          },
          body: JSON.stringify({ avatarId: id }),
        }),
        env
      );
      expect(res.status).toBe(200);
      const data = (await res.json()) as any;
      expect(data).toEqual({
        ok: true,
        avatarId: id,
        useGooglePhoto: false,
        photoUrl: null,
      });
    }

    const meRes = await worker.fetch(
      new Request('http://127.0.0.1/me', {
        method: 'GET',
        headers: { Authorization: 'Bearer dev:user_2' },
      }),
      env
    );
    expect(((await meRes.json()) as any).avatarId).toBe('f4');

    const invalidPayloads = [
      { avatarId: 'invalid' },
      { avatarId: '' },
      { avatarId: 'M1' },
      { avatarId: 42 },
      { avatarId: null },
      {},
    ];
    for (const payload of invalidPayloads) {
      const res = await worker.fetch(
        new Request('http://127.0.0.1/me/avatar', {
          method: 'POST',
          headers: {
            Authorization: 'Bearer dev:user_2',
            'Content-Type': 'application/json',
          },
          body: JSON.stringify(payload),
        }),
        env
      );
      expect(res.status).toBe(400);
      const data = (await res.json()) as any;
      expect(data.error).toBe('invalid_avatar');
    }

    const badJsonRes = await worker.fetch(
      new Request('http://127.0.0.1/me/avatar', {
        method: 'POST',
        headers: {
          Authorization: 'Bearer dev:user_2',
          'Content-Type': 'application/json',
        },
        body: '{broken',
      }),
      env
    );
    expect(badJsonRes.status).toBe(400);
    expect(((await badJsonRes.json()) as any).error).toBe('bad_request');
  });

  it('4. Misafir kullanıcı avatarını güncelleyebilir ve silinmiş hesapta 410 döner', async () => {
    const { env } = createEnv();

    // Misafir profili (isGuest: true)
    const guestStub = env.USER_PROFILE.get(env.USER_PROFILE.idFromName('guest_1'));
    const profile = await guestStub.getProfile('guest_1', 20, true);
    expect(profile.isGuest).toBe(true);
    expect(profile.avatarId).toBe('m1');

    const setRes = await guestStub.setAvatar('f3', 'guest_1', 20, true);
    expect(setRes).toEqual({
      ok: true,
      avatarId: 'f3',
      useGooglePhoto: true,
      photoUrl: null,
    });

    const updated = await guestStub.getProfile('guest_1', 20, true);
    expect(updated.avatarId).toBe('f3');

    // Hesap silme sonrası 410
    await guestStub.deleteProfile('guest_1');
    const delRes = await worker.fetch(
      new Request('http://127.0.0.1/me/avatar', {
        method: 'POST',
        headers: {
          Authorization: 'Bearer dev:guest_1',
          'Content-Type': 'application/json',
        },
        body: JSON.stringify({ avatarId: 'm2' }),
      }),
      env
    );
    expect(delRes.status).toBe(410);
    expect(((await delRes.json()) as any).error).toBe('account_deleted');
  });

  it('5. Maç state ve final mesajlarında rakip avatarId taşınır ve eksik/bilinmeyen değerde m1 olur', () => {
    const question: Question = {
      id: 'q1',
      categoryId: 'c1',
      text: 'Soru',
      answers: [{ id: 'cevap', display: 'Cevap', aliases: ['cevap'] }],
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

    const stateMsg = filterStateForPlayer({
      state,
      playerUid: 'p1',
      opponentUid: 'p2',
      opponentName: 'Rakip',
      opponentFrame: 'classic',
      opponentAvatarId: 'f2',
      opponentConnected: true,
      serverNowMs: Date.now(),
    });
    expect(stateMsg.opponentAvatarId).toBe('f2');

    const fallbackStateMsg = filterStateForPlayer({
      state,
      playerUid: 'p1',
      opponentUid: 'p2',
      opponentName: 'Rakip',
      opponentFrame: 'classic',
      opponentAvatarId: 'invalid_xyz',
      opponentConnected: true,
      serverNowMs: Date.now(),
    });
    expect(fallbackStateMsg.opponentAvatarId).toBe('m1');

    const finalMsg = buildFinalMessage({
      state,
      playerUid: 'p1',
      opponentUid: 'p2',
      opponentName: 'Rakip',
      opponentFrame: 'classic',
      opponentAvatarId: 'm4',
    });
    expect(finalMsg.opponentAvatarId).toBe('m4');

    const fallbackFinalMsg = buildFinalMessage({
      state,
      playerUid: 'p1',
      opponentUid: 'p2',
      opponentName: 'Rakip',
      opponentFrame: 'classic',
    });
    expect(fallbackFinalMsg.opponentAvatarId).toBe('m1');
  });

  it('6. Liderlik tablosunda avatarId kaydedilir, updateAvatar ile güncellenir ve yanıtlanır', async () => {
    const { env, getLeaderboard } = createEnv();
    const lb = getLeaderboard();

    await lb.recordMatchResult({
      matchId: 'm_lb_1',
      winnerUid: 'u_win',
      winnerNickname: 'Kazanan',
      winnerFrame: 'gold_leaf',
      winnerAvatarId: 'f1',
      loserUid: 'u_lose',
      loserNickname: 'Kaybeden',
    });

    const board1 = await lb.getLeaderboard('u_win');
    expect(board1.top[0].avatarId).toBe('f1');

    // POST /me/avatar liderlik tablosunu da günceller
    const res = await worker.fetch(
      new Request('http://127.0.0.1/me/avatar', {
        method: 'POST',
        headers: {
          Authorization: 'Bearer dev:u_win',
          'Content-Type': 'application/json',
        },
        body: JSON.stringify({ avatarId: 'm3' }),
      }),
      env
    );
    expect(res.status).toBe(200);

    const board2 = await lb.getLeaderboard('u_win');
    expect(board2.top[0].avatarId).toBe('m3');
  });

  it('7. Migration idempotentliği: avatar_id kolonu olmayan eski tablo sorunsuz göç eder', async () => {
    const ctx = createMockCtx();
    ctx.db.exec(`
      CREATE TABLE profiles (
        uid TEXT PRIMARY KEY,
        nickname TEXT,
        coins INTEGER NOT NULL,
        played INTEGER NOT NULL DEFAULT 0,
        won INTEGER NOT NULL DEFAULT 0,
        lost INTEGER NOT NULL DEFAULT 0,
        correct_answers INTEGER NOT NULL DEFAULT 0,
        created_at INTEGER NOT NULL
      );
      INSERT INTO profiles (uid, nickname, coins, played, won, lost, correct_answers, created_at)
      VALUES ('legacy_u', 'EskiOyuncu', 100, 1, 1, 0, 3, 1700000000000);
    `);

    const env = { START_COINS: '100' } as Env;
    const up = new UserProfile(ctx, env);

    const p1 = await up.getProfile('legacy_u');
    expect(p1.avatarId).toBe('m1');

    // İkinci çağrı idempotent olmalı
    const p2 = await up.getProfile('legacy_u');
    expect(p2.avatarId).toBe('m1');
  });
});
