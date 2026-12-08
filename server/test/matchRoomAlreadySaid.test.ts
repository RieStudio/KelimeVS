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
import { MatchEngine, type MatchConfig, type Question } from '../src/engine';
import { serializeMatchState } from '../src/storage';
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
      getTags(ws: any) {
        return ws?.tag ? [ws.tag] : [];
      },
      acceptWebSocket() {},
    } as unknown as DurableObjectState,
    store,
    sockets,
    getAlarm: () => alarmTime,
  };
}

function createMockSocket(tag: string, messages?: any[]) {
  let attachment: any = null;
  return {
    tag,
    readyState: 1,
    send: (txt: string) => {
      if (messages) messages.push(JSON.parse(txt));
    },
    close: () => {},
    deserializeAttachment: () => attachment,
    serializeAttachment: (val: any) => {
      attachment = val;
    },
  };
}

function createTestEnv(): Env {
  return {
    FAST_TIMERS: 'true',
    USER_PROFILE: {
      idFromName(name: string) {
        return name;
      },
      get() {
        return {
          async applyMatchReward() {
            return { ok: true, reward: { coinsEarned: 10 } };
          },
        };
      },
    },
  } as unknown as Env;
}

const sampleQuestion: Question = {
  id: 'q1',
  categoryId: 'c1',
  text: 'Örnek Soru',
  answers: [
    { id: 'besiktas', display: 'Beşiktaş', aliases: ['besiktas', 'bjk', 'kara kartal'] },
    { id: 'galatasaray', display: 'Galatasaray', aliases: ['galatasaray', 'gs'] },
    { id: 'orospu', display: 'orospu', aliases: ['orospu', 'testmask'] },
    { id: 'ankara', display: 'Ankara', aliases: ['ankara'] },
  ],
};

describe('MatchRoom alreadySaid Feedback & Visibility Parity', () => {
  beforeEach(() => {
    vi.useFakeTimers();
  });

  afterEach(() => {
    vi.useRealTimers();
  });

  it('1. Rakibin bulduğu satırın aliası veya aynı cevabı girilince alreadySaid answerDisplay taşır', async () => {
    const { ctx, sockets } = createMockRoomCtx();
    const aliceMessages: any[] = [];
    const bobMessages: any[] = [];

    const mockAlice = createMockSocket('alice', aliceMessages);
    const mockBob = createMockSocket('bob', bobMessages);
    sockets.push(mockAlice, mockBob);

    const room = new MatchRoom(ctx, createTestEnv());
    await room.initMatch({
      matchId: 'm_already_1',
      p1: { uid: 'alice', name: 'Alice' },
      p2: { uid: 'bob', name: 'Bob' },
      questions: [sampleQuestion],
      questionOrder: ['q1'],
    });

    vi.setSystemTime(1000);
    await (room as any).handlePlayerConnected('alice');
    await (room as any).handlePlayerConnected('bob');

    // Alice 'bjk' aliası ile Beşiktaş'ı bulur
    vi.setSystemTime(2000);
    await room.webSocketMessage(
      mockAlice as unknown as WebSocket,
      JSON.stringify({ t: 'submit', text: 'bjk' })
    );

    bobMessages.length = 0;

    // Bob aynı cevabın başka aliasını ('kara kartal') girer -> rakibin bulduğu satır
    vi.setSystemTime(3000);
    await room.webSocketMessage(
      mockBob as unknown as WebSocket,
      JSON.stringify({ t: 'submit', text: 'kara kartal' })
    );

    const fbAlias = bobMessages.find((m) => m.t === 'feedback' && m.kind === 'alreadySaid');
    expect(fbAlias).toEqual({
      t: 'feedback',
      kind: 'alreadySaid',
      answerDisplay: 'Beşiktaş',
    });

    bobMessages.length = 0;

    // Bob aynı cevabın kendisini ('Beşiktaş') girer
    vi.setSystemTime(3700);
    await room.webSocketMessage(
      mockBob as unknown as WebSocket,
      JSON.stringify({ t: 'submit', text: 'Beşiktaş' })
    );

    const fbExact = bobMessages.find((m) => m.t === 'feedback' && m.kind === 'alreadySaid');
    expect(fbExact).toEqual({
      t: 'feedback',
      kind: 'alreadySaid',
      answerDisplay: 'Beşiktaş',
    });
  });

  it('2. Kendi bulduğum satırın aliasını tekrar yazınca da answerDisplay taşır', async () => {
    const { ctx, sockets } = createMockRoomCtx();
    const aliceMessages: any[] = [];

    const mockAlice = createMockSocket('alice', aliceMessages);
    const mockBob = createMockSocket('bob');
    sockets.push(mockAlice, mockBob);

    const room = new MatchRoom(ctx, createTestEnv());
    await room.initMatch({
      matchId: 'm_already_2',
      p1: { uid: 'alice', name: 'Alice' },
      p2: { uid: 'bob', name: 'Bob' },
      questions: [sampleQuestion],
      questionOrder: ['q1'],
    });

    vi.setSystemTime(1000);
    await (room as any).handlePlayerConnected('alice');
    await (room as any).handlePlayerConnected('bob');

    // Alice 'bjk' ile Beşiktaş'ı bulur, sıra Bob'a geçer
    vi.setSystemTime(2000);
    await room.webSocketMessage(
      mockAlice as unknown as WebSocket,
      JSON.stringify({ t: 'submit', text: 'bjk' })
    );

    // Bob 'gs' ile Galatasaray'ı bulur, sıra Alice'e döner
    vi.setSystemTime(3000);
    await room.webSocketMessage(
      mockBob as unknown as WebSocket,
      JSON.stringify({ t: 'submit', text: 'gs' })
    );

    aliceMessages.length = 0;

    // Alice kendi bulduğu cevabın başka aliasını ('kara kartal') girer
    vi.setSystemTime(4000);
    await room.webSocketMessage(
      mockAlice as unknown as WebSocket,
      JSON.stringify({ t: 'submit', text: 'kara kartal' })
    );

    const fb = aliceMessages.find((m) => m.t === 'feedback' && m.kind === 'alreadySaid');
    expect(fb).toEqual({
      t: 'feedback',
      kind: 'alreadySaid',
      answerDisplay: 'Beşiktaş',
    });
  });

  it('3. Maskeleme tutarlılığı: rakibin bulduğu cevap maskeleniyorsa answerDisplay tahta metniyle birebir aynıdır', async () => {
    const { ctx, sockets } = createMockRoomCtx();
    const bobMessages: any[] = [];

    const mockAlice = createMockSocket('alice');
    const mockBob = createMockSocket('bob', bobMessages);
    sockets.push(mockAlice, mockBob);

    const room = new MatchRoom(ctx, createTestEnv());
    await room.initMatch({
      matchId: 'm_already_mask',
      p1: { uid: 'alice', name: 'Alice' },
      p2: { uid: 'bob', name: 'Bob' },
      questions: [sampleQuestion],
      questionOrder: ['q1'],
    });

    vi.setSystemTime(1000);
    await (room as any).handlePlayerConnected('alice');
    await (room as any).handlePlayerConnected('bob');

    // Alice uygunsuz kelime içeren cevabı bulur
    vi.setSystemTime(2000);
    await room.webSocketMessage(
      mockAlice as unknown as WebSocket,
      JSON.stringify({ t: 'submit', text: 'testmask' })
    );

    const stateForBob = bobMessages.filter((m) => m.t === 'state').pop();
    expect(stateForBob).toBeDefined();
    const boardBubbleText = stateForBob.attempts[0].text;
    expect(boardBubbleText).not.toBe('orospu'); // maskelenmiş olmalı

    bobMessages.length = 0;

    // Bob aynı cevabı tekrar girer -> answerDisplay tahtadaki maskeli metinle aynı olmalı
    vi.setSystemTime(3000);
    await room.webSocketMessage(
      mockBob as unknown as WebSocket,
      JSON.stringify({ t: 'submit', text: 'testmask' })
    );

    const fb = bobMessages.find((m) => m.t === 'feedback' && m.kind === 'alreadySaid');
    expect(fb).toEqual({
      t: 'feedback',
      kind: 'alreadySaid',
      answerDisplay: boardBubbleText,
    });
  });

  it('4. Eşleşen satır gönderene görünür değilse answerDisplay alanı GÖNDERİLMEZ', async () => {
    const { ctx, sockets } = createMockRoomCtx();
    const bobMessages: any[] = [];

    const mockAlice = createMockSocket('alice');
    const mockBob = createMockSocket('bob', bobMessages);
    sockets.push(mockAlice, mockBob);

    const room = new MatchRoom(ctx, createTestEnv());
    await room.initMatch({
      matchId: 'm_already_hidden',
      p1: { uid: 'alice', name: 'Alice' },
      p2: { uid: 'bob', name: 'Bob' },
      questions: [sampleQuestion],
      questionOrder: ['q1'],
    });

    vi.setSystemTime(1000);
    await (room as any).handlePlayerConnected('alice');
    await (room as any).handlePlayerConnected('bob');

    // Görünürlük sınaması: usedAnswerIds içinde 'besiktas' var ancak
    // currentRoundAttempts içinde bob'a görünür bir 'correct' deneme yok
    // (ör. gizlenmiş/filtrelenmiş bir satır senaryosu).
    const baseState = MatchEngine.start({
      config: {
        roundsToWin: 2,
        answerSeconds: 20,
        graceMs: 400,
        nearMissPerRound: 1,
        minAnswersPerQuestion: 4,
        minSubmitIntervalMs: 600,
        maxAttemptsPerTurn: 25,
      },
      playerIds: ['alice', 'bob'],
      questions: [sampleQuestion],
      nowMs: 1000,
      questionOrder: ['q1'],
    }).state;

    const syntheticState = {
      ...baseState,
      usedAnswerIds: new Set(['besiktas']),
      turnPlayerId: 'bob',
      deadlineMs: 25000,
      currentRoundAttempts: [
        // hintShown: true olduğu için visibleAttempts aktif turda bunu gizler
        {
          playerId: 'alice',
          rawInput: 'bjk',
          resultType: 'correct' as const,
          answerId: 'besiktas',
          displayText: 'Beşiktaş',
          nowMs: 2000,
          isClose: false,
          hintShown: true,
        },
      ],
    };
    (room as any).data.engineState = serializeMatchState(syntheticState);
    bobMessages.length = 0;

    vi.setSystemTime(3000);
    await room.webSocketMessage(
      mockBob as unknown as WebSocket,
      JSON.stringify({ t: 'submit', text: 'bjk' })
    );

    const fb = bobMessages.find((m) => m.t === 'feedback' && m.kind === 'alreadySaid');
    expect(fb).toEqual({
      t: 'feedback',
      kind: 'alreadySaid',
    });
    expect('answerDisplay' in fb).toBe(false);
  });

  it('5. wrong ve nearMiss feedback mesajları eski biçimini korur (answerDisplay alanı içermez)', async () => {
    const { ctx, sockets } = createMockRoomCtx();
    const aliceMessages: any[] = [];

    const mockAlice = createMockSocket('alice', aliceMessages);
    const mockBob = createMockSocket('bob');
    sockets.push(mockAlice, mockBob);

    const room = new MatchRoom(ctx, createTestEnv());
    await room.initMatch({
      matchId: 'm_already_compat',
      p1: { uid: 'alice', name: 'Alice' },
      p2: { uid: 'bob', name: 'Bob' },
      questions: [sampleQuestion],
      questionOrder: ['q1'],
    });

    vi.setSystemTime(1000);
    await (room as any).handlePlayerConnected('alice');
    await (room as any).handlePlayerConnected('bob');

    aliceMessages.length = 0;

    // Yakın tahmin (ankra -> Ankara)
    vi.setSystemTime(2000);
    await room.webSocketMessage(
      mockAlice as unknown as WebSocket,
      JSON.stringify({ t: 'submit', text: 'ankra' })
    );
    const fbNear = aliceMessages.find((m) => m.t === 'feedback' && m.kind === 'nearMiss');
    expect(fbNear).toEqual({ t: 'feedback', kind: 'nearMiss' });
    expect('answerDisplay' in fbNear).toBe(false);

    aliceMessages.length = 0;

    // Yanlış tahmin
    vi.setSystemTime(3000);
    await room.webSocketMessage(
      mockAlice as unknown as WebSocket,
      JSON.stringify({ t: 'submit', text: 'alakasizkelime' })
    );
    const fbWrong = aliceMessages.find((m) => m.t === 'feedback' && m.kind === 'wrong');
    expect(fbWrong).toEqual({ t: 'feedback', kind: 'wrong' });
    expect('answerDisplay' in fbWrong).toBe(false);
  });

  it('6. Motor: repeated denemeleri currentTurnAttempts sayacını artırmaz ama 600 ms cooldown korunur', () => {
    const config: MatchConfig = {
      roundsToWin: 2,
      answerSeconds: 20,
      graceMs: 0,
      nearMissPerRound: 1,
      minAnswersPerQuestion: 3,
      minSubmitIntervalMs: 600,
      maxAttemptsPerTurn: 25,
    };

    let { state } = MatchEngine.start({
      config,
      playerIds: ['p1', 'p2'],
      questions: [sampleQuestion],
      nowMs: 1000,
      questionOrder: ['q1'],
    });

    // p1 doğru cevap verir -> sıra p2'de, currentTurnAttempts = 0
    state = MatchEngine.submit({
      state,
      playerId: 'p1',
      rawInput: 'bjk',
      nowMs: 2000,
    }).state;
    expect(state.currentTurnAttempts).toBe(0);

    // p2 26 kez repeated gönderir (700 ms arayla)
    for (let i = 0; i < 26; i++) {
      const r = MatchEngine.submit({
        state,
        playerId: 'p2',
        rawInput: 'kara kartal',
        nowMs: 2700 + i * 700,
      });
      expect(r.events[0]).toEqual({
        type: 'AlreadySaid',
        playerId: 'p2',
        answerDisplay: 'Beşiktaş',
      });
      state = r.state;
      expect(state.currentTurnAttempts).toBe(0);
    }

    // 600 ms dolmadan hemen yeni gönderim tooFast ile reddedilir
    const tooFast = MatchEngine.submit({
      state,
      playerId: 'p2',
      rawInput: 'gs',
      nowMs: 2700 + 25 * 700 + 300,
    });
    expect(tooFast.events).toEqual([{ type: 'Ignored', reason: 'tooFast' }]);

    // 600 ms sonrasında geçerli cevap hâlâ kabul edilir (25 limiti tüketilmedi)
    const accepted = MatchEngine.submit({
      state,
      playerId: 'p2',
      rawInput: 'gs',
      nowMs: 2700 + 25 * 700 + 700,
    });
    expect(accepted.events[0]).toEqual({
      type: 'AnswerAccepted',
      playerId: 'p2',
      answerDisplay: 'Galatasaray',
    });
  });
});
