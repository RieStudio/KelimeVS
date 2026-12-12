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
import { Matchmaker } from '../src/matchmaker';
import { FriendDirectory } from '../src/friendDirectory';
import { parseUserClientMessage } from '../src/protocol';

class FakeWebSocket {
  public sent: string[] = [];
  public closed = false;
  public readyState = 1;
  private attachment: any = null;

  send(data: string) {
    this.sent.push(data);
  }

  close() {
    this.closed = true;
    this.readyState = 3;
  }

  serializeAttachment(att: any) {
    this.attachment = att;
  }

  deserializeAttachment() {
    return this.attachment;
  }

  messages(): any[] {
    return this.sent.map((s) => JSON.parse(s));
  }

  lastMessage(): any {
    if (this.sent.length === 0) return null;
    return JSON.parse(this.sent[this.sent.length - 1]);
  }
}

function createProfileCtx() {
  const db = new DatabaseSync(':memory:');
  const sockets: FakeWebSocket[] = [];
  const tagsMap = new Map<FakeWebSocket, string[]>();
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
      async setAlarm(t: number) {
        alarmTime = t;
      },
      async deleteAlarm() {
        alarmTime = null;
      },
      async deleteAll() {
        alarmTime = null;
      },
    },
    getWebSockets: () => sockets.filter((s) => !s.closed),
    getTags: (ws: FakeWebSocket) => tagsMap.get(ws) ?? [],
    connectSocket(uid: string): FakeWebSocket {
      const ws = new FakeWebSocket();
      sockets.push(ws);
      tagsMap.set(ws, [uid]);
      return ws;
    },
    disconnectAll() {
      for (const s of sockets) s.close();
      sockets.length = 0;
    },
    rawDb: db,
  };
}

function createMatchmakerCtx() {
  const store = new Map<string, any>();
  const sockets = new Map<string, FakeWebSocket[]>();

  return {
    state: {
      storage: {
        get: vi.fn(async (key: string) => store.get(key)),
        put: vi.fn(async (key: string, val: any) => store.set(key, val)),
        delete: vi.fn(async (key: string) => store.delete(key)),
        deleteAll: vi.fn(async () => store.clear()),
        setAlarm: vi.fn(async () => {}),
      },
      blockConcurrencyWhile: vi.fn(async (cb: () => Promise<void>) => {
        await cb();
      }),
      getWebSockets: vi.fn((tag?: string) => (tag ? sockets.get(tag) ?? [] : [])),
      getTags: vi.fn((ws: FakeWebSocket) => {
        for (const [uid, list] of sockets.entries()) {
          if (list.includes(ws)) return [uid, 'ip:127.0.0.1'];
        }
        return ['unknown', 'ip:127.0.0.1'];
      }),
    },
    sockets,
  };
}

function createEnv() {
  const profilesMap = new Map<string, UserProfile>();
  const ctxMap = new Map<string, ReturnType<typeof createProfileCtx>>();
  const dirCtx = createProfileCtx();
  let dirInstance: FriendDirectory | null = null;
  const mmBundle = createMatchmakerCtx();
  let matchmakerInstance: Matchmaker | null = null;

  const userProfileNamespace = {
    idFromName(name: string) {
      return { toString: () => `id_${name}`, name };
    },
    get(id: { toString: () => string; name?: string }) {
      const name = id.name ?? id.toString().replace(/^id_/, '');
      let inst = profilesMap.get(name);
      if (!inst) {
        const ctx = createProfileCtx();
        ctxMap.set(name, ctx);
        inst = new UserProfile(ctx as any, fullEnv);
        profilesMap.set(name, inst);
      }
      return inst;
    },
  } as unknown as DurableObjectNamespace<UserProfile>;

  const matchmakerNamespace = {
    idFromName(name: string) {
      return { toString: () => `mm_${name}`, name };
    },
    get() {
      if (!matchmakerInstance) {
        matchmakerInstance = new Matchmaker(mmBundle.state as any, fullEnv, {
          getQuestions: vi.fn(async () => []),
        } as any);
      }
      return matchmakerInstance;
    },
  } as unknown as DurableObjectNamespace<Matchmaker>;

  const friendDirectoryNamespace = {
    idFromName(name: string) {
      return { toString: () => `dir_${name}`, name };
    },
    get() {
      if (!dirInstance) {
        dirInstance = new FriendDirectory(dirCtx as any, fullEnv);
      }
      return dirInstance;
    },
  } as unknown as DurableObjectNamespace<FriendDirectory>;

  const fullEnv: Env = {
    MATCHMAKER: matchmakerNamespace,
    MATCH_ROOM: {} as any,
    USER_PROFILE: userProfileNamespace,
    FRIEND_DIRECTORY: friendDirectoryNamespace,
    ALLOW_DEV_AUTH: 'true',
  };

  const seedUser = async (uid: string, nickname: string, isGuest = false) => {
    const stub = userProfileNamespace.get(userProfileNamespace.idFromName(uid)) as unknown as UserProfile;
    await stub.getProfile(uid, 20, isGuest);
    if (!isGuest) {
      await stub.setNickname(nickname, uid, Date.now(), false);
    }
    return { stub, ctx: ctxMap.get(uid)! };
  };

  const makeFriends = async (u1: string, u2: string) => {
    const r = (await (
      await worker.fetch(
        new Request('http://127.0.0.1/friends/requests', {
          method: 'POST',
          headers: { Authorization: `Bearer dev:${u1}`, 'Content-Type': 'application/json' },
          body: JSON.stringify({ toUid: u2 }),
        }),
        fullEnv
      )
    ).json()) as any;
    await worker.fetch(
      new Request(`http://127.0.0.1/friends/requests/${r.id}/accept`, {
        method: 'POST',
        headers: { Authorization: `Bearer dev:${u2}` },
      }),
      fullEnv
    );
  };

  const createFriendRoom = async (hostUid: string) => {
    const mm = matchmakerNamespace.get(matchmakerNamespace.idFromName('global')) as unknown as Matchmaker;
    const ws = new FakeWebSocket();
    mmBundle.sockets.set(hostUid, [ws]);
    await mm.webSocketMessage(ws as any, JSON.stringify({ t: 'create_room' }));
    const created = ws.lastMessage();
    return { code: created.code as string, expiresAt: created.expiresAt as number, mm };
  };

  return {
    env: fullEnv,
    ctxMap,
    profilesMap,
    seedUser,
    makeFriends,
    createFriendRoom,
    getProfile: (uid: string) =>
      userProfileNamespace.get(userProfileNamespace.idFromName(uid)),
    getMatchmaker: () =>
      matchmakerNamespace.get(matchmakerNamespace.idFromName('global')),
  };
}

describe('/ws/user Protokol Doğrulama (room_invite_send)', () => {
  it('1. parseUserClientMessage geçerli room_invite_send mesajını normalleştirir, geçersizi reddeder', () => {
    expect(
      parseUserClientMessage(JSON.stringify({ t: 'room_invite_send', toUid: ' u2 ', roomCode: 'k7m9p2' }))
    ).toEqual({ t: 'room_invite_send', toUid: 'u2', roomCode: 'K7M9P2' });

    expect(parseUserClientMessage(JSON.stringify({ t: 'room_invite_send', toUid: '', roomCode: 'K7M9P2' }))).toBeNull();
    expect(parseUserClientMessage(JSON.stringify({ t: 'room_invite_send', toUid: 'u2', roomCode: 'BAD000' }))).toBeNull();
    expect(parseUserClientMessage(JSON.stringify({ t: 'unknown_msg' }))).toBeNull();
  });
});

describe('/ws/user Arkadaşlık Olayları (friend_request_received / accepted)', () => {
  it('2. friend_request_received ve friend_request_accepted yalnızca açık sokete gider; çevrimdışıysa hata vermez', async () => {
    const { env, seedUser } = createEnv();
    const u1 = await seedUser('u1', 'Ahmet');
    const u2 = await seedUser('u2', 'Zeynep');
    await seedUser('u3', 'Cevrimdisi');

    const ws1 = u1.ctx.connectSocket('u1');
    const ws2 = u2.ctx.connectSocket('u2');

    // u1 -> u2 (u2 çevrimiçi -> friend_request_received alır)
    const r1 = (await (
      await worker.fetch(
        new Request('http://127.0.0.1/friends/requests', {
          method: 'POST',
          headers: { Authorization: `Bearer dev:u1`, 'Content-Type': 'application/json' },
          body: JSON.stringify({ toUid: 'u2' }),
        }),
        env
      )
    ).json()) as any;

    const recEvent = ws2.messages().find((m) => m.t === 'friend_request_received');
    expect(recEvent).toBeDefined();
    expect(recEvent.id).toBe(r1.id);
    expect(recEvent.fromUid).toBe('u1');
    expect(recEvent.nickname).toBe('Ahmet');

    // u1 -> u3 (u3 çevrimdışı -> hata vermez, 201 döner)
    const rOffline = await worker.fetch(
      new Request('http://127.0.0.1/friends/requests', {
        method: 'POST',
        headers: { Authorization: `Bearer dev:u1`, 'Content-Type': 'application/json' },
        body: JSON.stringify({ toUid: 'u3' }),
      }),
      env
    );
    expect(rOffline.status).toBe(201);

    // u2 kabul eder -> u1 friend_request_accepted alır
    await worker.fetch(
      new Request(`http://127.0.0.1/friends/requests/${r1.id}/accept`, {
        method: 'POST',
        headers: { Authorization: `Bearer dev:u2` },
      }),
      env
    );
    const accEvent = ws1.messages().find((m) => m.t === 'friend_request_accepted');
    expect(accEvent).toBeDefined();
    expect(accEvent.uid).toBe('u2');
    expect(accEvent.nickname).toBe('Zeynep');
  });

  it('3. Karşılıklı otomatik kabulde her iki taraf da friend_request_accepted alır', async () => {
    const { env, seedUser } = createEnv();
    const u1 = await seedUser('u1', 'Ali');
    const u2 = await seedUser('u2', 'Veli');
    const ws1 = u1.ctx.connectSocket('u1');
    const ws2 = u2.ctx.connectSocket('u2');

    await worker.fetch(
      new Request('http://127.0.0.1/friends/requests', {
        method: 'POST',
        headers: { Authorization: `Bearer dev:u1`, 'Content-Type': 'application/json' },
        body: JSON.stringify({ toUid: 'u2' }),
      }),
      env
    );
    await worker.fetch(
      new Request('http://127.0.0.1/friends/requests', {
        method: 'POST',
        headers: { Authorization: `Bearer dev:u2`, 'Content-Type': 'application/json' },
        body: JSON.stringify({ toUid: 'u1' }),
      }),
      env
    );

    expect(ws1.messages().some((m) => m.t === 'friend_request_accepted' && m.uid === 'u2')).toBe(true);
    expect(ws2.messages().some((m) => m.t === 'friend_request_accepted' && m.uid === 'u1')).toBe(true);
  });

  it('4. Reddetme, engelleme ve arkadaş silme işlemleri WS olayı göndermez (gizlilik)', async () => {
    const { env, seedUser, makeFriends } = createEnv();
    const u1 = await seedUser('u1', 'Bir');
    const u2 = await seedUser('u2', 'Iki');
    const u3 = await seedUser('u3', 'Ucuncu');
    const ws1 = u1.ctx.connectSocket('u1');
    const ws2 = u2.ctx.connectSocket('u2');

    // Reddetme
    const r = (await (
      await worker.fetch(
        new Request('http://127.0.0.1/friends/requests', {
          method: 'POST',
          headers: { Authorization: `Bearer dev:u1`, 'Content-Type': 'application/json' },
          body: JSON.stringify({ toUid: 'u2' }),
        }),
        env
      )
    ).json()) as any;
    ws1.sent = [];
    ws2.sent = [];

    await worker.fetch(
      new Request(`http://127.0.0.1/friends/requests/${r.id}/decline`, {
        method: 'POST',
        headers: { Authorization: `Bearer dev:u2` },
      }),
      env
    );
    expect(ws1.sent).toHaveLength(0);
    expect(ws2.sent).toHaveLength(0);

    // Arkadaş silme ve engelleme
    await makeFriends('u1', 'u3');
    ws1.sent = [];
    await worker.fetch(
      new Request('http://127.0.0.1/friends/u3', {
        method: 'DELETE',
        headers: { Authorization: `Bearer dev:u1` },
      }),
      env
    );
    await worker.fetch(
      new Request('http://127.0.0.1/users/u2/block', {
        method: 'POST',
        headers: { Authorization: `Bearer dev:u1` },
      }),
      env
    );
    expect(ws1.sent).toHaveLength(0);
    expect(ws2.sent).toHaveLength(0);
  });
});

describe('/ws/user Oda Daveti (room_invite_send)', () => {
  it('5. Başarılı oda daveti: allowMatchRequests kapalıyken bile arkadaştan davet gider, expiresAtMs oda süresiyle eşittir ve idempotenttir', async () => {
    const { seedUser, makeFriends, createFriendRoom } = createEnv();
    const u1 = await seedUser('u1', 'HostOyuncu');
    const u2 = await seedUser('u2', 'Arkadas');
    await makeFriends('u1', 'u2');

    // u2 allowMatchRequests = false yapsa da arkadaş daveti çalışmalı
    await u2.stub.updateSettings({ allowMatchRequests: false });

    const ws1 = u1.ctx.connectSocket('u1');
    const ws2 = u2.ctx.connectSocket('u2');

    const { code, expiresAt, mm } = await createFriendRoom('u1');

    // Salt okunur RPC oda durumunu değiştirmez
    const statusBefore = await mm.getFriendRoomStatus(code);
    expect(statusBefore).toEqual({ hostUid: 'u1', status: 'waiting_for_guest', expiresAt });

    await u1.stub.webSocketMessage(
      ws1 as any,
      JSON.stringify({ t: 'room_invite_send', toUid: 'u2', roomCode: code })
    );

    const sentMsg = ws1.lastMessage();
    expect(sentMsg.t).toBe('room_invite_sent');
    expect(sentMsg.toUid).toBe('u2');
    expect(sentMsg.inviteId).toBeTruthy();

    const recvMsg = ws2.lastMessage();
    expect(recvMsg.t).toBe('room_invite_received');
    expect(recvMsg.inviteId).toBe(sentMsg.inviteId);
    expect(recvMsg.fromUid).toBe('u1');
    expect(recvMsg.roomCode).toBe(code);
    expect(recvMsg.expiresAtMs).toBe(expiresAt);

    // Aynı alıcıya aynı oda için tekrar gönderim -> idempotent (aynı inviteId, alıcıya ikinci push yok)
    ws2.sent = [];
    await u1.stub.webSocketMessage(
      ws1 as any,
      JSON.stringify({ t: 'room_invite_send', toUid: 'u2', roomCode: code })
    );
    expect(ws1.lastMessage().t).toBe('room_invite_sent');
    expect(ws1.lastMessage().inviteId).toBe(sentMsg.inviteId);
    expect(ws2.sent).toHaveLength(0);

    // Matchmaker odası hâlâ waiting_for_guest ve değişmemiş olmalı
    expect(await mm.getFriendRoomStatus(code)).toEqual(statusBefore);
  });

  it('6. Oda daveti doğrulama hataları: not_friends, friend_offline, friend_busy, room_not_active, invite_unavailable', async () => {
    const { seedUser, makeFriends, createFriendRoom } = createEnv();
    const u1 = await seedUser('u1', 'Host');
    const u2 = await seedUser('u2', 'Arkadas');
    const u3 = await seedUser('u3', 'Yabanci');
    await makeFriends('u1', 'u2');

    const ws1 = u1.ctx.connectSocket('u1');
    const { code: u1Code, mm } = await createFriendRoom('u1');
    const { code: u3Code } = await createFriendRoom('u3');

    // Arkadaş değil -> not_friends
    await u1.stub.webSocketMessage(
      ws1 as any,
      JSON.stringify({ t: 'room_invite_send', toUid: 'u3', roomCode: u1Code })
    );
    expect(ws1.lastMessage()).toEqual({ t: 'room_invite_error', toUid: 'u3', code: 'not_friends' });

    // Başkasının odası -> room_not_active
    await u1.stub.webSocketMessage(
      ws1 as any,
      JSON.stringify({ t: 'room_invite_send', toUid: 'u2', roomCode: u3Code })
    );
    expect(ws1.lastMessage()).toEqual({ t: 'room_invite_error', toUid: 'u2', code: 'room_not_active' });

    // Alıcı çevrimdışı -> friend_offline
    await u1.stub.webSocketMessage(
      ws1 as any,
      JSON.stringify({ t: 'room_invite_send', toUid: 'u2', roomCode: u1Code })
    );
    expect(ws1.lastMessage()).toEqual({ t: 'room_invite_error', toUid: 'u2', code: 'friend_offline' });

    // Alıcı çevrimiçi ama busy -> friend_busy
    const ws2 = u2.ctx.connectSocket('u2');
    await u2.stub.webSocketMessage(ws2 as any, JSON.stringify({ t: 'presence', state: 'busy' }));
    await u1.stub.webSocketMessage(
      ws1 as any,
      JSON.stringify({ t: 'room_invite_send', toUid: 'u2', roomCode: u1Code })
    );
    expect(ws1.lastMessage()).toEqual({ t: 'room_invite_error', toUid: 'u2', code: 'friend_busy' });

    // Oda süresi dolmuş -> room_not_active (ve getFriendRoomStatus odayı silmez)
    const internalRooms = (mm as any).friendRooms as Map<string, any>;
    internalRooms.get(u1Code).expiresAt = Date.now() - 1000;
    await u1.stub.webSocketMessage(
      ws1 as any,
      JSON.stringify({ t: 'room_invite_send', toUid: 'u2', roomCode: u1Code })
    );
    expect(ws1.lastMessage()).toEqual({ t: 'room_invite_error', toUid: 'u2', code: 'room_not_active' });
    expect(internalRooms.has(u1Code)).toBe(true); // Salt okunur RPC silmedi

    // Engelli ilişki -> invite_unavailable
    await u1.stub.blockUser({ blockedUid: 'u2', blockedNickname: 'Arkadas', uid: 'u1' });
    await u1.stub.webSocketMessage(
      ws1 as any,
      JSON.stringify({ t: 'room_invite_send', toUid: 'u2', roomCode: u1Code })
    );
    expect(ws1.lastMessage()).toEqual({
      t: 'room_invite_error',
      toUid: 'u2',
      code: 'invite_unavailable',
    });
  });

  it('7. Dakikada en fazla 5 oda daveti limiti ve ephemeral (SQLite tablosu yazılmaz) tasarım', async () => {
    const { seedUser, makeFriends, createFriendRoom } = createEnv();
    const u1 = await seedUser('u1', 'Host');
    const ws1 = u1.ctx.connectSocket('u1');
    const { code } = await createFriendRoom('u1');

    for (let i = 1; i <= 6; i++) {
      const f = await seedUser(`f${i}`, `Ark${i}`);
      await makeFriends('u1', `f${i}`);
      f.ctx.connectSocket(`f${i}`);
    }

    for (let i = 1; i <= 5; i++) {
      await u1.stub.webSocketMessage(
        ws1 as any,
        JSON.stringify({ t: 'room_invite_send', toUid: `f${i}`, roomCode: code })
      );
      expect(ws1.lastMessage().t).toBe('room_invite_sent');
    }

    // 6. davet -> invite_rate_limited
    await u1.stub.webSocketMessage(
      ws1 as any,
      JSON.stringify({ t: 'room_invite_send', toUid: 'f6', roomCode: code })
    );
    expect(ws1.lastMessage()).toEqual({
      t: 'room_invite_error',
      toUid: 'f6',
      code: 'invite_rate_limited',
    });

    // SQLite'da room_invite tablosu yoktur (ephemeral)
    const tables = u1.ctx.rawDb
      .prepare("SELECT name FROM sqlite_master WHERE type = 'table' AND name LIKE '%invite%'")
      .all();
    expect(tables).toHaveLength(0);
  });
});

describe('Giden Arkadaş İsteği Onarımı (getFriendsList)', () => {
  it('8. 1 saatten eski reddedilmiş/silinmiş giden istek sessizce temizlenir; RPC hatasında korunur; 24s cooldown geçerli kalır', async () => {
    const { env, seedUser, ctxMap, getProfile } = createEnv();
    await seedUser('u1', 'Gonderen');
    await seedUser('u2', 'Reddeden');
    await seedUser('u3', 'RpcHatali');

    const r2 = (await (
      await worker.fetch(
        new Request('http://127.0.0.1/friends/requests', {
          method: 'POST',
          headers: { Authorization: `Bearer dev:u1`, 'Content-Type': 'application/json' },
          body: JSON.stringify({ toUid: 'u2' }),
        }),
        env
      )
    ).json()) as any;

    const r3 = (await (
      await worker.fetch(
        new Request('http://127.0.0.1/friends/requests', {
          method: 'POST',
          headers: { Authorization: `Bearer dev:u1`, 'Content-Type': 'application/json' },
          body: JSON.stringify({ toUid: 'u3' }),
        }),
        env
      )
    ).json()) as any;

    // u2 isteği reddeder (u1'e bildirilmez)
    await worker.fetch(
      new Request(`http://127.0.0.1/friends/requests/${r2.id}/decline`, {
        method: 'POST',
        headers: { Authorization: `Bearer dev:u2` },
      }),
      env
    );

    // u1'deki giden isteklerin created_at değerlerini 2 saat geriye al
    const twoHoursAgo = Date.now() - 2 * 60 * 60 * 1000;
    ctxMap.get('u1')!.rawDb.prepare('UPDATE friend_requests_out SET created_at = ?').run(twoHoursAgo);

    // u3'ün hasPendingIncomingFriendRequest RPC'si hata fırlatsın
    const u3Stub = getProfile('u3');
    const spy = vi
      .spyOn(u3Stub, 'hasPendingIncomingFriendRequest')
      .mockRejectedValueOnce(new Error('do_timeout'));

    try {
      const list = (await (
        await worker.fetch(
          new Request('http://127.0.0.1/friends', { headers: { Authorization: `Bearer dev:u1` } }),
          env
        )
      ).json()) as any;

      // r2 sessizce temizlenmiş, r3 RPC hatası nedeniyle korunmuş olmalı
      expect(list.outgoingRequests.map((x: any) => x.id)).toEqual([r3.id]);

      // u1, u2'ye tekrar istek atarsa u2'deki 24 saat cooldown hâlâ geçerli (429 request_cooldown)
      const retry = await worker.fetch(
        new Request('http://127.0.0.1/friends/requests', {
          method: 'POST',
          headers: { Authorization: `Bearer dev:u1`, 'Content-Type': 'application/json' },
          body: JSON.stringify({ toUid: 'u2' }),
        }),
        env
      );
      expect(retry.status).toBe(429);
      expect(((await retry.json()) as any).error).toBe('request_cooldown');
    } finally {
      spy.mockRestore();
    }
  });
});
