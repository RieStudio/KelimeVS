import { DurableObject } from 'cloudflare:workers';
import { ECONOMY_CONFIG_DEFAULTS, getEconomyConfig } from './economyConfig';
import type { Env } from './index';
import { getIstanbulWeekInfo, type IstanbulWeekInfo, type LeaderboardSeedEntry } from './weekInfo';
import { resolveDisplayName } from './displayName';
import { normalizeAvatarId } from './avatars';
import { normalizeGooglePhotoUrl } from './photoUrl';

export { getIstanbulWeekInfo, type IstanbulWeekInfo, type LeaderboardSeedEntry };

export const LEADERBOARD_TOP_LIMIT = 100;
export const LEADERBOARD_TOP_CACHE_TTL_MS = 30_000;
export const DEFAULT_PAIR_WIN_CAP = ECONOMY_CONFIG_DEFAULTS.leaderboard.pairWinCap;

export interface LeaderboardEntry {
  readonly rank: number;
  readonly uid: string;
  readonly nickname: string;
  readonly wins: number;
  readonly isMe: boolean;
  readonly frame?: string;
  readonly avatarId?: string;
  readonly photoUrl?: string | null;
}

export interface LeaderboardMe {
  readonly rank: number;
  readonly wins: number;
}

export interface LeaderboardResponse {
  readonly weekKey: string;
  readonly endsAt: number;
  readonly top: readonly LeaderboardEntry[];
  readonly me: LeaderboardMe | null;
}

export interface RecordMatchResultParams {
  readonly matchId: string;
  readonly winnerUid: string;
  readonly winnerNickname: string | null;
  readonly loserUid: string;
  readonly loserNickname: string | null;
  readonly finishedAtMs?: number;
  readonly deletedUids?: readonly string[];
  readonly skipPairWins?: boolean;
  readonly winnerFrame?: string;
  readonly winnerAvatarId?: string;
  readonly winnerPhotoUrl?: string | null;
}

export interface RecordMatchResultResult {
  readonly ok: boolean;
  readonly alreadyProcessed?: boolean;
  readonly capped?: boolean;
}

interface CachedLeaderboardTopItem {
  readonly rank: number;
  readonly uid: string;
  readonly nickname: string;
  readonly wins: number;
  readonly frame: string;
  readonly avatarId: string;
  readonly photoUrl: string | null;
}

interface TopCacheEntry {
  readonly weekKey: string;
  readonly cachedAtMs: number;
  readonly items: readonly CachedLeaderboardTopItem[];
}

export class Leaderboard extends DurableObject<Env> {
  private initialized = false;
  private topCache: TopCacheEntry | null = null;

  constructor(ctx: DurableObjectState, env: Env) {
    super(ctx, env);
  }

  private invalidateTopCache(): void {
    this.topCache = null;
  }

  private get pairWinCap(): number {
    return getEconomyConfig(this.env).leaderboard.pairWinCap;
  }

  private ensureSchema(): void {
    if (this.initialized) return;

    this.ctx.storage.sql.exec(`
      CREATE TABLE IF NOT EXISTS week_wins (
        week_key TEXT NOT NULL,
        uid TEXT NOT NULL,
        nickname TEXT,
        wins INTEGER NOT NULL DEFAULT 0,
        losses INTEGER NOT NULL DEFAULT 0,
        reached_at INTEGER NOT NULL,
        PRIMARY KEY (week_key, uid)
      );

      CREATE TABLE IF NOT EXISTS pair_wins (
        week_key TEXT NOT NULL,
        winner_uid TEXT NOT NULL,
        loser_uid TEXT NOT NULL,
        count INTEGER NOT NULL DEFAULT 0,
        PRIMARY KEY (week_key, winner_uid, loser_uid)
      );

      CREATE TABLE IF NOT EXISTS processed_matches (
        match_id TEXT PRIMARY KEY,
        processed_at INTEGER NOT NULL
      );

      CREATE INDEX IF NOT EXISTS idx_week_wins_leaderboard ON week_wins (week_key, wins, losses, reached_at);
      CREATE INDEX IF NOT EXISTS idx_processed_matches_at ON processed_matches (processed_at);
    `);

    // PRAGMA ile week_wins tablosunda frame kolonunun varlığı kontrol edilir, yoksa ALTER çalıştırılır
    const weekWinsCols = this.ctx.storage.sql
      .exec<{ name: string }>('PRAGMA table_info(week_wins)')
      .toArray();
    const hasFrameCol = weekWinsCols.some((c) => c.name === 'frame');
    if (!hasFrameCol) {
      this.ctx.storage.sql.exec(
        "ALTER TABLE week_wins ADD COLUMN frame TEXT NOT NULL DEFAULT 'classic'"
      );
    }

    const hasAvatarIdCol = weekWinsCols.some((c) => c.name === 'avatar_id');
    if (!hasAvatarIdCol) {
      try {
        this.ctx.storage.sql.exec(
          "ALTER TABLE week_wins ADD COLUMN avatar_id TEXT NOT NULL DEFAULT 'm1'"
        );
      } catch (err) {
        const msg = err instanceof Error ? err.message : String(err);
        if (!msg.includes('duplicate column name')) {
          throw err;
        }
      }
    }

    const hasPhotoUrlCol = weekWinsCols.some((c) => c.name === 'photo_url');
    if (!hasPhotoUrlCol) {
      try {
        this.ctx.storage.sql.exec(
          'ALTER TABLE week_wins ADD COLUMN photo_url TEXT'
        );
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
   * 14 günden eski işlenmiş maçları ve 8 haftadan eski sıralama verilerini temizler.
   */
  cleanupOldData(nowMs: number = Date.now()): void {
    this.ensureSchema();

    const matchesCutoffMs = nowMs - 14 * 86400 * 1000;
    this.ctx.storage.sql.exec(
      'DELETE FROM processed_matches WHERE processed_at < ?',
      matchesCutoffMs
    );

    const weekCutoffInfo = getIstanbulWeekInfo(new Date(nowMs - 8 * 7 * 86400 * 1000));
    this.ctx.storage.sql.exec(
      'DELETE FROM week_wins WHERE week_key < ?',
      weekCutoffInfo.weekKey
    );
    this.ctx.storage.sql.exec(
      'DELETE FROM pair_wins WHERE week_key < ?',
      weekCutoffInfo.weekKey
    );

    this.invalidateTopCache();
  }

  /**
   * Maç sonucunu liderlik tablosuna kaydeder.
   * - matchId idempotenttir.
   * - Aynı rakibe karşı haftada en fazla varsayılan 60 galibiyet sayılır (LEADERBOARD_PAIR_WIN_CAP ile ayarlanabilir).
   * - Takma adı olmayan oyuncu tabloya yazılmaz.
   */
  async recordMatchResult(params: RecordMatchResultParams): Promise<RecordMatchResultResult> {
    this.ensureSchema();

    // 1. İdempotentlik kontrolü
    const existing = this.ctx.storage.sql.exec(
      'SELECT match_id FROM processed_matches WHERE match_id = ? LIMIT 1',
      params.matchId
    ).toArray();

    if (existing.length > 0) {
      return { ok: true, alreadyProcessed: true };
    }

    const nowMs = params.finishedAtMs ?? Date.now();
    const weekInfo = getIstanbulWeekInfo(new Date(nowMs));
    const weekKey = weekInfo.weekKey;

    // 2. Anti-farming / Pair win sınırı kontrolü (aynı rakibe haftada en fazla varsayılan 20 galibiyet)
    // Silinmiş kullanıcı varsa pair_wins'e yazılmaz.
    const isWinnerDeleted = params.deletedUids?.includes(params.winnerUid) ?? false;
    const isLoserDeleted = params.deletedUids?.includes(params.loserUid) ?? false;
    const shouldSkipPairWins = params.skipPairWins || isWinnerDeleted || isLoserDeleted;

    let isCapped = false;
    if (!shouldSkipPairWins) {
      const cap = this.pairWinCap;
      const pairRows = this.ctx.storage.sql.exec<{ count: number }>(
        'SELECT count FROM pair_wins WHERE week_key = ? AND winner_uid = ? AND loser_uid = ? LIMIT 1',
        weekKey,
        params.winnerUid,
        params.loserUid
      ).toArray();

      const currentPairCount = pairRows.length > 0 ? pairRows[0].count : 0;
      isCapped = cap > 0 && currentPairCount >= cap;

      // İkili galibiyet sayısını güncelle
      this.ctx.storage.sql.exec(
        `INSERT INTO pair_wins (week_key, winner_uid, loser_uid, count)
         VALUES (?, ?, ?, 1)
         ON CONFLICT(week_key, winner_uid, loser_uid) DO UPDATE SET count = count + 1`,
        weekKey,
        params.winnerUid,
        params.loserUid
      );
    }

    // 3. Kazananı güncelle (silinmemişse, sınır aşılmadıysa ve takma adı varsa)
    const winnerNick = params.winnerNickname?.trim()
      ? resolveDisplayName({
          nickname: params.winnerNickname,
          uid: params.winnerUid,
        })
      : undefined;
    const winnerFrame = params.winnerFrame?.trim() || 'classic';
    const winnerAvatarId = normalizeAvatarId(params.winnerAvatarId);
    const winnerPhotoUrl = normalizeGooglePhotoUrl(params.winnerPhotoUrl);
    if (winnerNick && !isCapped && !isWinnerDeleted) {
      this.ctx.storage.sql.exec(
        `INSERT INTO week_wins (week_key, uid, nickname, wins, losses, reached_at, frame, avatar_id, photo_url)
         VALUES (?, ?, ?, 1, 0, ?, ?, ?, ?)
         ON CONFLICT(week_key, uid) DO UPDATE SET
           wins = wins + 1,
           nickname = excluded.nickname,
           reached_at = excluded.reached_at,
           frame = excluded.frame,
           avatar_id = excluded.avatar_id,
           photo_url = excluded.photo_url`,
        weekKey,
        params.winnerUid,
        winnerNick,
        nowMs,
        winnerFrame,
        winnerAvatarId,
        winnerPhotoUrl
      );
    }

    // 4. Kaybedeni güncelle (silinmemişse ve takma adı varsa mağlubiyet sayacı eşitlik sırası için artar)
    const loserNick = params.loserNickname?.trim()
      ? resolveDisplayName({
          nickname: params.loserNickname,
          uid: params.loserUid,
        })
      : undefined;
    if (loserNick && !isLoserDeleted) {
      this.ctx.storage.sql.exec(
        `INSERT INTO week_wins (week_key, uid, nickname, wins, losses, reached_at)
         VALUES (?, ?, ?, 0, 1, ?)
         ON CONFLICT(week_key, uid) DO UPDATE SET
           losses = losses + 1,
           nickname = excluded.nickname`,
        weekKey,
        params.loserUid,
        loserNick,
        nowMs
      );
    }

    // 5. İşlenen maçı kaydet
    this.ctx.storage.sql.exec(
      'INSERT INTO processed_matches (match_id, processed_at) VALUES (?, ?)',
      params.matchId,
      nowMs
    );

    // 6. Veri temizliği (önbelleği de geçersiz kılar)
    this.cleanupOldData(nowMs);
    this.invalidateTopCache();

    // 7. Tek alarm: sonraki temizlik alarmı yoksa 24 saat sonrasına kur
    const existingAlarm = await this.ctx.storage.getAlarm();
    if (existingAlarm === null) {
      await this.ctx.storage.setAlarm(nowMs + 24 * 3600 * 1000);
    }

    return { ok: true, capped: isCapped };
  }

  /**
   * Kullanıcının haftalık galibiyet ve ikili galibiyet (pair_wins) verilerini kalıcı olarak siler.
   */
  async deleteUserData(uid: string): Promise<void> {
    this.ensureSchema();
    const effectiveUid = uid.trim();
    if (!effectiveUid) return;

    this.ctx.storage.sql.exec('DELETE FROM week_wins WHERE uid = ?', effectiveUid);
    this.ctx.storage.sql.exec(
      'DELETE FROM pair_wins WHERE winner_uid = ? OR loser_uid = ?',
      effectiveUid,
      effectiveUid
    );
    this.invalidateTopCache();
  }

  /**
   * Kullanıcının takma adı değiştiğinde mevcut tablodaki satırlarını günceller.
   */
  async updateNickname(uid: string, nickname: string): Promise<void> {
    this.ensureSchema();
    const trimmed = nickname.trim();
    if (!trimmed) return;

    this.ctx.storage.sql.exec(
      'UPDATE week_wins SET nickname = ? WHERE uid = ?',
      trimmed,
      uid
    );
    this.invalidateTopCache();
  }

  /**
   * Kullanıcının avatar çerçevesi değiştiğinde mevcut tablodaki satırlarını günceller.
   */
  async updateFrame(uid: string, frame: string): Promise<void> {
    this.ensureSchema();
    const trimmed = frame.trim();
    if (!trimmed) return;

    this.ctx.storage.sql.exec(
      'UPDATE week_wins SET frame = ? WHERE uid = ?',
      trimmed,
      uid
    );
    this.invalidateTopCache();
  }

  /**
   * Kullanıcının avatar kimliği değiştiğinde mevcut tablodaki satırlarını günceller.
   */
  async updateAvatar(uid: string, avatarId: string): Promise<void> {
    this.ensureSchema();
    const normalized = normalizeAvatarId(avatarId);

    this.ctx.storage.sql.exec(
      'UPDATE week_wins SET avatar_id = ? WHERE uid = ?',
      normalized,
      uid
    );
    this.invalidateTopCache();
  }

  /**
   * Kullanıcının etkin Google fotoğrafı URL'si değiştiğinde mevcut tablodaki satırlarını günceller.
   */
  async updatePhotoUrl(uid: string, photoUrl: string | null): Promise<void> {
    this.ensureSchema();
    const normalized = normalizeGooglePhotoUrl(photoUrl);

    this.ctx.storage.sql.exec(
      'UPDATE week_wins SET photo_url = ? WHERE uid = ?',
      normalized,
      uid
    );
    this.invalidateTopCache();
  }

  /**
   * Yerel test için toplu sahte oyuncu verisi ekler.
   * Güvenlik: Yalnızca 'seed_' ile başlayan UID'leri kabul eder; gerçek kullanıcılara dokunmaz.
   */
  async seedUsers(
    entries: readonly LeaderboardSeedEntry[],
    atMs: number = Date.now(),
    allowedMeUid?: string
  ): Promise<{ inserted: number }> {
    this.ensureSchema();

    const weekInfo = getIstanbulWeekInfo(new Date(atMs));
    const weekKey = weekInfo.weekKey;

    let inserted = 0;
    for (const entry of entries) {
      const isSeed = entry.uid.startsWith('seed_');
      const isAllowedMe = Boolean(allowedMeUid && entry.uid === allowedMeUid);
      if (!isSeed && !isAllowedMe) {
        continue;
      }
      const nickname = entry.nickname.trim();
      if (!nickname) {
        continue;
      }
      const frame = entry.frame.trim() || 'classic';
      const avatarId = normalizeAvatarId(entry.avatarId);
      const photoUrl = normalizeGooglePhotoUrl(entry.photoUrl);
      const wins = Math.max(0, Math.floor(entry.wins));
      const losses = Math.max(0, Math.floor(entry.losses));
      const reachedAt = entry.reachedAt || atMs;

      this.ctx.storage.sql.exec(
        `INSERT INTO week_wins (week_key, uid, nickname, wins, losses, reached_at, frame, avatar_id, photo_url)
         VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
         ON CONFLICT(week_key, uid) DO UPDATE SET
           nickname = excluded.nickname,
           wins = excluded.wins,
           losses = excluded.losses,
           reached_at = excluded.reached_at,
           frame = excluded.frame,
           avatar_id = excluded.avatar_id,
           photo_url = excluded.photo_url`,
        weekKey,
        entry.uid,
        nickname,
        wins,
        losses,
        reachedAt,
        frame,
        avatarId,
        photoUrl
      );
      inserted++;
    }

    if (inserted > 0) {
      this.invalidateTopCache();
    }
    return { inserted };
  }

  /**
   * Yerel test için eklenmiş 'seed_' ön ekli kayıtları liderlik tablosundan temizler.
   * Güvenlik: Yalnızca 'seed_%' desenine uyan kayıtları siler, gerçek kullanıcılara dokunmaz.
   */
  async clearSeedUsers(): Promise<{ deleted: number }> {
    this.ensureSchema();

    const countRow = this.ctx.storage.sql
      .exec<{ count: number }>("SELECT COUNT(*) as count FROM week_wins WHERE uid LIKE 'seed_%'")
      .toArray();
    const count = countRow[0]?.count ?? 0;

    this.ctx.storage.sql.exec("DELETE FROM week_wins WHERE uid LIKE 'seed_%'");
    this.ctx.storage.sql.exec(
      "DELETE FROM pair_wins WHERE winner_uid LIKE 'seed_%' OR loser_uid LIKE 'seed_%'"
    );
    this.invalidateTopCache();

    return { deleted: count };
  }

  /**
   * Yerel test için eklenmiş belirli bir test kullanıcısını liderlik tablosundan temizler.
   * Güvenlik: Yalnızca parametre olarak verilen uid'yi siler, diğer kullanıcılara dokunmaz.
   */
  async clearMeUser(uid: string): Promise<{ deleted: number }> {
    this.ensureSchema();
    const cleanUid = uid.trim();
    if (!cleanUid) {
      return { deleted: 0 };
    }

    const countRow = this.ctx.storage.sql
      .exec<{ count: number }>('SELECT COUNT(*) as count FROM week_wins WHERE uid = ?', cleanUid)
      .toArray();
    const count = countRow[0]?.count ?? 0;

    this.ctx.storage.sql.exec('DELETE FROM week_wins WHERE uid = ?', cleanUid);
    this.ctx.storage.sql.exec(
      'DELETE FROM pair_wins WHERE winner_uid = ? OR loser_uid = ?',
      cleanUid,
      cleanUid
    );
    this.invalidateTopCache();

    return { deleted: count };
  }

  /**
   * Haftalık liderlik tablosunu ve istek yapan kullanıcının sırasını getirir.
   */
  async getLeaderboard(callerUid?: string, atMs?: number): Promise<LeaderboardResponse> {
    this.ensureSchema();

    const nowMs = atMs ?? Date.now();
    const weekInfo = getIstanbulWeekInfo(new Date(nowMs));
    const weekKey = weekInfo.weekKey;
    const endsAt = weekInfo.endsAtMs;

    const isCacheValid =
      this.topCache !== null &&
      this.topCache.weekKey === weekKey &&
      nowMs >= this.topCache.cachedAtMs &&
      nowMs - this.topCache.cachedAtMs < LEADERBOARD_TOP_CACHE_TTL_MS;

    let cachedItems: readonly CachedLeaderboardTopItem[];
    if (isCacheValid && this.topCache !== null) {
      cachedItems = this.topCache.items;
    } else {
      const topCursor = this.ctx.storage.sql.exec<{
        rank: number;
        uid: string;
        nickname: string;
        wins: number;
        frame: string | null;
        avatar_id: string | null;
        photo_url: string | null;
      }>(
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
      );

      const topRows = topCursor.toArray();
      cachedItems = topRows.map((r) => ({
        rank: Number(r.rank),
        uid: String(r.uid),
        nickname: resolveDisplayName({
          nickname: r.nickname,
          uid: r.uid,
        }),
        wins: Number(r.wins),
        frame: r.frame || 'classic',
        avatarId: normalizeAvatarId(r.avatar_id),
        photoUrl: normalizeGooglePhotoUrl(r.photo_url),
      }));

      this.topCache = {
        weekKey,
        cachedAtMs: nowMs,
        items: cachedItems,
      };
    }

    const top: LeaderboardEntry[] = cachedItems.map((item) => ({
      rank: item.rank,
      uid: item.uid,
      nickname: item.nickname,
      wins: item.wins,
      isMe: callerUid ? item.uid === callerUid : false,
      frame: item.frame,
      avatarId: item.avatarId,
      photoUrl: item.photoUrl,
    }));

    let me: LeaderboardMe | null = null;
    const cleanCallerUid = callerUid?.trim();
    if (cleanCallerUid && cleanCallerUid.length > 0) {
      const topMatch = cachedItems.find((item) => item.uid === cleanCallerUid);
      if (topMatch) {
        me = {
          rank: topMatch.rank,
          wins: topMatch.wins,
        };
      } else {
        const userRows = this.ctx.storage.sql
          .exec<{
            wins: number;
            losses: number;
            reached_at: number;
            nickname: string | null;
          }>(
            'SELECT wins, losses, reached_at, nickname FROM week_wins WHERE week_key = ? AND uid = ? LIMIT 1',
            weekKey,
            cleanCallerUid
          )
          .toArray();

        if (userRows.length > 0) {
          const userRow = userRows[0];
          const uWins = Number(userRow.wins);
          const uLosses = Number(userRow.losses);
          const uReachedAt = Number(userRow.reached_at);
          const hasValidNickname =
            userRow.nickname !== null && userRow.nickname.trim().length > 0;

          if (uWins > 0 && hasValidNickname) {
            const aheadRows = this.ctx.storage.sql
              .exec<{ aheadCount: number }>(
                `SELECT COUNT(*) as aheadCount
                FROM week_wins
                WHERE week_key = ?
                  AND wins > 0
                  AND nickname IS NOT NULL
                  AND TRIM(nickname) != ''
                  AND (
                    wins > ?
                    OR (wins = ? AND losses < ?)
                    OR (wins = ? AND losses = ? AND reached_at < ?)
                    OR (wins = ? AND losses = ? AND reached_at = ? AND uid < ?)
                  )`,
                weekKey,
                uWins,
                uWins,
                uLosses,
                uWins,
                uLosses,
                uReachedAt,
                uWins,
                uLosses,
                uReachedAt,
                cleanCallerUid
              )
              .toArray();

            me = {
              rank: 1 + Number(aheadRows[0]?.aheadCount ?? 0),
              wins: uWins,
            };
          }
        }
      }
    }

    return {
      weekKey,
      endsAt,
      top,
      me,
    };
  }

  async alarm(): Promise<void> {
    this.ensureSchema();
    const nowMs = Date.now();
    this.cleanupOldData(nowMs);
    await this.ctx.storage.setAlarm(nowMs + 24 * 3600 * 1000);
  }

  async fetch(request: Request): Promise<Response> {
    const url = new URL(request.url);
    const callerUid = request.headers.get('X-User-Id') ?? undefined;

    if (request.method === 'DELETE' && (url.pathname === '/user' || url.pathname === '/me')) {
      if (callerUid) {
        await this.deleteUserData(callerUid);
      }
      return new Response(JSON.stringify({ ok: true }), {
        status: 200,
        headers: { 'Content-Type': 'application/json' },
      });
    }

    if (request.method === 'GET' && url.pathname === '/leaderboard') {
      const data = await this.getLeaderboard(callerUid);
      return new Response(JSON.stringify(data), {
        status: 200,
        headers: { 'Content-Type': 'application/json' },
      });
    }

    return new Response('Not Found', { status: 404 });
  }
}

