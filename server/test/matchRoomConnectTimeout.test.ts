import { describe, expect, it, vi, beforeEach, afterEach } from 'vitest';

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

import { MatchRoom } from '../src/matchRoom';
import type { Question } from '../src/engine';
import type { Env } from '../src/index';

function createMockRoomCtx() {
  const store = new Map<string, any>();
  const sockets: any[] = [];
  let alarmTime: number | null = null;

  return {
    ctx: {
      storage: {
        async get(key: string) {
          return store.get(key);
        },
        async put(key: string, val: any) {
          store.set(key, val);
        },
        async setAlarm(time: number) {
          alarmTime = time;
        },
        async getAlarm() {
          return alarmTime;
        },
        async deleteAlarm() {
          alarmTime = null;
        },
        async deleteAll() {
          store.clear();
        },
      },
      blockConcurrencyWhile(fn: () => Promise<void>) {
        return fn();
      },
      getWebSockets(tag?: string) {
        if (!tag) return sockets;
        return sockets.filter((s) => s.tag === tag);
      },
      acceptWebSocket() {},
    } as unknown as DurableObjectState,
    store,
    sockets,
    getAlarm: () => alarmTime,
  };
}

const sampleQuestion: Question = {
  id: 'q1',
  categoryId: 'c1',
  text: 'Meyveler',
  answers: [
    { id: 'a1', display: 'Elma', aliases: ['elma'] },
    { id: 'a2', display: 'Armut', aliases: ['armut'] },
  ],
};

describe('MatchRoom Connect Timeout Management', () => {
  beforeEach(() => {
    vi.useFakeTimers();
  });

  afterEach(() => {
    vi.useRealTimers();
  });

  it('1. Online (hızlı / ranked) maçta connect timeout 10 saniyedir (10000 ms)', async () => {
    const fixedNow = 1_700_000_000_000;
    vi.setSystemTime(fixedNow);

    const { ctx, store, getAlarm } = createMockRoomCtx();
    const env = { FAST_TIMERS: 'false' } as Env;
    const room = new MatchRoom(ctx, env);

    await room.initMatch({
      matchId: 'match_online_1',
      p1: { uid: 'p1', name: 'Alice' },
      p2: { uid: 'p2', name: 'Bob' },
      questions: [sampleQuestion],
      questionOrder: ['q1'],
      matchType: 'ranked',
    });

    const roomData = store.get('roomData');
    expect(roomData).toBeDefined();
    expect(roomData.status).toBe('waiting_for_players');
    expect(roomData.schedule.connectTimeoutAtMs).toBe(fixedNow + 10000);
    expect(getAlarm()).toBe(fixedNow + 10000);
  });

  it('2. Arkadaş maçında (isFriendly / matchType: friendly) connect timeout 25 saniyedir (25000 ms)', async () => {
    const fixedNow = 1_700_000_000_000;
    vi.setSystemTime(fixedNow);

    const { ctx, store, getAlarm } = createMockRoomCtx();
    const env = { FAST_TIMERS: 'false' } as Env;
    const room = new MatchRoom(ctx, env);

    await room.initMatch({
      matchId: 'match_friendly_1',
      p1: { uid: 'p1', name: 'Host' },
      p2: { uid: 'p2', name: 'Guest' },
      questions: [sampleQuestion],
      questionOrder: ['q1'],
      matchType: 'friendly',
    });

    const roomData = store.get('roomData');
    expect(roomData).toBeDefined();
    expect(roomData.status).toBe('waiting_for_players');
    expect(roomData.schedule.connectTimeoutAtMs).toBe(fixedNow + 25000);
    expect(getAlarm()).toBe(fixedNow + 25000);
  });

  it('3. Arkadaş maçında 1. oyuncu bağlanıp koptuktan sonra süre dolmadan tekrar bağlanınca ve 2. oyuncu gelince maç başlar', async () => {
    const fixedNow = 1_700_000_000_000;
    vi.setSystemTime(fixedNow);

    const { ctx, store, sockets } = createMockRoomCtx();
    (ctx as any).getTags = (ws: any) => [ws.tag];
    const env = { FAST_TIMERS: 'false' } as Env;
    const room = new MatchRoom(ctx, env);

    await room.initMatch({
      matchId: 'match_friendly_reconnect',
      p1: { uid: 'p1', name: 'Host' },
      p2: { uid: 'p2', name: 'Guest' },
      questions: [sampleQuestion],
      questionOrder: ['q1'],
      matchType: 'friendly',
    });

    // 1. oyuncu bağlanır, sonra kopar (waiting_for_players)
    const p1Ws1 = { tag: 'p1', sent: [] as string[], send(m: string) { this.sent.push(m); }, close() {} };
    sockets.push(p1Ws1);
    await (room as any).handlePlayerConnected('p1');
    expect(store.get('roomData').status).toBe('waiting_for_players');

    sockets.splice(sockets.indexOf(p1Ws1), 1);
    await room.webSocketClose(p1Ws1 as unknown as WebSocket, 1006, 'abnormal');
    expect(store.get('roomData').status).toBe('waiting_for_players');

    // 18 sn sonra (25 sn dolmadan) 1. oyuncu tekrar bağlanır ve 2. oyuncu gelir -> maç başlar
    vi.setSystemTime(fixedNow + 18000);
    const p1Ws2 = { tag: 'p1', sent: [] as string[], send(m: string) { this.sent.push(m); }, close() {} };
    const p2Ws = { tag: 'p2', sent: [] as string[], send(m: string) { this.sent.push(m); }, close() {} };
    sockets.push(p1Ws2);
    await (room as any).handlePlayerConnected('p1');
    expect(store.get('roomData').status).toBe('waiting_for_players');

    sockets.push(p2Ws);
    await (room as any).handlePlayerConnected('p2');
    expect(store.get('roomData').status).toBe('active');
    expect(p1Ws2.sent.some((m) => m.includes('"t":"state"'))).toBe(true);
    expect(p2Ws.sent.some((m) => m.includes('"t":"state"'))).toBe(true);
  });
});
