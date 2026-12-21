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
  let leaderboardInstance: Leaderboard | null = null;
  let reportStoreInstance: ReportStore | null = null;
  const lbCtx = createMockCtx();
  const rsCtx = createMockCtx();

  const envObj: any = {
    ADMIN_TOKEN: 'admin-secret-token',
    PHOTO_AUTO_BLOCK_REPORTS: '3',
    USER_PROFILE: {
      idFromName(name: string) {
        return { toString: () => `id_${name}`, name };
      },
      get(id: { toString: () => string; name?: string }) {
        const name = id.name ?? id.toString();
        let inst = profilesMap.get(name);
        if (!inst) {
          const pCtx = createMockCtx();
          inst = new UserProfile(pCtx, envObj);
          profilesMap.set(name, inst);
        }
        return inst;
      },
    },
    LEADERBOARD: {
      idFromName(name: string) {
        return { toString: () => `lb_${name}`, name };
      },
      get() {
        if (!leaderboardInstance) {
          leaderboardInstance = new Leaderboard(lbCtx, envObj);
        }
        return leaderboardInstance;
      },
    },
    REPORT_STORE: {
      idFromName(name: string) {
        return { toString: () => `rs_${name}`, name };
      },
      get() {
        if (!reportStoreInstance) {
          reportStoreInstance = new ReportStore(rsCtx, envObj);
        }
        return reportStoreInstance;
      },
    },
    ...overrides,
  };

  return { env: envObj as Env, rsCtx };
}

async function seedProfile(
  env: Env,
  uid: string,
  opts: {
    nickname?: string;
    photoUrl?: string;
    useGooglePhoto?: boolean;
    photoBlocked?: boolean;
    deleted?: boolean;
  } = {}
) {
  const stub = env.USER_PROFILE!.get(env.USER_PROFILE!.idFromName(uid)) as unknown as UserProfile;
  await stub.getProfile(
    uid,
    1,
    false,
    Date.now(),
    opts.photoUrl ?? `https://lh3.googleusercontent.com/a/${uid}=s128-c`,
    true
  );
  if (opts.nickname) {
    await stub.setNickname(opts.nickname, uid);
  }
  if (opts.useGooglePhoto === false) {
    await stub.setPhotoSetting({ enabled: false });
  }
  if (opts.photoBlocked === true) {
    await stub.setPhotoBlocked(true);
  }
  if (opts.deleted === true) {
    await stub.deleteProfile();
  }
}

describe('Admin unified user-reports endpoints', () => {
  it('returns 401 when admin token is missing or invalid', async () => {
    const { env } = createEnv();

    const r1 = await worker.fetch(
      new Request('https://api.test/admin/user-reports'),
      env
    );
    expect(r1.status).toBe(401);

    const r2 = await worker.fetch(
      new Request('https://api.test/admin/user-reports', {
        headers: { Authorization: 'Bearer wrong-token' },
      }),
      env
    );
    expect(r2.status).toBe(401);

    const r3 = await worker.fetch(
      new Request('https://api.test/admin/user-reports/user_target_1', {
        method: 'DELETE',
      }),
      env
    );
    expect(r3.status).toBe(401);

    const r4 = await worker.fetch(
      new Request('https://api.test/admin/user-reports/user_target_1', {
        method: 'DELETE',
        headers: { Authorization: 'Bearer wrong-token' },
      }),
      env
    );
    expect(r4.status).toBe(401);
  });

  it('returns 400 on invalid query parameters', async () => {
    const { env } = createEnv();

    const badReasonGet = await worker.fetch(
      new Request('https://api.test/admin/user-reports?reason=invalid_reason', {
        headers: { Authorization: 'Bearer admin-secret-token' },
      }),
      env
    );
    expect(badReasonGet.status).toBe(400);

    const badBlockedGet = await worker.fetch(
      new Request('https://api.test/admin/user-reports?blocked=maybe', {
        headers: { Authorization: 'Bearer admin-secret-token' },
      }),
      env
    );
    expect(badBlockedGet.status).toBe(400);

    const badReasonDelete = await worker.fetch(
      new Request('https://api.test/admin/user-reports/user_target_1?reason=invalid_reason', {
        method: 'DELETE',
        headers: { Authorization: 'Bearer admin-secret-token' },
      }),
      env
    );
    expect(badReasonDelete.status).toBe(400);
  });

  it('returns empty list when no reports exist', async () => {
    const { env } = createEnv();
    const res = await worker.fetch(
      new Request('https://api.test/admin/user-reports', {
        headers: { Authorization: 'Bearer admin-secret-token' },
      }),
      env
    );
    expect(res.status).toBe(200);
    expect(await res.json()).toEqual({ reports: [], total: 0 });
  });

  it('aggregates distinct reporters & byReason across match+profile reports, filters, sorts, excludes deleted, and logs nothing sensitive', async () => {
    const { env, rsCtx } = createEnv();
    await seedProfile(env, 'user_alpha_1', {
      nickname: 'AlphaNick',
      photoUrl: 'https://lh3.googleusercontent.com/a/alpha=s128-c',
      useGooglePhoto: false,
      photoBlocked: true,
    });
    await seedProfile(env, 'user_beta_2', {
      nickname: 'BetaNick',
      photoUrl: 'https://lh3.googleusercontent.com/a/beta=s128-c',
      useGooglePhoto: true,
      photoBlocked: false,
    });
    await seedProfile(env, 'user_gamma_3', {
      nickname: 'GammaNick',
      photoUrl: 'https://lh3.googleusercontent.com/a/gamma=s128-c',
      useGooglePhoto: true,
      photoBlocked: false,
    });
    await seedProfile(env, 'user_deleted_4', {
      nickname: 'DeletedNick',
      deleted: true,
    });

    const reportStore = env.REPORT_STORE!.get(env.REPORT_STORE!.idFromName('global')) as unknown as ReportStore;

    // user_alpha_1: 2 distinct reporters (rep_1 reports both match cheating + profile_photo + nickname; rep_2 reports match cheating + profile_photo)
    // totalReports = 4, reporterCount = 2
    await reportStore.addReport({
      reporterUid: 'rep_1',
      reportedUid: 'user_alpha_1',
      matchId: 'match_101',
      reason: 'cheating',
      reportedNickname: 'AlphaNick',
      answers: ['kelime'],
    });
    await reportStore.addReport({
      reporterUid: 'rep_1',
      reportedUid: 'user_alpha_1',
      matchId: 'photo_user_alpha_1',
      reason: 'profile_photo',
      reportedNickname: 'AlphaNick',
      answers: [],
    });
    await reportStore.addReport({
      reporterUid: 'rep_1',
      reportedUid: 'user_alpha_1',
      matchId: 'profile_user_alpha_1',
      reason: 'inappropriate_nickname',
      reportedNickname: 'AlphaNick',
      answers: [],
    });
    await reportStore.addReport({
      reporterUid: 'rep_2',
      reportedUid: 'user_alpha_1',
      matchId: 'match_102',
      reason: 'cheating',
      reportedNickname: 'AlphaNick',
      answers: [],
    });

    // user_beta_2: 1 reporter (rep_1, older) with 'other'
    await reportStore.addReport({
      reporterUid: 'rep_1',
      reportedUid: 'user_beta_2',
      matchId: 'match_201',
      reason: 'other',
      reportedNickname: 'BetaNick',
      answers: [],
    });

    // user_gamma_3: 1 reporter (rep_3, newer) with 'inappropriate_nickname'
    await reportStore.addReport({
      reporterUid: 'rep_3',
      reportedUid: 'user_gamma_3',
      matchId: 'profile_user_gamma_3',
      reason: 'inappropriate_nickname',
      reportedNickname: 'GammaNick',
      answers: [],
    });

    // user_deleted_4: 3 reporters, but profile is deleted -> excluded
    for (const rUid of ['rep_1', 'rep_2', 'rep_3']) {
      await reportStore.addReport({
        reporterUid: rUid,
        reportedUid: 'user_deleted_4',
        matchId: 'photo_user_deleted_4',
        reason: 'profile_photo',
        reportedNickname: 'DeletedNick',
        answers: [],
      });
    }

    const now = Date.now();
    rsCtx.db
      .prepare("UPDATE reports SET created_at = ? WHERE reported_uid = 'user_beta_2'")
      .run(now - 2000);
    rsCtx.db
      .prepare("UPDATE reports SET created_at = ? WHERE reported_uid = 'user_gamma_3'")
      .run(now - 1000);

    const logSpy = vi.spyOn(console, 'log');
    const warnSpy = vi.spyOn(console, 'warn');
    const errSpy = vi.spyOn(console, 'error');

    const resAll = await worker.fetch(
      new Request('https://api.test/admin/user-reports', {
        headers: { Authorization: 'Bearer admin-secret-token' },
      }),
      env
    );
    expect(resAll.status).toBe(200);
    const bodyAll = (await resAll.json()) as {
      reports: Array<{
        uid: string;
        nickname: string | null;
        photoUrl: string | null;
        useGooglePhoto: boolean;
        photoBlocked: boolean;
        reporterCount: number;
        totalReports: number;
        byReason: {
          inappropriate_nickname: number;
          cheating: number;
          profile_photo: number;
          other: number;
        };
        lastReportedAtMs: number;
        otherDetails: Array<{
          id: string;
          details: string;
          createdAt: number;
        }>;
      }>;
      total: number;
    };

    expect(bodyAll.total).toBe(3);
    expect(bodyAll.reports.map((r) => r.uid)).toEqual([
      'user_alpha_1',
      'user_gamma_3',
      'user_beta_2',
    ]);

    expect(bodyAll.reports[0]).toMatchObject({
      uid: 'user_alpha_1',
      nickname: 'AlphaNick',
      photoUrl: 'https://lh3.googleusercontent.com/a/alpha=s128-c',
      useGooglePhoto: false,
      photoBlocked: true,
      reporterCount: 2,
      totalReports: 4,
      byReason: {
        inappropriate_nickname: 1,
        cheating: 2,
        profile_photo: 1,
        other: 0,
      },
    });
    expect(Object.keys(bodyAll.reports[0]).sort()).toEqual([
      'byReason',
      'lastReportedAtMs',
      'nickname',
      'otherDetails',
      'photoBlocked',
      'photoUrl',
      'reporterCount',
      'totalReports',
      'uid',
      'useGooglePhoto',
    ]);
    expect(bodyAll.reports[0].otherDetails).toEqual([]);

    // Filter by reason=inappropriate_nickname -> alpha & gamma (alpha's byReason still shows all reasons)
    const resNick = await worker.fetch(
      new Request('https://api.test/admin/user-reports?reason=inappropriate_nickname', {
        headers: { Authorization: 'Bearer admin-secret-token' },
      }),
      env
    );
    const bodyNick = (await resNick.json()) as { reports: any[]; total: number };
    expect(bodyNick.total).toBe(2);
    expect(bodyNick.reports.map((r) => r.uid)).toEqual(['user_alpha_1', 'user_gamma_3']);
    expect(bodyNick.reports[0].byReason).toEqual({
      inappropriate_nickname: 1,
      cheating: 2,
      profile_photo: 1,
      other: 0,
    });

    // Filter by blocked=true
    const resBlocked = await worker.fetch(
      new Request('https://api.test/admin/user-reports?blocked=true', {
        headers: { Authorization: 'Bearer admin-secret-token' },
      }),
      env
    );
    const bodyBlocked = (await resBlocked.json()) as { reports: any[]; total: number };
    expect(bodyBlocked.total).toBe(1);
    expect(bodyBlocked.reports[0].uid).toBe('user_alpha_1');

    // Filter by blocked=false + limit=1
    const resUnblocked = await worker.fetch(
      new Request('https://api.test/admin/user-reports?blocked=false&limit=1', {
        headers: { Authorization: 'Bearer admin-secret-token' },
      }),
      env
    );
    const bodyUnblocked = (await resUnblocked.json()) as { reports: any[]; total: number };
    expect(bodyUnblocked.total).toBe(2);
    expect(bodyUnblocked.reports).toHaveLength(1);
    expect(bodyUnblocked.reports[0].uid).toBe('user_gamma_3');

    for (const spy of [logSpy, warnSpy, errSpy]) {
      for (const call of spy.mock.calls) {
        const text = call.map(String).join(' ');
        expect(text).not.toContain('user_alpha_1');
        expect(text).not.toContain('AlphaNick');
        expect(text).not.toContain('googleusercontent.com');
      }
      spy.mockRestore();
    }
  });

  it('DELETE /admin/user-reports/:uid deletes single reason or all reasons without changing photoBlocked', async () => {
    const { env } = createEnv();
    await seedProfile(env, 'user_del_all', {
      nickname: 'DelNick',
      photoBlocked: true,
    });

    const reportStore = env.REPORT_STORE!.get(env.REPORT_STORE!.idFromName('global')) as unknown as ReportStore;
    await reportStore.addReport({
      reporterUid: 'rep_1',
      reportedUid: 'user_del_all',
      matchId: 'match_1',
      reason: 'cheating',
      reportedNickname: 'DelNick',
      answers: [],
    });
    await reportStore.addReport({
      reporterUid: 'rep_2',
      reportedUid: 'user_del_all',
      matchId: 'photo_user_del_all',
      reason: 'profile_photo',
      reportedNickname: 'DelNick',
      answers: [],
    });
    await reportStore.addReport({
      reporterUid: 'rep_3',
      reportedUid: 'user_del_all',
      matchId: 'profile_user_del_all',
      reason: 'inappropriate_nickname',
      reportedNickname: 'DelNick',
      answers: [],
    });

    // 1. Delete only cheating
    const delCheating = await worker.fetch(
      new Request('https://api.test/admin/user-reports/user_del_all?reason=cheating', {
        method: 'DELETE',
        headers: { Authorization: 'Bearer admin-secret-token' },
      }),
      env
    );
    expect(delCheating.status).toBe(200);
    expect(await delCheating.json()).toEqual({ ok: true, deleted: 1 });

    // Remaining: 2
    const afterCheating = await reportStore.getReports({ reportedUid: 'user_del_all' });
    expect(afterCheating.total).toBe(2);

    // 2. Delete all remaining
    const delAll = await worker.fetch(
      new Request('https://api.test/admin/user-reports/user_del_all', {
        method: 'DELETE',
        headers: { Authorization: 'Bearer admin-secret-token' },
      }),
      env
    );
    expect(delAll.status).toBe(200);
    expect(await delAll.json()).toEqual({ ok: true, deleted: 2 });

    // 3. Delete again -> 200 { ok: true, deleted: 0 }
    const delEmpty = await worker.fetch(
      new Request('https://api.test/admin/user-reports/user_del_all', {
        method: 'DELETE',
        headers: { Authorization: 'Bearer admin-secret-token' },
      }),
      env
    );
    expect(delEmpty.status).toBe(200);
    expect(await delEmpty.json()).toEqual({ ok: true, deleted: 0 });

    // photoBlocked must remain true
    const stub = env.USER_PROFILE!.get(
      env.USER_PROFILE!.idFromName('user_del_all')
    ) as unknown as UserProfile;
    expect((await stub.getAdminPhotoSummary()).photoBlocked).toBe(true);
  });

  it('POST /users/:uid/report details akışı: other saklama, diğer sebepte yoksayma, doğrulama, otherDetails(max 10, en yeni önce, reporter yok) ve DELETE /me temizliği', async () => {
    const { env, rsCtx } = createEnv({ ALLOW_DEV_AUTH: 'true' });
    await seedProfile(env, 'target_details_user', { nickname: 'HedefKullanici' });
    await seedProfile(env, 'reporter_del_user', { nickname: 'SilinecekUye' });

    const logSpy = vi.spyOn(console, 'log');
    const warnSpy = vi.spyOn(console, 'warn');
    const errSpy = vi.spyOn(console, 'error');

    const secretText = 'Ozel serbest metin kontrol 123';

    // (a) details ile other raporu -> 200 { ok: true }
    const resOther = await worker.fetch(
      new Request('https://api.test/users/target_details_user/report', {
        method: 'POST',
        headers: {
          Authorization: 'Bearer dev:reporter_del_user',
          'Content-Type': 'application/json',
        },
        body: JSON.stringify({
          reason: 'other',
          details: `  ${secretText}\r\n\r\n\r\nsatir2\u202E  `,
        }),
      }),
      env
    );
    expect(resOther.status).toBe(200);
    expect(await resOther.json()).toEqual({ ok: true });

    // (b) başka sebepte details yok sayılır (hata yok, null kaydedilir)
    const resCheating = await worker.fetch(
      new Request('https://api.test/users/target_details_user/report', {
        method: 'POST',
        headers: {
          Authorization: 'Bearer dev:reporter_cheating',
          'Content-Type': 'application/json',
        },
        body: JSON.stringify({
          reason: 'cheating',
          details: 'Yok sayilmali',
        }),
      }),
      env
    );
    expect(resCheating.status).toBe(200);

    // (f) eski istemci gövdesi { reason: 'other' } çalışır -> details null
    const resOldClient = await worker.fetch(
      new Request('https://api.test/users/target_details_user/report', {
        method: 'POST',
        headers: {
          Authorization: 'Bearer dev:reporter_old_client',
          'Content-Type': 'application/json',
        },
        body: JSON.stringify({ reason: 'other' }),
      }),
      env
    );
    expect(resOldClient.status).toBe(200);

    // (c) boş/yalnız boşluk details -> null, hata yok
    const resWhitespace = await worker.fetch(
      new Request('https://api.test/users/target_details_user/report', {
        method: 'POST',
        headers: {
          Authorization: 'Bearer dev:reporter_ws',
          'Content-Type': 'application/json',
        },
        body: JSON.stringify({ reason: 'other', details: '   \n\t  ' }),
      }),
      env
    );
    expect(resWhitespace.status).toBe(200);

    // (d) 301 karakter -> 400 invalid_details; string olmayan tip -> 400 invalid_details
    const resTooLong = await worker.fetch(
      new Request('https://api.test/users/target_details_user/report', {
        method: 'POST',
        headers: {
          Authorization: 'Bearer dev:reporter_too_long',
          'Content-Type': 'application/json',
        },
        body: JSON.stringify({ reason: 'other', details: 'x'.repeat(301) }),
      }),
      env
    );
    expect(resTooLong.status).toBe(400);
    expect(((await resTooLong.json()) as any).error).toBe('invalid_details');

    const resWrongType = await worker.fetch(
      new Request('https://api.test/users/target_details_user/report', {
        method: 'POST',
        headers: {
          Authorization: 'Bearer dev:reporter_wrong_type',
          'Content-Type': 'application/json',
        },
        body: JSON.stringify({ reason: 'other', details: 42 }),
      }),
      env
    );
    expect(resWrongType.status).toBe(400);
    expect(((await resWrongType.json()) as any).error).toBe('invalid_details');

    // GET /admin/reports içinde details kontrolü
    const adminReportsRes = await worker.fetch(
      new Request('https://api.test/admin/reports?reportedUid=target_details_user', {
        headers: { Authorization: 'Bearer admin-secret-token' },
      }),
      env
    );
    expect(adminReportsRes.status).toBe(200);
    const adminReportsBody = (await adminReportsRes.json()) as {
      reports: Array<{ reporterUid: string; reason: string; details: string | null }>;
    };
    const byRep = new Map(adminReportsBody.reports.map((r) => [r.reporterUid, r]));
    expect(byRep.get('reporter_del_user')?.details).toBe(`${secretText}\n\nsatir2`);
    expect(byRep.get('reporter_cheating')?.details).toBeNull();
    expect(byRep.get('reporter_old_client')?.details).toBeNull();
    expect(byRep.get('reporter_ws')?.details).toBeNull();

    // (i) 12 adet ek other + details ekle -> otherDetails en fazla 10 ve en yeni önce, reporter bilgisi yok
    const baseTime = Date.now() + 10_000;
    for (let i = 1; i <= 12; i++) {
      const r = await worker.fetch(
        new Request('https://api.test/users/target_details_user/report', {
          method: 'POST',
          headers: {
            Authorization: `Bearer dev:reporter_bulk_${i}`,
            'Content-Type': 'application/json',
          },
          body: JSON.stringify({ reason: 'other', details: `Aciklama #${i}` }),
        }),
        env
      );
      expect(r.status).toBe(200);
      rsCtx.db
        .prepare('UPDATE reports SET created_at = ? WHERE reporter_uid = ?')
        .run(baseTime + i * 1000, `reporter_bulk_${i}`);
    }

    const userReportsRes = await worker.fetch(
      new Request('https://api.test/admin/user-reports?reason=other', {
        headers: { Authorization: 'Bearer admin-secret-token' },
      }),
      env
    );
    expect(userReportsRes.status).toBe(200);
    const userReportsBody = (await userReportsRes.json()) as {
      reports: Array<{
        uid: string;
        otherDetails: Array<Record<string, unknown>>;
      }>;
    };
    const targetItem = userReportsBody.reports.find((r) => r.uid === 'target_details_user');
    expect(targetItem).toBeDefined();
    expect(targetItem!.otherDetails).toHaveLength(10);
    expect(targetItem!.otherDetails[0].details).toBe('Aciklama #12');
    expect(targetItem!.otherDetails[9].details).toBe('Aciklama #3');
    for (const d of targetItem!.otherDetails) {
      expect(Object.keys(d).sort()).toEqual(['createdAt', 'details', 'id']);
    }

    // (h) DELETE /me sonrası reporter_del_user'ın yazdığı details NULL olur, satır korunur
    const delMeRes = await worker.fetch(
      new Request('https://api.test/me', {
        method: 'DELETE',
        headers: { Authorization: 'Bearer dev:reporter_del_user' },
      }),
      env
    );
    expect(delMeRes.status).toBe(200);

    const afterDelReportsRes = await worker.fetch(
      new Request('https://api.test/admin/reports?reportedUid=target_details_user', {
        headers: { Authorization: 'Bearer admin-secret-token' },
      }),
      env
    );
    const afterDelBody = (await afterDelReportsRes.json()) as {
      reports: Array<{ id: string; reporterUid: string; reason: string; details: string | null }>;
    };
    expect(
      afterDelBody.reports.find((r) => r.reporterUid === 'reporter_del_user')
    ).toBeUndefined();
    const deletedAuthorRow = afterDelBody.reports.find((r) =>
      r.reporterUid.startsWith('deleted:')
    );
    expect(deletedAuthorRow).toBeDefined();
    expect(deletedAuthorRow?.reporterUid).toBe(`deleted:${deletedAuthorRow?.id}`);
    expect(deletedAuthorRow?.reason).toBe('other');
    expect(deletedAuthorRow?.details).toBeNull();

    // Serbest metin hiçbir loga yazılmamış olmalı
    for (const spy of [logSpy, warnSpy, errSpy]) {
      for (const call of spy.mock.calls) {
        expect(call.map(String).join(' ')).not.toContain(secretText);
      }
      spy.mockRestore();
    }
  });
});
