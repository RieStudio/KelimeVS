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
import { ReportStore } from '../src/reportStore';

function createMockCtx() {
  const db = new DatabaseSync(':memory:');
  let alarmTime: number | null = null;
  const sql = {
    exec<T extends Record<string, any>>(query: string, ...bindings: any[]) {
      const trimmed = query.trim();
      const upper = trimmed.toUpperCase();
      if (upper.startsWith('SELECT') || upper.startsWith('PRAGMA')) {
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
    db,
    ctx: {
      storage: {
        sql,
        transactionSync<T>(fn: () => T): T {
          return fn();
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
      },
    } as unknown as DurableObjectState,
  };
}

function createEnv(overrides?: Partial<Env>) {
  const profilesMap = new Map<string, UserProfile>();
  const rsMock = createMockCtx();
  let reportStoreInstance: ReportStore | null = null;

  const userProfileNamespace = {
    idFromName(name: string) {
      return { toString: () => `id_${name}` };
    },
    get(id: { toString: () => string }) {
      const key = id.toString();
      if (!profilesMap.has(key)) {
        profilesMap.set(key, new UserProfile(createMockCtx().ctx, fullEnv));
      }
      return profilesMap.get(key)!;
    },
  } as unknown as DurableObjectNamespace<UserProfile>;

  const reportStoreNamespace = {
    idFromName(name: string) {
      return { toString: () => `id_${name}` };
    },
    get(_id: any) {
      if (!reportStoreInstance) {
        reportStoreInstance = new ReportStore(rsMock.ctx, fullEnv);
      }
      return reportStoreInstance;
    },
  } as unknown as DurableObjectNamespace<ReportStore>;

  const fullEnv = {
    ALLOW_DEV_AUTH: 'true',
    ADMIN_TOKEN: 'secret_admin_token',
    MAX_OBJECTIONS_PER_DAY: '20',
    USER_PROFILE: userProfileNamespace,
    REPORT_STORE: reportStoreNamespace,
    ...overrides,
  } as unknown as Env;

  return {
    env: fullEnv,
    reportStoreDb: rsMock.db,
    getReportStore: () => {
      if (!reportStoreInstance) {
        reportStoreInstance = new ReportStore(rsMock.ctx, fullEnv);
      }
      return reportStoreInstance;
    },
  };
}

function postObjection(
  env: Env,
  body: unknown,
  uid = 'user_alpha'
): Promise<Response> {
  const req = new Request('https://api.example.com/objections', {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      Authorization: `Bearer dev:${uid}`,
    },
    body: typeof body === 'string' ? body : JSON.stringify(body),
  });
  return worker.fetch(req, env);
}

function getAdminObjections(
  env: Env,
  query = '',
  token = 'secret_admin_token'
): Promise<Response> {
  const headers: Record<string, string> = {};
  if (token) {
    headers.Authorization = `Bearer ${token}`;
  }
  const req = new Request(`https://api.example.com/admin/objections${query}`, {
    method: 'GET',
    headers,
  });
  return worker.fetch(req, env);
}

describe('Objections API & ReportStore Aggregation', () => {
  it('1. Geçerli/geçersiz gövde ve yetki doğrulaması', async () => {
    const { env } = createEnv();

    // Auth eksik -> 401
    const noAuth = await worker.fetch(
      new Request('https://api.example.com/objections', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          questionId: 'q1',
          word: 'Elma',
          type: 'should_accept',
        }),
      }),
      env
    );
    expect(noAuth.status).toBe(401);

    // Geçersiz JSON -> 400
    const badJson = await postObjection(env, '{bad');
    expect(badJson.status).toBe(400);

    // Geçersiz type -> 400
    const badType = await postObjection(env, {
      questionId: 'q1',
      word: 'Elma',
      type: 'invalid_type',
    });
    expect(badType.status).toBe(400);

    // Boş / yalnızca sembol word (normalize sonrası boş) -> 400
    const symbolWord = await postObjection(env, {
      questionId: 'q1',
      word: '!!! ---',
      type: 'suggestion',
    });
    expect(symbolWord.status).toBe(400);

    // 40 karakter aşımı -> 400
    const longWord = await postObjection(env, {
      questionId: 'q1',
      word: 'a'.repeat(41),
      type: 'suggestion',
    });
    expect(longWord.status).toBe(400);

    // Boş questionId -> 400
    const emptyQ = await postObjection(env, {
      questionId: '   ',
      word: 'Elma',
      type: 'typo_in_answer',
    });
    expect(emptyQ.status).toBe(400);

    // Geçerli gövde -> 200
    const valid = await postObjection(env, {
      questionId: 'q1',
      word: 'Elma',
      type: 'should_accept',
    });
    expect(valid.status).toBe(200);
    const json = (await valid.json()) as { ok: boolean; duplicate: boolean };
    expect(json).toEqual({ ok: true, duplicate: false });
  });

  it('2. Normalizasyonla sayaç birleşmesi ve en sık görülen displayWord seçimi', async () => {
    const { env } = createEnv();

    // 3 farklı kullanıcı aynı kelimenin farklı büyük/küçük/aksan varyantlarını gönderir
    await postObjection(
      env,
      { questionId: 'q_cities', word: 'istanbul', type: 'should_accept' },
      'u1'
    );
    await postObjection(
      env,
      { questionId: 'q_cities', word: 'İstanbul', type: 'should_accept' },
      'u2'
    );
    await postObjection(
      env,
      { questionId: 'q_cities', word: '  İstanbul  ', type: 'should_accept' },
      'u3'
    );

    const adminRes = await getAdminObjections(env);
    expect(adminRes.status).toBe(200);
    const data = (await adminRes.json()) as any;

    expect(data.totalQuestions).toBe(1);
    expect(data.totalRecords).toBe(1);
    expect(data.questions[0].questionId).toBe('q_cities');
    expect(data.questions[0].totalCount).toBe(3);
    expect(data.questions[0].items[0].normalizedWord).toBe('istanbul');
    // 'İstanbul' 2 kez, 'istanbul' 1 kez görüldüğü için displayWord 'İstanbul' olmalı
    expect(data.questions[0].items[0].word).toBe('İstanbul');
    expect(data.questions[0].items[0].count).toBe(3);
  });

  it('3. Tür bazlı sayaç ve GET /admin/objections sıralama + auth koruması', async () => {
    const { env } = createEnv();

    // Admin auth yok / yanlış -> 401
    expect((await getAdminObjections(env, '', '')).status).toBe(401);
    expect((await getAdminObjections(env, '', 'wrong_token')).status).toBe(401);

    // q_high: toplam 3 (2 should_accept, 1 typo_in_answer)
    await postObjection(
      env,
      { questionId: 'q_high', word: 'Ankara', type: 'should_accept' },
      'u1'
    );
    await postObjection(
      env,
      { questionId: 'q_high', word: 'Ankara', type: 'should_accept' },
      'u2'
    );
    await postObjection(
      env,
      { questionId: 'q_high', word: 'Ankra', type: 'typo_in_answer' },
      'u1'
    );

    // q_low: toplam 1 (1 suggestion)
    await postObjection(
      env,
      { questionId: 'q_low', word: 'İzmir', type: 'suggestion' },
      'u1'
    );

    const res = await getAdminObjections(env);
    expect(res.status).toBe(200);
    const data = (await res.json()) as any;

    expect(data.totalQuestions).toBe(2);
    expect(data.questions[0].questionId).toBe('q_high');
    expect(data.questions[0].totalCount).toBe(3);
    expect(data.questions[0].byType).toEqual({
      typo_in_answer: 1,
      should_accept: 2,
      suggestion: 0,
    });
    expect(data.questions[1].questionId).toBe('q_low');
    expect(data.questions[1].byType).toEqual({
      typo_in_answer: 0,
      should_accept: 0,
      suggestion: 1,
    });
  });

  it('4. Günlük limit aşılınca 429 döner', async () => {
    const { env } = createEnv({ MAX_OBJECTIONS_PER_DAY: '2' });

    const r1 = await postObjection(
      env,
      { questionId: 'q1', word: 'Bir', type: 'suggestion' },
      'limited_user'
    );
    const r2 = await postObjection(
      env,
      { questionId: 'q1', word: 'İki', type: 'suggestion' },
      'limited_user'
    );
    const r3 = await postObjection(
      env,
      { questionId: 'q1', word: 'Üç', type: 'suggestion' },
      'limited_user'
    );

    expect(r1.status).toBe(200);
    expect(r2.status).toBe(200);
    expect(r3.status).toBe(429);
    const body3 = (await r3.json()) as { error: string };
    expect(body3.error).toBe('daily_limit_exceeded');
  });

  it('5. Aynı kullanıcının aynı (questionId, normalizedWord, type) tekrarı sayaca yansımaz', async () => {
    const { env } = createEnv();

    const first = await postObjection(
      env,
      { questionId: 'q_dup', word: 'Çilek', type: 'should_accept' },
      'same_user'
    );
    const second = await postObjection(
      env,
      { questionId: 'q_dup', word: 'cilek', type: 'should_accept' },
      'same_user'
    );

    expect(first.status).toBe(200);
    expect(second.status).toBe(200);
    expect(await first.json()).toEqual({ ok: true, duplicate: false });
    expect(await second.json()).toEqual({ ok: true, duplicate: true });

    const adminRes = await getAdminObjections(env);
    const data = (await adminRes.json()) as any;
    expect(data.questions[0].totalCount).toBe(1);
    expect(data.questions[0].items[0].count).toBe(1);
  });

  it('6. Kalıcı itiraz deposunda (objections) uid sütunu ve değeri bulunmaz', async () => {
    const secretUid = 'uid_must_never_be_persisted_987654';
    const { env, reportStoreDb } = createEnv();

    await postObjection(
      env,
      { questionId: 'q_privacy', word: 'Muz', type: 'suggestion' },
      secretUid
    );

    // Tablo şemasında uid/match_id/round/attempt sütunu olmamalı
    const objCols = reportStoreDb
      .prepare('PRAGMA table_info(objections)')
      .all()
      .map((c: any) => String(c.name));
    expect(objCols).toEqual([
      'question_id',
      'normalized_word',
      'type',
      'count',
      'display_word',
      'first_at_ms',
      'last_at_ms',
    ]);

    const varCols = reportStoreDb
      .prepare('PRAGMA table_info(objection_display_variants)')
      .all()
      .map((c: any) => String(c.name));
    expect(varCols).not.toContain('uid');
    expect(varCols).not.toContain('reporter_uid');
    expect(varCols).not.toContain('match_id');

    // Satırlarda uid dizesi geçmemeli
    const allObjRows = reportStoreDb.prepare('SELECT * FROM objections').all();
    const allVarRows = reportStoreDb
      .prepare('SELECT * FROM objection_display_variants')
      .all();
    expect(JSON.stringify(allObjRows)).not.toContain(secretUid);
    expect(JSON.stringify(allVarRows)).not.toContain(secretUid);
  });

  it('7. Budama: 90 gün TTL ve kayıt üst sınırı (maxRecords) çalışır', async () => {
    const { getReportStore } = createEnv();
    const store = getReportStore();

    const dayMs = 24 * 60 * 60 * 1000;
    const baseNow = 1_750_000_000_000;

    // 100 gün önce eklenmiş kayıt (TTL aşmış)
    await store.recordObjection({
      questionId: 'q_old',
      normalizedWord: 'eski',
      displayWord: 'Eski',
      type: 'suggestion',
      nowMs: baseNow - 100 * dayMs,
      ttlDays: 90,
      maxRecords: 100,
    });

    // Güncel 3 kayıt
    await store.recordObjection({
      questionId: 'q_new',
      normalizedWord: 'bir',
      displayWord: 'Bir',
      type: 'suggestion',
      nowMs: baseNow - 3_000,
      ttlDays: 90,
      maxRecords: 100,
    });
    await store.recordObjection({
      questionId: 'q_new',
      normalizedWord: 'iki',
      displayWord: 'İki',
      type: 'suggestion',
      nowMs: baseNow - 2_000,
      ttlDays: 90,
      maxRecords: 100,
    });
    await store.recordObjection({
      questionId: 'q_new',
      normalizedWord: 'uc',
      displayWord: 'Üç',
      type: 'suggestion',
      nowMs: baseNow - 1_000,
      ttlDays: 90,
      maxRecords: 100,
    });

    // Önce TTL budaması ile q_old silinmiş olmalı
    const afterTtl = await store.getObjectionsAdmin();
    expect(afterTtl.totalRecords).toBe(3);
    expect(afterTtl.questions.some((q) => q.questionId === 'q_old')).toBe(false);

    // Şimdi maxRecords = 2 ile budama yap -> en eski ('bir') silinmeli
    const pruneRes = await store.pruneExpiredObjections(baseNow, 90, 2);
    expect(pruneRes.deletedByCap).toBe(1);

    const afterCap = await store.getObjectionsAdmin();
    expect(afterCap.totalRecords).toBe(2);
    const remainingWords = afterCap.questions[0].items.map(
      (i) => i.normalizedWord
    );
    expect(remainingWords).not.toContain('bir');
    expect(remainingWords).toContain('iki');
    expect(remainingWords).toContain('uc');
  });
});
