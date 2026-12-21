import { DurableObject } from 'cloudflare:workers';
import type { Env } from './index';
import {
  getObjectionsMaxRecords,
  getObjectionsTtlDays,
  type ObjectionType,
} from './objections';

export interface ObjectionEntry {
  readonly questionId: string;
  readonly normalizedWord: string;
  readonly displayWord: string;
  readonly type: ObjectionType;
  readonly count: number;
  readonly firstAtMs: number;
  readonly lastAtMs: number;
}

export interface ObjectionQuestionGroup {
  readonly questionId: string;
  readonly totalCount: number;
  readonly byType: {
    readonly typo_in_answer: number;
    readonly should_accept: number;
    readonly suggestion: number;
  };
  readonly items: readonly {
    readonly word: string;
    readonly normalizedWord: string;
    readonly type: ObjectionType;
    readonly count: number;
    readonly firstAtMs: number;
    readonly lastAtMs: number;
  }[];
}

interface ObjectionRow extends Record<string, string | number | null> {
  question_id: string;
  normalized_word: string;
  type: string;
  count: number;
  display_word: string;
  first_at_ms: number;
  last_at_ms: number;
}

interface DisplayVariantRow extends Record<string, string | number | null> {
  display_word: string;
}

interface ObjectionKeyRow extends Record<string, string | number | null> {
  question_id: string;
  normalized_word: string;
  type: string;
}

export const MAX_REPORT_DETAILS_LENGTH = 300;

export type SanitizeReportDetailsResult =
  | { readonly ok: true; readonly value: string | null }
  | { readonly ok: false; readonly error: 'invalid_details' };

/**
 * "Diğer" şikayet sebebi için serbest metin açıklamasını doğrular ve temizler.
 * - undefined / null -> null (eski istemci uyumu)
 * - string dışı tip -> invalid_details
 * - \r\n ve \r -> \n
 * - Kontrol (\u0000-\u0008, \u000B, \u000C, \u000E-\u001F, \u007F) ve bidi (\u202A-\u202E, \u2066-\u2069) karakterleri silinir
 * - trim uygulanır, ardışık 3+ satır sonu en fazla 2'ye indirilir
 * - Boşsa null; temizleme sonrası Array.from karakter sayısı > 300 ise invalid_details
 */
export function sanitizeReportDetails(raw: unknown): SanitizeReportDetailsResult {
  if (raw === undefined || raw === null) {
    return { ok: true, value: null };
  }
  if (typeof raw !== 'string') {
    return { ok: false, error: 'invalid_details' };
  }

  const normalized = raw
    .replace(/\r\n?/g, '\n')
    .replace(/[\u0000-\u0008\u000B\u000C\u000E-\u001F\u007F\u202A-\u202E\u2066-\u2069]/g, '')
    .trim()
    .replace(/\n{3,}/g, '\n\n');

  if (normalized.length === 0) {
    return { ok: true, value: null };
  }

  if (Array.from(normalized).length > MAX_REPORT_DETAILS_LENGTH) {
    return { ok: false, error: 'invalid_details' };
  }

  return { ok: true, value: normalized };
}

export interface ReportEntry {
  readonly id: string;
  readonly reporterUid: string;
  readonly reportedUid: string;
  readonly matchId: string;
  readonly reason: string;
  readonly reportedNickname: string;
  readonly answers: readonly string[];
  readonly createdAt: number;
  readonly details: string | null;
}

export interface ReportSummaryEntry {
  readonly reportedUid: string;
  readonly reportedNickname: string;
  readonly reportCount: number;
  readonly lastReportedAt: number;
}

export interface PhotoReportAggregate {
  readonly uid: string;
  readonly reportCount: number;
  readonly lastReportedAtMs: number;
}

export const VALID_USER_REPORT_REASONS = [
  'inappropriate_nickname',
  'cheating',
  'profile_photo',
  'other',
] as const;

export type UserReportReason = (typeof VALID_USER_REPORT_REASONS)[number];

export interface UserReportReasonCounts {
  readonly inappropriate_nickname: number;
  readonly cheating: number;
  readonly profile_photo: number;
  readonly other: number;
}

export interface UserReportOtherDetail {
  readonly id: string;
  readonly details: string;
  readonly createdAt: number;
}

export interface UserReportAggregate {
  readonly uid: string;
  readonly reporterCount: number;
  readonly totalReports: number;
  readonly byReason: UserReportReasonCounts;
  readonly lastReportedAtMs: number;
  readonly otherDetails: readonly UserReportOtherDetail[];
}

interface ReportRow extends Record<string, string | number | null> {
  id: string;
  reporter_uid: string;
  reported_uid: string;
  match_id: string;
  reason: string;
  reported_nickname: string;
  answers_json: string;
  created_at: number;
  details: string | null;
}

interface SummaryRow extends Record<string, string | number | null> {
  reported_uid: string;
  reported_nickname: string;
  report_count: number;
  last_reported_at: number;
}

interface CountRow extends Record<string, string | number | null> {
  cnt: number;
}

export class ReportStore extends DurableObject<Env> {
  private initialized = false;

  constructor(ctx: DurableObjectState, env: Env) {
    super(ctx, env);
  }

  private ensureSchema(): void {
    if (this.initialized) return;

    this.ctx.storage.sql.exec(`
      CREATE TABLE IF NOT EXISTS reports (
        id TEXT PRIMARY KEY,
        reporter_uid TEXT NOT NULL,
        reported_uid TEXT NOT NULL,
        match_id TEXT NOT NULL,
        reason TEXT NOT NULL,
        reported_nickname TEXT NOT NULL,
        answers_json TEXT NOT NULL,
        created_at INTEGER NOT NULL,
        details TEXT NULL,
        UNIQUE(reporter_uid, match_id)
      );

      CREATE INDEX IF NOT EXISTS idx_reports_reported_uid ON reports(reported_uid);
      CREATE INDEX IF NOT EXISTS idx_reports_created_at ON reports(created_at);
      CREATE INDEX IF NOT EXISTS idx_reports_reporter_created ON reports(reporter_uid, created_at);

      CREATE TABLE IF NOT EXISTS objections (
        question_id TEXT NOT NULL,
        normalized_word TEXT NOT NULL,
        type TEXT NOT NULL,
        count INTEGER NOT NULL DEFAULT 1,
        display_word TEXT NOT NULL,
        first_at_ms INTEGER NOT NULL,
        last_at_ms INTEGER NOT NULL,
        PRIMARY KEY (question_id, normalized_word, type)
      );

      CREATE INDEX IF NOT EXISTS idx_objections_last_at ON objections(last_at_ms);
      CREATE INDEX IF NOT EXISTS idx_objections_question_count ON objections(question_id, count DESC);

      CREATE TABLE IF NOT EXISTS objection_display_variants (
        question_id TEXT NOT NULL,
        normalized_word TEXT NOT NULL,
        type TEXT NOT NULL,
        display_word TEXT NOT NULL,
        count INTEGER NOT NULL DEFAULT 1,
        last_at_ms INTEGER NOT NULL,
        PRIMARY KEY (question_id, normalized_word, type, display_word)
      );
    `);

    const reportCols = this.ctx.storage.sql
      .exec<{ name: string }>('PRAGMA table_info(reports)')
      .toArray();
    const hasDetailsColumn = reportCols.some((c) => c.name === 'details');
    if (!hasDetailsColumn) {
      try {
        this.ctx.storage.sql.exec('ALTER TABLE reports ADD COLUMN details TEXT');
      } catch (err) {
        const msg = err instanceof Error ? err.message : String(err);
        if (!msg.includes('duplicate column name')) {
          throw err;
        }
      }
    }

    this.initialized = true;
  }

  /**
   * Yeni bir oyuncu bildirimi kaydeder.
   *
   * ÖNEMLİ KURAL: Genel bildirimler (takma ad, hile vb.) yalnızca inceleme içindir;
   * otomatik yaptırım uygulanmaz. Tek istisna `profile_photo` sebebidir: farklı
   * kullanıcılardan gelen fotoğraf şikayeti sayısı eşiği aştığında çağrı yapan
   * katman tarafından `photo_blocked = 1` otomatik uygulanabilir.
   */
  async addReport(params: {
    readonly reporterUid: string;
    readonly reportedUid: string;
    readonly matchId: string;
    readonly reason: string;
    readonly reportedNickname: string;
    readonly answers: readonly string[];
    readonly details?: string | null;
  }): Promise<
    | { ok: true; distinctPhotoReporters?: number }
    | { ok: false; error: 'already_reported' | 'daily_limit_exceeded' }
  > {
    this.ensureSchema();

    // 1. Mükerrer bildirim kontrolü (aynı maç için tek bildirim)
    const existing = this.ctx.storage.sql.exec<ReportRow>(
      'SELECT id FROM reports WHERE reporter_uid = ? AND match_id = ? LIMIT 1',
      params.reporterUid,
      params.matchId
    ).toArray();

    if (existing.length > 0) {
      return { ok: false, error: 'already_reported' };
    }

    // 2. 24 saatlik günlük kota kontrolü
    const nowMs = Date.now();
    const twentyFourHoursAgo = nowMs - 24 * 60 * 60 * 1000;
    const maxDaily = parseInt(this.env.MAX_REPORTS_PER_DAY ?? '10', 10);
    const limit = Number.isFinite(maxDaily) && maxDaily > 0 ? maxDaily : 10;

    const countRow = this.ctx.storage.sql.exec<CountRow>(
      'SELECT COUNT(*) as cnt FROM reports WHERE reporter_uid = ? AND created_at > ?',
      params.reporterUid,
      twentyFourHoursAgo
    ).toArray();

    const count = countRow.length > 0 ? Number(countRow[0].cnt) : 0;
    if (count >= limit) {
      return { ok: false, error: 'daily_limit_exceeded' };
    }

    // 3. Bildirimi ekle
    const reportId = crypto.randomUUID();
    const answersJson = JSON.stringify(params.answers ?? []);
    const detailsValue =
      params.reason === 'other' &&
      typeof params.details === 'string' &&
      params.details.length > 0
        ? params.details
        : null;

    this.ctx.storage.sql.exec(
      `INSERT INTO reports (
        id, reporter_uid, reported_uid, match_id, reason, reported_nickname, answers_json, created_at, details
      ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)`,
      reportId,
      params.reporterUid,
      params.reportedUid,
      params.matchId,
      params.reason,
      params.reportedNickname,
      answersJson,
      nowMs,
      detailsValue
    );

    // 4. 90 günlük saklama temizliğini planla / fırsatçı temizle
    await this.pruneExpiredReports(nowMs);
    await this.schedulePruneAlarm(nowMs);

    if (params.reason === 'profile_photo') {
      const distinctRow = this.ctx.storage.sql
        .exec<CountRow>(
          "SELECT COUNT(DISTINCT reporter_uid) as cnt FROM reports WHERE reported_uid = ? AND reason = 'profile_photo'",
          params.reportedUid
        )
        .toArray();
      const distinctPhotoReporters =
        distinctRow.length > 0 ? Number(distinctRow[0].cnt) : 0;
      return { ok: true, distinctPhotoReporters };
    }

    return { ok: true };
  }

  /**
   * Bildirimleri listeler. İsteğe bağlı olarak reportedUid ile filtreler.
   */
  async getReports(params?: {
    readonly limit?: number;
    readonly offset?: number;
    readonly reportedUid?: string;
  }): Promise<{ reports: ReportEntry[]; total: number }> {
    this.ensureSchema();

    const limit = Math.min(100, Math.max(1, params?.limit ?? 50));
    const offset = Math.max(0, params?.offset ?? 0);

    let rows: ReportRow[];
    let totalCount = 0;

    if (params?.reportedUid && params.reportedUid.trim().length > 0) {
      const uid = params.reportedUid.trim();
      const countRes = this.ctx.storage.sql.exec<CountRow>(
        'SELECT COUNT(*) as cnt FROM reports WHERE reported_uid = ?',
        uid
      ).toArray();
      totalCount = countRes.length > 0 ? Number(countRes[0].cnt) : 0;

      rows = this.ctx.storage.sql.exec<ReportRow>(
        `SELECT id, reporter_uid, reported_uid, match_id, reason, reported_nickname, answers_json, created_at, details
         FROM reports
         WHERE reported_uid = ?
         ORDER BY created_at DESC
         LIMIT ? OFFSET ?`,
        uid,
        limit,
        offset
      ).toArray();
    } else {
      const countRes = this.ctx.storage.sql.exec<CountRow>(
        'SELECT COUNT(*) as cnt FROM reports'
      ).toArray();
      totalCount = countRes.length > 0 ? Number(countRes[0].cnt) : 0;

      rows = this.ctx.storage.sql.exec<ReportRow>(
        `SELECT id, reporter_uid, reported_uid, match_id, reason, reported_nickname, answers_json, created_at, details
         FROM reports
         ORDER BY created_at DESC
         LIMIT ? OFFSET ?`,
        limit,
        offset
      ).toArray();
    }

    const reports: ReportEntry[] = rows.map((r) => {
      let answers: string[] = [];
      try {
        answers = JSON.parse(r.answers_json);
      } catch {
        // yoksay
      }
      return {
        id: r.id,
        reporterUid: r.reporter_uid,
        reportedUid: r.reported_uid,
        matchId: r.match_id,
        reason: r.reason,
        reportedNickname: r.reported_nickname,
        answers,
        createdAt: r.created_at,
        details: r.details ?? null,
      };
    });

    return { reports, total: totalCount };
  }

  /**
   * Bildirilen oyunculara göre bildirim sayımlarını özetler.
   */
  async getSummary(limit = 50): Promise<ReportSummaryEntry[]> {
    this.ensureSchema();

    const maxLimit = Math.min(100, Math.max(1, limit));
    const rows = this.ctx.storage.sql.exec<SummaryRow>(
      `SELECT reported_uid, reported_nickname, COUNT(*) as report_count, MAX(created_at) as last_reported_at
       FROM reports
       GROUP BY reported_uid
       ORDER BY report_count DESC, last_reported_at DESC
       LIMIT ?`,
      maxLimit
    ).toArray();

    return rows.map((r) => ({
      reportedUid: r.reported_uid,
      reportedNickname: r.reported_nickname,
      reportCount: Number(r.report_count),
      lastReportedAt: Number(r.last_reported_at),
    }));
  }

  /**
   * Profil fotoğrafı (`profile_photo`) sebebiyle bildirilen kullanıcıları
   * tekil şikayetçi sayısı ve son bildirim zamanı ile özetler.
   */
  async getPhotoReportSummaries(): Promise<PhotoReportAggregate[]> {
    this.ensureSchema();

    const rows = this.ctx.storage.sql
      .exec<{
        reported_uid: string;
        report_count: number;
        last_reported_at: number;
      }>(
        `SELECT
           reported_uid,
           COUNT(DISTINCT reporter_uid) as report_count,
           MAX(created_at) as last_reported_at
         FROM reports
         WHERE reason = 'profile_photo'
         GROUP BY reported_uid
         ORDER BY report_count DESC, last_reported_at DESC`
      )
      .toArray();

    return rows.map((r) => ({
      uid: r.reported_uid,
      reportCount: Number(r.report_count),
      lastReportedAtMs: Number(r.last_reported_at),
    }));
  }

  /**
   * Belirtilen hedef kullanıcıya ait `profile_photo` bildirimlerini siler.
   * Profilin `photo_blocked` durumunu değiştirmez.
   */
  async deletePhotoReportsForUser(uid: string): Promise<{ deleted: number }> {
    this.ensureSchema();

    return this.runSync(() => {
      const countRows = this.ctx.storage.sql
        .exec<CountRow>(
          "SELECT COUNT(*) as cnt FROM reports WHERE reported_uid = ? AND reason = 'profile_photo'",
          uid
        )
        .toArray();
      const deleted = countRows.length > 0 ? Number(countRows[0].cnt) : 0;

      if (deleted > 0) {
        this.ctx.storage.sql.exec(
          "DELETE FROM reports WHERE reported_uid = ? AND reason = 'profile_photo'",
          uid
        );
      }

      return { deleted };
    });
  }

  /**
   * Şikayet edilen kullanıcı başına tüm sebepleri tekil şikayetçi sayısı,
   * toplam satır sayısı ve sebep kırılımıyla özetler.
   */
  async getUserReportSummaries(
    reasonFilter: UserReportReason | 'all' = 'all'
  ): Promise<UserReportAggregate[]> {
    this.ensureSchema();

    const baseSelect = `
      SELECT
        reported_uid,
        COUNT(DISTINCT reporter_uid) as reporter_count,
        COUNT(*) as total_reports,
        COUNT(DISTINCT CASE WHEN reason = 'inappropriate_nickname' THEN reporter_uid END) as cnt_inappropriate_nickname,
        COUNT(DISTINCT CASE WHEN reason = 'cheating' THEN reporter_uid END) as cnt_cheating,
        COUNT(DISTINCT CASE WHEN reason = 'profile_photo' THEN reporter_uid END) as cnt_profile_photo,
        COUNT(DISTINCT CASE WHEN reason = 'other' THEN reporter_uid END) as cnt_other,
        MAX(created_at) as last_reported_at
      FROM reports
      GROUP BY reported_uid
    `;

    type UserReportRow = {
      reported_uid: string;
      reporter_count: number;
      total_reports: number;
      cnt_inappropriate_nickname: number;
      cnt_cheating: number;
      cnt_profile_photo: number;
      cnt_other: number;
      last_reported_at: number;
    };

    const rows =
      reasonFilter !== 'all'
        ? this.ctx.storage.sql
            .exec<UserReportRow>(
              `${baseSelect}
               HAVING COUNT(CASE WHEN reason = ? THEN 1 END) > 0
               ORDER BY reporter_count DESC, last_reported_at DESC`,
              reasonFilter
            )
            .toArray()
        : this.ctx.storage.sql
            .exec<UserReportRow>(
              `${baseSelect}
               ORDER BY reporter_count DESC, last_reported_at DESC`
            )
            .toArray();

    const otherDetailRows = this.ctx.storage.sql
      .exec<{
        id: string;
        reported_uid: string;
        details: string;
        created_at: number;
      }>(
        `SELECT id, reported_uid, details, created_at
         FROM reports
         WHERE reason = 'other' AND details IS NOT NULL AND details != ''
         ORDER BY created_at DESC, id DESC`
      )
      .toArray();

    const otherDetailsByUid = new Map<string, UserReportOtherDetail[]>();
    for (const d of otherDetailRows) {
      let list = otherDetailsByUid.get(d.reported_uid);
      if (!list) {
        list = [];
        otherDetailsByUid.set(d.reported_uid, list);
      }
      if (list.length < 10) {
        list.push({
          id: d.id,
          details: d.details,
          createdAt: Number(d.created_at),
        });
      }
    }

    return rows.map((r) => ({
      uid: r.reported_uid,
      reporterCount: Number(r.reporter_count),
      totalReports: Number(r.total_reports),
      byReason: {
        inappropriate_nickname: Number(r.cnt_inappropriate_nickname),
        cheating: Number(r.cnt_cheating),
        profile_photo: Number(r.cnt_profile_photo),
        other: Number(r.cnt_other),
      },
      lastReportedAtMs: Number(r.last_reported_at),
      otherDetails: otherDetailsByUid.get(r.reported_uid) ?? [],
    }));
  }

  /**
   * Hesap silme (DELETE /me) akışında:
   * 1. Silinen kullanıcının GÖNDERDİĞİ şikayetlerde `reporter_uid` geri çevrilemez
   *    biçimde anonimleştirilir (`deleted:<reportId>`) ve `details` NULL yapılır.
   * 2. Silinen kullanıcı HAKKINDAKİ şikayetlerde moderasyon kaydı (90 gün) korunur,
   *    ancak `reported_nickname` kişisel verisi temizlenir (`''`).
   */
  async anonymizeDeletedUser(uid: string): Promise<{
    readonly anonymizedAsReporter: number;
    readonly clearedNicknameAsReported: number;
  }> {
    this.ensureSchema();

    return this.runSync(() => {
      const reporterCountRows = this.ctx.storage.sql
        .exec<CountRow>(
          'SELECT COUNT(*) as cnt FROM reports WHERE reporter_uid = ?',
          uid
        )
        .toArray();
      const anonymizedAsReporter =
        reporterCountRows.length > 0 ? Number(reporterCountRows[0].cnt) : 0;

      if (anonymizedAsReporter > 0) {
        this.ctx.storage.sql.exec(
          "UPDATE reports SET reporter_uid = 'deleted:' || id, details = NULL WHERE reporter_uid = ?",
          uid
        );
      }

      const reportedCountRows = this.ctx.storage.sql
        .exec<CountRow>(
          "SELECT COUNT(*) as cnt FROM reports WHERE reported_uid = ? AND reported_nickname != ''",
          uid
        )
        .toArray();
      const clearedNicknameAsReported =
        reportedCountRows.length > 0 ? Number(reportedCountRows[0].cnt) : 0;

      if (clearedNicknameAsReported > 0) {
        this.ctx.storage.sql.exec(
          "UPDATE reports SET reported_nickname = '' WHERE reported_uid = ? AND reported_nickname != ''",
          uid
        );
      }

      return { anonymizedAsReporter, clearedNicknameAsReported };
    });
  }

  /**
   * Geriye dönük uyumluluk: silinen raporlayanın hem serbest metnini hem kimliğini anonimleştirir.
   */
  async clearDetailsByReporter(reporterUid: string): Promise<{ cleared: number }> {
    const res = await this.anonymizeDeletedUser(reporterUid);
    return { cleared: res.anonymizedAsReporter };
  }

  /**
   * Belirtilen hedef kullanıcıya ait tüm şikayetleri veya belirli bir sebebe
   * ait şikayet satırlarını siler. Profilin `photo_blocked` durumunu değiştirmez.
   */
  async deleteUserReports(
    uid: string,
    reason?: UserReportReason
  ): Promise<{ deleted: number }> {
    this.ensureSchema();

    return this.runSync(() => {
      const countRows = reason
        ? this.ctx.storage.sql
            .exec<CountRow>(
              'SELECT COUNT(*) as cnt FROM reports WHERE reported_uid = ? AND reason = ?',
              uid,
              reason
            )
            .toArray()
        : this.ctx.storage.sql
            .exec<CountRow>(
              'SELECT COUNT(*) as cnt FROM reports WHERE reported_uid = ?',
              uid
            )
            .toArray();
      const deleted = countRows.length > 0 ? Number(countRows[0].cnt) : 0;

      if (deleted > 0) {
        if (reason) {
          this.ctx.storage.sql.exec(
            'DELETE FROM reports WHERE reported_uid = ? AND reason = ?',
            uid,
            reason
          );
        } else {
          this.ctx.storage.sql.exec(
            'DELETE FROM reports WHERE reported_uid = ?',
            uid
          );
        }
      }

      return { deleted };
    });
  }

  /**
   * 90 günden eski bildirimleri ve süresi dolmuş / üst sınırı aşan itirazları siler.
   */
  async alarm(): Promise<void> {
    const nowMs = Date.now();
    await this.pruneExpiredReports(nowMs);
    await this.pruneExpiredObjections(nowMs);
    await this.schedulePruneAlarm(nowMs);
  }

  private runSync<T>(fn: () => T): T {
    if (typeof this.ctx.storage.transactionSync === 'function') {
      return this.ctx.storage.transactionSync(fn);
    }
    return fn();
  }

  /**
   * Kimliksiz toplu itiraz/öneri sayacını artırır.
   * ÖNEMLİ: uid, matchId, tur veya deneme bilgisi hiçbir tabloya yazılmaz.
   */
  async recordObjection(params: {
    readonly questionId: string;
    readonly normalizedWord: string;
    readonly displayWord: string;
    readonly type: ObjectionType;
    readonly nowMs?: number;
    readonly ttlDays?: number;
    readonly maxRecords?: number;
  }): Promise<ObjectionEntry> {
    this.ensureSchema();

    const nowMs = params.nowMs ?? Date.now();
    const ttlDays = params.ttlDays ?? getObjectionsTtlDays(this.env);
    const maxRecords = params.maxRecords ?? getObjectionsMaxRecords(this.env);

    const entry = this.runSync(() => {
      // 1. Gösterim yazımı frekansını güncelle
      this.ctx.storage.sql.exec(
        `INSERT INTO objection_display_variants (
          question_id, normalized_word, type, display_word, count, last_at_ms
        ) VALUES (?, ?, ?, ?, 1, ?)
        ON CONFLICT(question_id, normalized_word, type, display_word)
        DO UPDATE SET
          count = count + 1,
          last_at_ms = excluded.last_at_ms`,
        params.questionId,
        params.normalizedWord,
        params.type,
        params.displayWord,
        nowMs
      );

      // 2. En sık görülen gösterim yazımını seç (eşitlikte en son görülen)
      const topVariant = this.ctx.storage.sql
        .exec<DisplayVariantRow>(
          `SELECT display_word
           FROM objection_display_variants
           WHERE question_id = ? AND normalized_word = ? AND type = ?
           ORDER BY count DESC, last_at_ms DESC
           LIMIT 1`,
          params.questionId,
          params.normalizedWord,
          params.type
        )
        .toArray();
      const resolvedDisplayWord =
        topVariant.length > 0 ? topVariant[0].display_word : params.displayWord;

      // 3. Ana toplu sayaç kaydını ekle veya artır
      this.ctx.storage.sql.exec(
        `INSERT INTO objections (
          question_id, normalized_word, type, count, display_word, first_at_ms, last_at_ms
        ) VALUES (?, ?, ?, 1, ?, ?, ?)
        ON CONFLICT(question_id, normalized_word, type)
        DO UPDATE SET
          count = count + 1,
          display_word = excluded.display_word,
          last_at_ms = excluded.last_at_ms`,
        params.questionId,
        params.normalizedWord,
        params.type,
        resolvedDisplayWord,
        nowMs,
        nowMs
      );

      const saved = this.ctx.storage.sql
        .exec<ObjectionRow>(
          `SELECT question_id, normalized_word, type, count, display_word, first_at_ms, last_at_ms
           FROM objections
           WHERE question_id = ? AND normalized_word = ? AND type = ?
           LIMIT 1`,
          params.questionId,
          params.normalizedWord,
          params.type
        )
        .toArray()[0];

      // 4. Fırsatçı TTL ve üst sınır budaması
      this.pruneExpiredObjectionsSync(nowMs, ttlDays, maxRecords);

      return {
        questionId: saved.question_id,
        normalizedWord: saved.normalized_word,
        displayWord: saved.display_word,
        type: saved.type as ObjectionType,
        count: Number(saved.count),
        firstAtMs: Number(saved.first_at_ms),
        lastAtMs: Number(saved.last_at_ms),
      };
    });

    await this.schedulePruneAlarm(nowMs);
    return entry;
  }

  /**
   * Yönetici okuma: questionId'ye göre gruplanmış, toplam sayıya göre azalan, tür kırılımlı liste.
   */
  async getObjectionsAdmin(params?: {
    readonly limit?: number;
    readonly questionId?: string;
    readonly type?: ObjectionType;
  }): Promise<{
    readonly questions: ObjectionQuestionGroup[];
    readonly totalQuestions: number;
    readonly totalRecords: number;
  }> {
    this.ensureSchema();

    const maxQuestions = Math.min(200, Math.max(1, params?.limit ?? 50));
    const whereClauses: string[] = [];
    const bindArgs: (string | number)[] = [];

    if (params?.questionId && params.questionId.trim().length > 0) {
      whereClauses.push('question_id = ?');
      bindArgs.push(params.questionId.trim());
    }
    if (params?.type) {
      whereClauses.push('type = ?');
      bindArgs.push(params.type);
    }

    const whereSql =
      whereClauses.length > 0 ? `WHERE ${whereClauses.join(' AND ')}` : '';

    const rows = this.ctx.storage.sql
      .exec<ObjectionRow>(
        `SELECT question_id, normalized_word, type, count, display_word, first_at_ms, last_at_ms
         FROM objections
         ${whereSql}
         ORDER BY count DESC, last_at_ms DESC`,
        ...bindArgs
      )
      .toArray();

    const grouped = new Map<
      string,
      {
        totalCount: number;
        lastAtMs: number;
        byType: {
          typo_in_answer: number;
          should_accept: number;
          suggestion: number;
        };
        items: {
          word: string;
          normalizedWord: string;
          type: ObjectionType;
          count: number;
          firstAtMs: number;
          lastAtMs: number;
        }[];
      }
    >();

    for (const r of rows) {
      const qId = r.question_id;
      const cnt = Number(r.count);
      const t = r.type as ObjectionType;
      const lastAt = Number(r.last_at_ms);

      let g = grouped.get(qId);
      if (!g) {
        g = {
          totalCount: 0,
          lastAtMs: 0,
          byType: {
            typo_in_answer: 0,
            should_accept: 0,
            suggestion: 0,
          },
          items: [],
        };
        grouped.set(qId, g);
      }

      g.totalCount += cnt;
      if (lastAt > g.lastAtMs) g.lastAtMs = lastAt;
      if (t === 'typo_in_answer' || t === 'should_accept' || t === 'suggestion') {
        g.byType[t] += cnt;
      }

      g.items.push({
        word: r.display_word,
        normalizedWord: r.normalized_word,
        type: t,
        count: cnt,
        firstAtMs: Number(r.first_at_ms),
        lastAtMs: lastAt,
      });
    }

    const sortedGroups: ObjectionQuestionGroup[] = Array.from(grouped.entries())
      .sort((a, b) => {
        if (b[1].totalCount !== a[1].totalCount) {
          return b[1].totalCount - a[1].totalCount;
        }
        return b[1].lastAtMs - a[1].lastAtMs;
      })
      .slice(0, maxQuestions)
      .map(([questionId, g]) => ({
        questionId,
        totalCount: g.totalCount,
        byType: g.byType,
        items: g.items,
      }));

    return {
      questions: sortedGroups,
      totalQuestions: grouped.size,
      totalRecords: rows.length,
    };
  }

  /**
   * Yönetici silme: belirtilen (questionId, normalizedWord, type) kaydını
   * hem `objections` hem `objection_display_variants` tablolarından aynı işlemde siler.
   * İdempotenttir; kayıt yoksa deleted: 0 döner.
   */
  async deleteObjection(params: {
    readonly questionId: string;
    readonly normalizedWord: string;
    readonly type: ObjectionType;
  }): Promise<{ readonly ok: true; readonly deleted: number }> {
    this.ensureSchema();

    const deleted = this.runSync(() => {
      const existing = this.ctx.storage.sql
        .exec<CountRow>(
          `SELECT COUNT(*) as cnt
           FROM objections
           WHERE question_id = ? AND normalized_word = ? AND type = ?`,
          params.questionId,
          params.normalizedWord,
          params.type
        )
        .toArray();
      const count = existing.length > 0 ? Number(existing[0].cnt) : 0;

      this.ctx.storage.sql.exec(
        `DELETE FROM objection_display_variants
         WHERE question_id = ? AND normalized_word = ? AND type = ?`,
        params.questionId,
        params.normalizedWord,
        params.type
      );

      this.ctx.storage.sql.exec(
        `DELETE FROM objections
         WHERE question_id = ? AND normalized_word = ? AND type = ?`,
        params.questionId,
        params.normalizedWord,
        params.type
      );

      return count;
    });

    return { ok: true, deleted };
  }

  /**
   * Testler ve bakım için TTL + kayıt üst sınırı budamasını tetikler.
   */
  async pruneExpiredObjections(
    nowMs = Date.now(),
    ttlDays?: number,
    maxRecords?: number
  ): Promise<{ readonly deletedByTtl: number; readonly deletedByCap: number }> {
    this.ensureSchema();
    const effectiveTtlDays = ttlDays ?? getObjectionsTtlDays(this.env);
    const effectiveMaxRecords = maxRecords ?? getObjectionsMaxRecords(this.env);
    return this.runSync(() =>
      this.pruneExpiredObjectionsSync(nowMs, effectiveTtlDays, effectiveMaxRecords)
    );
  }

  private pruneExpiredObjectionsSync(
    nowMs: number,
    ttlDays: number,
    maxRecords: number
  ): { readonly deletedByTtl: number; readonly deletedByCap: number } {
    const cutoff = nowMs - ttlDays * 24 * 60 * 60 * 1000;

    const expiredKeys = this.ctx.storage.sql
      .exec<ObjectionKeyRow>(
        'SELECT question_id, normalized_word, type FROM objections WHERE last_at_ms < ?',
        cutoff
      )
      .toArray();

    for (const k of expiredKeys) {
      this.ctx.storage.sql.exec(
        'DELETE FROM objection_display_variants WHERE question_id = ? AND normalized_word = ? AND type = ?',
        k.question_id,
        k.normalized_word,
        k.type
      );
      this.ctx.storage.sql.exec(
        'DELETE FROM objections WHERE question_id = ? AND normalized_word = ? AND type = ?',
        k.question_id,
        k.normalized_word,
        k.type
      );
    }

    let deletedByCap = 0;
    const countRow = this.ctx.storage.sql
      .exec<CountRow>('SELECT COUNT(*) as cnt FROM objections')
      .toArray();
    const total = countRow.length > 0 ? Number(countRow[0].cnt) : 0;

    if (total > maxRecords) {
      const overflow = total - maxRecords;
      const oldestKeys = this.ctx.storage.sql
        .exec<ObjectionKeyRow>(
          `SELECT question_id, normalized_word, type
           FROM objections
           ORDER BY last_at_ms ASC, count ASC
           LIMIT ?`,
          overflow
        )
        .toArray();

      for (const k of oldestKeys) {
        this.ctx.storage.sql.exec(
          'DELETE FROM objection_display_variants WHERE question_id = ? AND normalized_word = ? AND type = ?',
          k.question_id,
          k.normalized_word,
          k.type
        );
        this.ctx.storage.sql.exec(
          'DELETE FROM objections WHERE question_id = ? AND normalized_word = ? AND type = ?',
          k.question_id,
          k.normalized_word,
          k.type
        );
        deletedByCap += 1;
      }
    }

    return {
      deletedByTtl: expiredKeys.length,
      deletedByCap,
    };
  }

  private async pruneExpiredReports(nowMs: number): Promise<void> {
    const ninetyDaysMs = 90 * 24 * 60 * 60 * 1000;
    const cutoff = nowMs - ninetyDaysMs;
    this.ctx.storage.sql.exec(
      'DELETE FROM reports WHERE created_at < ?',
      cutoff
    );
  }

  private async schedulePruneAlarm(nowMs: number): Promise<void> {
    // 24 saat sonrasına alarm kur
    const currentAlarm = await this.ctx.storage.getAlarm();
    if (currentAlarm === null || currentAlarm <= nowMs) {
      await this.ctx.storage.setAlarm(nowMs + 24 * 60 * 60 * 1000);
    }
  }
}

