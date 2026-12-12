import { DurableObject } from 'cloudflare:workers';
import { FRIEND_CODE_ALPHABET } from './protocol';
import type { Env } from './index';

export const FRIEND_CODE_PREFIX = 'KV-';
export const FRIEND_CODE_BODY_LENGTH = 6;
export const MAX_FRIEND_CODE_GEN_ATTEMPTS = 30;

export interface FriendsLimitsEnv {
  readonly MAX_FRIENDS_PER_USER?: string;
  readonly MAX_FRIEND_REQUESTS_PER_DAY?: string;
  readonly MAX_PENDING_OUTGOING_FRIEND_REQUESTS?: string;
  readonly MAX_PENDING_INCOMING_FRIEND_REQUESTS?: string;
  readonly FRIEND_REQUEST_COOLDOWN_HOURS?: string;
  readonly MAX_FRIEND_CODE_ATTEMPTS_PER_HOUR?: string;
  readonly FRIEND_REQUEST_TTL_DAYS?: string;
}

export interface FriendsLimitsConfig {
  readonly maxFriendsPerUser: number;
  readonly maxRequestsPerDay: number;
  readonly maxPendingOutgoing: number;
  readonly maxPendingIncoming: number;
  readonly cooldownMs: number;
  readonly maxCodeAttemptsPerHour: number;
  readonly requestTtlMs: number;
  readonly refreshStaleMs: number;
  readonly refreshMaxPerCall: number;
}

function parsePositiveInt(raw: string | undefined, fallback: number): number {
  if (!raw) return fallback;
  const parsed = parseInt(raw, 10);
  return Number.isFinite(parsed) && parsed > 0 ? parsed : fallback;
}

export function getFriendsLimits(env?: FriendsLimitsEnv): FriendsLimitsConfig {
  const cooldownHours = parsePositiveInt(env?.FRIEND_REQUEST_COOLDOWN_HOURS, 24);
  const ttlDays = parsePositiveInt(env?.FRIEND_REQUEST_TTL_DAYS, 30);
  return {
    maxFriendsPerUser: parsePositiveInt(env?.MAX_FRIENDS_PER_USER, 100),
    maxRequestsPerDay: parsePositiveInt(env?.MAX_FRIEND_REQUESTS_PER_DAY, 20),
    maxPendingOutgoing: parsePositiveInt(env?.MAX_PENDING_OUTGOING_FRIEND_REQUESTS, 50),
    maxPendingIncoming: parsePositiveInt(env?.MAX_PENDING_INCOMING_FRIEND_REQUESTS, 50),
    cooldownMs: cooldownHours * 60 * 60 * 1000,
    maxCodeAttemptsPerHour: parsePositiveInt(env?.MAX_FRIEND_CODE_ATTEMPTS_PER_HOUR, 10),
    requestTtlMs: ttlDays * 24 * 60 * 60 * 1000,
    refreshStaleMs: 60 * 60 * 1000,
    refreshMaxPerCall: 10,
  };
}

/**
 * Kalıcı arkadaş kodu üretir: "KV-" + 6 karakter (FRIEND_CODE_ALPHABET, kriptografik rastgele).
 */
export function generatePermanentFriendCode(): string {
  const bytes = new Uint8Array(FRIEND_CODE_BODY_LENGTH);
  crypto.getRandomValues(bytes);
  let body = '';
  for (let i = 0; i < FRIEND_CODE_BODY_LENGTH; i++) {
    body += FRIEND_CODE_ALPHABET[bytes[i] % FRIEND_CODE_ALPHABET.length];
  }
  return `${FRIEND_CODE_PREFIX}${body}`;
}

/**
 * Kullanıcı girdisini kalıcı arkadaş kodu biçimine normalize eder.
 * - Büyük harfe çevirir, boşluk ve tireleri atar.
 * - "KV" öneki isteğe bağlıdır.
 * - Kalan gövde tam 6 karakter ve tümü FRIEND_CODE_ALPHABET içinde olmalıdır.
 * Geçersizse null döner.
 */
export function normalizeFriendCode(raw: unknown): string | null {
  if (typeof raw !== 'string') return null;
  const cleaned = raw.trim().toUpperCase().replace(/[\s-]+/g, '');
  const body = cleaned.startsWith('KV') ? cleaned.slice(2) : cleaned;
  if (body.length !== FRIEND_CODE_BODY_LENGTH) return null;
  for (let i = 0; i < FRIEND_CODE_BODY_LENGTH; i++) {
    if (!FRIEND_CODE_ALPHABET.includes(body[i])) {
      return null;
    }
  }
  return `${FRIEND_CODE_PREFIX}${body}`;
}

/**
 * Global singleton Durable Object (idFromName('global')).
 * Kalıcı arkadaş kodlarını (KV-XXXXXX) UID'lere eşler.
 */
export class FriendDirectory extends DurableObject<Env> {
  private initialized = false;

  constructor(ctx: DurableObjectState, env: Env) {
    super(ctx, env);
  }

  private ensureSchema(): void {
    if (this.initialized) return;

    this.ctx.storage.sql.exec(`
      CREATE TABLE IF NOT EXISTS friend_codes (
        code TEXT PRIMARY KEY,
        uid TEXT UNIQUE NOT NULL,
        created_at INTEGER NOT NULL
      );
    `);

    this.initialized = true;
  }

  /**
   * Kullanıcı için kalıcı arkadaş kodu döndürür; yoksa benzersiz yeni bir kod üretip saklar.
   * İdempotenttir. En fazla 30 çakışma denemesi yapar.
   */
  async getOrCreateCode(uid: string, nowMs = Date.now()): Promise<string> {
    this.ensureSchema();

    const existing = this.ctx.storage.sql
      .exec<{ code: string }>('SELECT code FROM friend_codes WHERE uid = ? LIMIT 1', uid)
      .toArray();
    if (existing.length > 0) {
      return existing[0].code;
    }

    for (let attempt = 0; attempt < MAX_FRIEND_CODE_GEN_ATTEMPTS; attempt++) {
      const candidate = generatePermanentFriendCode();
      const collision = this.ctx.storage.sql
        .exec<{ code: string }>('SELECT code FROM friend_codes WHERE code = ? LIMIT 1', candidate)
        .toArray();
      if (collision.length > 0) {
        continue;
      }

      try {
        this.ctx.storage.sql.exec(
          'INSERT INTO friend_codes (code, uid, created_at) VALUES (?, ?, ?)',
          candidate,
          uid,
          nowMs
        );
        return candidate;
      } catch {
        // Yarış durumunda uid zaten eklenmiş olabilir
        const recheck = this.ctx.storage.sql
          .exec<{ code: string }>('SELECT code FROM friend_codes WHERE uid = ? LIMIT 1', uid)
          .toArray();
        if (recheck.length > 0) {
          return recheck[0].code;
        }
      }
    }

    throw new Error('friend_code_generation_failed');
  }

  /**
   * Arkadaş kodunu UID'ye çözümler. Geçersiz veya bulunamayan kod için null döner.
   */
  async resolve(rawCode: string): Promise<string | null> {
    this.ensureSchema();

    const normalized = normalizeFriendCode(rawCode);
    if (!normalized) {
      return null;
    }

    const rows = this.ctx.storage.sql
      .exec<{ uid: string }>('SELECT uid FROM friend_codes WHERE code = ? LIMIT 1', normalized)
      .toArray();
    return rows.length > 0 ? rows[0].uid : null;
  }

  /**
   * Hesap silme sırasında kullanıcının kalıcı arkadaş kodunu siler.
   */
  async deleteByUid(uid: string): Promise<{ ok: true }> {
    this.ensureSchema();

    this.ctx.storage.sql.exec('DELETE FROM friend_codes WHERE uid = ?', uid);
    return { ok: true };
  }
}
