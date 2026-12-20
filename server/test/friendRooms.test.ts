import { describe, it, expect, vi, beforeEach } from 'vitest';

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

const mockCodeState = vi.hoisted(() => ({
  overrideCode: null as string | null,
}));

vi.mock('../src/protocol', async (importOriginal) => {
  const actual = await importOriginal<typeof import('../src/protocol')>();
  return {
    ...actual,
    generateFriendCode: () => mockCodeState.overrideCode ?? actual.generateFriendCode(),
  };
});

import {
  FRIEND_CODE_ALPHABET,
  generateFriendCode,
  sanitizeFriendCode,
  parseMatchmakerMessage,
} from '../src/protocol';
import { Matchmaker } from '../src/matchmaker';
import { MatchRoom } from '../src/matchRoom';
import type { Question } from '../src/engine';
import type { Env } from '../src/index';

// 8 geçerli soru
const mockQuestions: any[] = [
  { id: 'q1', text: 'Soru 1', answers: [{ text: 'elma', points: 1 }] },
  { id: 'q2', text: 'Soru 2', answers: [{ text: 'armut', points: 1 }] },
  { id: 'q3', text: 'Soru 3', answers: [{ text: 'kiraz', points: 1 }] },
  { id: 'q4', text: 'Soru 4', answers: [{ text: 'muz', points: 1 }] },
  { id: 'q5', text: 'Soru 5', answers: [{ text: 'çilek', points: 1 }] },
  { id: 'q6', text: 'Soru 6', answers: [{ text: 'karpuz', points: 1 }] },
  { id: 'q7', text: 'Soru 7', answers: [{ text: 'kavun', points: 1 }] },
  { id: 'q8', text: 'Soru 8', answers: [{ text: 'incir', points: 1 }] },
];

function createMockContentProvider() {
  return {
    getQuestions: vi.fn(async () => mockQuestions),
  };
}

class FakeWebSocket {
  public sent: string[] = [];
  public closed = false;
  public closeCode?: number;
  public closeReason?: string;
  private attachment: any = null;

  send(data: string) {
    this.sent.push(data);
  }

  close(code?: number, reason?: string) {
    this.closed = true;
    this.closeCode = code;
    this.closeReason = reason;
  }

  serializeAttachment(att: any) {
    this.attachment = att;
  }

  deserializeAttachment() {
    return this.attachment;
  }

  getLastMessage(): any {
    if (this.sent.length === 0) return null;
    return JSON.parse(this.sent[this.sent.length - 1]);
  }
}

function createMockMatchmakerState() {
  const store = new Map<string, any>();
  const sockets = new Map<string, FakeWebSocket[]>();

  const state = {
    storage: {
      get: vi.fn(async (key: string) => store.get(key)),
      put: vi.fn(async (key: string, val: any) => store.set(key, val)),
      delete: vi.fn(async (key: string) => store.delete(key)),
      deleteAll: vi.fn(async () => store.clear()),
      setAlarm: vi.fn(async (_time: number) => {}),
    },
    blockConcurrencyWhile: vi.fn(async (cb: () => Promise<void>) => {
      await cb();
    }),
    acceptWebSocket: vi.fn((_ws: any, tags: string[]) => {
      const uid = tags[0];
      const ws = new FakeWebSocket();
      const list = sockets.get(uid) ?? [];
      list.push(ws);
      sockets.set(uid, list);
    }),
    getWebSockets: vi.fn((tag?: string) => {
      if (!tag) {
        const all: FakeWebSocket[] = [];
        for (const list of sockets.values()) all.push(...list);
        return all;
      }
      return sockets.get(tag) ?? [];
    }),
    getTags: vi.fn((ws: any) => {
      for (const [uid, list] of sockets.entries()) {
        if (list.includes(ws)) return [uid, 'ip:127.0.0.1'];
      }
      return ['unknown', 'ip:127.0.0.1'];
    }),
  };

  return { state, store, sockets };
}

describe('Arkadaş Düellosu - Kod Alfabesi ve Üretimi', () => {
  it('1. Alfabe tam olarak 28 karakterdir ve sesli harfler (A, E, I, O, U) ile karıştırılan karakterler (0, 1, L) yer almaz', () => {
    expect(FRIEND_CODE_ALPHABET.length).toBe(28);
    // Sesli harfler olmamalı
    for (const vowel of ['A', 'E', 'I', 'O', 'U']) {
      expect(FRIEND_CODE_ALPHABET).not.toContain(vowel);
    }
    // Karışan karakterler olmamalı
    for (const char of ['0', '1', 'L']) {
      expect(FRIEND_CODE_ALPHABET).not.toContain(char);
    }
    // 2-9 rakamları olmalı
    for (let d = 2; d <= 9; d++) {
      expect(FRIEND_CODE_ALPHABET).toContain(String(d));
    }
  });

  it('2. generateFriendCode 6 karakterli geçerli bir kod üretir', () => {
    for (let i = 0; i < 50; i++) {
      const code = generateFriendCode();
      expect(code.length).toBe(6);
      expect(sanitizeFriendCode(code)).toBe(code);
    }
  });

  it('3. sanitizeFriendCode geçersiz veya yasaklı karakterleri reddeder', () => {
    expect(sanitizeFriendCode('234567')).toBe('234567');
    expect(sanitizeFriendCode('bcdfgh')).toBe('BCDFGH');
    expect(sanitizeFriendCode('BCDFG0')).toBeNull(); // 0 yasak
    expect(sanitizeFriendCode('BCDFGA')).toBeNull(); // A yasak
    expect(sanitizeFriendCode('BCDFGE')).toBeNull(); // E yasak
    expect(sanitizeFriendCode('BCDFGI')).toBeNull(); // I yasak
    expect(sanitizeFriendCode('BCDFGO')).toBeNull(); // O yasak
    expect(sanitizeFriendCode('BCDFGU')).toBeNull(); // U yasak
    expect(sanitizeFriendCode('BCDFGL')).toBeNull(); // L yasak
    expect(sanitizeFriendCode('123456')).toBeNull(); // 1 yasak
    expect(sanitizeFriendCode('ABC')).toBeNull(); // uzunluk 6 olmalı
  });
});

describe('Arkadaş Düellosu - Matchmaker Lobi Yönetimi', () => {
  let mockMatchRoomStub: any;
  let mockUserProfileStub: any;
  let mockEnv: any;

  beforeEach(() => {
    mockCodeState.overrideCode = null;
    mockMatchRoomStub = {
      initMatch: vi.fn(async () => {}),
    };
    mockUserProfileStub = {
      getProfile: vi.fn(async (uid: string) => ({ nickname: `User_${uid}`, coins: 100 })),
      getBlockedUids: vi.fn(async () => []),
      isDeleted: vi.fn(async () => false),
    };

    mockEnv = {
      MATCH_ROOM: {
        get: vi.fn(() => mockMatchRoomStub),
        idFromName: vi.fn((name: string) => ({ toString: () => name })),
      },
      USER_PROFILE: {
        get: vi.fn(() => mockUserProfileStub),
        idFromName: vi.fn((name: string) => ({ toString: () => name })),
      },
      FAST_TIMERS: 'true',
    } as unknown as Env;
  });

  it('4. create_room başarılı şekilde oda kurar ve 6 haneli kod döner', async () => {
    const { state, sockets } = createMockMatchmakerState();
    const matchmaker = new Matchmaker(state as any, mockEnv, createMockContentProvider() as any);

    const ws = new FakeWebSocket();
    sockets.set('user_host', [ws]);

    await matchmaker.webSocketMessage(ws as any, JSON.stringify({ t: 'create_room' }));

    const res = ws.getLastMessage();
    expect(res).not.toBeNull();
    expect(res.t).toBe('room_created');
    expect(res.code.length).toBe(6);
    expect(res.expiresAt).toBeGreaterThan(Date.now());
  });

  it('5. Kurucunun soketi koptuğunda (WhatsApp geçişi) oda silinmez; resume_room ile odaya devam eder (Grace Period)', async () => {
    const { state, sockets } = createMockMatchmakerState();
    const matchmaker = new Matchmaker(state as any, mockEnv, createMockContentProvider() as any);

    const wsHost1 = new FakeWebSocket();
    sockets.set('user_host', [wsHost1]);

    await matchmaker.webSocketMessage(wsHost1 as any, JSON.stringify({ t: 'create_room' }));
    const createdMsg = wsHost1.getLastMessage();
    const roomCode = createdMsg.code;

    // Kurucu arka plana geçer, soket kapanır
    await matchmaker.webSocketClose(wsHost1 as any, 1000, 'background', true);

    // Yeni soket açılır (uygulamaya dönüş)
    const wsHost2 = new FakeWebSocket();
    sockets.set('user_host', [wsHost2]);

    await matchmaker.webSocketMessage(
      wsHost2 as any,
      JSON.stringify({ t: 'resume_room', code: roomCode })
    );

    const resumedMsg = wsHost2.getLastMessage();
    expect(resumedMsg).not.toBeNull();
    expect(resumedMsg.t).toBe('room_resumed');
    expect(resumedMsg.code).toBe(roomCode);
  });

  it('6. Kurucu arka plandayken katılan oyuncu kodu girerse maç kurulur, kurucu dönünce matched alır', async () => {
    const { state, sockets } = createMockMatchmakerState();
    const matchmaker = new Matchmaker(state as any, mockEnv, createMockContentProvider() as any);

    // 1. Kurucu odayı kurar
    const wsHost1 = new FakeWebSocket();
    sockets.set('user_host', [wsHost1]);
    await matchmaker.webSocketMessage(wsHost1 as any, JSON.stringify({ t: 'create_room' }));
    const roomCode = wsHost1.getLastMessage().code;

    // 2. Kurucu WhatsApp'a geçer, kurucunun soketi kapanır/temizlenir
    sockets.set('user_host', []);

    // 3. Katılan oyuncu koda katılır
    const wsGuest = new FakeWebSocket();
    sockets.set('user_guest', [wsGuest]);
    await matchmaker.webSocketMessage(
      wsGuest as any,
      JSON.stringify({ t: 'join_room', code: roomCode })
    );

    // Katılan derhal matched alır
    const guestMsg = wsGuest.getLastMessage();
    expect(guestMsg.t).toBe('matched');
    expect(guestMsg.isFriendly).toBe(true);

    // 4. Kurucu WhatsApp'tan döner ve resume_room çağırır
    const wsHost2 = new FakeWebSocket();
    sockets.set('user_host', [wsHost2]);
    await matchmaker.webSocketMessage(
      wsHost2 as any,
      JSON.stringify({ t: 'resume_room', code: roomCode })
    );

    // Kurucu bekletilmeden anında matched alır
    const hostMsg = wsHost2.getLastMessage();
    expect(hostMsg.t).toBe('matched');
    expect(hostMsg.matchId).toBe(guestMsg.matchId);
    expect(hostMsg.isFriendly).toBe(true);
  });

  it('7. Kendi odasına katılmak cannot_join_own_room hatası verir', async () => {
    const { state, sockets } = createMockMatchmakerState();
    const matchmaker = new Matchmaker(state as any, mockEnv, createMockContentProvider() as any);

    const ws = new FakeWebSocket();
    sockets.set('user_self', [ws]);

    await matchmaker.webSocketMessage(ws as any, JSON.stringify({ t: 'create_room' }));
    const code = ws.getLastMessage().code;

    await matchmaker.webSocketMessage(ws as any, JSON.stringify({ t: 'join_room', code }));
    const err = ws.getLastMessage();
    expect(err.t).toBe('error');
    expect(err.code).toBe('cannot_join_own_room');
  });

  it('8. Karşılıklı engelleme durumunda katılım engellenir (room_unavailable)', async () => {
    mockUserProfileStub.getBlockedUids = vi.fn(async () => ['user_guest']); // Host, Guest'i engellemiş

    const { state, sockets } = createMockMatchmakerState();
    const matchmaker = new Matchmaker(state as any, mockEnv, createMockContentProvider() as any);

    const wsHost = new FakeWebSocket();
    sockets.set('user_host', [wsHost]);
    await matchmaker.webSocketMessage(wsHost as any, JSON.stringify({ t: 'create_room' }));
    const code = wsHost.getLastMessage().code;

    const wsGuest = new FakeWebSocket();
    sockets.set('user_guest', [wsGuest]);
    await matchmaker.webSocketMessage(wsGuest as any, JSON.stringify({ t: 'join_room', code }));

    const err = wsGuest.getLastMessage();
    expect(err.t).toBe('error');
    expect(err.code).toBe('room_unavailable');
  });

  it('9. Hatalı kod denemelerinde rate limit (dakikada 5) devreye girer', async () => {
    const { state, sockets } = createMockMatchmakerState();
    const matchmaker = new Matchmaker(state as any, mockEnv, createMockContentProvider() as any);

    const wsGuest = new FakeWebSocket();
    sockets.set('user_attacker', [wsGuest]);

    for (let i = 0; i < 5; i++) {
      await matchmaker.webSocketMessage(
        wsGuest as any,
        JSON.stringify({ t: 'join_room', code: '999999' })
      );
      expect(wsGuest.getLastMessage().code).toBe('room_not_found');
    }

    // 6. deneme rate_limited olmalı
    await matchmaker.webSocketMessage(
      wsGuest as any,
      JSON.stringify({ t: 'join_room', code: '999999' })
    );
    const rlErr = wsGuest.getLastMessage();
    expect(rlErr.t).toBe('error');
    expect(rlErr.code).toBe('rate_limited');
  });

  it('10. cancel_room ve removeFromQueue (hesap silme) açık arkadaş odasını temizler', async () => {
    const { state, sockets } = createMockMatchmakerState();
    const matchmaker = new Matchmaker(state as any, mockEnv, createMockContentProvider() as any);

    const wsHost = new FakeWebSocket();
    sockets.set('user_delete', [wsHost]);
    await matchmaker.webSocketMessage(wsHost as any, JSON.stringify({ t: 'create_room' }));
    const code = wsHost.getLastMessage().code;

    // Hesap silme çağrısı
    await matchmaker.removeFromQueue('user_delete');

    // Başka bir oyuncu bu koda katılmayı denerse oda bulunamaz
    const wsGuest = new FakeWebSocket();
    sockets.set('user_guest', [wsGuest]);
    await matchmaker.webSocketMessage(wsGuest as any, JSON.stringify({ t: 'join_room', code }));

    expect(wsGuest.getLastMessage().code).toBe('room_not_found');
  });

  it('10a. İki eşzamanlı join_room çağrısında tam olarak bir maç başlar, diğeri room_full alır', async () => {
    let releaseQuestions!: () => void;
    const questionsGate = new Promise<void>((resolve) => {
      releaseQuestions = resolve;
    });
    const slowContentProvider = {
      getQuestions: vi.fn(async () => {
        await questionsGate;
        return mockQuestions;
      }),
    };

    const { state, sockets } = createMockMatchmakerState();
    const matchmaker = new Matchmaker(state as any, mockEnv, slowContentProvider as any);

    const wsHost = new FakeWebSocket();
    sockets.set('user_host', [wsHost]);
    await matchmaker.webSocketMessage(wsHost as any, JSON.stringify({ t: 'create_room' }));
    const code = wsHost.getLastMessage().code;

    const wsGuest1 = new FakeWebSocket();
    const wsGuest2 = new FakeWebSocket();
    sockets.set('user_guest_1', [wsGuest1]);
    sockets.set('user_guest_2', [wsGuest2]);

    const join1 = matchmaker.webSocketMessage(
      wsGuest1 as any,
      JSON.stringify({ t: 'join_room', code })
    );
    const join2 = matchmaker.webSocketMessage(
      wsGuest2 as any,
      JSON.stringify({ t: 'join_room', code })
    );

    // İki istek de ilk await'lere ulaştıktan sonra soru havuzunu serbest bırak
    await Promise.resolve();
    await Promise.resolve();
    releaseQuestions();
    await Promise.all([join1, join2]);

    expect(mockMatchRoomStub.initMatch).toHaveBeenCalledTimes(1);
    expect(wsGuest1.getLastMessage().t).toBe('matched');
    expect(wsGuest2.getLastMessage().t).toBe('error');
    expect(wsGuest2.getLastMessage().code).toBe('room_full');
  });

  it('10b. join_room sırasında bir adım başarısız olursa oda waiting_for_guest durumuna ve aynı expiresAt ile geri döner', async () => {
    let shouldFailInit = true;
    mockMatchRoomStub.initMatch = vi.fn(async () => {
      if (shouldFailInit) {
        throw new Error('init_failed');
      }
    });

    const { state, sockets } = createMockMatchmakerState();
    const matchmaker = new Matchmaker(state as any, mockEnv, createMockContentProvider() as any);

    const wsHost = new FakeWebSocket();
    sockets.set('user_host', [wsHost]);
    await matchmaker.webSocketMessage(wsHost as any, JSON.stringify({ t: 'create_room' }));
    const { code, expiresAt } = wsHost.getLastMessage();

    const wsGuest1 = new FakeWebSocket();
    sockets.set('user_guest_1', [wsGuest1]);
    await matchmaker.webSocketMessage(wsGuest1 as any, JSON.stringify({ t: 'join_room', code }));

    expect(wsGuest1.getLastMessage().t).toBe('error');
    expect(wsGuest1.getLastMessage().code).toBe('room_unavailable');

    // Oda aynı expiresAt ile tekrar waiting_for_guest olmalı ve başka oyuncu katılabilmeli
    shouldFailInit = false;
    const storedRooms = (await state.storage.get('friend_rooms')) as any[];
    const roomRecord = storedRooms.find((r) => r.code === code);
    expect(roomRecord.status).toBe('waiting_for_guest');
    expect(roomRecord.expiresAt).toBe(expiresAt);

    const wsGuest2 = new FakeWebSocket();
    sockets.set('user_guest_2', [wsGuest2]);
    await matchmaker.webSocketMessage(wsGuest2 as any, JSON.stringify({ t: 'join_room', code }));
    expect(wsGuest2.getLastMessage().t).toBe('matched');
  });

  it('10c. Host joining sırasında (initMatch öncesi) cancel_room gönderirse oda iptal olur ve maç başlamaz', async () => {
    let releaseQuestions!: () => void;
    const questionsGate = new Promise<void>((resolve) => {
      releaseQuestions = resolve;
    });
    const slowContentProvider = {
      getQuestions: vi.fn(async () => {
        await questionsGate;
        return mockQuestions;
      }),
    };

    const { state, sockets } = createMockMatchmakerState();
    const matchmaker = new Matchmaker(state as any, mockEnv, slowContentProvider as any);

    const wsHost = new FakeWebSocket();
    sockets.set('user_host', [wsHost]);
    await matchmaker.webSocketMessage(wsHost as any, JSON.stringify({ t: 'create_room' }));
    const code = wsHost.getLastMessage().code;

    const wsGuest = new FakeWebSocket();
    sockets.set('user_guest', [wsGuest]);
    const joinPromise = matchmaker.webSocketMessage(
      wsGuest as any,
      JSON.stringify({ t: 'join_room', code })
    );

    // Join getQuestions'ta beklerken host iptal eder
    await Promise.resolve();
    await Promise.resolve();
    await matchmaker.webSocketMessage(wsHost as any, JSON.stringify({ t: 'cancel_room', code }));

    releaseQuestions();
    await joinPromise;

    expect(mockMatchRoomStub.initMatch).not.toHaveBeenCalled();
    expect(wsHost.getLastMessage().t).toBe('cancelled');
    expect(wsGuest.getLastMessage().t).toBe('error');
    expect(wsGuest.getLastMessage().code).toBe('room_not_found');
  });

  it('10d. Süre dolumu (alarm) joining durumundaki odayı silmez; join tamamlanınca maç başlar', async () => {
    let releaseQuestions!: () => void;
    const questionsGate = new Promise<void>((resolve) => {
      releaseQuestions = resolve;
    });
    const slowContentProvider = {
      getQuestions: vi.fn(async () => {
        await questionsGate;
        return mockQuestions;
      }),
    };

    const { state, sockets } = createMockMatchmakerState();
    const matchmaker = new Matchmaker(state as any, mockEnv, slowContentProvider as any);

    const wsHost = new FakeWebSocket();
    sockets.set('user_host', [wsHost]);
    await matchmaker.webSocketMessage(wsHost as any, JSON.stringify({ t: 'create_room' }));
    const code = wsHost.getLastMessage().code;

    const wsGuest = new FakeWebSocket();
    sockets.set('user_guest', [wsGuest]);
    const joinPromise = matchmaker.webSocketMessage(
      wsGuest as any,
      JSON.stringify({ t: 'join_room', code })
    );

    await Promise.resolve();
    await Promise.resolve();

    // Odanın süresi dolmuş gibi ayarla ve alarm tetikle
    const internalRooms = (matchmaker as any).friendRooms as Map<string, any>;
    internalRooms.get(code).expiresAt = Date.now() - 1000;
    await matchmaker.alarm();

    // Alarm joining odayı silmemiş ve room_expired göndermemiş olmalı
    expect(internalRooms.has(code)).toBe(true);
    expect(wsHost.sent.some((s) => JSON.parse(s).t === 'room_expired')).toBe(false);

    releaseQuestions();
    await joinPromise;

    expect(mockMatchRoomStub.initMatch).toHaveBeenCalledTimes(1);
    expect(wsGuest.getLastMessage().t).toBe('matched');
    expect(wsHost.getLastMessage().t).toBe('matched');
  });

  it('10e. Silinmiş (tombstone) kurucunun odasına katılma girişimi room_not_found ile reddedilir', async () => {
    const deletedUids = new Set<string>();
    mockEnv.USER_PROFILE = {
      get: vi.fn((id: any) => {
        const uid = id.toString();
        return {
          ...mockUserProfileStub,
          isDeleted: vi.fn(async () => deletedUids.has(uid)),
        };
      }),
      idFromName: vi.fn((name: string) => ({ toString: () => name })),
    };

    const { state, sockets } = createMockMatchmakerState();
    const matchmaker = new Matchmaker(state as any, mockEnv, createMockContentProvider() as any);

    const wsHost = new FakeWebSocket();
    sockets.set('user_host', [wsHost]);
    await matchmaker.webSocketMessage(wsHost as any, JSON.stringify({ t: 'create_room' }));
    const code = wsHost.getLastMessage().code;

    // Kurucu silinmiş olarak işaretlenir
    deletedUids.add('user_host');

    const wsGuest = new FakeWebSocket();
    sockets.set('user_guest', [wsGuest]);
    await matchmaker.webSocketMessage(wsGuest as any, JSON.stringify({ t: 'join_room', code }));

    expect(wsGuest.getLastMessage().t).toBe('error');
    expect(wsGuest.getLastMessage().code).toBe('room_not_found');
    expect(mockMatchRoomStub.initMatch).not.toHaveBeenCalled();
  });

  it('10f. Boş kod bulunamazsa mevcut odanın üzerine yazılmaz ve lobby_busy döner', async () => {
    const { state, sockets } = createMockMatchmakerState();
    const matchmaker = new Matchmaker(state as any, mockEnv, createMockContentProvider() as any);

    mockCodeState.overrideCode = 'K7M9P2';
    const wsHost1 = new FakeWebSocket();
    sockets.set('user_host_1', [wsHost1]);
    await matchmaker.webSocketMessage(wsHost1 as any, JSON.stringify({ t: 'create_room' }));
    expect(wsHost1.getLastMessage().t).toBe('room_created');
    expect(wsHost1.getLastMessage().code).toBe('K7M9P2');

    // İkinci kurucu da hep aynı çakışan kodu üretir
    const wsHost2 = new FakeWebSocket();
    sockets.set('user_host_2', [wsHost2]);
    await matchmaker.webSocketMessage(wsHost2 as any, JSON.stringify({ t: 'create_room' }));

    expect(wsHost2.getLastMessage().t).toBe('error');
    expect(wsHost2.getLastMessage().code).toBe('lobby_busy');

    // İlk kurucunun odası korunmuş olmalı
    const internalRooms = (matchmaker as any).friendRooms as Map<string, any>;
    expect(internalRooms.get('K7M9P2')?.hostUid).toBe('user_host_1');
  });
});

describe('Arkadaş Düellosu - MatchRoom Ödül ve İstatistik İzolasyonu', () => {
  it('11. Arkadaş maçında (friendly) maç bittiğinde UserProfile.applyMatchReward ve Leaderboard çağrılmaz', async () => {
    const mockProfileStub = {
      applyMatchReward: vi.fn(),
    };
    const mockLeaderboardStub = {
      recordMatchResult: vi.fn(),
    };

    const mockEnv = {
      USER_PROFILE: {
        get: vi.fn(() => mockProfileStub),
        idFromName: vi.fn(() => ({ toString: () => 'mock' })),
      },
      LEADERBOARD: {
        get: vi.fn(() => mockLeaderboardStub),
        idFromName: vi.fn(() => ({ toString: () => 'global' })),
      },
      FAST_TIMERS: 'true',
    } as unknown as Env;

    const store = new Map<string, any>();
    const sockets = new Map<string, FakeWebSocket[]>();
    const state = {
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
      getWebSockets: vi.fn((uid?: string) => (uid ? sockets.get(uid) ?? [] : [])),
      getTags: vi.fn((ws: any) => {
        for (const [uid, list] of sockets.entries()) {
          if (list.includes(ws)) return [uid];
        }
        return ['p1'];
      }),
    };

    const room = new MatchRoom(state as any, mockEnv);

    // Arkadaş maçı başlat
    await room.initMatch({
      matchId: 'friend_match_123',
      p1: { uid: 'p1', name: 'Ali' },
      p2: { uid: 'p2', name: 'Veli' },
      questions: mockQuestions,
      questionOrder: mockQuestions.map((q) => q.id),
      matchType: 'friendly',
    });

    const ws1 = new FakeWebSocket();
    const ws2 = new FakeWebSocket();
    sockets.set('p1', [ws1]);
    sockets.set('p2', [ws2]);

    // İki oyuncu da bağlanır
    await (room as any).handlePlayerConnected('p1');
    await (room as any).handlePlayerConnected('p2');

    // p1 maçı terk eder (forfeit çıkış yolu)
    await room.webSocketMessage(ws1 as any, JSON.stringify({ t: 'leave' }));

    // UserProfile ödülü ve Leaderboard ASLA çağrılmamalıdır
    expect(mockProfileStub.applyMatchReward).not.toHaveBeenCalled();
    expect(mockLeaderboardStub.recordMatchResult).not.toHaveBeenCalled();

    // Gönderilen final mesajında coinsAwarded 0 olmalıdır
    const final1 = ws1.sent.map((s) => JSON.parse(s)).find((m) => m.t === 'final');
    expect(final1).toBeDefined();
    expect(final1.coinsAwarded).toBe(0);
  });
});

describe('Arkadaş Düellosu - Profil Fotoğrafı Akışı', () => {
  it('12. Oda kurma, koda katılma ve MatchRoom state/final mesajlarında her iki oyuncunun photoUrl alanı taşınır', async () => {
    const hostPhoto = 'https://lh3.googleusercontent.com/a/host-avatar=s96-c';
    const guestPhoto = 'https://lh3.googleusercontent.com/a/guest-avatar=s96-c';
    const expectedHostPhoto = 'https://lh3.googleusercontent.com/a/host-avatar=s128-c';
    const expectedGuestPhoto = 'https://lh3.googleusercontent.com/a/guest-avatar=s128-c';

    const { state, sockets } = createMockMatchmakerState();
    const initMatchSpy = vi.fn(async (_params: any) => {});

    const profiles: Record<string, any> = {
      host_u: {
        uid: 'host_u',
        nickname: 'EvSahibi',
        equippedFrame: 'gold',
        avatarId: 'm2',
        photoUrl: hostPhoto,
        isGuest: false,
      },
      guest_u: {
        uid: 'guest_u',
        nickname: 'MisafirArkadas',
        equippedFrame: 'silver',
        avatarId: 'f3',
        photoUrl: guestPhoto,
        isGuest: false,
      },
    };

    const env = {
      MATCH_ROOM: {
        idFromName: vi.fn((id: string) => ({ toString: () => id })),
        get: vi.fn(() => ({ initMatch: initMatchSpy })),
      },
      USER_PROFILE: {
        idFromName: vi.fn((uid: string) => uid),
        get: vi.fn((uid: string) => ({
          isDeleted: vi.fn(async () => false),
          getBlockedUids: vi.fn(async () => []),
          getProfile: vi.fn(async () => profiles[uid]),
        })),
      },
      FAST_TIMERS: 'true',
    } as unknown as Env;

    const mm = new Matchmaker(state as any, env, createMockContentProvider());

    const wsHost = new FakeWebSocket();
    const wsGuest = new FakeWebSocket();
    sockets.set('host_u', [wsHost]);
    sockets.set('guest_u', [wsGuest]);

    await mm.webSocketMessage(wsHost as any, JSON.stringify({ t: 'create_room' }));
    const created = wsHost.getLastMessage();
    expect(created.t).toBe('room_created');

    await mm.webSocketMessage(
      wsGuest as any,
      JSON.stringify({ t: 'join_room', code: created.code })
    );

    const guestMatched = wsGuest.sent.map((s) => JSON.parse(s)).find((m) => m.t === 'matched');
    const hostMatched = wsHost.sent.map((s) => JSON.parse(s)).find((m) => m.t === 'matched');

    expect(guestMatched.opponentPhotoUrl).toBe(expectedHostPhoto);
    expect(hostMatched.opponentPhotoUrl).toBe(expectedGuestPhoto);

    expect(initMatchSpy).toHaveBeenCalledTimes(1);
    const initArgs = initMatchSpy.mock.calls[0][0];
    expect(initArgs.p1.photoUrl).toBe(expectedHostPhoto);
    expect(initArgs.p2.photoUrl).toBe(expectedGuestPhoto);

    // MatchRoom state ve final mesajlarında da taşındığını doğrula
    const roomStore = new Map<string, any>();
    const roomSockets = new Map<string, FakeWebSocket[]>();
    const roomState = {
      storage: {
        get: vi.fn(async (key: string) => roomStore.get(key)),
        put: vi.fn(async (key: string, val: any) => roomStore.set(key, val)),
        delete: vi.fn(async (key: string) => roomStore.delete(key)),
        deleteAll: vi.fn(async () => roomStore.clear()),
        setAlarm: vi.fn(async () => {}),
      },
      blockConcurrencyWhile: vi.fn(async (cb: () => Promise<void>) => {
        await cb();
      }),
      getWebSockets: vi.fn((uid?: string) => (uid ? roomSockets.get(uid) ?? [] : [])),
      getTags: vi.fn((ws: any) => {
        for (const [uid, list] of roomSockets.entries()) {
          if (list.includes(ws)) return [uid];
        }
        return ['host_u'];
      }),
    };

    const room = new MatchRoom(roomState as any, env);
    await room.initMatch(initArgs);

    const rws1 = new FakeWebSocket();
    const rws2 = new FakeWebSocket();
    roomSockets.set('host_u', [rws1]);
    roomSockets.set('guest_u', [rws2]);

    await (room as any).handlePlayerConnected('host_u');
    await (room as any).handlePlayerConnected('guest_u');

    const stateForHost = rws1.sent.map((s) => JSON.parse(s)).find((m) => m.t === 'state');
    const stateForGuest = rws2.sent.map((s) => JSON.parse(s)).find((m) => m.t === 'state');
    expect(stateForHost.opponentPhotoUrl).toBe(expectedGuestPhoto);
    expect(stateForGuest.opponentPhotoUrl).toBe(expectedHostPhoto);

    await room.webSocketMessage(rws1 as any, JSON.stringify({ t: 'leave' }));
    const finalForHost = rws1.sent.map((s) => JSON.parse(s)).find((m) => m.t === 'final');
    const finalForGuest = rws2.sent.map((s) => JSON.parse(s)).find((m) => m.t === 'final');
    expect(finalForHost.opponentPhotoUrl).toBe(expectedGuestPhoto);
    expect(finalForGuest.opponentPhotoUrl).toBe(expectedHostPhoto);
  });
});
