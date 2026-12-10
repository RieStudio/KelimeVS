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
  const profileCtxMap = new Map<string, ReturnType<typeof createMockCtx>>();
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
          profileCtxMap.set(name, pCtx);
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

  return { env: envObj as Env, profilesMap, profileCtxMap, rsCtx };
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

describe('Admin photo-reports endpoints', () => {
  it('returns 401 when admin token is missing or invalid', async () => {
    const { env } = createEnv();

    const r1 = await worker.fetch(
      new Request('https://api.test/admin/photo-reports'),
      env
    );
    expect(r1.status).toBe(401);

    const r2 = await worker.fetch(
      new Request('https://api.test/admin/photo-reports', {
        headers: { Authorization: 'Bearer wrong-token' },
      }),
      env
    );
    expect(r2.status).toBe(401);

    const r3 = await worker.fetch(
      new Request('https://api.test/admin/photo-reports/user_target_1', {
        method: 'DELETE',
      }),
      env
    );
    expect(r3.status).toBe(401);

    const r4 = await worker.fetch(
      new Request('https://api.test/admin/photo-reports/user_target_1', {
        method: 'DELETE',
        headers: { Authorization: 'Bearer wrong-token' },
      }),
      env
    );
    expect(r4.status).toBe(401);
  });

  it('returns empty list when no photo reports exist', async () => {
    const { env } = createEnv();
    const res = await worker.fetch(
      new Request('https://api.test/admin/photo-reports', {
        headers: { Authorization: 'Bearer admin-secret-token' },
      }),
      env
    );
    expect(res.status).toBe(200);
    expect(await res.json()).toEqual({ reports: [], total: 0 });
  });

  it('aggregates distinct reporters, sorts by count desc then lastReportedAtMs desc, filters blocked & excludes deleted profiles', async () => {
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
    // user_alpha_1: 2 distinct reporters
    await reportStore.addReport({
      reporterUid: 'rep_1',
      reportedUid: 'user_alpha_1',
      matchId: 'photo_user_alpha_1',
      reason: 'profile_photo',
      reportedNickname: 'AlphaNick',
      answers: [],
    });
    await reportStore.addReport({
      reporterUid: 'rep_2',
      reportedUid: 'user_alpha_1',
      matchId: 'photo_user_alpha_1',
      reason: 'profile_photo',
      reportedNickname: 'AlphaNick',
      answers: [],
    });

    // user_beta_2: 1 reporter (older)
    await reportStore.addReport({
      reporterUid: 'rep_1',
      reportedUid: 'user_beta_2',
      matchId: 'photo_user_beta_2',
      reason: 'profile_photo',
      reportedNickname: 'BetaNick',
      answers: [],
    });

    // user_gamma_3: 1 reporter (newer)
    await reportStore.addReport({
      reporterUid: 'rep_3',
      reportedUid: 'user_gamma_3',
      matchId: 'photo_user_gamma_3',
      reason: 'profile_photo',
      reportedNickname: 'GammaNick',
      answers: [],
    });

    // Ensure deterministic timestamps for tie-breaker (within 90-day TTL)
    const now = Date.now();
    rsCtx.db
      .prepare("UPDATE reports SET created_at = ? WHERE reported_uid = 'user_beta_2'")
      .run(now - 2000);
    rsCtx.db
      .prepare("UPDATE reports SET created_at = ? WHERE reported_uid = 'user_gamma_3'")
      .run(now - 1000);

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

    // Non-photo report should not be counted
    await reportStore.addReport({
      reporterUid: 'rep_4',
      reportedUid: 'user_beta_2',
      matchId: 'profile_user_beta_2',
      reason: 'cheating',
      reportedNickname: 'BetaNick',
      answers: [],
    });

    const logSpy = vi.spyOn(console, 'log');
    const warnSpy = vi.spyOn(console, 'warn');
    const errSpy = vi.spyOn(console, 'error');

    const resAll = await worker.fetch(
      new Request('https://api.test/admin/photo-reports', {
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
        reportCount: number;
        lastReportedAtMs: number;
      }>;
      total: number;
    };

    expect(bodyAll.total).toBe(3);
    expect(bodyAll.reports.map((r) => r.uid)).toEqual([
      'user_alpha_1',
      'user_gamma_3',
      'user_beta_2',
    ]);

    // Alpha has raw photoUrl even though useGooglePhoto is false and photoBlocked is true
    expect(bodyAll.reports[0]).toMatchObject({
      uid: 'user_alpha_1',
      nickname: 'AlphaNick',
      photoUrl: 'https://lh3.googleusercontent.com/a/alpha=s128-c',
      useGooglePhoto: false,
      photoBlocked: true,
      reportCount: 2,
    });
    expect(Object.keys(bodyAll.reports[0]).sort()).toEqual([
      'lastReportedAtMs',
      'nickname',
      'photoBlocked',
      'photoUrl',
      'reportCount',
      'uid',
      'useGooglePhoto',
    ]);

    // Filter blocked=true
    const resBlocked = await worker.fetch(
      new Request('https://api.test/admin/photo-reports?blocked=true', {
        headers: { Authorization: 'Bearer admin-secret-token' },
      }),
      env
    );
    const bodyBlocked = (await resBlocked.json()) as { reports: any[]; total: number };
    expect(bodyBlocked.total).toBe(1);
    expect(bodyBlocked.reports[0].uid).toBe('user_alpha_1');

    // Filter blocked=false + limit=1
    const resUnblockedLimit = await worker.fetch(
      new Request('https://api.test/admin/photo-reports?blocked=false&limit=1', {
        headers: { Authorization: 'Bearer admin-secret-token' },
      }),
      env
    );
    const bodyUnblocked = (await resUnblockedLimit.json()) as {
      reports: any[];
      total: number;
    };
    expect(bodyUnblocked.total).toBe(2);
    expect(bodyUnblocked.reports).toHaveLength(1);
    expect(bodyUnblocked.reports[0].uid).toBe('user_gamma_3');

    // No sensitive data logged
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

  it('DELETE /admin/photo-reports/:uid deletes photo reports without changing photoBlocked and returns 200 deleted:0 when empty', async () => {
    const { env } = createEnv();
    await seedProfile(env, 'user_target_del', {
      nickname: 'TargetNick',
      photoBlocked: true,
    });

    const reportStore = env.REPORT_STORE!.get(env.REPORT_STORE!.idFromName('global')) as unknown as ReportStore;
    await reportStore.addReport({
      reporterUid: 'rep_1',
      reportedUid: 'user_target_del',
      matchId: 'photo_user_target_del',
      reason: 'profile_photo',
      reportedNickname: 'TargetNick',
      answers: [],
    });
    await reportStore.addReport({
      reporterUid: 'rep_2',
      reportedUid: 'user_target_del',
      matchId: 'photo_user_target_del',
      reason: 'profile_photo',
      reportedNickname: 'TargetNick',
      answers: [],
    });
    // Non-photo report must remain untouched
    await reportStore.addReport({
      reporterUid: 'rep_1',
      reportedUid: 'user_target_del',
      matchId: 'profile_user_target_del',
      reason: 'cheating',
      reportedNickname: 'TargetNick',
      answers: [],
    });

    const delRes = await worker.fetch(
      new Request('https://api.test/admin/photo-reports/user_target_del', {
        method: 'DELETE',
        headers: { Authorization: 'Bearer admin-secret-token' },
      }),
      env
    );
    expect(delRes.status).toBe(200);
    expect(await delRes.json()).toEqual({ ok: true, deleted: 2 });

    // photoBlocked must remain true
    const stub = env.USER_PROFILE!.get(
      env.USER_PROFILE!.idFromName('user_target_del')
    ) as unknown as UserProfile;
    const summary = await stub.getAdminPhotoSummary();
    expect(summary.photoBlocked).toBe(true);

    // Other reports remain
    const remaining = await reportStore.getReports({ reportedUid: 'user_target_del' });
    expect(remaining.total).toBe(1);
    expect(remaining.reports[0].reason).toBe('cheating');

    // Second delete returns 200 { ok: true, deleted: 0 }
    const delRes2 = await worker.fetch(
      new Request('https://api.test/admin/photo-reports/user_target_del', {
        method: 'DELETE',
        headers: { Authorization: 'Bearer admin-secret-token' },
      }),
      env
    );
    expect(delRes2.status).toBe(200);
    expect(await delRes2.json()).toEqual({ ok: true, deleted: 0 });

    // Same reporter can report profile_photo again
    const reReport = await reportStore.addReport({
      reporterUid: 'rep_1',
      reportedUid: 'user_target_del',
      matchId: 'photo_user_target_del',
      reason: 'profile_photo',
      reportedNickname: 'TargetNick',
      answers: [],
    });
    expect(reReport).toEqual({ ok: true, distinctPhotoReporters: 1 });
  });
});
