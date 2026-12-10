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

import {
  Leaderboard,
  getIstanbulWeekInfo,
  LEADERBOARD_TOP_LIMIT,
  LEADERBOARD_TOP_CACHE_TTL_MS,
} from '../src/leaderboard';
import type { Env } from '../src/index';

function createMockCtx() {
  const db = new DatabaseSync(':memory:');
  let currentAlarm: number | null = null;

  const sql = {
    exec<T extends Record<string, any>>(query: string, ...bindings: any[]) {
      const trimmed = query.trim();
      if (trimmed.toUpperCase().startsWith('SELECT') || trimmed.toUpperCase().startsWith('WITH')) {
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

  const storage = {
    sql,
    getAlarm: async () => currentAlarm,
    setAlarm: async (time: number) => {
      currentAlarm = time;
    },
    deleteAlarm: async () => {
      currentAlarm = null;
    },
  };

  return { storage } as unknown as DurableObjectState;
}

function createEnv(overrides?: Partial<Env>): Env {
  return {
    MATCHMAKER: {} as any,
    MATCH_ROOM: {} as any,
    USER_PROFILE: {} as any,
    LEADERBOARD: {} as any,
    ...overrides,
  };
}

describe('Leaderboard - getIstanbulWeekInfo (Europe/Istanbul Hafta Hesaplama)', () => {
  it('1. Pazar 23:59:59.999 ile Pazartesi 00:00:00.000 hafta geçişini doğru ayırır', () => {
    // 18 Ekim 2026 Pazar 23:59:59 Istanbul (UTC+3 -> 20:59:59.999 UTC)
    const sunNight = new Date('2026-10-18T20:59:59.999Z');
    const sunInfo = getIstanbulWeekInfo(sunNight);
    expect(sunInfo.weekKey).toBe('2026-W42');

    // 19 Ekim 2026 Pazartesi 00:00:00 Istanbul (UTC+3 -> 20:59:59.999 UTC'den 1 ms sonra: 21:00:00.000Z)
    const monMidnight = new Date('2026-10-18T21:00:00.000Z');
    const monInfo = getIstanbulWeekInfo(monMidnight);
    expect(monInfo.weekKey).toBe('2026-W43');

    // sunInfo'nun endsAtMs değeri tam olarak monMidnight anıdır
    expect(sunInfo.endsAtMs).toBe(monMidnight.getTime());
  });

  it('2. Çarşamba günü haftanın başlangıç ve bitişini doğru verir', () => {
    // 14 Ekim 2026 Çarşamba 12:00:00 UTC
    const wed = new Date('2026-10-14T12:00:00.000Z');
    const info = getIstanbulWeekInfo(wed);
    expect(info.weekKey).toBe('2026-W42');

    // Pazartesi 00:00 Istanbul = 11 Ekim 21:00:00 UTC
    const expectedStart = new Date('2026-10-11T21:00:00.000Z').getTime();
    const expectedEnd = new Date('2026-10-18T21:00:00.000Z').getTime();
    expect(info.startOfWeekMs).toBe(expectedStart);
    expect(info.endsAtMs).toBe(expectedEnd);
  });
});

describe('Leaderboard Durable Object - SQLite, Eşitlik Sıralaması, Anti-Farming & Filtreler', () => {
  it('1. Boş tabloda top boş liste ve me null döner (empty state)', async () => {
    const ctx = createMockCtx();
    const env = createEnv();
    const lb = new Leaderboard(ctx, env);

    const res = await lb.getLeaderboard('user_alice');
    expect(res.top).toEqual([]);
    expect(res.me).toBeNull();
    expect(res.weekKey).toBeDefined();
    expect(res.endsAt).toBeGreaterThan(Date.now() - 1000);
  });

  it('2. Takma adı olmayan oyuncu veya 0 galibiyeti olan oyuncu listeye girmez, me null döner', async () => {
    const ctx = createMockCtx();
    const env = createEnv();
    const lb = new Leaderboard(ctx, env);
    const nowMs = new Date('2026-10-14T12:00:00Z').getTime();

    // Takma adı null olan oyuncu maç kazandı
    await lb.recordMatchResult({
      matchId: 'm1',
      winnerUid: 'anon_winner',
      winnerNickname: null,
      loserUid: 'loser_1',
      loserNickname: 'Kaybeden_1',
      finishedAtMs: nowMs,
    });

    const resAnon = await lb.getLeaderboard('anon_winner', nowMs);
    expect(resAnon.top).toHaveLength(0);
    expect(resAnon.me).toBeNull();

    // loser_1 sadece mağlubiyet aldı (wins = 0)
    const resLoser = await lb.getLeaderboard('loser_1', nowMs);
    expect(resLoser.top).toHaveLength(0);
    expect(resLoser.me).toBeNull();
  });

  it('3. Sıralama ve eşitlik kuralları (wins DESC, losses ASC, reached_at ASC)', async () => {
    const ctx = createMockCtx();
    const env = createEnv();
    const lb = new Leaderboard(ctx, env);
    const baseTime = new Date('2026-10-14T10:00:00Z').getTime();

    // A: 2 galibiyet, 1 mağlubiyet
    // B: 2 galibiyet, 0 mağlubiyet -> daha az mağlubiyet (B > A)
    // C: 2 galibiyet, 1 mağlubiyet -> A'dan 10 dakika sonra ulaştı (A > C)
    // D: 1 galibiyet -> (D en son)

    // A 1. galibiyet
    await lb.recordMatchResult({
      matchId: 'm_a1',
      winnerUid: 'uid_a',
      winnerNickname: 'Oyuncu_A',
      loserUid: 'uid_dummy1',
      loserNickname: 'Dummy1',
      finishedAtMs: baseTime,
    });
    // A 1 mağlubiyet
    await lb.recordMatchResult({
      matchId: 'm_a_loss',
      winnerUid: 'uid_dummy2',
      winnerNickname: 'Dummy2',
      loserUid: 'uid_a',
      loserNickname: 'Oyuncu_A',
      finishedAtMs: baseTime + 1000,
    });
    // A 2. galibiyet (reached_at = baseTime + 5000)
    await lb.recordMatchResult({
      matchId: 'm_a2',
      winnerUid: 'uid_a',
      winnerNickname: 'Oyuncu_A',
      loserUid: 'uid_dummy3',
      loserNickname: 'Dummy3',
      finishedAtMs: baseTime + 5000,
    });

    // B 2 galibiyet, 0 mağlubiyet
    await lb.recordMatchResult({
      matchId: 'm_b1',
      winnerUid: 'uid_b',
      winnerNickname: 'Oyuncu_B',
      loserUid: 'uid_dummy1',
      loserNickname: 'Dummy1',
      finishedAtMs: baseTime + 2000,
    });
    await lb.recordMatchResult({
      matchId: 'm_b2',
      winnerUid: 'uid_b',
      winnerNickname: 'Oyuncu_B',
      loserUid: 'uid_dummy2',
      loserNickname: 'Dummy2',
      finishedAtMs: baseTime + 8000,
    });

    // C 2 galibiyet, 1 mağlubiyet (2. galibiyete A'dan sonra ulaştı: baseTime + 10000)
    await lb.recordMatchResult({
      matchId: 'm_c_loss',
      winnerUid: 'uid_dummy1',
      winnerNickname: 'Dummy1',
      loserUid: 'uid_c',
      loserNickname: 'Oyuncu_C',
      finishedAtMs: baseTime + 1000,
    });
    await lb.recordMatchResult({
      matchId: 'm_c1',
      winnerUid: 'uid_c',
      winnerNickname: 'Oyuncu_C',
      loserUid: 'uid_dummy4',
      loserNickname: 'Dummy4',
      finishedAtMs: baseTime + 3000,
    });
    await lb.recordMatchResult({
      matchId: 'm_c2',
      winnerUid: 'uid_c',
      winnerNickname: 'Oyuncu_C',
      loserUid: 'uid_dummy5',
      loserNickname: 'Dummy5',
      finishedAtMs: baseTime + 10000,
    });

    // D 1 galibiyet
    await lb.recordMatchResult({
      matchId: 'm_d1',
      winnerUid: 'uid_d',
      winnerNickname: 'Oyuncu_D',
      loserUid: 'uid_dummy6',
      loserNickname: 'Dummy6',
      finishedAtMs: baseTime + 4000,
    });

    const res = await lb.getLeaderboard('uid_a', baseTime + 20000);
    // Dummy'ler de wins>0 ise tabloda yer alabilir, ilk 3 sıraya bakalım:
    // 2 galibiyetliler: B (0 loss), A (1 loss, reached earlier), C (1 loss, reached later)
    const topNicks = res.top.map((r) => r.nickname);
    expect(topNicks.slice(0, 3)).toEqual(['Oyuncu_B', 'Oyuncu_A', 'Oyuncu_C']);

    // Rütbeler
    expect(res.top[0].rank).toBe(1);
    expect(res.top[0].nickname).toBe('Oyuncu_B');
    expect(res.top[0].isMe).toBe(false);

    expect(res.top[1].rank).toBe(2);
    expect(res.top[1].nickname).toBe('Oyuncu_A');
    expect(res.top[1].isMe).toBe(true);

    expect(res.top[2].rank).toBe(3);
    expect(res.top[2].nickname).toBe('Oyuncu_C');
    expect(res.top[2].isMe).toBe(false);

    // me doğrulaması
    expect(res.me).toEqual({ rank: 2, wins: 2 });
  });

  it('4. Anti-farming kuralı: Aynı rakibe karşı haftada en fazla varsayılan 60 galibiyet yazılır', async () => {
    const ctx = createMockCtx();
    const env = createEnv();
    const lb = new Leaderboard(ctx, env);
    const baseTime = new Date('2026-10-14T12:00:00Z').getTime();

    // A, B'yi 1'den 60'a kadar yeniyor
    for (let i = 1; i <= 60; i++) {
      const res = await lb.recordMatchResult({
        matchId: `farm_${i}`,
        winnerUid: 'uid_farmer',
        winnerNickname: 'Farmer',
        loserUid: 'uid_alt',
        loserNickname: 'AltAcc',
        finishedAtMs: baseTime + i * 1000,
      });
      expect(res.capped).toBe(false);
    }

    let check = await lb.getLeaderboard('uid_farmer', baseTime + 61000);
    expect(check.me?.wins).toBe(60);

    // 61. galibiyet aynı rakibe karşı -> capped
    const res61 = await lb.recordMatchResult({
      matchId: 'farm_61',
      winnerUid: 'uid_farmer',
      winnerNickname: 'Farmer',
      loserUid: 'uid_alt',
      loserNickname: 'AltAcc',
      finishedAtMs: baseTime + 62000,
    });
    expect(res61.capped).toBe(true);

    check = await lb.getLeaderboard('uid_farmer', baseTime + 63000);
    expect(check.me?.wins).toBe(60); // Galibiyet 60'ta kalır!

    // Farklı bir rakibe karşı galibiyet -> artar
    const resDifferent = await lb.recordMatchResult({
      matchId: 'diff_1',
      winnerUid: 'uid_farmer',
      winnerNickname: 'Farmer',
      loserUid: 'uid_other',
      loserNickname: 'OtherPlayer',
      finishedAtMs: baseTime + 64000,
    });
    expect(resDifferent.capped).toBe(false);

    check = await lb.getLeaderboard('uid_farmer', baseTime + 65000);
    expect(check.me?.wins).toBe(61);
  });

  it('4b. Anti-farming kuralı: LEADERBOARD_PAIR_WIN_CAP=5 iken 5 galibiyet sayılır, 6. galibiyet sınırlandırılır', async () => {
    const ctx = createMockCtx();
    const env = createEnv({ LEADERBOARD_PAIR_WIN_CAP: '5' });
    const lb = new Leaderboard(ctx, env);
    const baseTime = new Date('2026-10-14T12:00:00Z').getTime();

    for (let i = 1; i <= 5; i++) {
      const res = await lb.recordMatchResult({
        matchId: `cap5_${i}`,
        winnerUid: 'uid_farmer',
        winnerNickname: 'Farmer',
        loserUid: 'uid_alt',
        loserNickname: 'AltAcc',
        finishedAtMs: baseTime + i * 1000,
      });
      expect(res.capped).toBe(false);
    }

    let check = await lb.getLeaderboard('uid_farmer', baseTime + 6000);
    expect(check.me?.wins).toBe(5);

    const res6 = await lb.recordMatchResult({
      matchId: 'cap5_6',
      winnerUid: 'uid_farmer',
      winnerNickname: 'Farmer',
      loserUid: 'uid_alt',
      loserNickname: 'AltAcc',
      finishedAtMs: baseTime + 7000,
    });
    expect(res6.capped).toBe(true);

    check = await lb.getLeaderboard('uid_farmer', baseTime + 8000);
    expect(check.me?.wins).toBe(5);
  });

  it('4c. Anti-farming kuralı: LEADERBOARD_PAIR_WIN_CAP=0 veya negatif iken sınır uygulanmaz (sınırsız)', async () => {
    const ctx = createMockCtx();
    const env = createEnv({ LEADERBOARD_PAIR_WIN_CAP: '0' });
    const lb = new Leaderboard(ctx, env);
    const baseTime = new Date('2026-10-14T12:00:00Z').getTime();

    for (let i = 1; i <= 25; i++) {
      const res = await lb.recordMatchResult({
        matchId: `unlimited_${i}`,
        winnerUid: 'uid_farmer',
        winnerNickname: 'Farmer',
        loserUid: 'uid_alt',
        loserNickname: 'AltAcc',
        finishedAtMs: baseTime + i * 1000,
      });
      expect(res.capped).toBe(false);
    }

    const check = await lb.getLeaderboard('uid_farmer', baseTime + 30000);
    expect(check.me?.wins).toBe(25);

    // Negatif değer testi (-1)
    const ctxNeg = createMockCtx();
    const envNeg = createEnv({ LEADERBOARD_PAIR_WIN_CAP: '-1' });
    const lbNeg = new Leaderboard(ctxNeg, envNeg);
    for (let i = 1; i <= 25; i++) {
      const res = await lbNeg.recordMatchResult({
        matchId: `unlimited_neg_${i}`,
        winnerUid: 'uid_farmer_neg',
        winnerNickname: 'FarmerNeg',
        loserUid: 'uid_alt_neg',
        loserNickname: 'AltAccNeg',
        finishedAtMs: baseTime + i * 1000,
      });
      expect(res.capped).toBe(false);
    }
    const checkNeg = await lbNeg.getLeaderboard('uid_farmer_neg', baseTime + 30000);
    expect(checkNeg.me?.wins).toBe(25);
  });

  it('4d. Anti-farming kuralı: LEADERBOARD_PAIR_WIN_CAP geçersiz ("abc", "") iken varsayılan 60 geçerlidir', async () => {
    // "abc" geçersiz string testi
    const ctxAbc = createMockCtx();
    const envAbc = createEnv({ LEADERBOARD_PAIR_WIN_CAP: 'abc' });
    const lbAbc = new Leaderboard(ctxAbc, envAbc);
    const baseTime = new Date('2026-10-14T12:00:00Z').getTime();

    for (let i = 1; i <= 60; i++) {
      const res = await lbAbc.recordMatchResult({
        matchId: `invalid_abc_${i}`,
        winnerUid: 'uid_abc',
        winnerNickname: 'AbcWinner',
        loserUid: 'uid_loser',
        loserNickname: 'Loser',
        finishedAtMs: baseTime + i * 1000,
      });
      expect(res.capped).toBe(false);
    }
    const res61Abc = await lbAbc.recordMatchResult({
      matchId: 'invalid_abc_61',
      winnerUid: 'uid_abc',
      winnerNickname: 'AbcWinner',
      loserUid: 'uid_loser',
      loserNickname: 'Loser',
      finishedAtMs: baseTime + 61000,
    });
    expect(res61Abc.capped).toBe(true);

    // "" boş string testi
    const ctxEmpty = createMockCtx();
    const envEmpty = createEnv({ LEADERBOARD_PAIR_WIN_CAP: '' });
    const lbEmpty = new Leaderboard(ctxEmpty, envEmpty);

    for (let i = 1; i <= 60; i++) {
      const res = await lbEmpty.recordMatchResult({
        matchId: `empty_${i}`,
        winnerUid: 'uid_empty',
        winnerNickname: 'EmptyWinner',
        loserUid: 'uid_loser',
        loserNickname: 'Loser',
        finishedAtMs: baseTime + i * 1000,
      });
      expect(res.capped).toBe(false);
    }
    const res61Empty = await lbEmpty.recordMatchResult({
      matchId: 'empty_61',
      winnerUid: 'uid_empty',
      winnerNickname: 'EmptyWinner',
      loserUid: 'uid_loser',
      loserNickname: 'Loser',
      finishedAtMs: baseTime + 61000,
    });
    expect(res61Empty.capped).toBe(true);
  });

  it('5. İdempotentlik: Aynı matchId ikinci kez sayılmaz', async () => {
    const ctx = createMockCtx();
    const env = createEnv();
    const lb = new Leaderboard(ctx, env);
    const nowMs = Date.now();

    const r1 = await lb.recordMatchResult({
      matchId: 'idem_match_1',
      winnerUid: 'user_1',
      winnerNickname: 'Ali',
      loserUid: 'user_2',
      loserNickname: 'Veli',
      finishedAtMs: nowMs,
    });
    expect(r1.alreadyProcessed).toBeUndefined();

    const r2 = await lb.recordMatchResult({
      matchId: 'idem_match_1',
      winnerUid: 'user_1',
      winnerNickname: 'Ali',
      loserUid: 'user_2',
      loserNickname: 'Veli',
      finishedAtMs: nowMs,
    });
    expect(r2.alreadyProcessed).toBe(true);

    const check = await lb.getLeaderboard('user_1', nowMs);
    expect(check.me?.wins).toBe(1);
  });

  it('6. updateNickname kullanıcının mevcut tablodaki adını günceller', async () => {
    const ctx = createMockCtx();
    const env = createEnv();
    const lb = new Leaderboard(ctx, env);
    const nowMs = Date.now();

    await lb.recordMatchResult({
      matchId: 'rename_m1',
      winnerUid: 'u_rename',
      winnerNickname: 'EskiAd',
      loserUid: 'u_opp',
      loserNickname: 'Rakip',
      finishedAtMs: nowMs,
    });

    let data = await lb.getLeaderboard('u_rename', nowMs);
    expect(data.top[0].nickname).toBe('EskiAd');

    await lb.updateNickname('u_rename', 'YeniHarikaAd');

    data = await lb.getLeaderboard('u_rename', nowMs);
    expect(data.top[0].nickname).toBe('YeniHarikaAd');
  });

  it('7. İlk 100 dışındaki kullanıcı için me sırası doğru hesaplanır', async () => {
    const ctx = createMockCtx();
    const env = createEnv();
    const lb = new Leaderboard(ctx, env);
    const baseTime = new Date('2026-10-14T12:00:00Z').getTime();

    // 105 farklı kullanıcıya galibiyet yazalım
    // user_1 .. user_100: 10 galibiyet
    // user_101 .. user_105: 1 galibiyet
    for (let i = 1; i <= 100; i++) {
      await lb.recordMatchResult({
        matchId: `top_${i}`,
        winnerUid: `uid_${i}`,
        winnerNickname: `Player_${i}`,
        loserUid: 'dummy_loser',
        loserNickname: 'Loser',
        finishedAtMs: baseTime + i * 10,
      });
    }

    // caller: user_103
    for (let i = 101; i <= 105; i++) {
      await lb.recordMatchResult({
        matchId: `low_${i}`,
        winnerUid: `uid_${i}`,
        winnerNickname: `Low_${i}`,
        loserUid: 'dummy_loser',
        loserNickname: 'Loser',
        finishedAtMs: baseTime + 2000 + i * 10,
      });
    }

    const res = await lb.getLeaderboard('uid_103', baseTime + 5000);
    // top uzunluğu en fazla LEADERBOARD_TOP_LIMIT (100) olmalıdır
    expect(res.top).toHaveLength(LEADERBOARD_TOP_LIMIT);
    // top listesinde uid_103 olmamalıdır
    expect(res.top.some((e) => e.nickname === 'Low_103')).toBe(false);
    // me nesnesi 103. sırada olduğunu ve 1 galibiyeti olduğunu göstermelidir
    expect(res.me).toEqual({
      rank: 103,
      wins: 1,
    });
  });

  it('8. cleanupOldData 14 günden eski processed_matches ve 8 haftadan eski week_wins temizler', async () => {
    const ctx = createMockCtx();
    const env = createEnv();
    const lb = new Leaderboard(ctx, env);
    const nowMs = new Date('2026-10-18T12:00:00Z').getTime();

    // 20 gün öncesine ait maç
    const oldTime = nowMs - 20 * 86400 * 1000;
    await lb.recordMatchResult({
      matchId: 'very_old_match',
      winnerUid: 'uid_old',
      winnerNickname: 'Oldie',
      loserUid: 'uid_old2',
      loserNickname: 'Oldie2',
      finishedAtMs: oldTime,
    });

    // 10 hafta öncesine ait hafta verisi ekleyelim
    const tenWeeksAgoTime = nowMs - 10 * 7 * 86400 * 1000;
    const oldWeek = getIstanbulWeekInfo(new Date(tenWeeksAgoTime)).weekKey;
    (ctx.storage as any).sql.exec(
      'INSERT INTO week_wins (week_key, uid, nickname, wins, losses, reached_at) VALUES (?, ?, ?, 5, 0, ?)',
      oldWeek,
      'uid_fossil',
      'Fossil',
      tenWeeksAgoTime
    );

    // Temizliği çalıştır
    lb.cleanupOldData(nowMs);

    // Eski processed_matches silinmiş olmalı
    const oldMatches = (ctx.storage as any).sql
      .exec('SELECT match_id FROM processed_matches WHERE match_id = ?', 'very_old_match')
      .toArray();
    expect(oldMatches).toHaveLength(0);

    // 10 hafta önceki week_wins silinmiş olmalı
    const fossilRows = (ctx.storage as any).sql
      .exec('SELECT uid FROM week_wins WHERE week_key = ?', oldWeek)
      .toArray();
    expect(fossilRows).toHaveLength(0);
  });

  it('9. deleteUserData kullanıcının week_wins ve pair_wins satırlarını temizler', async () => {
    const ctx = createMockCtx();
    const env = createEnv();
    const lb = new Leaderboard(ctx, env);
    const nowMs = new Date('2026-10-18T12:00:00Z').getTime();

    // Alice Bob'a karşı kazandı
    await lb.recordMatchResult({
      matchId: 'match_del_1',
      winnerUid: 'alice',
      winnerNickname: 'Alice',
      loserUid: 'bob',
      loserNickname: 'Bob',
      finishedAtMs: nowMs,
    });

    // Bob Charlie'ye karşı kazandı
    await lb.recordMatchResult({
      matchId: 'match_del_2',
      winnerUid: 'bob',
      winnerNickname: 'Bob',
      loserUid: 'charlie',
      loserNickname: 'Charlie',
      finishedAtMs: nowMs + 100,
    });

    // Bob hesabını sildi
    await lb.deleteUserData('bob');

    // Bob week_wins içinde bulunmamalı
    const bobWeekWins = (ctx.storage as any).sql
      .exec('SELECT * FROM week_wins WHERE uid = ?', 'bob')
      .toArray();
    expect(bobWeekWins).toHaveLength(0);

    // pair_wins içinde Bob winner veya loser olarak bulunmamalı
    const bobPairWins = (ctx.storage as any).sql
      .exec('SELECT * FROM pair_wins WHERE winner_uid = ? OR loser_uid = ?', 'bob', 'bob')
      .toArray();
    expect(bobPairWins).toHaveLength(0);

    // Alice'in week_wins kaydı korunmalı
    const aliceWeekWins = (ctx.storage as any).sql
      .exec('SELECT * FROM week_wins WHERE uid = ?', 'alice')
      .toArray();
    expect(aliceWeekWins).toHaveLength(1);
  });

  it('10. Silinen kullanıcıyla (deletedUids) oynayıp kazanan rakibin galibiyeti week_wins tablosuna yazılır ancak pair_wins tablosuna yazılmaz', async () => {
    const ctx = createMockCtx();
    const env = createEnv();
    const lb = new Leaderboard(ctx, env);
    const nowMs = new Date('2026-10-18T12:00:00Z').getTime();

    // Alice kazandı, ancak rakip Bob maç anında silinmiş (deletedUids: ['bob'])
    await lb.recordMatchResult({
      matchId: 'match_deleted_opponent',
      winnerUid: 'alice',
      winnerNickname: 'Alice',
      loserUid: 'bob',
      loserNickname: 'Bob',
      finishedAtMs: nowMs,
      deletedUids: ['bob'],
    });

    // Alice'in galibiyeti week_wins'e yazılmalıdır
    const aliceWins = (ctx.storage as any).sql
      .exec('SELECT wins FROM week_wins WHERE uid = ?', 'alice')
      .toArray();
    expect(aliceWins).toHaveLength(1);
    expect(aliceWins[0].wins).toBe(1);

    // Bob silindiği için week_wins'e mağlubiyet yazılmamalıdır
    const bobWins = (ctx.storage as any).sql
      .exec('SELECT * FROM week_wins WHERE uid = ?', 'bob')
      .toArray();
    expect(bobWins).toHaveLength(0);

    // pair_wins tablosuna silinen Bob'un uid'si yazılmamalıdır
    const pairRows = (ctx.storage as any).sql
      .exec('SELECT * FROM pair_wins WHERE winner_uid = ? OR loser_uid = ?', 'bob', 'bob')
      .toArray();
    expect(pairRows).toHaveLength(0);
  });

  it('11. recordMatchResult hafta geçişi sınır durumları: Pazar 23:59:59.999 eski haftaya, Pazartesi 00:00:00.000 yeni haftaya yazılır', async () => {
    const ctx = createMockCtx();
    const env = createEnv();
    const lb = new Leaderboard(ctx, env);

    // 18 Ekim 2026 Pazar 23:59:59.999 Istanbul = 20:59:59.999 UTC (2026-W42)
    const sunFinishMs = new Date('2026-10-18T20:59:59.999Z').getTime();
    // 19 Ekim 2026 Pazartesi 00:00:00.000 Istanbul = 21:00:00.000 UTC (2026-W43)
    const monFinishMs = new Date('2026-10-18T21:00:00.000Z').getTime();

    // 1) Pazar 23:59:59.999'da biten maç (gecikmeli/sonradan kaydedilse bile finishedAtMs ile eski haftaya yazılır)
    await lb.recordMatchResult({
      matchId: 'match_sun_boundary',
      winnerUid: 'uid_sun',
      winnerNickname: 'SunWinner',
      loserUid: 'uid_sun_loser',
      loserNickname: 'SunLoser',
      finishedAtMs: sunFinishMs,
    });

    // 2) Pazartesi 00:00:00.000'da biten maç (yeni haftaya yazılır)
    await lb.recordMatchResult({
      matchId: 'match_mon_boundary',
      winnerUid: 'uid_mon',
      winnerNickname: 'MonWinner',
      loserUid: 'uid_mon_loser',
      loserNickname: 'MonLoser',
      finishedAtMs: monFinishMs,
    });

    // Pazar anındaki leaderboard (2026-W42)
    const sunLeaderboard = await lb.getLeaderboard('uid_sun', sunFinishMs);
    expect(sunLeaderboard.weekKey).toBe('2026-W42');
    expect(sunLeaderboard.top).toHaveLength(1);
    expect(sunLeaderboard.top[0].nickname).toBe('SunWinner');
    expect(sunLeaderboard.top[0].isMe).toBe(true);
    expect(sunLeaderboard.me).toEqual({ rank: 1, wins: 1 });

    // Pazar tablosunda Pazartesi kazananı OLMAMALIDIR
    const monInSunWeek = await lb.getLeaderboard('uid_mon', sunFinishMs);
    expect(monInSunWeek.top.some((e) => e.nickname === 'MonWinner')).toBe(false);
    expect(monInSunWeek.me).toBeNull();

    // Pazartesi anındaki leaderboard (2026-W43)
    const monLeaderboard = await lb.getLeaderboard('uid_mon', monFinishMs);
    expect(monLeaderboard.weekKey).toBe('2026-W43');
    expect(monLeaderboard.top).toHaveLength(1);
    expect(monLeaderboard.top[0].nickname).toBe('MonWinner');
    expect(monLeaderboard.top[0].isMe).toBe(true);
    expect(monLeaderboard.me).toEqual({ rank: 1, wins: 1 });

    // Pazartesi tablosunda Pazar kazananı OLMAMALIDIR
    const sunInMonWeek = await lb.getLeaderboard('uid_sun', monFinishMs);
    expect(sunInMonWeek.top.some((e) => e.nickname === 'SunWinner')).toBe(false);
    expect(sunInMonWeek.me).toBeNull();

    // week_wins tablosundaki week_key kayıtlarını doğrudan doğrula
    const sunRows = (ctx.storage as any).sql
      .exec('SELECT week_key FROM week_wins WHERE uid = ?', 'uid_sun')
      .toArray();
    expect(sunRows).toEqual([{ week_key: '2026-W42' }]);

    const monRows = (ctx.storage as any).sql
      .exec('SELECT week_key FROM week_wins WHERE uid = ?', 'uid_mon')
      .toArray();
    expect(monRows).toEqual([{ week_key: '2026-W43' }]);
  });

  it('12. seedUsers ve clearSeedUsers: sadece seed_ ön ekli kullanıcıları ekler ve temizler, gerçek kullanıcılara dokunmaz', async () => {
    const ctx = createMockCtx();
    const env = createEnv();
    const lb = new Leaderboard(ctx, env);
    const nowMs = new Date('2026-10-14T12:00:00Z').getTime();

    // Önce gerçek bir kullanıcının maç galibiyeti olsun
    await lb.recordMatchResult({
      matchId: 'real_match_1',
      winnerUid: 'real_user_42',
      winnerNickname: 'GercekOyuncu',
      loserUid: 'real_loser_1',
      loserNickname: 'Loser',
      finishedAtMs: nowMs,
    });

    // 1) seedUsers: seed_ olmayan UID yoksayılmalı, seed_ olanlar eklenmeli
    const seedResult = await lb.seedUsers(
      [
        {
          uid: 'real_hacker_trying_seed',
          nickname: 'Hacker',
          wins: 99,
          losses: 0,
          reachedAt: nowMs,
          frame: 'classic',
        },
        {
          uid: 'seed_001',
          nickname: 'Test 001',
          wins: 40,
          losses: 1,
          reachedAt: nowMs,
          frame: 'vine',
        },
        {
          uid: 'seed_002',
          nickname: 'Test 002',
          wins: 38,
          losses: 2,
          reachedAt: nowMs,
          frame: 'sakura',
        },
      ],
      nowMs
    );

    // Yalnızca 2 adet seed_ kullanıcısı eklenmiş olmalı, real_hacker atlanmalı
    expect(seedResult.inserted).toBe(2);

    // Liderlik tablosunu çek
    const lbResult = await lb.getLeaderboard('seed_001', nowMs);
    // seed_001 (40W), seed_002 (38W), real_user_42 (1W)
    expect(lbResult.top).toHaveLength(3);
    expect(lbResult.top[0].nickname).toBe('Test 001');
    expect(lbResult.top[0].wins).toBe(40);
    expect(lbResult.top[0].frame).toBe('vine');
    expect(lbResult.top[0].isMe).toBe(true);

    expect(lbResult.top[1].nickname).toBe('Test 002');
    expect(lbResult.top[1].frame).toBe('sakura');

    expect(lbResult.top[2].nickname).toBe('GercekOyuncu');

    // 2) clearSeedUsers: Yalnızca seed_ kayıtları silinmeli, gerçek oyuncu KORUNMALI
    const clearResult = await lb.clearSeedUsers();
    expect(clearResult.deleted).toBe(2);

    const afterClear = await lb.getLeaderboard('real_user_42', nowMs);
    expect(afterClear.top).toHaveLength(1);
    expect(afterClear.top[0].nickname).toBe('GercekOyuncu');
    expect(afterClear.top[0].isMe).toBe(true);
  });
});

describe('Leaderboard - ME Optimizasyonu, DO Top Önbelleği ve Eşdeğerlik', () => {
  function createSpiedMockCtx() {
    const ctx = createMockCtx();
    const queries: string[] = [];
    const origExec = (ctx.storage as any).sql.exec;
    (ctx.storage as any).sql.exec = function (query: string, ...bindings: any[]) {
      queries.push(query.trim());
      return origExec.call(this, query, ...bindings);
    };
    return { ctx, queries };
  }

  function runLegacyReferenceQuery(
    ctx: DurableObjectState,
    weekKey: string,
    callerUid?: string
  ) {
    const sql = (ctx.storage as any).sql;
    const topRows = sql
      .exec(
        `WITH ranked AS (
          SELECT
            uid,
            nickname,
            wins,
            losses,
            reached_at,
            frame,
            avatar_id,
            photo_url,
            ROW_NUMBER() OVER (
              ORDER BY wins DESC, losses ASC, reached_at ASC, uid ASC
            ) as rank
          FROM week_wins
          WHERE week_key = ? AND wins > 0 AND nickname IS NOT NULL AND TRIM(nickname) != ''
        )
        SELECT rank, uid, nickname, wins, frame, avatar_id, photo_url FROM ranked ORDER BY rank ASC LIMIT ${LEADERBOARD_TOP_LIMIT}`,
        weekKey
      )
      .toArray() as Array<{
      rank: number;
      uid: string;
      nickname: string;
      wins: number;
      frame: string | null;
      avatar_id: string | null;
      photo_url: string | null;
    }>;

    const top = topRows.map((r) => ({
      rank: Number(r.rank),
      uid: String(r.uid),
      nickname: r.nickname,
      wins: Number(r.wins),
      isMe: callerUid ? r.uid === callerUid : false,
      frame: r.frame || 'classic',
      avatarId: r.avatar_id || 'm1',
      photoUrl: r.photo_url || null,
    }));

    let me: { rank: number; wins: number } | null = null;
    if (callerUid && callerUid.trim().length > 0) {
      const meRows = sql
        .exec(
          `WITH ranked AS (
            SELECT
              uid,
              wins,
              losses,
              reached_at,
              ROW_NUMBER() OVER (
                ORDER BY wins DESC, losses ASC, reached_at ASC, uid ASC
              ) as rank
            FROM week_wins
            WHERE week_key = ? AND wins > 0 AND nickname IS NOT NULL AND TRIM(nickname) != ''
          )
          SELECT rank, wins FROM ranked WHERE uid = ? LIMIT 1`,
          weekKey,
          callerUid.trim()
        )
        .toArray() as Array<{ rank: number; wins: number }>;

      if (meRows.length > 0) {
        me = {
          rank: Number(meRows[0].rank),
          wins: Number(meRows[0].wins),
        };
      }
    }

    return { top, me };
  }

  it('1. Eşdeğerlik: beraberlikler (wins/losses/reached_at/uid), wins=0, boş takma ad ve çoklu haftada eski sorgu ile birebir aynı sonuç döner', async () => {
    const ctx = createMockCtx();
    const env = createEnv();
    const lb = new Leaderboard(ctx, env);
    const week1Ms = new Date('2026-10-14T12:00:00Z').getTime();
    const week2Ms = new Date('2026-10-21T12:00:00Z').getTime();

    // Şema oluşsun
    await lb.getLeaderboard(undefined, week1Ms);

    const sql = (ctx.storage as any).sql;
    const week1Key = getIstanbulWeekInfo(new Date(week1Ms)).weekKey;
    const week2Key = getIstanbulWeekInfo(new Date(week2Ms)).weekKey;

    // 105 uygun oyuncu + wins=0 + boş/whitespace nickname + 2. hafta oyuncuları
    for (let i = 1; i <= 105; i++) {
      const uid = `u_${String(i).padStart(3, '0')}`;
      // Çeşitli eşitlik grupları oluştur
      let wins = 20;
      let losses = 5;
      let reachedAt = week1Ms + i * 100;

      if (i <= 5) {
        wins = 50;
        losses = i % 2; // 0 ve 1 beraberlikleri
        reachedAt = week1Ms + (i <= 3 ? 1000 : 2000); // Aynı wins+losses+reached_at -> uid ayrımı
      } else if (i <= 15) {
        wins = 40;
        losses = 2;
        reachedAt = week1Ms + 5000; // Tamamı uid ASC ile ayrışır
      } else {
        wins = Math.max(1, 35 - Math.floor(i / 4));
        losses = i % 4;
      }

      sql.exec(
        `INSERT INTO week_wins (week_key, uid, nickname, wins, losses, reached_at, frame)
         VALUES (?, ?, ?, ?, ?, ?, ?)`,
        week1Key,
        uid,
        `Player_${i}`,
        wins,
        losses,
        reachedAt,
        i % 2 === 0 ? 'sakura' : 'classic'
      );
    }

    // Uygun olmayan kayıtlar
    sql.exec(
      `INSERT INTO week_wins (week_key, uid, nickname, wins, losses, reached_at, frame)
       VALUES (?, 'zero_wins', 'ZeroPlayer', 0, 5, ?, 'classic')`,
      week1Key,
      week1Ms
    );
    sql.exec(
      `INSERT INTO week_wins (week_key, uid, nickname, wins, losses, reached_at, frame)
       VALUES (?, 'blank_nick', '   ', 99, 0, ?, 'classic')`,
      week1Key,
      week1Ms
    );
    sql.exec(
      `INSERT INTO week_wins (week_key, uid, nickname, wins, losses, reached_at, frame)
       VALUES (?, 'null_nick', NULL, 99, 0, ?, 'classic')`,
      week1Key,
      week1Ms
    );

    // 2. hafta kaydı
    sql.exec(
      `INSERT INTO week_wins (week_key, uid, nickname, wins, losses, reached_at, frame)
       VALUES (?, 'w2_user', 'Week2Player', 10, 0, ?, 'vine')`,
      week2Key,
      week2Ms
    );

    const callersToCheck = [
      undefined,
      'u_001',
      'u_004',
      'u_010',
      'u_100',
      'u_101',
      'u_105',
      'zero_wins',
      'blank_nick',
      'null_nick',
      'non_existent',
    ];

    for (let idx = 0; idx < callersToCheck.length; idx++) {
      const caller = callersToCheck[idx];
      // Her kontrolü önbellek dışından taze okumayla da doğrulamak için TTL aşımıyla çağır
      const t = week1Ms + (idx + 1) * (LEADERBOARD_TOP_CACHE_TTL_MS + 1000);
      const actual = await lb.getLeaderboard(caller, t);
      const expected = runLegacyReferenceQuery(ctx, week1Key, caller);

      expect(actual.weekKey).toBe(week1Key);
      expect(actual.top).toEqual(expected.top);
      expect(actual.me).toEqual(expected.me);
    }

    // 2. hafta kontrolü
    const actualW2 = await lb.getLeaderboard('w2_user', week2Ms);
    const expectedW2 = runLegacyReferenceQuery(ctx, week2Key, 'w2_user');
    expect(actualW2.weekKey).toBe(week2Key);
    expect(actualW2.top).toEqual(expectedW2.top);
    expect(actualW2.me).toEqual(expectedW2.me);
  });

  it('2. ME sorgusu: top içindeki kullanıcı için ikinci SQL çalışmaz, top dışı için doğru sıra döner, uygunsuz kullanıcıda me null olur', async () => {
    const { ctx, queries } = createSpiedMockCtx();
    const env = createEnv();
    const lb = new Leaderboard(ctx, env);
    const nowMs = new Date('2026-10-14T12:00:00Z').getTime();

    const entries = Array.from({ length: 105 }, (_, i) => ({
      uid: `seed_${String(i + 1).padStart(3, '0')}`,
      nickname: `Test ${i + 1}`,
      wins: 200 - i,
      losses: 0,
      reachedAt: nowMs + i,
      frame: 'classic',
    }));
    await lb.seedUsers(entries, nowMs);

    // İlk 100 içinde (seed_005 -> rank 5): cache miss olduğu için sadece 1 adet top sorgusu çalışmalı, me sorgusu çalışmamalı
    queries.length = 0;
    const resInTop = await lb.getLeaderboard('seed_005', nowMs);
    expect(resInTop.me).toEqual({ rank: 5, wins: 196 });
    expect(queries).toHaveLength(1);
    expect(queries[0]).toContain('ROW_NUMBER()');

    // Aynı kullanıcı tekrar çağrıldığında (cache hit): 0 SQL sorgusu
    queries.length = 0;
    const resInTopCached = await lb.getLeaderboard('seed_005', nowMs + 1000);
    expect(resInTopCached.me).toEqual({ rank: 5, wins: 196 });
    expect(queries).toHaveLength(0);

    // Top dışında (seed_103 -> rank 103): top cache hit olur, sadece PK + COUNT(*) çalışır (ROW_NUMBER çalışmaz)
    queries.length = 0;
    const resOutTop = await lb.getLeaderboard('seed_103', nowMs + 2000);
    expect(resOutTop.me).toEqual({ rank: 103, wins: 98 });
    expect(queries).toHaveLength(2);
    expect(queries[0]).toContain('SELECT wins, losses, reached_at, nickname FROM week_wins');
    expect(queries[1]).toContain('SELECT COUNT(*) as aheadCount');

    // Olmayan kullanıcı: top cache hit + sadece PK sorgusu (COUNT çalışmaz)
    queries.length = 0;
    const resMissing = await lb.getLeaderboard('missing_user', nowMs + 3000);
    expect(resMissing.me).toBeNull();
    expect(queries).toHaveLength(1);
  });

  it('3. Önbellek: TTL, hafta değişimi, isMe ayrımı ve tüm yazma metotlarında geçersiz kılma', async () => {
    const { ctx, queries } = createSpiedMockCtx();
    const env = createEnv();
    const lb = new Leaderboard(ctx, env);
    const nowMs = new Date('2026-10-14T12:00:00Z').getTime();

    await lb.recordMatchResult({
      matchId: 'm1',
      winnerUid: 'alice',
      winnerNickname: 'Alice',
      loserUid: 'bob',
      loserNickname: 'Bob',
      finishedAtMs: nowMs,
      winnerFrame: 'classic',
    });

    // 1. çağrı (cache miss -> 1 SQL)
    queries.length = 0;
    const r1 = await lb.getLeaderboard('alice', nowMs);
    expect(queries).toHaveLength(1);
    expect(r1.top[0].isMe).toBe(true);
    expect(r1.me).toEqual({ rank: 1, wins: 1 });

    // 2. çağrı farklı kullanıcı ile (cache hit -> 0 top SQL, isMe doğru ayrılır)
    queries.length = 0;
    const r2 = await lb.getLeaderboard('bob', nowMs + 5000);
    // bob top'ta olmadığı için (0 win) sadece PK sorgusu çalışır, top sorgusu çalışmaz
    expect(queries.some((q) => q.includes('ROW_NUMBER()'))).toBe(false);
    expect(r2.top[0].isMe).toBe(false);
    expect(r2.me).toBeNull();

    // Başka bir top-100 kullanıcısı eklemeden önce bob'a maç kazandır -> recordMatchResult cache'i sıfırlar
    await lb.recordMatchResult({
      matchId: 'm2',
      winnerUid: 'bob',
      winnerNickname: 'Bob',
      loserUid: 'alice',
      loserNickname: 'Alice',
      finishedAtMs: nowMs + 6000,
    });
    queries.length = 0;
    const rAfterMatch = await lb.getLeaderboard('bob', nowMs + 7000);
    expect(queries.some((q) => q.includes('ROW_NUMBER()'))).toBe(true);
    expect(rAfterMatch.top).toHaveLength(2);
    expect(rAfterMatch.top.find((e) => e.uid === 'bob')?.isMe).toBe(true);
    expect(rAfterMatch.top.find((e) => e.uid === 'alice')?.isMe).toBe(false);

    // updateNickname -> cache'i sıfırlar
    await lb.updateNickname('bob', 'Bobby');
    const rAfterNick = await lb.getLeaderboard('bob', nowMs + 8000);
    expect(rAfterNick.top.find((e) => e.uid === 'bob')?.nickname).toBe('Bobby');

    // updateFrame -> cache'i sıfırlar
    await lb.updateFrame('bob', 'sakura');
    const rAfterFrame = await lb.getLeaderboard('bob', nowMs + 9000);
    expect(rAfterFrame.top.find((e) => e.uid === 'bob')?.frame).toBe('sakura');

    // deleteUserData -> cache'i sıfırlar
    await lb.deleteUserData('bob');
    const rAfterDelete = await lb.getLeaderboard('alice', nowMs + 10000);
    expect(rAfterDelete.top).toHaveLength(1);
    expect(rAfterDelete.top[0].uid).toBe('alice');

    // TTL dolunca (30 sn) yeniden SQL çalışır
    queries.length = 0;
    await lb.getLeaderboard('alice', nowMs + 10000 + LEADERBOARD_TOP_CACHE_TTL_MS - 1);
    expect(queries).toHaveLength(0);

    queries.length = 0;
    await lb.getLeaderboard('alice', nowMs + 10000 + LEADERBOARD_TOP_CACHE_TTL_MS);
    expect(queries).toHaveLength(1);

    // Hafta değişince eski hafta önbelleği kullanılmaz (top sorgusu + alice top'ta olmadığı için PK sorgusu)
    const nextWeekMs = nowMs + 7 * 86400 * 1000;
    queries.length = 0;
    const rNextWeek = await lb.getLeaderboard('alice', nextWeekMs);
    expect(queries).toHaveLength(2);
    expect(queries[0]).toContain('ROW_NUMBER()');
    expect(rNextWeek.weekKey).not.toBe(rAfterDelete.weekKey);
    expect(rNextWeek.top).toEqual([]);
  });
});

