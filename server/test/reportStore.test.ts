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
  MAX_REPORT_DETAILS_LENGTH,
  ReportStore,
  sanitizeReportDetails,
} from '../src/reportStore';
import type { Env } from '../src/index';

function createMockCtx(existingDb?: DatabaseSync) {
  const db = existingDb ?? new DatabaseSync(':memory:');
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
    db,
  } as unknown as DurableObjectState & { db: DatabaseSync };
}

describe('ReportStore Durable Object Tests', () => {
  const mockEnv = {
    MAX_REPORTS_PER_DAY: '3',
  } as unknown as Env;

  it('1. Bildirim başarıyla kaydedilir ve listelenir', async () => {
    const ctx = createMockCtx();
    const store = new ReportStore(ctx, mockEnv);

    const res = await store.addReport({
      reporterUid: 'user_1',
      reportedUid: 'user_2',
      matchId: 'match_100',
      reason: 'inappropriate_nickname',
      reportedNickname: 'KotuOyuncu',
      answers: ['kufur1', 'kufur2'],
    });

    expect(res.ok).toBe(true);

    const list = await store.getReports();
    expect(list.total).toBe(1);
    expect(list.reports[0].reportedNickname).toBe('KotuOyuncu');
    expect(list.reports[0].answers).toEqual(['kufur1', 'kufur2']);
    expect(list.reports[0].reason).toBe('inappropriate_nickname');
  });

  it('2. Aynı maç için mükerrer bildirim engellenir (already_reported)', async () => {
    const ctx = createMockCtx();
    const store = new ReportStore(ctx, mockEnv);

    await store.addReport({
      reporterUid: 'user_1',
      reportedUid: 'user_2',
      matchId: 'match_100',
      reason: 'cheating',
      reportedNickname: 'Hileci',
      answers: [],
    });

    const res2 = await store.addReport({
      reporterUid: 'user_1',
      reportedUid: 'user_2',
      matchId: 'match_100',
      reason: 'other',
      reportedNickname: 'Hileci',
      answers: [],
    });

    expect(res2.ok).toBe(false);
    if (!res2.ok) {
      expect(res2.error).toBe('already_reported');
    }
  });

  it('3. Günlük bildirim üst sınırı aşılınca daily_limit_exceeded döner', async () => {
    const ctx = createMockCtx();
    const store = new ReportStore(ctx, mockEnv); // Limit 3

    for (let i = 1; i <= 3; i++) {
      const res = await store.addReport({
        reporterUid: 'user_spammer',
        reportedUid: `user_target_${i}`,
        matchId: `match_${i}`,
        reason: 'other',
        reportedNickname: 'Hedef',
        answers: [],
      });
      expect(res.ok).toBe(true);
    }

    // 4. bildirim reddedilmeli
    const res4 = await store.addReport({
      reporterUid: 'user_spammer',
      reportedUid: 'user_target_4',
      matchId: 'match_4',
      reason: 'other',
      reportedNickname: 'Hedef',
      answers: [],
    });

    expect(res4.ok).toBe(false);
    if (!res4.ok) {
      expect(res4.error).toBe('daily_limit_exceeded');
    }
  });

  it('4. Özet raporu en çok bildirilen oyuncuları doğru gruplar', async () => {
    const ctx = createMockCtx();
    const store = new ReportStore(ctx, { MAX_REPORTS_PER_DAY: '50' } as unknown as Env);

    // user_bad 2 kez bildirilsin
    await store.addReport({
      reporterUid: 'u1',
      reportedUid: 'user_bad',
      matchId: 'm1',
      reason: 'cheating',
      reportedNickname: 'BadGuy',
      answers: [],
    });
    await store.addReport({
      reporterUid: 'u2',
      reportedUid: 'user_bad',
      matchId: 'm2',
      reason: 'cheating',
      reportedNickname: 'BadGuy',
      answers: [],
    });

    // user_mild 1 kez bildirilsin
    await store.addReport({
      reporterUid: 'u3',
      reportedUid: 'user_mild',
      matchId: 'm3',
      reason: 'other',
      reportedNickname: 'MildGuy',
      answers: [],
    });

    const summary = await store.getSummary();
    expect(summary.length).toBe(2);
    expect(summary[0].reportedUid).toBe('user_bad');
    expect(summary[0].reportCount).toBe(2);
    expect(summary[1].reportedUid).toBe('user_mild');
    expect(summary[1].reportCount).toBe(1);
  });

  it('5. 90 günden eski bildirimler alarm ile otomatik silinir ve sonraki alarm yeniden kurulur', async () => {
    const ctx = createMockCtx();
    const store = new ReportStore(ctx, mockEnv);

    // Tablo şemasının hazır olması için
    await store.getReports();

    const nowMs = Date.now();
    const oneDayMs = 24 * 60 * 60 * 1000;
    const ninetyOneDaysAgo = nowMs - 91 * oneDayMs;
    const eightyNineDaysAgo = nowMs - 89 * oneDayMs;

    ctx.storage.sql.exec(
      `INSERT INTO reports (
        id, reporter_uid, reported_uid, match_id, reason, reported_nickname, answers_json, created_at
      ) VALUES (?, ?, ?, ?, ?, ?, ?, ?)`,
      'report_91_days_old',
      'reporter_1',
      'target_1',
      'match_91',
      'cheating',
      'EskiOyuncu',
      '[]',
      ninetyOneDaysAgo
    );

    ctx.storage.sql.exec(
      `INSERT INTO reports (
        id, reporter_uid, reported_uid, match_id, reason, reported_nickname, answers_json, created_at
      ) VALUES (?, ?, ?, ?, ?, ?, ?, ?)`,
      'report_89_days_old',
      'reporter_2',
      'target_2',
      'match_89',
      'cheating',
      'YeniOyuncu',
      '[]',
      eightyNineDaysAgo
    );

    const initialList = await store.getReports();
    expect(initialList.total).toBe(2);

    await store.alarm();

    // 91 günlük silinmiş, 89 günlük kalmış olmalı
    const afterList = await store.getReports();
    expect(afterList.total).toBe(1);
    expect(afterList.reports[0].id).toBe('report_89_days_old');

    // Bir sonraki alarm yeniden kurulmuş olmalı
    const nextAlarm = await ctx.storage.getAlarm();
    expect(nextAlarm).not.toBeNull();
    expect(nextAlarm).toBeGreaterThanOrEqual(nowMs + 24 * 60 * 60 * 1000);
  });

  it('6. sanitizeReportDetails: tip, boşluk, uzunluk (300/301, emoji), kontrol/bidi ve satır sonu kuralları', () => {
    expect(MAX_REPORT_DETAILS_LENGTH).toBe(300);

    // Eksik, null, boş veya yalnız boşluk -> null
    expect(sanitizeReportDetails(undefined)).toEqual({ ok: true, value: null });
    expect(sanitizeReportDetails(null)).toEqual({ ok: true, value: null });
    expect(sanitizeReportDetails('')).toEqual({ ok: true, value: null });
    expect(sanitizeReportDetails('   \n\t\r\n  ')).toEqual({ ok: true, value: null });

    // String dışı tipler -> invalid_details
    for (const bad of [123, true, false, {}, ['a']]) {
      expect(sanitizeReportDetails(bad)).toEqual({ ok: false, error: 'invalid_details' });
    }

    // Kontrol ve bidi karakterleri silinir; yalnız bunlardan oluşuyorsa null
    expect(sanitizeReportDetails('\u0000\u0007\u000B\u000C\u001F\u007F\u202E\u2066')).toEqual({
      ok: true,
      value: null,
    });
    expect(
      sanitizeReportDetails('  Merhaba\u0000\u202E dünya\r\n\r\n\r\n\r\nikinci\rsatır\u007F\u2069  ')
    ).toEqual({
      ok: true,
      value: 'Merhaba dünya\n\nikinci\nsatır',
    });

    // 300 karakter geçerli, 301 geçersiz
    const exactly300 = 'a'.repeat(300);
    expect(sanitizeReportDetails(exactly300)).toEqual({ ok: true, value: exactly300 });
    expect(sanitizeReportDetails('a'.repeat(301))).toEqual({
      ok: false,
      error: 'invalid_details',
    });

    // Çok baytlı / surrogate pair emoji sayımı (Array.from ile 300 karakter, UTF-16 length = 600)
    const emojis300 = '😀'.repeat(300);
    expect(emojis300.length).toBe(600);
    expect(sanitizeReportDetails(emojis300)).toEqual({ ok: true, value: emojis300 });

    const emojis301 = '😀'.repeat(301);
    expect(sanitizeReportDetails(emojis301)).toEqual({
      ok: false,
      error: 'invalid_details',
    });
  });

  it('7. ALTER TABLE migrasyonu: details sütunu olmayan eski tabloda sütun eklenir, eski satırlar null döner ve soğuk başlangıç idempotenttir', async () => {
    const legacyDb = new DatabaseSync(':memory:');
    legacyDb.exec(`
      CREATE TABLE reports (
        id TEXT PRIMARY KEY,
        reporter_uid TEXT NOT NULL,
        reported_uid TEXT NOT NULL,
        match_id TEXT NOT NULL,
        reason TEXT NOT NULL,
        reported_nickname TEXT NOT NULL,
        answers_json TEXT NOT NULL,
        created_at INTEGER NOT NULL,
        UNIQUE(reporter_uid, match_id)
      );
    `);
    legacyDb
      .prepare(
        `INSERT INTO reports (
          id, reporter_uid, reported_uid, match_id, reason, reported_nickname, answers_json, created_at
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?)`
      )
      .run(
        'legacy_rep_1',
        'u_old_reporter',
        'u_old_target',
        'profile_u_old_target',
        'other',
        'EskiHedef',
        '[]',
        Date.now() - 1000
      );

    // 1. soğuk başlangıç: sütun eklenmeli ve eski satır details: null dönmeli
    const ctx1 = createMockCtx(legacyDb);
    const store1 = new ReportStore(ctx1, mockEnv);
    const list1 = await store1.getReports();
    expect(list1.total).toBe(1);
    expect(list1.reports[0].id).toBe('legacy_rep_1');
    expect(list1.reports[0].details).toBeNull();

    // 2. soğuk başlangıç (yeni ReportStore örneği, aynı DB): hata vermemeli
    const ctx2 = createMockCtx(legacyDb);
    const store2 = new ReportStore(ctx2, mockEnv);
    const addRes = await store2.addReport({
      reporterUid: 'u_new_reporter',
      reportedUid: 'u_old_target',
      matchId: 'profile_u_old_target',
      reason: 'other',
      reportedNickname: 'EskiHedef',
      answers: [],
      details: 'Yeni açıklama',
    });
    expect(addRes.ok).toBe(true);

    const list2 = await store2.getReports({ reportedUid: 'u_old_target' });
    expect(list2.total).toBe(2);
    const newRow = list2.reports.find((r) => r.reporterUid === 'u_new_reporter');
    const oldRow = list2.reports.find((r) => r.id === 'legacy_rep_1');
    expect(newRow?.details).toBe('Yeni açıklama');
    expect(oldRow?.details).toBeNull();
  });

  it('8. clearDetailsByReporter yalnız silinen raporlayanın details alanını NULL yapar, satırı ve diğer alanları korur', async () => {
    const ctx = createMockCtx();
    const store = new ReportStore(ctx, { MAX_REPORTS_PER_DAY: '50' } as unknown as Env);

    await store.addReport({
      reporterUid: 'u_deleted',
      reportedUid: 'u_target',
      matchId: 'profile_u_target',
      reason: 'other',
      reportedNickname: 'Hedef',
      answers: [],
      details: 'Silinecek metin',
    });
    await store.addReport({
      reporterUid: 'u_kept',
      reportedUid: 'u_target',
      matchId: 'profile_u_target',
      reason: 'other',
      reportedNickname: 'Hedef',
      answers: [],
      details: 'Korunacak metin',
    });

    const clearRes = await store.clearDetailsByReporter('u_deleted');
    expect(clearRes).toEqual({ cleared: 1 });

    const list = await store.getReports({ reportedUid: 'u_target' });
    expect(list.total).toBe(2);
    expect(list.reports.find((r) => r.reporterUid === 'u_deleted')).toBeUndefined();
    const deletedReporterRow = list.reports.find((r) =>
      r.reporterUid.startsWith('deleted:')
    );
    const keptReporterRow = list.reports.find((r) => r.reporterUid === 'u_kept');
    expect(deletedReporterRow).toBeDefined();
    expect(deletedReporterRow?.reporterUid).toBe(`deleted:${deletedReporterRow?.id}`);
    expect(deletedReporterRow?.reason).toBe('other');
    expect(deletedReporterRow?.details).toBeNull();
    expect(keptReporterRow?.details).toBe('Korunacak metin');
  });
});

