import { DurableObject } from 'cloudflare:workers';
import { getEconomyConfig, type DailyCalendarReward } from './economyConfig';
import { computeMatchReward, type MatchCoinOutcome, type RewardBreakdown } from './matchReward';
import { getIstanbulDayKey, getNextIstanbulMidnightMs } from './weekInfo';
import { validateNickname, isGuestPatternNickname } from './engine/nicknameValidator';
import { generateGuestNickname, resolveDisplayName } from './displayName';
export { generateGuestNickname, resolveDisplayName };
import {
  type EnergyBreakdown,
  type RoomInviteErrorCode,
  type UserClientMessage,
  type UserServerMessage,
  parseUserClientMessage,
} from './protocol';
import {
  VALID_AVATAR_IDS,
  DEFAULT_AVATAR_ID,
  isValidAvatarId,
  normalizeAvatarId,
  type AvatarId,
} from './avatars';
import { normalizeGooglePhotoUrl } from './photoUrl';
export { VALID_AVATAR_IDS, DEFAULT_AVATAR_ID, isValidAvatarId, normalizeAvatarId, type AvatarId };
import {
  FRAME_CATALOG,
  getFrameCatalogItem,
  getMinClientBuildForFrame,
  isValidFrameId,
  RETIRED_FRAME_IDS,
  isFrameRetiredForBuild,
  DEFAULT_RETIRED_FRAMES_BUILD,
  type FrameKind,
  type FrameTier,
} from './frames';
import {
  calculateRegeneratedEnergy,
  getEnergyMax,
  getEnergyOverflowMax,
  getEnergyRegenMinutes,
  getEnergyCostPerMatch,
  getEnergyPerEnergyCost,
  buildEnergyPacks,
  isEnergyEnabledForUser,
  type EnergyState,
  type EnergyPack,
  type EnergyCoinPurchaseInfo,
} from './energy';
import {
  AD_PLACEMENTS,
  getAdRewardDayKey,
  getAdRewardMinIntervalSeconds,
  getAdSsvTimestampToleranceSeconds,
  isAdLegacyClaimEnabled,
  isAdRewardsEnabled,
  isAdSsvRequired,
  isValidAdClaimId,
  isValidAdPlacement,
  isValidAdToken,
  type AdPlacement,
  type AdRewardKind,
  type AdRewardType,
  type AdRewardsStatus,
} from './adRewards';

export const GUEST_NICKNAME_LOCK_MIN_BUILD = 13;

export const NICKNAME_WINDOW_MS = 24 * 60 * 60 * 1000;
export const NICKNAME_MAX_CHANGES = 2;

export function formatRemainingCooldown(remainingSeconds: number): string {
  if (remainingSeconds >= 3600) {
    const hours = Math.ceil(remainingSeconds / 3600);
    return `${hours} saat sonra`;
  }
  const minutes = Math.max(1, Math.ceil(remainingSeconds / 60));
  return `${minutes} dakika sonra`;
}

export function getNicknameCooldownMessage(remainingSeconds: number): string {
  const timeStr = formatRemainingCooldown(remainingSeconds);
  return `Takma adını 24 saat içinde en fazla 2 kez değiştirebilirsin. Bir sonraki değişiklik hakkın: ${timeStr}.`;
}

export function getGuestNicknameLockMinBuild(env?: { GUEST_NICKNAME_LOCK_MIN_BUILD?: string }): number {
  if (env?.GUEST_NICKNAME_LOCK_MIN_BUILD) {
    const parsed = parseInt(env.GUEST_NICKNAME_LOCK_MIN_BUILD, 10);
    if (Number.isFinite(parsed) && parsed > 0) return parsed;
  }
  return GUEST_NICKNAME_LOCK_MIN_BUILD;
}
import type { Env } from './index';
import {
  evaluateAchievements,
  evaluateRepeatableStreaks,
} from './achievements/definitions';
import {
  MIN_SOLO_LOSS_SECONDS,
  MIN_SOLO_WIN_SECONDS,
  SOLO_DAILY_SAFETY_CAP,
  SOLO_VOID_DAILY_REFUND_CAP,
} from './soloMatch';
import { getFriendsLimits } from './friendDirectory';

export type FriendshipStatus =
  | 'none'
  | 'pending_out'
  | 'pending_in'
  | 'friends'
  | 'unavailable';

export interface FriendProfileSummary {
  readonly nickname: string;
  readonly frame: string;
  readonly avatarId: string;
  readonly photoUrl: string | null;
  readonly wins: number;
  readonly isGuest: boolean;
}

export interface FriendListItem {
  readonly uid: string;
  readonly nickname: string;
  readonly avatarId: string;
  readonly photoUrl: string | null;
  readonly frame: string;
  readonly wins: number;
}

export interface IncomingFriendRequestItem {
  readonly id: string;
  readonly fromUid: string;
  readonly nickname: string;
  readonly avatarId: string;
  readonly photoUrl: string | null;
  readonly frame: string;
  readonly createdAtMs: number;
}

export interface OutgoingFriendRequestItem {
  readonly id: string;
  readonly toUid: string;
  readonly nickname: string;
  readonly avatarId?: string;
  readonly photoUrl?: string | null;
  readonly frame?: string;
  readonly createdAtMs: number;
}

export interface FriendsListResponse {
  readonly friendCode: string;
  readonly friends: readonly FriendListItem[];
  readonly incomingRequests: readonly IncomingFriendRequestItem[];
  readonly outgoingRequests: readonly OutgoingFriendRequestItem[];
}

export type MatchRewardOutcome =
  | 'win'
  | 'loss'
  | 'win_by_opponent_disconnect'
  | 'loss_by_disconnect';

export interface UserStats {
  readonly played: number;
  readonly won: number;
  readonly lost: number;
  readonly correctAnswers: number;
}

export interface UserAchievementItem {
  readonly id: string;
  readonly unlockedAt: number;
  readonly count: number;
}

export interface ApplyResultToCountersParams {
  readonly matchId: string;
  readonly isWin: boolean;
  readonly isLoss: boolean;
  readonly source: 'ranked' | 'solo';
  readonly correctCount?: number;
  readonly nowMs?: number;
}

export interface ApplyResultToCountersResult {
  readonly unlockedAchievements: readonly string[];
  readonly currentStreak: number;
  readonly maxStreak: number;
  readonly lossStreak?: number;
  readonly played: number;
  readonly won: number;
}

export interface ApplyBotMatchRewardParams {
  readonly matchId?: string;
  readonly ticketId: string;
  readonly outcome: 'win' | 'loss' | 'forfeit' | 'void';
  readonly myScore?: number;
  readonly oppScore?: number;
  readonly correctAnswers?: number;
  readonly durationSeconds?: number;
  readonly endedBy?: 'normal' | 'forfeit' | 'draw_limit_reached';
  readonly uid?: string;
  readonly nowMs?: number;
}

export interface IssueSoloTicketResult {
  readonly ok: boolean;
  readonly reason?: 'no_energy' | 'account_deleted';
  readonly ticketId?: string;
  readonly matchId?: string;
  readonly issuedAt?: number;
  readonly energy?: {
    readonly current: number;
    readonly max: number;
    readonly nextEnergyAtMs: number | null;
  };
}

export interface ApplyBotMatchRewardResult {
  readonly ok: true;
  readonly counted: boolean;
  readonly voided?: boolean;
  readonly refunded?: boolean;
  readonly alreadyProcessed?: boolean;
  readonly coinsAwarded?: number;
  readonly coins?: number;
  readonly rewardBreakdown?: RewardBreakdown;
  readonly energyBreakdown?: EnergyBreakdown;
  readonly energy: EnergyState;
  readonly unlockedAchievements: readonly string[];
}

export interface FrameMigrationResult {
  readonly refundedCoins: number;
  readonly removedFrames: readonly string[];
}

export interface PublicProfileStats {
  readonly played: number;
  readonly won: number;
  readonly lost: number;
  readonly winRate: number;
}

export interface PublicProfileData {
  readonly nickname: string;
  readonly equippedFrame: string;
  readonly avatarId: string;
  readonly photoUrl: string | null;
  readonly stats: PublicProfileStats;
  readonly isGuest: boolean;
  readonly achievements: readonly UserAchievementItem[];
}

export type PublicProfileResult =
  | { readonly kind: 'deleted' }
  | { readonly kind: 'not_found' }
  | {
      readonly kind: 'ok';
      readonly profile: PublicProfileData;
    };

export interface UserProfileData {
  readonly uid: string;
  readonly nickname: string | null;
  readonly coins: number;
  readonly stats: UserStats;
  readonly createdAt: number;
  readonly equippedFrame: string;
  readonly avatarId: string;
  readonly photoUrl: string | null;
  readonly useGooglePhoto: boolean;
  readonly photoBlocked: boolean;
  readonly photoNoticeSeen: boolean;
  readonly hasGooglePhoto: boolean;
  readonly isGuest?: boolean;
  readonly isSystemNickname?: boolean;
  readonly frameMigration?: FrameMigrationResult;
  readonly allowMatchRequests?: boolean;
  readonly currentStreak?: number;
  readonly maxStreak?: number;
  readonly achievements?: readonly UserAchievementItem[];
  readonly adRewards?: AdRewardsStatus;
  readonly dailyCalendar?: DailyCalendarStatus;
}

export interface DailyCalendarStatus {
  readonly enabled: boolean;
  readonly dayIndex: number;
  readonly canClaimToday: boolean;
  readonly claimedToday: boolean;
  readonly todayReward: DailyCalendarReward;
  readonly rewards: readonly DailyCalendarReward[];
  readonly nextResetAtMs: number;
}

export type ClaimDailyCalendarResult =
  | {
      readonly ok: true;
      readonly coins: number;
      readonly energy: number;
      readonly dayIndexAfter: number;
      readonly balance: number;
      readonly energyState: EnergyState;
      readonly dailyCalendar: DailyCalendarStatus;
    }
  | {
      readonly ok: false;
      readonly error: 'already_claimed' | 'calendar_disabled';
      readonly dailyCalendar: DailyCalendarStatus;
    };

export type StartAdSessionResult =
  | {
      readonly ok: true;
      readonly token: string;
      readonly expiresAtMs: number;
      readonly placement: AdPlacement;
    }
  | {
      readonly ok: false;
      readonly error:
        | 'ads_disabled'
        | 'invalid_placement'
        | 'too_soon'
        | 'daily_limit_reached'
        | 'energy_full'
        | 'match_required'
        | 'match_not_eligible'
        | 'match_window_expired'
        | 'already_claimed'
        | 'invalid_reward_kind'
        | 'ssv_pending'
        | 'legacy_flow_deprecated';
      readonly retryAfterSeconds?: number;
      readonly nextClaimAtMs?: number | null;
      readonly adRewards?: AdRewardsStatus;
    };

export type ClaimAdRewardResult =
  | {
      readonly ok: true;
      readonly type?: AdRewardType;
      readonly placement: AdPlacement;
      readonly granted: boolean;
      readonly alreadyProcessed?: boolean;
      readonly reward: { readonly coins: number; readonly energy: number };
      readonly coins: number;
      readonly energy: EnergyState;
      readonly adRewards: AdRewardsStatus;
      readonly remainingToday: { readonly energy: number; readonly coins: number };
      readonly nextClaimAtMs: number | null;
    }
  | {
      readonly ok: false;
      readonly error:
        | 'ads_disabled'
        | 'invalid_type'
        | 'invalid_claim_id'
        | 'invalid_token'
        | 'token_expired'
        | 'too_early'
        | 'too_soon'
        | 'daily_limit_reached'
        | 'energy_full'
        | 'match_required'
        | 'match_not_eligible'
        | 'match_window_expired'
        | 'already_claimed'
        | 'invalid_reward_kind'
        | 'ssv_pending'
        | 'legacy_flow_deprecated';
      readonly retryAfterSeconds?: number;
      readonly remainingToday?: { readonly energy: number; readonly coins: number };
      readonly nextClaimAtMs?: number | null;
      readonly adRewards?: AdRewardsStatus;
    };

export interface MatchRewardResult {
  readonly coinsAwarded: number;
  readonly coins: number;
  readonly rewardBreakdown?: RewardBreakdown;
  readonly energyBreakdown?: EnergyBreakdown;
  readonly nickname?: string | null;
  readonly alreadyProcessed?: boolean;
  readonly unlockedAchievements?: readonly string[];
}

export interface SpendCoinsResult {
  readonly success: boolean;
  readonly coins: number;
  readonly alreadySpent?: boolean;
  readonly error?: 'not_enough_coins' | 'account_deleted';
}

export interface RefundPowerupResult {
  readonly ok: true;
  readonly refunded: boolean;
  readonly coins: number;
}

export interface StoreCatalogItem {
  readonly id: string;
  readonly name: string;
  readonly cost: number;
  readonly price?: number;
  readonly description: string;
  readonly order: number;
  readonly isOwned: boolean;
  readonly owned?: boolean;
  readonly isEquipped: boolean;
  readonly kind?: FrameKind;
  readonly tier?: FrameTier;
}

export interface StoreStateResult {
  readonly coins: number;
  readonly equippedFrame: string;
  readonly items: readonly StoreCatalogItem[];
}

export type PurchaseItemResult =
  | { readonly success: true; readonly itemId: string; readonly coins: number }
  | {
      readonly success: false;
      readonly error:
        | 'not_enough_coins'
        | 'already_owned'
        | 'invalid_item'
        | 'unsupported_client_version'
        | 'item_retired';
      readonly coins?: number;
    };

export type EquipFrameResult =
  | { readonly success: true; readonly equippedFrame: string }
  | { readonly success: false; readonly error: 'item_not_owned' | 'invalid_frame' | 'item_retired' };

export interface SpendEnergyResult {
  readonly success: boolean;
  readonly energy: number;
  readonly max?: number;
  readonly nextEnergyAtMs?: number | null;
  readonly alreadySpent?: boolean;
  readonly error?: 'not_enough_energy' | 'account_deleted';
}

export interface RefundEnergyResult {
  readonly ok: true;
  readonly refunded: boolean;
  readonly energy: number;
}

export type PurchaseEnergyResult =
  | {
      readonly success: true;
      readonly pack: 'one' | 'full';
      readonly coins: number;
      readonly energy: number;
      readonly max: number;
      readonly nextEnergyAtMs: number | null;
      readonly serverNowMs: number;
      readonly coinPurchase: EnergyCoinPurchaseInfo;
    }
  | {
      readonly success: false;
      readonly error:
        | 'not_enough_coins'
        | 'energy_full'
        | 'energy_disabled'
        | 'invalid_pack'
        | 'daily_limit_reached';
      readonly coins?: number;
      readonly energy?: number;
      readonly coinPurchase?: EnergyCoinPurchaseInfo;
    };

export type LedgerCurrency = 'coins' | 'energy';

export const LEDGER_REASONS = [
  'start_grant',
  'match_win',
  'match_loss',
  'match_draw',
  'match_disconnect_win',
  'match_disconnect_loss',
  'first_win_bonus',
  'streak_bonus',
  'comeback_bonus',
  'solo_win',
  'solo_loss',
  'solo_forfeit',
  'powerup_spend',
  'powerup_refund',
  'store_purchase',
  'energy_spend',
  'energy_refund',
  'energy_win_refund',
  'energy_breath',
  'energy_purchase',
  'ad_reward_coins',
  'ad_reward_energy',
  'ad_win_double',
  'ad_loss_breath_coins',
  'ad_loss_breath_energy',
  'ad_wall_energy',
  'ad_store_coins',
  'calendar_coins',
  'calendar_energy',
  'admin_grant',
  'retired_frame_refund',
] as const;

export type LedgerReason = (typeof LEDGER_REASONS)[number];

export interface EconomyLedgerEntry {
  readonly id: number;
  readonly currency: LedgerCurrency;
  readonly delta: number;
  readonly balanceAfter: number;
  readonly reason: string;
  readonly refId: string | null;
  readonly createdAt: number;
}

export type AdminGrantResult =
  | { readonly success: true; readonly coins: number; readonly grantedFrames: readonly string[]; readonly energy?: number }
  | { readonly success: false; readonly error: 'account_deleted' | string };

interface ProfileRow extends Record<string, string | number | null> {
  uid: string;
  nickname: string | null;
  coins: number;
  played: number;
  won: number;
  lost: number;
  correct_answers: number;
  created_at: number;
  equipped_frame: string | null;
  avatar_id: string | null;
  use_google_photo: number | null;
  google_photo_url: string | null;
  photo_blocked: number | null;
  photo_notice_seen: number | null;
  energy: number | null;
  energy_updated_at: number | null;
  allow_match_requests: number | null;
  current_streak: number | null;
  max_streak: number | null;
  achievements_initialized: number | null;
  played_solo: number | null;
  won_solo: number | null;
}

interface DailyCoinsRow extends Record<string, string | number | null> {
  day_key: string;
  earned: number;
}

interface ProcessedMatchRow extends Record<string, string | number | null> {
  match_id: string;
  applied_at: number;
  outcome: string;
  coins_awarded: number;
}

interface TombstoneRow extends Record<string, string | number | null> {
  uid: string;
  deleted_at: number;
}

interface BlockedUserRow extends Record<string, string | number | null> {
  id: string;
  blocked_uid: string;
  blocked_nickname: string;
  blocked_at: number;
}

interface CountRow extends Record<string, string | number | null> {
  cnt: number;
}

interface PowerupPurchaseRow extends Record<string, string | number | null> {
  match_id: string;
  powerup: string;
  amount: number;
  created_at: number;
}

export interface BlockedUserItem {
  readonly id: string;
  readonly nickname: string;
  readonly blockedAt: number;
}


export class UserProfile extends DurableObject<Env> {
  private initialized = false;
  private inTransaction = false;

  private runInTransaction<T>(fn: () => T): T {
    if (this.inTransaction) {
      return fn();
    }
    if (typeof this.ctx.storage.transactionSync === 'function') {
      this.inTransaction = true;
      try {
        return this.ctx.storage.transactionSync(fn);
      } finally {
        this.inTransaction = false;
      }
    }
    return fn();
  }

  constructor(ctx: DurableObjectState, env: Env) {
    super(ctx, env);
  }

  private ensureSchema(nowMs = Date.now()): void {
    if (this.initialized) return;

    this.ctx.storage.sql.exec(`
      CREATE TABLE IF NOT EXISTS profiles (
        uid TEXT PRIMARY KEY,
        nickname TEXT,
        coins INTEGER NOT NULL,
        played INTEGER NOT NULL DEFAULT 0,
        won INTEGER NOT NULL DEFAULT 0,
        lost INTEGER NOT NULL DEFAULT 0,
        created_at INTEGER NOT NULL
      );

      CREATE TABLE IF NOT EXISTS user_achievements (
        id TEXT PRIMARY KEY,
        unlocked_at INTEGER NOT NULL,
        match_id TEXT NOT NULL,
        count INTEGER NOT NULL DEFAULT 1
      );
      CREATE INDEX IF NOT EXISTS idx_user_achievements_match ON user_achievements(match_id);

      CREATE TABLE IF NOT EXISTS daily_coins (
        day_key TEXT PRIMARY KEY,
        earned INTEGER NOT NULL DEFAULT 0
      );

      CREATE TABLE IF NOT EXISTS processed_matches (
        match_id TEXT PRIMARY KEY,
        applied_at INTEGER NOT NULL,
        outcome TEXT NOT NULL,
        coins_awarded INTEGER NOT NULL
      );

      CREATE TABLE IF NOT EXISTS tombstone (
        uid TEXT PRIMARY KEY,
        deleted_at INTEGER NOT NULL
      );

      CREATE TABLE IF NOT EXISTS blocked_users (
        id TEXT PRIMARY KEY,
        blocked_uid TEXT UNIQUE NOT NULL,
        blocked_nickname TEXT NOT NULL,
        blocked_at INTEGER NOT NULL
      );

      CREATE TABLE IF NOT EXISTS blocked_by_users (
        blocker_uid TEXT PRIMARY KEY,
        created_at INTEGER NOT NULL
      );

      CREATE TABLE IF NOT EXISTS powerup_purchases (
        match_id TEXT NOT NULL,
        powerup TEXT NOT NULL,
        amount INTEGER NOT NULL,
        created_at INTEGER NOT NULL,
        PRIMARY KEY (match_id, powerup)
      );

      CREATE TABLE IF NOT EXISTS owned_items (
        item_id TEXT PRIMARY KEY,
        purchased_at INTEGER NOT NULL
      );

      CREATE TABLE IF NOT EXISTS energy_spends (
        match_id TEXT NOT NULL,
        uid TEXT NOT NULL,
        amount INTEGER NOT NULL,
        created_at INTEGER NOT NULL,
        refunded_at INTEGER,
        PRIMARY KEY (match_id, uid)
      );

      CREATE TABLE IF NOT EXISTS energy_purchases (
        id TEXT PRIMARY KEY,
        uid TEXT NOT NULL,
        pack TEXT NOT NULL,
        amount INTEGER NOT NULL,
        cost INTEGER NOT NULL,
        created_at INTEGER NOT NULL
      );

      CREATE TABLE IF NOT EXISTS ad_rewards_daily (
        day_key TEXT NOT NULL,
        reward_type TEXT NOT NULL,
        count INTEGER NOT NULL DEFAULT 0,
        PRIMARY KEY (day_key, reward_type)
      );

      CREATE TABLE IF NOT EXISTS processed_ad_rewards (
        reward_id TEXT PRIMARY KEY,
        reward_type TEXT NOT NULL,
        amount INTEGER NOT NULL,
        created_at INTEGER NOT NULL
      );

      CREATE TABLE IF NOT EXISTS ad_sessions (
        token TEXT PRIMARY KEY,
        uid TEXT NOT NULL,
        placement TEXT NOT NULL,
        ref_id TEXT,
        issued_at INTEGER NOT NULL,
        used INTEGER NOT NULL DEFAULT 0,
        result_json TEXT,
        ssv_verified INTEGER NOT NULL DEFAULT 0,
        ssv_transaction_id TEXT,
        ssv_verified_at INTEGER
      );

      CREATE TABLE IF NOT EXISTS processed_ssv_transactions (
        transaction_id TEXT PRIMARY KEY,
        processed_at INTEGER NOT NULL
      );

      CREATE TABLE IF NOT EXISTS ad_match_claims (
        match_id TEXT NOT NULL,
        placement TEXT NOT NULL,
        claimed_at INTEGER NOT NULL,
        PRIMARY KEY (match_id, placement)
      );
    `);

    // PRAGMA ile equipped_frame sütununun varlığı kontrol edilir, yoksa ALTER çalıştırılır
    const profileCols = this.ctx.storage.sql
      .exec<{ name: string }>('PRAGMA table_info(profiles)')
      .toArray();
    const hasEquippedFrame = profileCols.some((c) => c.name === 'equipped_frame');
    if (!hasEquippedFrame) {
      this.ctx.storage.sql.exec(
        "ALTER TABLE profiles ADD COLUMN equipped_frame TEXT NOT NULL DEFAULT 'classic'"
      );
    }

    const hasAvatarId = profileCols.some((c) => c.name === 'avatar_id');
    if (!hasAvatarId) {
      try {
        this.ctx.storage.sql.exec(
          "ALTER TABLE profiles ADD COLUMN avatar_id TEXT NOT NULL DEFAULT 'm1'"
        );
      } catch (err) {
        const msg = err instanceof Error ? err.message : String(err);
        if (!msg.includes('duplicate column name')) {
          throw err;
        }
      }
    }

    const profilePhotoCols: readonly { name: string; sql: string }[] = [
      {
        name: 'use_google_photo',
        sql: 'ALTER TABLE profiles ADD COLUMN use_google_photo INTEGER NOT NULL DEFAULT 1',
      },
      {
        name: 'google_photo_url',
        sql: 'ALTER TABLE profiles ADD COLUMN google_photo_url TEXT',
      },
      {
        name: 'photo_blocked',
        sql: 'ALTER TABLE profiles ADD COLUMN photo_blocked INTEGER NOT NULL DEFAULT 0',
      },
      {
        name: 'photo_notice_seen',
        sql: 'ALTER TABLE profiles ADD COLUMN photo_notice_seen INTEGER NOT NULL DEFAULT 0',
      },
    ];
    for (const col of profilePhotoCols) {
      if (!profileCols.some((c) => c.name === col.name)) {
        try {
          this.ctx.storage.sql.exec(col.sql);
        } catch (err) {
          const msg = err instanceof Error ? err.message : String(err);
          if (!msg.includes('duplicate column name')) {
            throw err;
          }
        }
      }
    }

    const hasEnergy = profileCols.some((c) => c.name === 'energy');
    if (!hasEnergy) {
      this.ctx.storage.sql.exec(
        'ALTER TABLE profiles ADD COLUMN energy INTEGER NOT NULL DEFAULT 6'
      );
    }

    const hasEnergyUpdatedAt = profileCols.some((c) => c.name === 'energy_updated_at');
    if (!hasEnergyUpdatedAt) {
      this.ctx.storage.sql.exec(
        'ALTER TABLE profiles ADD COLUMN energy_updated_at INTEGER NOT NULL DEFAULT 0'
      );
    }

    const adSessionCols = this.ctx.storage.sql
      .exec<{ name: string }>('PRAGMA table_info(ad_sessions)')
      .toArray();
    if (adSessionCols.length > 0) {
      if (!adSessionCols.some((c) => c.name === 'ssv_verified')) {
        this.ctx.storage.sql.exec(
          'ALTER TABLE ad_sessions ADD COLUMN ssv_verified INTEGER NOT NULL DEFAULT 0'
        );
      }
      if (!adSessionCols.some((c) => c.name === 'ssv_transaction_id')) {
        this.ctx.storage.sql.exec(
          'ALTER TABLE ad_sessions ADD COLUMN ssv_transaction_id TEXT'
        );
      }
      if (!adSessionCols.some((c) => c.name === 'ssv_verified_at')) {
        this.ctx.storage.sql.exec(
          'ALTER TABLE ad_sessions ADD COLUMN ssv_verified_at INTEGER'
        );
      }
    }

    const hasLossStreak = profileCols.some((c) => c.name === 'loss_streak');
    if (!hasLossStreak) {
      this.ctx.storage.sql.exec(
        'ALTER TABLE profiles ADD COLUMN loss_streak INTEGER NOT NULL DEFAULT 0'
      );
    }

    const hasCorrectAnswers = profileCols.some((c) => c.name === 'correct_answers');
    if (!hasCorrectAnswers) {
      this.ctx.storage.sql.exec(
        'ALTER TABLE profiles ADD COLUMN correct_answers INTEGER NOT NULL DEFAULT 0'
      );
    }

    const hasNicknameUpdatedAt = profileCols.some((c) => c.name === 'nickname_updated_at');
    if (!hasNicknameUpdatedAt) {
      this.ctx.storage.sql.exec(
        'ALTER TABLE profiles ADD COLUMN nickname_updated_at INTEGER NOT NULL DEFAULT 0'
      );
    }

    const hasCalendarDayIndex = profileCols.some((c) => c.name === 'calendar_day_index');
    if (!hasCalendarDayIndex) {
      this.ctx.storage.sql.exec(
        'ALTER TABLE profiles ADD COLUMN calendar_day_index INTEGER NOT NULL DEFAULT 0'
      );
    }

    const hasLastCalendarClaimDayKey = profileCols.some(
      (c) => c.name === 'last_calendar_claim_day_key'
    );
    if (!hasLastCalendarClaimDayKey) {
      this.ctx.storage.sql.exec(
        'ALTER TABLE profiles ADD COLUMN last_calendar_claim_day_key TEXT'
      );
    }

    const hasIsGuest = profileCols.some((c) => c.name === 'is_guest');
    if (!hasIsGuest) {
      this.ctx.storage.sql.exec(
        'ALTER TABLE profiles ADD COLUMN is_guest INTEGER NOT NULL DEFAULT 1'
      );
    }

    const hasIsSystemNickname = profileCols.some((c) => c.name === 'is_system_nickname');
    if (!hasIsSystemNickname) {
      this.ctx.storage.sql.exec(
        'ALTER TABLE profiles ADD COLUMN is_system_nickname INTEGER NOT NULL DEFAULT 0'
      );
      // Mevcut satırlar için: Eğer nickname null ise veya M-#### kalıbına uyuyorsa is_system_nickname = 1,
      // aksi takdirde (özel adlı mevcut kullanıcılar, örn. "Sevbans") is_system_nickname = 0 olarak kalır.
      const rows = this.ctx.storage.sql
        .exec<{ uid: string; nickname: string | null }>('SELECT uid, nickname FROM profiles')
        .toArray();
      for (const row of rows) {
        const isSys = !row.nickname || isGuestPatternNickname(row.nickname);
        if (isSys) {
          this.ctx.storage.sql.exec(
            'UPDATE profiles SET is_system_nickname = 1 WHERE uid = ?',
            row.uid
          );
        }
      }
    }

    const hasNicknameChangesTable = this.ctx.storage.sql
      .exec<{ name: string }>(
        "SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'nickname_changes'"
      )
      .toArray().length > 0;

    if (!hasNicknameChangesTable) {
      this.ctx.storage.sql.exec(`
        CREATE TABLE IF NOT EXISTS nickname_changes (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          changed_at INTEGER NOT NULL
        );
      `);

      // KRİTİK GÖÇ: Yalnızca tablo ilk kez oluşturulurken BİR KEZ çalışır.
      // profiles tablosunda is_system_nickname = 0 VE nickname_updated_at > 0 VE (şimdi - nickname_updated_at) < NICKNAME_WINDOW_MS
      // ise kullanıcının tek bir geçmiş değişikliği olduğu kabul edilip nickname_changes tablosuna eklenir (1 hakkı kalır).
      const legacyProfiles = this.ctx.storage.sql
        .exec<{ nickname_updated_at: number | null; is_system_nickname: number | null }>(
          'SELECT nickname_updated_at, is_system_nickname FROM profiles LIMIT 1'
        )
        .toArray();

      if (legacyProfiles.length > 0) {
        const lastUpdated = legacyProfiles[0].nickname_updated_at ?? 0;
        const isSystem = legacyProfiles[0].is_system_nickname ?? 0;
        if (isSystem === 0 && lastUpdated > 0 && nowMs - lastUpdated < NICKNAME_WINDOW_MS) {
          this.ctx.storage.sql.exec(
            'INSERT INTO nickname_changes (changed_at) VALUES (?)',
            lastUpdated
          );
        }
      }
    }

    const hasAllowMatchRequests = profileCols.some((c) => c.name === 'allow_match_requests');
    if (!hasAllowMatchRequests) {
      this.ctx.storage.sql.exec(
        'ALTER TABLE profiles ADD COLUMN allow_match_requests INTEGER NOT NULL DEFAULT 1'
      );
    }

    const hasCurrentStreak = profileCols.some((c) => c.name === 'current_streak');
    if (!hasCurrentStreak) {
      this.ctx.storage.sql.exec(
        'ALTER TABLE profiles ADD COLUMN current_streak INTEGER NOT NULL DEFAULT 0'
      );
    }

    const hasMaxStreak = profileCols.some((c) => c.name === 'max_streak');
    if (!hasMaxStreak) {
      this.ctx.storage.sql.exec(
        'ALTER TABLE profiles ADD COLUMN max_streak INTEGER NOT NULL DEFAULT 0'
      );
    }

    const hasAchievementsInitialized = profileCols.some((c) => c.name === 'achievements_initialized');
    if (!hasAchievementsInitialized) {
      this.ctx.storage.sql.exec(
        'ALTER TABLE profiles ADD COLUMN achievements_initialized INTEGER NOT NULL DEFAULT 0'
      );
    }

    const hasFriendCode = profileCols.some((c) => c.name === 'friend_code');
    if (!hasFriendCode) {
      this.ctx.storage.sql.exec('ALTER TABLE profiles ADD COLUMN friend_code TEXT');
    }

    const hasPlayedSolo = profileCols.some((c) => c.name === 'played_solo');
    if (!hasPlayedSolo) {
      this.ctx.storage.sql.exec(
        'ALTER TABLE profiles ADD COLUMN played_solo INTEGER NOT NULL DEFAULT 0'
      );
    }

    const hasWonSolo = profileCols.some((c) => c.name === 'won_solo');
    if (!hasWonSolo) {
      this.ctx.storage.sql.exec(
        'ALTER TABLE profiles ADD COLUMN won_solo INTEGER NOT NULL DEFAULT 0'
      );
    }

    const achCols = this.ctx.storage.sql
      .exec<{ name: string }>('PRAGMA table_info(user_achievements)')
      .toArray();
    if (!achCols.some((c) => c.name === 'count')) {
      try {
        this.ctx.storage.sql.exec(
          'ALTER TABLE user_achievements ADD COLUMN count INTEGER NOT NULL DEFAULT 1'
        );
      } catch (err) {
        const msg = err instanceof Error ? err.message : String(err);
        if (!msg.includes('duplicate column name')) {
          throw err;
        }
      }
    }

    this.ctx.storage.sql.exec(`
      CREATE TABLE IF NOT EXISTS daily_solo_matches (
        day_key TEXT PRIMARY KEY,
        count INTEGER NOT NULL DEFAULT 0
      );

      CREATE TABLE IF NOT EXISTS daily_objections (
        day_key TEXT NOT NULL,
        objection_key TEXT NOT NULL,
        created_at INTEGER NOT NULL,
        PRIMARY KEY (day_key, objection_key)
      );

      CREATE TABLE IF NOT EXISTS solo_tickets (
        ticket_id TEXT PRIMARY KEY,
        match_id TEXT NOT NULL,
        issued_at INTEGER NOT NULL,
        expires_at INTEGER NOT NULL,
        used INTEGER NOT NULL DEFAULT 0
      );

      CREATE INDEX IF NOT EXISTS idx_solo_tickets_match ON solo_tickets(match_id);
    `);

    const soloDailyCols = this.ctx.storage.sql
      .exec<{ name: string }>('PRAGMA table_info(daily_solo_matches)')
      .toArray();
    if (!soloDailyCols.some((c) => c.name === 'void_refund_count')) {
      try {
        this.ctx.storage.sql.exec(
          'ALTER TABLE daily_solo_matches ADD COLUMN void_refund_count INTEGER NOT NULL DEFAULT 0'
        );
      } catch (err) {
        const msg = err instanceof Error ? err.message : String(err);
        if (!msg.includes('duplicate column name')) {
          throw err;
        }
      }
    }

    this.ctx.storage.sql.exec(`
      CREATE TABLE IF NOT EXISTS incoming_requests (
        id TEXT PRIMARY KEY,
        from_uid TEXT NOT NULL,
        from_nickname TEXT NOT NULL,
        from_frame TEXT NOT NULL,
        from_avatar_id TEXT NOT NULL DEFAULT 'm1',
        from_photo_url TEXT,
        type TEXT NOT NULL,
        origin TEXT NOT NULL,
        match_id TEXT,
        created_at INTEGER NOT NULL,
        expires_at INTEGER NOT NULL,
        status TEXT NOT NULL
      );

      CREATE TABLE IF NOT EXISTS outgoing_requests (
        id TEXT PRIMARY KEY,
        to_uid TEXT NOT NULL,
        to_nickname TEXT NOT NULL,
        type TEXT NOT NULL,
        origin TEXT NOT NULL,
        match_id TEXT,
        created_at INTEGER NOT NULL,
        expires_at INTEGER NOT NULL,
        status TEXT NOT NULL
      );

      CREATE TABLE IF NOT EXISTS match_request_cooldowns (
        target_uid TEXT PRIMARY KEY,
        cooldown_until INTEGER NOT NULL
      );

      CREATE TABLE IF NOT EXISTS match_request_rate_limits (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        created_at INTEGER NOT NULL
      );

      CREATE TABLE IF NOT EXISTS user_presence (
        key TEXT PRIMARY KEY,
        state TEXT NOT NULL
      );

      CREATE TABLE IF NOT EXISTS economy_ledger (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        currency TEXT NOT NULL,
        delta INTEGER NOT NULL,
        balance_after INTEGER NOT NULL,
        reason TEXT NOT NULL,
        ref_id TEXT,
        created_at INTEGER NOT NULL
      );

      CREATE INDEX IF NOT EXISTS idx_economy_ledger_created_at
        ON economy_ledger(created_at);

      CREATE TABLE IF NOT EXISTS daily_progress (
        day_key TEXT PRIMARY KEY,
        matches_counted INTEGER NOT NULL DEFAULT 0,
        first_win_claimed INTEGER NOT NULL DEFAULT 0,
        streak_bonus_coins INTEGER NOT NULL DEFAULT 0,
        comeback_count INTEGER NOT NULL DEFAULT 0,
        draw_count INTEGER NOT NULL DEFAULT 0,
        wins INTEGER NOT NULL DEFAULT 0,
        breath_claimed INTEGER NOT NULL DEFAULT 0,
        energy_bought INTEGER NOT NULL DEFAULT 0
      );

      CREATE TABLE IF NOT EXISTS friends (
        friend_uid TEXT PRIMARY KEY,
        nickname TEXT NOT NULL,
        frame TEXT NOT NULL,
        avatar_id TEXT NOT NULL DEFAULT 'm1',
        photo_url TEXT,
        wins INTEGER NOT NULL DEFAULT 0,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL
      );

      CREATE TABLE IF NOT EXISTS friend_requests_in (
        id TEXT PRIMARY KEY,
        from_uid TEXT NOT NULL,
        from_nickname TEXT NOT NULL,
        from_frame TEXT NOT NULL,
        from_avatar_id TEXT NOT NULL DEFAULT 'm1',
        from_photo_url TEXT,
        created_at INTEGER NOT NULL,
        status TEXT NOT NULL
      );

      CREATE TABLE IF NOT EXISTS friend_requests_out (
        id TEXT PRIMARY KEY,
        to_uid TEXT NOT NULL,
        to_nickname TEXT NOT NULL,
        to_frame TEXT NOT NULL DEFAULT 'classic',
        to_avatar_id TEXT NOT NULL DEFAULT 'm1',
        to_photo_url TEXT,
        created_at INTEGER NOT NULL,
        status TEXT NOT NULL
      );

      CREATE TABLE IF NOT EXISTS friend_request_cooldowns (
        target_uid TEXT PRIMARY KEY,
        cooldown_until INTEGER NOT NULL
      );

      CREATE TABLE IF NOT EXISTS friend_request_rate_limits (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        created_at INTEGER NOT NULL
      );

      CREATE TABLE IF NOT EXISTS friend_code_attempts (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        created_at INTEGER NOT NULL
      );
    `);

    const dpCols = this.ctx.storage.sql
      .exec<{ name: string }>('PRAGMA table_info(daily_progress)')
      .toArray();
    if (dpCols.length > 0) {
      if (!dpCols.some((c) => c.name === 'wins')) {
        this.ctx.storage.sql.exec(
          'ALTER TABLE daily_progress ADD COLUMN wins INTEGER NOT NULL DEFAULT 0'
        );
      }
      if (!dpCols.some((c) => c.name === 'breath_claimed')) {
        this.ctx.storage.sql.exec(
          'ALTER TABLE daily_progress ADD COLUMN breath_claimed INTEGER NOT NULL DEFAULT 0'
        );
      }
      if (!dpCols.some((c) => c.name === 'energy_bought')) {
        this.ctx.storage.sql.exec(
          'ALTER TABLE daily_progress ADD COLUMN energy_bought INTEGER NOT NULL DEFAULT 0'
        );
      }
    }

    const incomingReqCols = this.ctx.storage.sql
      .exec<{ name: string }>('PRAGMA table_info(incoming_requests)')
      .toArray();
    if (!incomingReqCols.some((c) => c.name === 'from_avatar_id')) {
      try {
        this.ctx.storage.sql.exec(
          "ALTER TABLE incoming_requests ADD COLUMN from_avatar_id TEXT NOT NULL DEFAULT 'm1'"
        );
      } catch (err) {
        const msg = err instanceof Error ? err.message : String(err);
        if (!msg.includes('duplicate column name')) {
          throw err;
        }
      }
    }
    if (!incomingReqCols.some((c) => c.name === 'from_photo_url')) {
      try {
        this.ctx.storage.sql.exec(
          'ALTER TABLE incoming_requests ADD COLUMN from_photo_url TEXT'
        );
      } catch (err) {
        const msg = err instanceof Error ? err.message : String(err);
        if (!msg.includes('duplicate column name')) {
          throw err;
        }
      }
    }

    const outgoingFriendReqCols = this.ctx.storage.sql
      .exec<{ name: string }>('PRAGMA table_info(friend_requests_out)')
      .toArray();
    if (!outgoingFriendReqCols.some((c) => c.name === 'to_frame')) {
      try {
        this.ctx.storage.sql.exec(
          "ALTER TABLE friend_requests_out ADD COLUMN to_frame TEXT NOT NULL DEFAULT 'classic'"
        );
      } catch (err) {
        const msg = err instanceof Error ? err.message : String(err);
        if (!msg.includes('duplicate column name')) {
          throw err;
        }
      }
    }
    if (!outgoingFriendReqCols.some((c) => c.name === 'to_avatar_id')) {
      try {
        this.ctx.storage.sql.exec(
          "ALTER TABLE friend_requests_out ADD COLUMN to_avatar_id TEXT NOT NULL DEFAULT 'm1'"
        );
      } catch (err) {
        const msg = err instanceof Error ? err.message : String(err);
        if (!msg.includes('duplicate column name')) {
          throw err;
        }
      }
    }
    if (!outgoingFriendReqCols.some((c) => c.name === 'to_photo_url')) {
      try {
        this.ctx.storage.sql.exec(
          'ALTER TABLE friend_requests_out ADD COLUMN to_photo_url TEXT'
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

  private lastLedgerPruneAtMs = 0;

  // Ephemeral (bellek içi) oda daveti durumu — kalıcı SQLite yazımı yapılmaz
  private roomInviteRateTimestamps: number[] = [];
  private sentRoomInvites = new Map<string, { inviteId: string; expiresAtMs: number }>();
  private pendingIncomingRoomInvites = new Map<
    string,
    { inviteId: string; fromUid: string; roomCode: string; expiresAtMs: number }
  >();

  /**
   * Bakiye değişimini çağıran transaction içinde economy_ledger tablosuna yazar.
   * delta === 0 ise kayıt yazılmaz.
   * Not: Enerji zamanla yenilenmesi (regen) lazy hesaplandığı için ayrı defter satırı yazılmaz;
   * sonraki işlemdeki balance_after gerçek güncel bakiyeyi zaten yansıtır.
   */
  private recordLedgerEntry(
    currency: LedgerCurrency,
    delta: number,
    balanceAfter: number,
    reason: LedgerReason,
    refId: string | null | undefined,
    nowMs: number
  ): void {
    if (delta === 0) return;
    this.ctx.storage.sql.exec(
      `INSERT INTO economy_ledger (currency, delta, balance_after, reason, ref_id, created_at)
       VALUES (?, ?, ?, ?, ?, ?)`,
      currency,
      delta,
      balanceAfter,
      reason,
      refId ?? null,
      nowMs
    );
  }

  /**
   * Defterin sınırsız büyümesini önlemek için 90 günden eski kayıtları en fazla günde bir kez budar.
   * Budama mevcut bakiyeleri etkilemez.
   */
  private pruneEconomyLedgerIfDue(nowMs: number): void {
    const oneDayMs = 24 * 60 * 60 * 1000;
    if (nowMs - this.lastLedgerPruneAtMs < oneDayMs) return;
    this.lastLedgerPruneAtMs = nowMs;
    const cutoffMs = nowMs - 90 * oneDayMs;
    this.ctx.storage.sql.exec(
      'DELETE FROM economy_ledger WHERE created_at < ?',
      cutoffMs
    );
  }

  /**
   * Profilin silinip silinmediğini (tombstone) kontrol eder.
   */
  isDeleted(): boolean {
    this.ensureSchema();
    const cursor = this.ctx.storage.sql.exec<TombstoneRow>(
      'SELECT uid, deleted_at FROM tombstone LIMIT 1'
    );
    return cursor.toArray().length > 0;
  }

  /**
   * Hesabı kalıcı olarak siler ve 24 saatlik tombstone kaydı bırakır.
   * 24 saat sonra DO alarmı tetiklenir ve tüm depolama silinir.
   * İdempotenttir; tombstone zaten varken çağrılsa bile 200 döner.
   */
  async deleteProfile(uid?: string): Promise<{ ok: true; deleted: true }> {
    this.ensureSchema();

    let effectiveUid = uid && uid.trim().length > 0 ? uid.trim() : '';
    if (!effectiveUid) {
      const existing = this.ctx.storage.sql.exec<ProfileRow>(
        'SELECT uid FROM profiles LIMIT 1'
      ).toArray();
      effectiveUid = existing.length > 0 ? existing[0].uid : 'unknown';
    }

    // Tablolardaki tüm kişisel verileri sil
    this.ctx.storage.sql.exec(`
      DELETE FROM profiles;
      DELETE FROM daily_coins;
      DELETE FROM processed_matches;
      DELETE FROM user_achievements;
      DELETE FROM blocked_users;
      DELETE FROM blocked_by_users;
      DELETE FROM powerup_purchases;
      DELETE FROM owned_items;
      DELETE FROM energy_spends;
      DELETE FROM energy_purchases;
      DELETE FROM nickname_changes;
      DELETE FROM incoming_requests;
      DELETE FROM outgoing_requests;
      DELETE FROM match_request_cooldowns;
      DELETE FROM match_request_rate_limits;
      DELETE FROM user_presence;
      DELETE FROM daily_solo_matches;
      DELETE FROM solo_tickets;
      DELETE FROM ad_rewards_daily;
      DELETE FROM processed_ad_rewards;
      DELETE FROM ad_sessions;
      DELETE FROM processed_ssv_transactions;
      DELETE FROM ad_match_claims;
      DELETE FROM economy_ledger;
      DELETE FROM daily_progress;
      DELETE FROM daily_objections;
      DELETE FROM friends;
      DELETE FROM friend_requests_in;
      DELETE FROM friend_requests_out;
      DELETE FROM friend_request_cooldowns;
      DELETE FROM friend_request_rate_limits;
      DELETE FROM friend_code_attempts;
    `);

    // Bellek içi ephemeral oda davetlerini de temizle
    this.roomInviteRateTimestamps = [];
    this.sentRoomInvites.clear();
    this.pendingIncomingRoomInvites.clear();

    // Tombstone kaydı ekle veya güncelle
    const nowMs = Date.now();
    this.ctx.storage.sql.exec(
      'INSERT OR REPLACE INTO tombstone (uid, deleted_at) VALUES (?, ?)',
      effectiveUid,
      nowMs
    );

    // Açık tüm WebSocket bağlantılarını 4001, "account_deleted" ile kapat
    const sockets = this.getWebSocketsSafe();
    for (const ws of sockets) {
      try {
        ws.close(4001, 'account_deleted');
      } catch {}
    }

    // 24 saat sonra DO verilerini tamamen temizleyecek alarm kur (multiplexer üzerinden)
    await this.scheduleNextAlarm(nowMs);

    return { ok: true, deleted: true };
  }

  /**
   * Alarm multiplexer:
   * 1. 24 saat sonra çalışan tombstone temizliği
   * 2. Süresi dolan (45 sn) bekleyen gelen isteklerin 'expired' yapılması ve taraflara bildirilmesi
   * 3. Süresi dolan (45 sn) bekleyen giden isteklerin 'expired' yapılması ve taraflara bildirilmesi
   */
  async alarm(): Promise<void> {
    const nowMs = Date.now();
    const tombstone = this.ctx.storage.sql
      .exec<{ deleted_at: number }>('SELECT deleted_at FROM tombstone LIMIT 1')
      .toArray();
    if (tombstone.length > 0) {
      const tombstoneExpiry = tombstone[0].deleted_at + 24 * 60 * 60 * 1000;
      if (nowMs >= tombstoneExpiry) {
        if (typeof this.ctx.storage.deleteAll === 'function') {
          await this.ctx.storage.deleteAll();
        }
        return;
      }
      await this.scheduleNextAlarm(nowMs);
      return;
    }

    await this.expirePendingIncomingRequests(nowMs);
    await this.expirePendingOutgoingRequests(nowMs);
    this.pruneExpiredRecords(nowMs);
    await this.scheduleNextAlarm(nowMs);
  }

  /**
   * Sonuçlanmış ve süresi dolmuş istek, bekleme süresi ve hız sınırı kayıtlarını temizler.
   * Tabloların sonsuz büyümesini engeller.
   */
  pruneExpiredRecords(nowMs = Date.now()): void {
    // 1. Sonuçlanmış (accepted, declined, cancelled, expired) istekleri 5 dakika sonra sil
    const fiveMinutesAgo = nowMs - 5 * 60 * 1000;
    this.ctx.storage.sql.exec(
      "DELETE FROM incoming_requests WHERE status IN ('accepted', 'declined', 'cancelled', 'expired') AND expires_at < ?",
      fiveMinutesAgo
    );
    this.ctx.storage.sql.exec(
      "DELETE FROM outgoing_requests WHERE status IN ('accepted', 'declined', 'cancelled', 'expired') AND expires_at < ?",
      fiveMinutesAgo
    );

    // 2. Süresi dolmuş bekleme sürelerini (cooldown) temizle
    this.ctx.storage.sql.exec(
      'DELETE FROM match_request_cooldowns WHERE cooldown_until <= ?',
      nowMs
    );

    // 3. 1 dakikadan eski hız sınırı kayıtlarını temizle
    this.ctx.storage.sql.exec(
      'DELETE FROM match_request_rate_limits WHERE created_at <= ?',
      nowMs - 60_000
    );

    // 4. Arkadaşlık TTL ve limit kayıtlarını temizle
    this.pruneExpiredFriendRecords(nowMs);
  }

  /**
   * Emekli çerçevelerin iadeli geçişi (build >= 11 için).
   * Kullanıcı bu emekli çerçevelerden birine sahipse veya kuşanmışsa:
   * 1. owned_items tablosundan silinir.
   * 2. Orijinal maliyetleri jeton olarak bakiye eklenir (günlük kazanç tavanını etkilemez).
   * 3. Kuşanılan çerçeve emeklilerden biriyse 'classic' yapılır ve Leaderboard güncellenir.
   * 4. Idempotent: İkinci çağrıda silinecek kayıt olmayacağı için iade yapılmaz.
   */
  async migrateRetiredFrames(
    uid?: string,
    clientBuild = 0
  ): Promise<FrameMigrationResult | null> {
    if (this.isDeleted()) {
      return null;
    }

    const minRetiredBuild = parseInt(
      this.env.RETIRED_FRAMES_BUILD ?? String(DEFAULT_RETIRED_FRAMES_BUILD),
      10
    );
    const effectiveThreshold =
      Number.isFinite(minRetiredBuild) && minRetiredBuild >= 0
        ? minRetiredBuild
        : DEFAULT_RETIRED_FRAMES_BUILD;

    if (clientBuild < effectiveThreshold) {
      return null;
    }

    const retiredIds = RETIRED_FRAME_IDS;
    const placeholders = retiredIds.map(() => '?').join(',');

    // Ucuz kontrol: kullanıcının owned_items tablosunda emekli çerçeve var mı?
    const ownedRetired = this.ctx.storage.sql
      .exec<{ item_id: string }>(
        `SELECT item_id FROM owned_items WHERE item_id IN (${placeholders})`,
        ...retiredIds
      )
      .toArray();

    // Kuşanılan çerçeve emekli mi?
    const profileRows = this.ctx.storage.sql
      .exec<{ equipped_frame: string | null }>(
        'SELECT equipped_frame FROM profiles LIMIT 1'
      )
      .toArray();
    const currentEquipped = profileRows.length > 0 ? profileRows[0].equipped_frame : null;
    const isEquippedRetired = currentEquipped ? retiredIds.includes(currentEquipped) : false;

    // Emekli çerçeveye sahip değilse ve kuşanmamışsa hiçbir işlem yapma
    if (ownedRetired.length === 0 && !isEquippedRetired) {
      return null;
    }

    // Atomik geçiş işlemi
    const migrationResult = this.ctx.storage.transactionSync(() => {
      // 1. Transaction içinde güncel listeyi al
      const itemsToRefund = this.ctx.storage.sql
        .exec<{ item_id: string }>(
          `SELECT item_id FROM owned_items WHERE item_id IN (${placeholders})`,
          ...retiredIds
        )
        .toArray();

      let totalRefund = 0;
      const removedFrames: string[] = [];

      for (const row of itemsToRefund) {
        const itemDef = getFrameCatalogItem(row.item_id);
        const cost = itemDef?.cost ?? 0;
        totalRefund += cost;
        removedFrames.push(row.item_id);
      }

      // 2. owned_items tablosundan emeklileri sil
      if (itemsToRefund.length > 0) {
        this.ctx.storage.sql.exec(
          `DELETE FROM owned_items WHERE item_id IN (${placeholders})`,
          ...retiredIds
        );
      }

      // 3. Jetonları ekle (günlük kazanç tavanını etkilemez, direkt profiles.coins artar)
      if (totalRefund > 0) {
        this.ctx.storage.sql.exec(
          'UPDATE profiles SET coins = coins + ?',
          totalRefund
        );
        const coinRow = this.ctx.storage.sql
          .exec<{ coins: number }>('SELECT coins FROM profiles LIMIT 1')
          .toArray();
        const balanceAfter = coinRow.length > 0 ? coinRow[0].coins : totalRefund;
        this.recordLedgerEntry(
          'coins',
          totalRefund,
          balanceAfter,
          'retired_frame_refund',
          removedFrames.join(','),
          Date.now()
        );
      }

      // 4. Kuşanılan çerçeve kontrolü
      const pRows = this.ctx.storage.sql
        .exec<{ equipped_frame: string | null }>(
          'SELECT equipped_frame FROM profiles LIMIT 1'
        )
        .toArray();
      const equipped = pRows.length > 0 ? pRows[0].equipped_frame : null;
      let resetEquipped = false;
      if (equipped && retiredIds.includes(equipped)) {
        this.ctx.storage.sql.exec(
          "UPDATE profiles SET equipped_frame = 'classic'"
        );
        resetEquipped = true;
      }

      return {
        totalRefund,
        removedFrames,
        resetEquipped,
      };
    });

    // 5. Kuşanılan çerçeve 'classic' olduysa haftalık sıralamayı (Leaderboard) güncelle
    if (migrationResult.resetEquipped && this.env.LEADERBOARD) {
      const effectiveUid =
        uid && uid.trim().length > 0
          ? uid.trim()
          : (this.ctx.storage.sql
              .exec<{ uid: string }>('SELECT uid FROM profiles LIMIT 1')
              .toArray()[0]?.uid ?? 'unknown');
      try {
        const leaderboardStub = this.env.LEADERBOARD.get(
          this.env.LEADERBOARD.idFromName('global')
        );
        await leaderboardStub.updateFrame(effectiveUid, 'classic');
      } catch (lbErr) {
        console.error('Leaderboard updateFrame during frame migration failed:', lbErr);
      }
    }

    if (migrationResult.removedFrames.length > 0 || migrationResult.resetEquipped) {
      return {
        refundedCoins: migrationResult.totalRefund,
        removedFrames: migrationResult.removedFrames,
      };
    }

    return null;
  }

  /**
   * Herkese açık profil verisini döndürür.
   * SADECE OKUMA yapar. Var olmayan bir uid için profil oluşturmaz ve yan etki yaratmaz.
   * Silinmiş hesap (tombstone) için { kind: 'deleted' }, bulunamazsa { kind: 'not_found' } döner.
   */
  async getPublicProfile(): Promise<PublicProfileResult> {
    this.ensureSchema();

    if (this.isDeleted()) {
      return { kind: 'deleted' };
    }

    const cursor = this.ctx.storage.sql.exec<{
      uid: string;
      nickname: string | null;
      played: number;
      won: number;
      lost: number;
      equipped_frame: string | null;
      avatar_id: string | null;
      use_google_photo: number | null;
      google_photo_url: string | null;
      photo_blocked: number | null;
      is_guest: number | null;
    }>(
      'SELECT uid, nickname, played, won, lost, equipped_frame, avatar_id, use_google_photo, google_photo_url, photo_blocked, is_guest FROM profiles LIMIT 1'
    );
    const rows = cursor.toArray();

    if (rows.length === 0) {
      return { kind: 'not_found' };
    }

    const row = rows[0];
    const isGuest = (row.is_guest as number | undefined) === 1;
    const nickname = resolveDisplayName({
      nickname: row.nickname,
      uid: row.uid,
      isGuest,
    });

    const played = Math.max(0, row.played ?? 0);
    const won = Math.max(0, row.won ?? 0);
    const lost = Math.max(0, row.lost ?? 0);
    const winRate = played === 0 ? 0 : Math.round((won / played) * 100);

    const achRows = this.ctx.storage.sql
      .exec<{ id: string; unlocked_at: number; count: number | null }>(
        'SELECT id, unlocked_at, count FROM user_achievements ORDER BY unlocked_at ASC, id ASC'
      )
      .toArray();
    const achievements: UserAchievementItem[] = achRows.map((r) => ({
      id: r.id,
      unlockedAt: r.unlocked_at,
      count: Number(r.count ?? 1),
    }));

    const useGooglePhoto = (row.use_google_photo as number | undefined) !== 0;
    const photoBlocked = (row.photo_blocked as number | undefined) === 1;
    const normalizedGooglePhoto = normalizeGooglePhotoUrl(row.google_photo_url);
    const photoUrl =
      !isGuest && useGooglePhoto && !photoBlocked ? normalizedGooglePhoto : null;

    return {
      kind: 'ok',
      profile: {
        nickname,
        equippedFrame: (row.equipped_frame as string) || 'classic',
        avatarId: normalizeAvatarId(row.avatar_id),
        photoUrl,
        stats: {
          played,
          won,
          lost,
          winRate,
        },
        isGuest,
        achievements,
      },
    };
  }

  /**
   * Kullanıcının profilini döndürür; mevcut değilse varsayılan başlangıç bakiyesiyle oluşturur.
   */
  async getProfile(
    uid?: string,
    clientBuild = 0,
    isGuest?: boolean,
    nowMs = Date.now(),
    tokenPictureUrl?: string,
    syncTokenPicture = false
  ): Promise<UserProfileData> {
    this.ensureSchema(nowMs);

    if (this.isDeleted()) {
      throw new Error('account_deleted');
    }

    // Achievements listesi ve gerekirse sessiz backfill
    this.ensureAchievementsBackfilled(nowMs);

    let frameMigration: FrameMigrationResult | undefined;
    if (clientBuild > 0) {
      const res = await this.migrateRetiredFrames(uid, clientBuild);
      if (res) {
        frameMigration = res;
      }
    }

    const cursor = this.ctx.storage.sql.exec<ProfileRow>(
      'SELECT uid, nickname, coins, played, won, lost, correct_answers, created_at, equipped_frame, avatar_id, use_google_photo, google_photo_url, photo_blocked, photo_notice_seen, is_guest, is_system_nickname, allow_match_requests, current_streak, max_streak, achievements_initialized FROM profiles LIMIT 1'
    );
    let rows = cursor.toArray();

    if (rows.length > 0) {
      if (this.expireAbandonedTickets(nowMs, rows[0].uid)) {
        rows = this.ctx.storage.sql.exec<ProfileRow>(
          'SELECT uid, nickname, coins, played, won, lost, correct_answers, created_at, equipped_frame, avatar_id, use_google_photo, google_photo_url, photo_blocked, photo_notice_seen, is_guest, is_system_nickname, allow_match_requests, current_streak, max_streak, achievements_initialized FROM profiles LIMIT 1'
        ).toArray();
      }
      const row = rows[0];
      let currentIsGuest = (row.is_guest as number | undefined) ?? 0;
      let currentIsSystem = (row.is_system_nickname as number | undefined) ?? 0;
      let currentNickname = row.nickname;

      // 1) Misafirlik bayrağı tek yönlü kuralı: profiles.is_guest yalnızca 1 -> 0 geçebilir.
      // Bir kez 0 olduktan sonra (Google'a bağlanmış), eski anonim token gelse bile ASLA tekrar 1 yapma!
      if (currentIsGuest === 1 && isGuest === false) {
        this.ctx.storage.sql.exec(
          'UPDATE profiles SET is_guest = 0 WHERE uid = ?',
          row.uid
        );
        currentIsGuest = 0;
      }

      // 2) Tembel migrasyon & Misafir takma ad atama:
      // A) Token isGuest === true VE DB'de is_guest hâlâ 1 iken (tüm misafirler M-#### yapılır).
      // B) Token isGuest === true VE DB'de nickname NULL/boş iken (takma adsız kalmış misafir profilleri).
      // YALNIZCA DB'de is_guest === 0 VE mevcut özel bir takma adı olan (Google'a bağlanmış) hesaplarda anonim token gelse bile ad DEĞİŞMEZ.
      if (isGuest === true && (currentIsGuest === 1 || !currentNickname)) {
        const autoName = generateGuestNickname(row.uid);
        if (currentNickname !== autoName || currentIsGuest !== 1 || currentIsSystem !== 1) {
          this.ctx.storage.sql.exec(
            'UPDATE profiles SET nickname = ?, is_guest = 1, is_system_nickname = 1, nickname_updated_at = 0 WHERE uid = ?',
            autoName,
            row.uid
          );
          currentNickname = autoName;
          currentIsGuest = 1;
          currentIsSystem = 1;

          // Leaderboard tablosundaki adı da güncelle
          if (this.env.LEADERBOARD) {
            try {
              const leaderboardStub = this.env.LEADERBOARD.get(
                this.env.LEADERBOARD.idFromName('global')
              );
              await leaderboardStub.updateNickname(row.uid, autoName);
            } catch (lbErr) {
              console.error('Leaderboard updateNickname failed for guest migration:', lbErr);
            }
          }
        }
      }

      const useGooglePhoto = (row.use_google_photo as number | undefined) !== 0;
      const photoBlocked = (row.photo_blocked as number | undefined) === 1;
      const photoNoticeSeen = (row.photo_notice_seen as number | undefined) === 1;
      let storedGooglePhotoUrl = normalizeGooglePhotoUrl(row.google_photo_url);
      const prevEffectivePhotoUrl =
        currentIsGuest === 0 && useGooglePhoto && !photoBlocked
          ? storedGooglePhotoUrl
          : null;

      if (syncTokenPicture && currentIsGuest === 0) {
        const normalizedTokenUrl = normalizeGooglePhotoUrl(tokenPictureUrl);
        if (normalizedTokenUrl !== storedGooglePhotoUrl) {
          this.ctx.storage.sql.exec(
            'UPDATE profiles SET google_photo_url = ? WHERE uid = ?',
            normalizedTokenUrl,
            row.uid
          );
          storedGooglePhotoUrl = normalizedTokenUrl;
        }
      }

      const effectivePhotoUrl =
        currentIsGuest === 0 && useGooglePhoto && !photoBlocked
          ? storedGooglePhotoUrl
          : null;

      if (effectivePhotoUrl !== prevEffectivePhotoUrl && this.env.LEADERBOARD) {
        try {
          const leaderboardStub = this.env.LEADERBOARD.get(
            this.env.LEADERBOARD.idFromName('global')
          );
          await leaderboardStub.updatePhotoUrl(row.uid, effectivePhotoUrl);
        } catch (lbErr) {
          console.error('Leaderboard updatePhotoUrl failed during sync:', lbErr);
        }
      }

      const allowMatchRequests = (row.allow_match_requests as number | undefined) !== 0;

      const achRows = this.ctx.storage.sql
        .exec<{ id: string; unlocked_at: number; count: number | null }>(
          'SELECT id, unlocked_at, count FROM user_achievements ORDER BY unlocked_at ASC, id ASC'
        )
        .toArray();
      const achievements: UserAchievementItem[] = achRows.map((r) => ({
        id: r.id,
        unlockedAt: r.unlocked_at,
        count: Number(r.count ?? 1),
      }));

      return {
        uid: row.uid,
        nickname: currentNickname,
        coins: row.coins,
        stats: {
          played: row.played,
          won: row.won,
          lost: row.lost,
          correctAnswers: row.correct_answers ?? 0,
        },
        createdAt: row.created_at,
        equippedFrame: (row.equipped_frame as string) || 'classic',
        avatarId: normalizeAvatarId(row.avatar_id),
        photoUrl: effectivePhotoUrl,
        useGooglePhoto,
        photoBlocked,
        photoNoticeSeen,
        hasGooglePhoto: storedGooglePhotoUrl !== null,
        isGuest: currentIsGuest === 1,
        isSystemNickname: currentIsSystem === 1,
        allowMatchRequests,
        currentStreak: (row.current_streak as number | undefined) ?? 0,
        maxStreak: (row.max_streak as number | undefined) ?? 0,
        achievements,
        adRewards: this.getAdRewardsStatusInternal(nowMs),
        dailyCalendar: this.getDailyCalendarStatusInternal(nowMs),
        ...(frameMigration ? { frameMigration } : {}),
      };
    }

    const effectiveUid = uid && uid.trim().length > 0 ? uid.trim() : 'unknown';
    const initialCoins = getEconomyConfig(this.env).coins.startCoins;
    const maxEnergy = getEnergyMax(this.env);

    const initialIsGuest = isGuest === true ? 1 : 0;
    const initialNickname = isGuest === true ? generateGuestNickname(effectiveUid) : null;
    const initialIsSystem = isGuest === true ? 1 : 0;
    const initialGooglePhotoUrl =
      syncTokenPicture && initialIsGuest === 0
        ? normalizeGooglePhotoUrl(tokenPictureUrl)
        : null;

    this.runInTransaction(() => {
      this.ctx.storage.sql.exec(
        `INSERT INTO profiles (uid, nickname, coins, played, won, lost, correct_answers, created_at, equipped_frame, avatar_id, use_google_photo, google_photo_url, photo_blocked, photo_notice_seen, energy, energy_updated_at, is_guest, is_system_nickname, allow_match_requests, current_streak, max_streak, achievements_initialized)
         VALUES (?, ?, ?, 0, 0, 0, 0, ?, 'classic', ?, 1, ?, 0, 0, ?, 0, ?, ?, 1, 0, 0, 1)`,
        effectiveUid,
        initialNickname,
        initialCoins,
        nowMs,
        DEFAULT_AVATAR_ID,
        initialGooglePhotoUrl,
        maxEnergy,
        initialIsGuest,
        initialIsSystem
      );
      this.recordLedgerEntry(
        'coins',
        initialCoins,
        initialCoins,
        'start_grant',
        effectiveUid,
        nowMs
      );
    });

    return {
      uid: effectiveUid,
      nickname: initialNickname,
      coins: initialCoins,
      stats: { played: 0, won: 0, lost: 0, correctAnswers: 0 },
      createdAt: nowMs,
      equippedFrame: 'classic',
      avatarId: DEFAULT_AVATAR_ID,
      photoUrl: initialIsGuest === 0 ? initialGooglePhotoUrl : null,
      useGooglePhoto: true,
      photoBlocked: false,
      photoNoticeSeen: false,
      hasGooglePhoto: initialGooglePhotoUrl !== null,
      isGuest: initialIsGuest === 1,
      isSystemNickname: initialIsSystem === 1,
      allowMatchRequests: true,
      currentStreak: 0,
      maxStreak: 0,
      achievements: [],
      adRewards: this.getAdRewardsStatusInternal(nowMs),
      dailyCalendar: this.getDailyCalendarStatusInternal(nowMs),
    };
  }

  /**
   * Takma adı sanitize/validate edip kaydeder.
   * İlk özel ad belirleme kotaya sayılmaz ve serbesttir.
   * Sonraki değişiklikler 24 saatlik kayan pencerede en fazla 2 kez yapılabilir (NICKNAME_MAX_CHANGES).
   */
  async setNickname(
    nickname: string,
    uid?: string,
    nowMs = Date.now(),
    isGuest?: boolean
  ): Promise<{ ok: true; nickname: string }> {
    this.ensureSchema(nowMs);

    if (this.isDeleted()) {
      throw new Error('account_deleted');
    }

    if (isGuest === true) {
      throw new Error('guest_nickname_locked');
    }

    const validation = validateNickname(nickname);
    if (!validation.isValid || validation.normalized === null) {
      if (validation.error === 'reserved') {
        throw new Error('reserved_nickname');
      }
      if (validation.error === 'profanity') {
        throw new Error('nickname_blocked');
      }
      throw new Error('invalid_nickname');
    }

    const normalized = validation.normalized;

    // Profil yoksa önce oluştur
    await this.getProfile(uid, 0, isGuest, nowMs);

    return this.ctx.storage.transactionSync(() => {
      // 1. 24 saatten eski kayıtları temizle
      const windowStart = nowMs - NICKNAME_WINDOW_MS;
      this.ctx.storage.sql.exec(
        'DELETE FROM nickname_changes WHERE changed_at < ?',
        windowStart
      );

      // 2. Mevcut profil bilgilerini al
      const rows = this.ctx.storage.sql
        .exec<{
          nickname: string | null;
          nickname_updated_at: number | null;
          is_guest: number | null;
          is_system_nickname: number | null;
        }>(
          'SELECT nickname, nickname_updated_at, is_guest, is_system_nickname FROM profiles LIMIT 1'
        )
        .toArray();

      if (rows.length > 0) {
        if (rows[0].is_guest === 1) {
          throw new Error('guest_nickname_locked');
        }

        const currentNickname = rows[0].nickname;
        const lastUpdatedAt = rows[0].nickname_updated_at ?? 0;
        const isSystemNickname = rows[0].is_system_nickname ?? 0;

        const hasExistingNickname =
          typeof currentNickname === 'string' && currentNickname.trim().length > 0;

        // İlk özel ad belirleme kontrolü (SEÇENEK A):
        // Eğer mevcut ad null/boş ise VEYA sistem tarafından atanmışsa (is_system_nickname === 1)
        // VEYA lastUpdatedAt <= 0 ise: İLK ÖZEL AD SEÇİMİDİR -> Cooldown uygulanmaz ve kotaya sayılmaz!
        const isFirstCustomNickname =
          !hasExistingNickname || isSystemNickname === 1 || lastUpdatedAt <= 0;

        if (!isFirstCustomNickname) {
          const recentChanges = this.ctx.storage.sql
            .exec<{ changed_at: number }>(
              'SELECT changed_at FROM nickname_changes WHERE changed_at >= ? ORDER BY changed_at ASC',
              windowStart
            )
            .toArray();

          if (recentChanges.length >= NICKNAME_MAX_CHANGES) {
            const oldestChange = recentChanges[0].changed_at;
            const nextAvailable = oldestChange + NICKNAME_WINDOW_MS;
            const remainingSeconds = Math.max(1, Math.ceil((nextAvailable - nowMs) / 1000));
            const error = new Error('nickname_cooldown');
            (error as any).remainingSeconds = remainingSeconds;
            throw error;
          }

          this.ctx.storage.sql.exec(
            'INSERT INTO nickname_changes (changed_at) VALUES (?)',
            nowMs
          );
        }
      }

      this.ctx.storage.sql.exec(
        'UPDATE profiles SET nickname = ?, nickname_updated_at = ?, is_system_nickname = 0',
        normalized,
        nowMs
      );

      return { ok: true, nickname: normalized };
    });
  }

  /**
   * profiles.achievements_initialized = 0 ise mevcut played/won değerleriyle
   * evaluateAchievements çalıştırıp açılanları match_id = 'backfill' ile ekler.
   * Bu kayıtlar maç sonu unlockedAchievements listesine girmez.
   */
  private ensureAchievementsBackfilled(nowMs = Date.now()): void {
    const row = this.ctx.storage.sql
      .exec<{
        uid: string;
        played: number;
        won: number;
        achievements_initialized: number | null;
      }>('SELECT uid, played, won, achievements_initialized FROM profiles LIMIT 1')
      .toArray()[0];

    if (!row || (row.achievements_initialized ?? 0) === 1) {
      return;
    }

    const unlockedRows = this.ctx.storage.sql
      .exec<{ id: string }>('SELECT id FROM user_achievements')
      .toArray();
    const unlocked = new Set(unlockedRows.map((x) => x.id));

    const toUnlock = evaluateAchievements(
      {
        played: Math.max(0, row.played ?? 0),
        won: Math.max(0, row.won ?? 0),
        currentStreak: 0,
        maxStreak: 0,
      },
      unlocked
    );

    this.runInTransaction(() => {
      for (const achId of toUnlock) {
        this.ctx.storage.sql.exec(
          'INSERT OR IGNORE INTO user_achievements (id, unlocked_at, match_id) VALUES (?, ?, ?)',
          achId,
          nowMs,
          'backfill'
        );
      }

      this.ctx.storage.sql.exec(
        'UPDATE profiles SET achievements_initialized = 1 WHERE uid = ?',
        row.uid
      );
    });
  }

  /**
   * Sayaç, seri ve başarım güncellemesini gerçekleştiren yeniden kullanılabilir fonksiyon.
   * Galibiyet/mağlubiyet sonucu, kaynak ('ranked' | 'solo') ve maç kimliği alır.
   * applyMatchReward'a bağımlı değildir.
   */
  applyResultToCounters(params: ApplyResultToCountersParams): ApplyResultToCountersResult {
    this.ensureSchema();

    if (this.isDeleted()) {
      throw new Error('account_deleted');
    }

    const nowMs = params.nowMs ?? Date.now();

    // 1. Önce sessiz backfill: Maçın sayaçları uygulanmadan ÖNCE mevcut played/won değerleriyle çalışır
    this.ensureAchievementsBackfilled(nowMs);

    // 2. Mevcut sayaçları oku
    const profRows = this.ctx.storage.sql
      .exec<{
        uid: string;
        played: number;
        won: number;
        lost: number;
        correct_answers: number;
        current_streak: number | null;
        max_streak: number | null;
        loss_streak: number | null;
      }>(
        'SELECT uid, played, won, lost, correct_answers, current_streak, max_streak, loss_streak FROM profiles LIMIT 1'
      )
      .toArray();

    if (profRows.length === 0) {
      throw new Error('profile_not_found');
    }

    const prof = profRows[0];
    const curStreak = prof.current_streak ?? 0;
    const maxStreak = prof.max_streak ?? 0;
    const curLossStreak = prof.loss_streak ?? 0;

    let newCurrentStreak = curStreak;
    let newLossStreak = curLossStreak;
    if (params.isWin) {
      newCurrentStreak = curStreak + 1;
      newLossStreak = 0;
    } else if (params.isLoss) {
      newCurrentStreak = 0;
      newLossStreak = curLossStreak + 1;
    }
    const newMaxStreak = Math.max(maxStreak, newCurrentStreak);

    const isPlayedInc = params.source === 'ranked' || params.source === 'solo';
    const newPlayed = prof.played + (isPlayedInc ? 1 : 0);
    const newWon = prof.won + (params.isWin ? 1 : 0);
    const newLost = prof.lost + (params.isLoss ? 1 : 0);
    const correctCount = Math.max(0, params.correctCount ?? 0);
    const newCorrectAnswers = (prof.correct_answers ?? 0) + correctCount;

    // 3. Profili güncelle
    this.ctx.storage.sql.exec(
      `UPDATE profiles
       SET played = ?,
           won = ?,
           lost = ?,
           correct_answers = ?,
           current_streak = ?,
           max_streak = ?,
           loss_streak = ?,
           achievements_initialized = 1
       WHERE uid = ?`,
      newPlayed,
      newWon,
      newLost,
      newCorrectAnswers,
      newCurrentStreak,
      newMaxStreak,
      newLossStreak,
      prof.uid
    );

    // 4. Açılmış başarımları oku
    const unlockedRows = this.ctx.storage.sql
      .exec<{ id: string }>('SELECT id FROM user_achievements')
      .toArray();
    const unlockedSet = new Set(unlockedRows.map((r) => r.id));

    // 5. Güncel sayaçlarla evaluateAchievements çalıştır
    const newlyUnlocked = evaluateAchievements(
      {
        played: newPlayed,
        won: newWon,
        currentStreak: newCurrentStreak,
        maxStreak: newMaxStreak,
      },
      unlockedSet
    );

    // 6. Yeni açılanları match_id ve count = 1 ile ekle
    for (const achId of newlyUnlocked) {
      this.ctx.storage.sql.exec(
        'INSERT INTO user_achievements (id, unlocked_at, match_id, count) VALUES (?, ?, ?, 1)',
        achId,
        nowMs,
        params.matchId
      );
    }

    // 7. Tekrarlanabilir seri başarımları (streak_3, streak_5, streak_10) için sayaç artışı
    // unlockedSet yeni açılışlardan önce okunduğu için aynı maçta hem ilk açılış hem tekrar sayılmaz.
    // unlocked_at ve match_id korunur; tekrarlarda unlockedAchievements'a (bildirimlere) eklenmez.
    const repeatableHits = evaluateRepeatableStreaks(
      newCurrentStreak,
      params.isWin,
      unlockedSet
    );
    for (const achId of repeatableHits) {
      this.ctx.storage.sql.exec(
        'UPDATE user_achievements SET count = count + 1 WHERE id = ?',
        achId
      );
    }

    return {
      unlockedAchievements: newlyUnlocked,
      currentStreak: newCurrentStreak,
      maxStreak: newMaxStreak,
      lossStreak: newLossStreak,
      played: newPlayed,
      won: newWon,
    };
  }

  /**
   * Maç ödülü uygular. İdempotenttir; aynı matchId için ödül ve istatistik tekrar yazılmaz.
   */
  async applyMatchReward(params: {
    readonly matchId: string;
    readonly outcome: MatchRewardOutcome;
    readonly uid?: string;
    readonly correctAnswers?: number;
  }): Promise<MatchRewardResult> {
    this.ensureSchema();

    if (this.isDeleted()) {
      throw new Error('account_deleted');
    }

    // Profilin varlığını garantiye al
    const profile = await this.getProfile(params.uid);

    // 1. İdempotentlik kontrolü: bu matchId daha önce işlendi mi?
    const existingMatchCursor = this.ctx.storage.sql.exec<ProcessedMatchRow>(
      'SELECT match_id, coins_awarded FROM processed_matches WHERE match_id = ? LIMIT 1',
      params.matchId
    );
    const existingMatches = existingMatchCursor.toArray();

    if (existingMatches.length > 0) {
      const unlockedRows = this.ctx.storage.sql
        .exec<{ id: string }>(
          "SELECT id FROM user_achievements WHERE match_id = ? AND match_id != 'backfill' ORDER BY rowid ASC",
          params.matchId
        )
        .toArray();

      return {
        coinsAwarded: existingMatches[0].coins_awarded,
        coins: profile.coins,
        nickname: profile.nickname,
        alreadyProcessed: true,
        unlockedAchievements: unlockedRows.map((r) => r.id),
      };
    }

    // 2. Jeton ödülü ve sayaçları tek atomik transaction içinde hesapla & uygula
    const nowMs = Date.now();
    const dayKey = getIstanbulDayKey(nowMs);

    const isWin =
      params.outcome === 'win' || params.outcome === 'win_by_opponent_disconnect';
    const isLoss =
      params.outcome === 'loss' || params.outcome === 'loss_by_disconnect';
    const correctCount = Math.max(0, params.correctAnswers ?? 0);
    const matchReason: LedgerReason =
      params.outcome === 'win'
        ? 'match_win'
        : params.outcome === 'loss'
          ? 'match_loss'
          : params.outcome === 'win_by_opponent_disconnect'
            ? 'match_disconnect_win'
            : 'match_disconnect_loss';

    const txRes = this.runInTransaction(() => {
      const rewardRes = this.applyMatchCoinRewardInTransaction({
        uid: profile.uid,
        matchId: params.matchId,
        outcome: params.outcome,
        baseReason: matchReason,
        nowMs,
        dayKey,
      });

      const counterRes = this.applyResultToCounters({
        matchId: params.matchId,
        isWin,
        isLoss,
        source: 'ranked',
        correctCount,
        nowMs,
      });

      const energyBreakdown = this.applyMatchEnergyBonusesInTransaction({
        uid: profile.uid,
        matchId: params.matchId,
        isWin,
        isNormalLoss: params.outcome === 'loss',
        lossStreakAfter: counterRes.lossStreak ?? 0,
        nowMs,
        dayKey,
      });

      // İŞLEMİN EN SONUNDA: İşlenen maçı kaydet
      this.ctx.storage.sql.exec(
        `INSERT INTO processed_matches (match_id, applied_at, outcome, coins_awarded)
         VALUES (?, ?, ?, ?)`,
        params.matchId,
        nowMs,
        params.outcome,
        rewardRes.total
      );

      // Son 100 maçı koruyup daha eskilerini temizle
      this.ctx.storage.sql.exec(`
        DELETE FROM processed_matches
        WHERE match_id NOT IN (
          SELECT match_id FROM processed_matches ORDER BY applied_at DESC LIMIT 100
        )
      `);

      this.pruneEconomyLedgerIfDue(nowMs);

      return {
        counterRes,
        rewardRes,
        energyBreakdown,
      };
    });

    // Güncel bakiyeyi oku
    const updatedProfile = await this.getProfile();
    return {
      coinsAwarded: txRes.rewardRes.total,
      coins: updatedProfile.coins,
      rewardBreakdown: {
        ...txRes.rewardRes.breakdown,
        streakAfter: txRes.counterRes.currentStreak,
        lossStreakAfter: txRes.counterRes.lossStreak ?? 0,
      },
      energyBreakdown: txRes.energyBreakdown,
      nickname: updatedProfile.nickname,
      unlockedAchievements: txRes.counterRes.unlockedAchievements,
    };
  }

  /**
   * Online ve solo maçlar için Ekonomi v2 jeton ödüllerini, daily_progress sayaçlarını
   * ve bileşen bazlı defter satırlarını mevcut SQLite transaction'ı içinde uygular.
   */
  private applyMatchCoinRewardInTransaction(params: {
    readonly uid: string;
    readonly matchId: string;
    readonly outcome: MatchCoinOutcome;
    readonly isShortSoloLoss?: boolean;
    readonly baseReason: LedgerReason;
    readonly nowMs: number;
    readonly dayKey: string;
  }): { readonly total: number; readonly breakdown: RewardBreakdown } {
    const coinsCfg = getEconomyConfig(this.env).coins;

    const profRow = this.ctx.storage.sql
      .exec<{
        coins: number;
        current_streak: number | null;
        loss_streak: number | null;
      }>('SELECT coins, current_streak, loss_streak FROM profiles WHERE uid = ? LIMIT 1', params.uid)
      .toArray()[0];

    const prevCoins = profRow ? Number(profRow.coins) : 0;
    const prevStreak = profRow?.current_streak ?? 0;
    const prevLossStreak = profRow?.loss_streak ?? 0;

    const isVerifiedWin =
      params.outcome === 'win' || params.outcome === 'win_by_opponent_disconnect';
    const newCurrentStreak = isVerifiedWin ? prevStreak + 1 : 0;

    const progressRow = this.ctx.storage.sql
      .exec<{
        matches_counted: number;
        first_win_claimed: number;
        streak_bonus_coins: number;
        comeback_count: number;
      }>(
        'SELECT matches_counted, first_win_claimed, streak_bonus_coins, comeback_count FROM daily_progress WHERE day_key = ? LIMIT 1',
        params.dayKey
      )
      .toArray()[0];

    const dailyCoinsRow = this.ctx.storage.sql
      .exec<DailyCoinsRow>(
        'SELECT day_key, earned FROM daily_coins WHERE day_key = ? LIMIT 1',
        params.dayKey
      )
      .toArray()[0];

    const computed = computeMatchReward({
      outcome: params.outcome,
      isShortSoloLoss: params.isShortSoloLoss,
      coinsConfig: coinsCfg,
      matchesCountedTodayBefore: progressRow?.matches_counted ?? 0,
      firstWinClaimedToday: (progressRow?.first_win_claimed ?? 0) === 1,
      streakBonusCoinsToday: progressRow?.streak_bonus_coins ?? 0,
      comebackCountToday: progressRow?.comeback_count ?? 0,
      newCurrentStreak,
      previousLossStreak: prevLossStreak,
      earnedTodayInDailyCoins: dailyCoinsRow?.earned ?? 0,
    });

    if (computed.total > 0) {
      this.ctx.storage.sql.exec(
        `INSERT INTO daily_coins (day_key, earned) VALUES (?, ?)
         ON CONFLICT(day_key) DO UPDATE SET earned = earned + ?`,
        params.dayKey,
        computed.total,
        computed.total
      );

      this.ctx.storage.sql.exec(
        'UPDATE profiles SET coins = coins + ? WHERE uid = ?',
        computed.total,
        params.uid
      );
    }

    if (computed.countsTowardDailyTempo) {
      this.ctx.storage.sql.exec(
        `INSERT INTO daily_progress (day_key, matches_counted, first_win_claimed, streak_bonus_coins, comeback_count, draw_count)
         VALUES (?, 1, ?, ?, ?, 0)
         ON CONFLICT(day_key) DO UPDATE SET
           matches_counted = matches_counted + 1,
           first_win_claimed = CASE WHEN first_win_claimed = 1 OR excluded.first_win_claimed = 1 THEN 1 ELSE 0 END,
           streak_bonus_coins = streak_bonus_coins + excluded.streak_bonus_coins,
           comeback_count = comeback_count + excluded.comeback_count`,
        params.dayKey,
        computed.claimedFirstWin ? 1 : 0,
        computed.breakdown.streak,
        computed.usedComeback ? 1 : 0
      );

      const cutoffDayKey = getIstanbulDayKey(
        params.nowMs - 7 * 24 * 60 * 60 * 1000
      );
      this.ctx.storage.sql.exec(
        'DELETE FROM daily_progress WHERE day_key < ?',
        cutoffDayKey
      );
    }

    // Bileşen bazlı ardışık ledger satırları
    let runningBalance = prevCoins;
    const { base, firstWin, streak, comeback } = computed.breakdown;
    if (base > 0) {
      runningBalance += base;
      this.recordLedgerEntry(
        'coins',
        base,
        runningBalance,
        params.baseReason,
        params.matchId,
        params.nowMs
      );
    }
    if (firstWin > 0) {
      runningBalance += firstWin;
      this.recordLedgerEntry(
        'coins',
        firstWin,
        runningBalance,
        'first_win_bonus',
        params.matchId,
        params.nowMs
      );
    }
    if (streak > 0) {
      runningBalance += streak;
      this.recordLedgerEntry(
        'coins',
        streak,
        runningBalance,
        'streak_bonus',
        params.matchId,
        params.nowMs
      );
    }
    if (comeback > 0) {
      runningBalance += comeback;
      this.recordLedgerEntry(
        'coins',
        comeback,
        runningBalance,
        'comeback_bonus',
        params.matchId,
        params.nowMs
      );
    }

    return {
      total: computed.total,
      breakdown: computed.breakdown,
    };
  }

  private grantEnergyInTransaction(params: {
    readonly uid: string;
    readonly amount: number;
    readonly reason: LedgerReason;
    readonly refId: string;
    readonly nowMs: number;
  }): { readonly gained: number; readonly current: number } {
    if (params.amount <= 0) {
      return { gained: 0, current: 0 };
    }
    const maxEnergy = getEnergyMax(this.env);
    const overflowMax = getEnergyOverflowMax(this.env);
    const regenMinutes = getEnergyRegenMinutes(this.env);

    const rows = this.ctx.storage.sql
      .exec<{ energy?: number; energy_updated_at?: number }>(
        'SELECT energy, energy_updated_at FROM profiles LIMIT 1'
      )
      .toArray();

    const savedEnergy =
      rows.length > 0 && rows[0].energy !== undefined && rows[0].energy !== null
        ? Number(rows[0].energy)
        : maxEnergy;
    const savedUpdatedAt =
      rows.length > 0 &&
      rows[0].energy_updated_at !== undefined &&
      rows[0].energy_updated_at !== null
        ? Number(rows[0].energy_updated_at)
        : 0;

    const regen = calculateRegeneratedEnergy(
      savedEnergy,
      savedUpdatedAt,
      params.nowMs,
      maxEnergy,
      regenMinutes
    );

    const newEnergy = Math.min(overflowMax, regen.current + params.amount);
    const gained = Math.max(0, newEnergy - regen.current);

    if (gained > 0) {
      const newUpdatedAtMs = newEnergy >= maxEnergy ? params.nowMs : regen.updatedAtMs;
      this.ctx.storage.sql.exec(
        'UPDATE profiles SET energy = ?, energy_updated_at = ?',
        newEnergy,
        newUpdatedAtMs
      );
      this.recordLedgerEntry(
        'energy',
        gained,
        newEnergy,
        params.reason,
        params.refId,
        params.nowMs
      );
    }

    return { gained, current: newEnergy };
  }

  private applyMatchEnergyBonusesInTransaction(params: {
    readonly uid: string;
    readonly matchId: string;
    readonly isWin: boolean;
    readonly isNormalLoss: boolean;
    readonly lossStreakAfter: number;
    readonly nowMs: number;
    readonly dayKey: string;
  }): EnergyBreakdown {
    const energyCfg = getEconomyConfig(this.env).energy;
    const energyEnabled = isEnergyEnabledForUser(this.env, params.uid);

    let winRefund: 0 | 1 = 0;
    let breath: 0 | 1 = 0;

    if (params.isWin) {
      this.ctx.storage.sql.exec(
        `INSERT INTO daily_progress (day_key, wins)
         VALUES (?, 1)
         ON CONFLICT(day_key) DO UPDATE SET wins = wins + 1`,
        params.dayKey
      );
      const cutoffDayKey = getIstanbulDayKey(
        params.nowMs - 7 * 24 * 60 * 60 * 1000
      );
      this.ctx.storage.sql.exec(
        'DELETE FROM daily_progress WHERE day_key < ?',
        cutoffDayKey
      );
    }

    const dpRow = this.ctx.storage.sql
      .exec<{ wins: number; breath_claimed: number }>(
        'SELECT wins, breath_claimed FROM daily_progress WHERE day_key = ? LIMIT 1',
        params.dayKey
      )
      .toArray()[0];

    const winsToday = dpRow?.wins ?? 0;
    const breathClaimed = (dpRow?.breath_claimed ?? 0) === 1;

    if (
      energyEnabled &&
      params.isWin &&
      winsToday > 0 &&
      winsToday <= energyCfg.winRefundDailyCap
    ) {
      const spendRow = this.ctx.storage.sql
        .exec<{ refunded_at: number | null }>(
          'SELECT refunded_at FROM energy_spends WHERE match_id = ? AND uid = ? LIMIT 1',
          params.matchId,
          params.uid
        )
        .toArray()[0];

      const alreadyRefunded = spendRow !== undefined && spendRow.refunded_at !== null;
      if (!alreadyRefunded) {
        const granted = this.grantEnergyInTransaction({
          uid: params.uid,
          amount: 1,
          reason: 'energy_win_refund',
          refId: params.matchId,
          nowMs: params.nowMs,
        });
        if (granted.gained > 0) {
          winRefund = 1;
        }
      }
    }

    if (
      energyEnabled &&
      params.isNormalLoss &&
      params.lossStreakAfter === energyCfg.lossBreathStreak &&
      !breathClaimed
    ) {
      this.ctx.storage.sql.exec(
        `INSERT INTO daily_progress (day_key, breath_claimed)
         VALUES (?, 1)
         ON CONFLICT(day_key) DO UPDATE SET breath_claimed = 1`,
        params.dayKey
      );
      const granted = this.grantEnergyInTransaction({
        uid: params.uid,
        amount: 1,
        reason: 'energy_breath',
        refId: params.matchId,
        nowMs: params.nowMs,
      });
      if (granted.gained > 0) {
        breath = 1;
      }
    }

    return {
      winRefund,
      breath,
      winsToday,
    };
  }

  private closeTicketAsAbandonedInTransaction(params: {
    readonly ticketId: string;
    readonly matchId: string;
    readonly uid: string;
    readonly nowMs: number;
  }): ApplyResultToCountersResult {
    this.ctx.storage.sql.exec(
      'UPDATE solo_tickets SET used = 1 WHERE ticket_id = ?',
      params.ticketId
    );
    this.ctx.storage.sql.exec(
      'UPDATE profiles SET played_solo = played_solo + 1 WHERE uid = ?',
      params.uid
    );
    const counterRes = this.applyResultToCounters({
      matchId: params.matchId,
      isWin: false,
      isLoss: true,
      correctCount: 0,
      source: 'solo',
      nowMs: params.nowMs,
    });
    this.ctx.storage.sql.exec(
      `INSERT OR IGNORE INTO processed_matches (match_id, applied_at, outcome, coins_awarded)
       VALUES (?, ?, 'solo_abandoned', 0)`,
      params.matchId,
      params.nowMs
    );
    return counterRes;
  }

  private expireAbandonedTickets(nowMs: number, effectiveUid: string): boolean {
    const expired = this.ctx.storage.sql
      .exec<{ ticket_id: string; match_id: string }>(
        'SELECT ticket_id, match_id FROM solo_tickets WHERE used = 0 AND expires_at < ? LIMIT 10',
        nowMs
      )
      .toArray();

    if (expired.length === 0) return false;

    this.runInTransaction(() => {
      for (const t of expired) {
        this.closeTicketAsAbandonedInTransaction({
          ticketId: t.ticket_id,
          matchId: t.match_id,
          uid: effectiveUid,
          nowMs,
        });
      }
      this.ctx.storage.sql.exec(`
        DELETE FROM processed_matches
        WHERE match_id NOT IN (
          SELECT match_id FROM processed_matches ORDER BY applied_at DESC LIMIT 100
        )
      `);
    });
    return true;
  }

  /**
   * İstemcide oynanacak maç için bilet üretir ve enerjiyi atomik olarak düşer.
   * Önceki kullanılmamış biletleri 'terk edilmiş' (kayıp) olarak kapatır.
   */
  async issueSoloTicket(uid?: string, nowMs = Date.now()): Promise<IssueSoloTicketResult> {
    this.ensureSchema(nowMs);

    if (this.isDeleted()) {
      throw new Error('account_deleted');
    }

    const profile = await this.getProfile(uid, 0, undefined, nowMs);
    const effectiveUid = profile.uid;

    return this.runInTransaction(() => {
      // 1. Enerji kontrolü (yetersizse HİÇBİR ŞEY yazma ve hemen dön)
      const energyEnabled = isEnergyEnabledForUser(this.env, effectiveUid);
      const maxEnergy = getEnergyMax(this.env);
      const regenMinutes = getEnergyRegenMinutes(this.env);
      const cost = getEnergyCostPerMatch(this.env);

      let newEnergy = maxEnergy;
      let nextEnergyAtMs: number | null = null;
      let newUpdatedAtMs = nowMs;

      if (energyEnabled) {
        const rows = this.ctx.storage.sql
          .exec<{ energy?: number; energy_updated_at?: number }>(
            'SELECT energy, energy_updated_at FROM profiles LIMIT 1'
          )
          .toArray();

        const savedEnergy =
          rows.length > 0 && rows[0].energy !== undefined && rows[0].energy !== null
            ? Number(rows[0].energy)
            : maxEnergy;
        const savedUpdatedAt =
          rows.length > 0 &&
          rows[0].energy_updated_at !== undefined &&
          rows[0].energy_updated_at !== null
            ? Number(rows[0].energy_updated_at)
            : 0;

        const regen = calculateRegeneratedEnergy(
          savedEnergy,
          savedUpdatedAt,
          nowMs,
          maxEnergy,
          regenMinutes
        );

        if (regen.current < cost) {
          return {
            ok: false,
            reason: 'no_energy',
          };
        }

        newEnergy = regen.current - cost;
        newUpdatedAtMs = regen.current >= maxEnergy ? nowMs : regen.updatedAtMs;
        nextEnergyAtMs =
          newEnergy < maxEnergy ? newUpdatedAtMs + regenMinutes * 60 * 1000 : null;
      }

      // 2. Önceki kullanılmamış (used=0) biletleri "terk edilmiş" (kayıp) olarak kapat
      const unusedTickets = this.ctx.storage.sql
        .exec<{ ticket_id: string; match_id: string }>(
          'SELECT ticket_id, match_id FROM solo_tickets WHERE used = 0'
        )
        .toArray();

      for (const t of unusedTickets) {
        this.closeTicketAsAbandonedInTransaction({
          ticketId: t.ticket_id,
          matchId: t.match_id,
          uid: effectiveUid,
          nowMs,
        });
      }
      if (unusedTickets.length > 0) {
        this.ctx.storage.sql.exec(`
          DELETE FROM processed_matches
          WHERE match_id NOT IN (
            SELECT match_id FROM processed_matches ORDER BY applied_at DESC LIMIT 100
          )
        `);
      }

      // 3. match_id ve ticketId üret
      const chars = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-';
      const matchBytes = new Uint8Array(24);
      crypto.getRandomValues(matchBytes);
      let randMatch = '';
      for (let i = 0; i < 24; i++) {
        randMatch += chars[matchBytes[i] % chars.length];
      }
      const matchId = `bot:${randMatch}`;

      const ticketBytes = new Uint8Array(24);
      crypto.getRandomValues(ticketBytes);
      let randTicket = '';
      for (let i = 0; i < 24; i++) {
        randTicket += chars[ticketBytes[i] % chars.length];
      }
      const ticketId = `stk_${randTicket}`;

      // 4. Enerjiyi düş
      if (energyEnabled) {
        this.ctx.storage.sql.exec(
          'UPDATE profiles SET energy = ?, energy_updated_at = ?',
          newEnergy,
          newUpdatedAtMs
        );
        this.ctx.storage.sql.exec(
          'INSERT INTO energy_spends (match_id, uid, amount, created_at) VALUES (?, ?, ?, ?)',
          matchId,
          effectiveUid,
          cost,
          nowMs
        );
        this.recordLedgerEntry(
          'energy',
          -cost,
          newEnergy,
          'energy_spend',
          matchId,
          nowMs
        );
      }
      this.pruneEconomyLedgerIfDue(nowMs);

      // 5. Yeni bileti kaydet (15 dakika geçerli) ve eski kayıtları buda
      const expiresAt = nowMs + 15 * 60 * 1000;
      this.ctx.storage.sql.exec(
        'INSERT INTO solo_tickets (ticket_id, match_id, issued_at, expires_at, used) VALUES (?, ?, ?, ?, 0)',
        ticketId,
        matchId,
        nowMs,
        expiresAt
      );

      const ticketPruneCutoffMs = nowMs - 30 * 24 * 60 * 60 * 1000;
      this.ctx.storage.sql.exec(
        'DELETE FROM solo_tickets WHERE used = 1 AND issued_at < ?',
        ticketPruneCutoffMs
      );
      const dailySoloCutoffKey = getIstanbulDayKey(nowMs - 7 * 24 * 60 * 60 * 1000);
      this.ctx.storage.sql.exec(
        'DELETE FROM daily_solo_matches WHERE day_key < ?',
        dailySoloCutoffKey
      );

      return {
        ok: true,
        ticketId,
        matchId,
        issuedAt: nowMs,
        energy: {
          current: newEnergy,
          max: maxEnergy,
          nextEnergyAtMs,
        },
      };
    });
  }

  /**
   * İstemcide oynanan solo maç sonucunu bilet doğrulamasıyla atomik ve idempotent olarak işler.
   * Lider tablosuna yazmaz.
   */
  async applyBotMatchReward(params: ApplyBotMatchRewardParams): Promise<ApplyBotMatchRewardResult> {
    this.ensureSchema(params.nowMs);

    if (this.isDeleted()) {
      throw new Error('account_deleted');
    }

    const nowMs = params.nowMs ?? Date.now();
    const profile = await this.getProfile(params.uid, 0, undefined, nowMs);
    const effectiveUid = profile.uid;

    // 0. İptal / beraberlik ('void') akışı: bileti kapatır, günlük tavan dahilinde 1 enerji iade eder,
    // sayaç/seri/başarım/jeton/liderliğe dokunmaz.
    if (params.outcome === 'void') {
      if (!params.ticketId || typeof params.ticketId !== 'string' || params.ticketId.trim().length === 0) {
        throw new Error('ticket_required');
      }

      const trimmedTicketId = params.ticketId.trim();
      const ticketRows = this.ctx.storage.sql
        .exec<{
          ticket_id: string;
          match_id: string;
          issued_at: number;
          expires_at: number;
          used: number;
        }>(
          'SELECT ticket_id, match_id, issued_at, expires_at, used FROM solo_tickets WHERE ticket_id = ? LIMIT 1',
          trimmedTicketId
        )
        .toArray();

      if (ticketRows.length === 0) {
        throw new Error('ticket_invalid');
      }
      const ticket = ticketRows[0];
      if (params.matchId && ticket.match_id !== params.matchId) {
        throw new Error('ticket_invalid');
      }

      // Aynı bilet/maç daha önce 'solo_voided' olarak işlendiyse idempotent yanıt dön (ikinci kez iade etme)
      const existingVoidRows = this.ctx.storage.sql
        .exec<ProcessedMatchRow>(
          'SELECT match_id, coins_awarded, outcome FROM processed_matches WHERE match_id = ? LIMIT 1',
          ticket.match_id
        )
        .toArray();

      if (existingVoidRows.length > 0 && existingVoidRows[0].outcome === 'solo_voided') {
        const energyState = await this.getEnergyState(effectiveUid, nowMs);
        return {
          ok: true,
          counted: false,
          voided: true,
          refunded: false,
          alreadyProcessed: true,
          energy: energyState,
          unlockedAchievements: [],
        };
      }

      if (ticket.expires_at < nowMs) {
        throw new Error('ticket_expired');
      }
      if (ticket.used === 1) {
        throw new Error('ticket_already_used');
      }

      const dayKey = getIstanbulDayKey(nowMs);
      const voidTxResult = this.runInTransaction(() => {
        const dailyRow = this.ctx.storage.sql
          .exec<{ void_refund_count: number }>(
            'SELECT void_refund_count FROM daily_solo_matches WHERE day_key = ? LIMIT 1',
            dayKey
          )
          .toArray()[0];
        const currentVoidRefunds = dailyRow?.void_refund_count ?? 0;

        if (currentVoidRefunds >= getEconomyConfig(this.env).solo.voidDailyRefundCap) {
          // Günlük iade sınırı aşıldı: terk edilmiş bilet (solo_abandoned) gibi kapat (kayıp + seri sıfırla, jeton yok)
          const counterRes = this.closeTicketAsAbandonedInTransaction({
            ticketId: ticket.ticket_id,
            matchId: ticket.match_id,
            uid: effectiveUid,
            nowMs,
          });

          this.ctx.storage.sql.exec(`
            DELETE FROM processed_matches
            WHERE match_id NOT IN (
              SELECT match_id FROM processed_matches ORDER BY applied_at DESC LIMIT 100
            )
          `);

          return {
            counted: true,
            voided: false,
            refunded: false,
            unlockedAchievements: counterRes.unlockedAchievements,
          };
        }

        this.ctx.storage.sql.exec(
          'UPDATE solo_tickets SET used = 1 WHERE ticket_id = ?',
          ticket.ticket_id
        );

        const refundRes = this.refundEnergyInTransaction({
          matchId: ticket.match_id,
          uid: effectiveUid,
          nowMs,
          amount: 1,
        });
        const didRefund = refundRes.refunded;
        if (didRefund) {
          this.ctx.storage.sql.exec(
            `INSERT INTO daily_solo_matches (day_key, count, void_refund_count) VALUES (?, 0, 1)
             ON CONFLICT(day_key) DO UPDATE SET void_refund_count = void_refund_count + 1`,
            dayKey
          );
        }

        this.ctx.storage.sql.exec(
          `INSERT INTO processed_matches (match_id, applied_at, outcome, coins_awarded)
           VALUES (?, ?, 'solo_voided', 0)`,
          ticket.match_id,
          nowMs
        );

        this.ctx.storage.sql.exec(`
          DELETE FROM processed_matches
          WHERE match_id NOT IN (
            SELECT match_id FROM processed_matches ORDER BY applied_at DESC LIMIT 100
          )
        `);

        return {
          counted: false,
          voided: true,
          refunded: didRefund,
          unlockedAchievements: [] as readonly string[],
        };
      });

      const energyState = await this.getEnergyState(effectiveUid, nowMs);
      return {
        ok: true,
        counted: voidTxResult.counted,
        voided: voidTxResult.voided,
        refunded: voidTxResult.refunded,
        energy: energyState,
        unlockedAchievements: voidTxResult.unlockedAchievements,
      };
    }

    if (!params.matchId) {
      throw new Error('bad_request');
    }
    const matchId = params.matchId;

    // 1. İdempotency kontrolü: Bu matchId zaten işlendi mi?
    // Not: Normal tamamlanmış bir maç tekrar gelirse 200 idempotent yanıt dönülür.
    // Terk edilmiş (solo_abandoned) veya iptal edilmiş (solo_voided) biletler ise geçerli sonuç olarak kabul edilmez.
    const existingMatchCursor = this.ctx.storage.sql.exec<ProcessedMatchRow>(
      'SELECT match_id, coins_awarded, outcome FROM processed_matches WHERE match_id = ? LIMIT 1',
      matchId
    );
    const existingMatches = existingMatchCursor.toArray();

    if (
      existingMatches.length > 0 &&
      existingMatches[0].outcome !== 'solo_abandoned' &&
      existingMatches[0].outcome !== 'solo_voided'
    ) {
      const unlockedRows = this.ctx.storage.sql
        .exec<{ id: string }>(
          "SELECT id FROM user_achievements WHERE match_id = ? AND match_id != 'backfill' ORDER BY rowid ASC",
          matchId
        )
        .toArray();

      const energyState = await this.getEnergyState(effectiveUid, nowMs);
      return {
        ok: true,
        counted: true,
        alreadyProcessed: true,
        coinsAwarded: existingMatches[0].coins_awarded,
        coins: profile.coins,
        energy: energyState,
        unlockedAchievements: unlockedRows.map((r) => r.id),
      };
    }

    // 2. Bilet doğrulaması: Var, bu kullanıcıya ait, match_id eşleşiyor, used=0, süresi dolmamış
    if (!params.ticketId || typeof params.ticketId !== 'string') {
      throw new Error('ticket_required');
    }
    const ticketRows = this.ctx.storage.sql
      .exec<{
        ticket_id: string;
        match_id: string;
        issued_at: number;
        expires_at: number;
        used: number;
      }>(
        'SELECT ticket_id, match_id, issued_at, expires_at, used FROM solo_tickets WHERE ticket_id = ? LIMIT 1',
        params.ticketId.trim()
      )
      .toArray();

    if (ticketRows.length === 0) {
      throw new Error('ticket_invalid');
    }
    const ticket = ticketRows[0];
    if (ticket.expires_at < nowMs) {
      throw new Error('ticket_expired');
    }
    if (ticket.used === 1) {
      throw new Error('ticket_already_used');
    }
    if (ticket.match_id !== matchId) {
      throw new Error('ticket_invalid');
    }

    const soloCfg = getEconomyConfig(this.env).solo;

    // 3. Galibiyette sunucu saatine göre minimum süre kontrolü (MIN_SOLO_WIN_SECONDS = 20)
    // Çok hızlı galibiyet 400 ile reddedilir ve bilet kullanılmamış (used=0) kalır.
    if (params.outcome === 'win') {
      const elapsedSeconds = Math.floor((nowMs - ticket.issued_at) / 1000);
      if (elapsedSeconds < soloCfg.minWinSeconds) {
        throw new Error('match_too_fast');
      }
    }

    // 4. Günlük güvenlik tavanı kontrolü (SOLO_DAILY_SAFETY_CAP = 1000)
    const dayKey = getIstanbulDayKey(nowMs);
    const safetyCursor = this.ctx.storage.sql.exec<{ count: number }>(
      'SELECT count FROM daily_solo_matches WHERE day_key = ? LIMIT 1',
      dayKey
    );
    const safetyRows = safetyCursor.toArray();
    const todaySoloCount = safetyRows.length > 0 ? safetyRows[0].count : 0;

    if (todaySoloCount >= soloCfg.dailySafetyCap) {
      this.ctx.storage.sql.exec(
        'UPDATE solo_tickets SET used = 1 WHERE ticket_id = ?',
        ticket.ticket_id
      );
      const energyState = await this.getEnergyState(effectiveUid, nowMs);
      return {
        ok: true,
        counted: false,
        coinsAwarded: 0,
        coins: profile.coins,
        energy: energyState,
        unlockedAchievements: [],
      };
    }

    // 5. Jeton hesaplama (pes etme -> 0; kısa yenilgi < MIN_SOLO_LOSS_SECONDS -> 0; normal yenilgi/galibiyet -> ortak Ekonomi v2 hesabı)
    const isForfeit = params.outcome === 'forfeit' || params.endedBy === 'forfeit';
    const elapsedSeconds = Math.floor((nowMs - ticket.issued_at) / 1000);
    const isShortSoloLoss =
      !isForfeit && params.outcome === 'loss' && elapsedSeconds < soloCfg.minLossSeconds;
    const coinOutcome: MatchCoinOutcome = isForfeit
      ? 'forfeit'
      : params.outcome === 'win'
        ? 'win'
        : 'loss';

    const isWin = !isForfeit && params.outcome === 'win';
    const isLoss = isForfeit || params.outcome === 'loss';
    const correctCount = Math.max(0, params.correctAnswers ?? 0);
    const soloReason: LedgerReason =
      isWin ? 'solo_win' : isForfeit ? 'solo_forfeit' : 'solo_loss';

    // 6. Atomik SQLite işlemi (bileti used=1 yap, ödül/sayaçlar/defter uygula, processed_matches en sonda)
    // NOT: Enerji bilet verilirken düşüldüğü için tekrar düşülmez!
    const txRes = this.runInTransaction(() => {
      this.ctx.storage.sql.exec(
        'UPDATE solo_tickets SET used = 1 WHERE ticket_id = ?',
        ticket.ticket_id
      );

      const rewardRes = this.applyMatchCoinRewardInTransaction({
        uid: effectiveUid,
        matchId,
        outcome: coinOutcome,
        isShortSoloLoss,
        baseReason: soloReason,
        nowMs,
        dayKey,
      });

      this.ctx.storage.sql.exec(
        `UPDATE profiles
         SET played_solo = played_solo + 1,
             won_solo = won_solo + ?
         WHERE uid = ?`,
        isWin ? 1 : 0,
        effectiveUid
      );

      this.ctx.storage.sql.exec(
        `INSERT INTO daily_solo_matches (day_key, count) VALUES (?, 1)
         ON CONFLICT(day_key) DO UPDATE SET count = count + 1`,
        dayKey
      );

      const counterRes = this.applyResultToCounters({
        matchId,
        isWin,
        isLoss,
        source: 'solo',
        correctCount,
        nowMs,
      });

      const energyBreakdown = this.applyMatchEnergyBonusesInTransaction({
        uid: effectiveUid,
        matchId,
        isWin,
        isNormalLoss: !isForfeit && !isShortSoloLoss && params.outcome === 'loss',
        lossStreakAfter: counterRes.lossStreak ?? 0,
        nowMs,
        dayKey,
      });

      this.ctx.storage.sql.exec(
        `INSERT INTO processed_matches (match_id, applied_at, outcome, coins_awarded)
         VALUES (?, ?, ?, ?)`,
        matchId,
        nowMs,
        params.outcome,
        rewardRes.total
      );

      this.ctx.storage.sql.exec(`
        DELETE FROM processed_matches
        WHERE match_id NOT IN (
          SELECT match_id FROM processed_matches ORDER BY applied_at DESC LIMIT 100
        )
      `);

      this.pruneEconomyLedgerIfDue(nowMs);

      return {
        counterRes,
        rewardRes,
        energyBreakdown,
      };
    });

    const updatedProfile = await this.getProfile(effectiveUid);
    const energyState = await this.getEnergyState(effectiveUid, nowMs);

    return {
      ok: true,
      counted: true,
      coinsAwarded: txRes.rewardRes.total,
      coins: updatedProfile.coins,
      rewardBreakdown: {
        ...txRes.rewardRes.breakdown,
        streakAfter: txRes.counterRes.currentStreak,
        lossStreakAfter: txRes.counterRes.lossStreak ?? 0,
      },
      energyBreakdown: txRes.energyBreakdown,
      energy: energyState,
      unlockedAchievements: txRes.counterRes.unlockedAchievements,
    };
  }

  /**
   * Güçlendirici harcamasını tek bir SQLite transaction içinde atomik ve idempotent olarak uygular.
   * Aynı (match_id, powerup) için tekrar jeton düşülmez.
   * Günlük maç ödülü limitini (daily_coins) etkilemez.
   * 7 günden eski powerup_purchases kayıtlarını fırsatçı temizler.
   */
  async spendCoins(params: {
    readonly matchId: string;
    readonly powerup: string;
    readonly amount: number;
    readonly uid?: string;
  }): Promise<SpendCoinsResult> {
    this.ensureSchema();

    if (this.isDeleted()) {
      return { success: false, error: 'account_deleted', coins: 0 };
    }

    // Profilin varlığını garantiye al
    await this.getProfile(params.uid);

    const nowMs = Date.now();

    // 7 günden eski powerup kayıtlarını fırsatçı temizle
    const sevenDaysAgoMs = nowMs - 7 * 24 * 60 * 60 * 1000;
    this.ctx.storage.sql.exec(
      'DELETE FROM powerup_purchases WHERE created_at < ?',
      sevenDaysAgoMs
    );

    // ctx.storage.transactionSync ile tek SQLite transaction içinde atomik kontrol + bakiye düşme + kayıt ekleme
    return this.ctx.storage.transactionSync(() => {
      // 1. İdempotentlik kontrolü: bu (match_id, powerup) zaten satın alındı mı?
      const existingCursor = this.ctx.storage.sql.exec<PowerupPurchaseRow>(
        'SELECT match_id, amount FROM powerup_purchases WHERE match_id = ? AND powerup = ? LIMIT 1',
        params.matchId,
        params.powerup
      );
      const existing = existingCursor.toArray();

      const profileRows = this.ctx.storage.sql.exec<ProfileRow>(
        'SELECT coins FROM profiles LIMIT 1'
      ).toArray();
      const currentCoins = profileRows.length > 0 ? profileRows[0].coins : 0;

      if (existing.length > 0) {
        return {
          success: true,
          coins: currentCoins,
          alreadySpent: true,
        };
      }

      // 2. Bakiye kontrolü
      if (currentCoins < params.amount) {
        return {
          success: false,
          error: 'not_enough_coins',
          coins: currentCoins,
        };
      }

      // 3. Atomik düşme (coins >= amount ile çift koruma)
      this.ctx.storage.sql.exec(
        'UPDATE profiles SET coins = coins - ? WHERE coins >= ?',
        params.amount,
        params.amount
      );

      // 4. powerup_purchases tablosuna kayıt
      this.ctx.storage.sql.exec(
        'INSERT INTO powerup_purchases (match_id, powerup, amount, created_at) VALUES (?, ?, ?, ?)',
        params.matchId,
        params.powerup,
        params.amount,
        nowMs
      );

      this.recordLedgerEntry(
        'coins',
        -params.amount,
        currentCoins - params.amount,
        'powerup_spend',
        `${params.matchId}:${params.powerup}`,
        nowMs
      );

      return {
        success: true,
        coins: currentCoins - params.amount,
      };
    });
  }

  /**
   * Yarış durumunda güçlendirici kullanılamadıysa jeton iadesi yapar.
   * İdempotenttir; kayıt zaten silinmişse tekrar iade yapmaz.
   */
  async refundPowerup(params: {
    readonly matchId: string;
    readonly powerup: string;
    readonly amount: number;
    readonly uid?: string;
  }): Promise<RefundPowerupResult> {
    this.ensureSchema();

    if (this.isDeleted()) {
      return { ok: true, refunded: false, coins: 0 };
    }

    return this.ctx.storage.transactionSync(() => {
      const existing = this.ctx.storage.sql.exec<PowerupPurchaseRow>(
        'SELECT amount FROM powerup_purchases WHERE match_id = ? AND powerup = ? LIMIT 1',
        params.matchId,
        params.powerup
      ).toArray();

      if (existing.length === 0) {
        const profileRows = this.ctx.storage.sql.exec<ProfileRow>(
          'SELECT coins FROM profiles LIMIT 1'
        ).toArray();
        const currentCoins = profileRows.length > 0 ? profileRows[0].coins : 0;
        return { ok: true, refunded: false, coins: currentCoins };
      }

      const refundAmount = existing[0].amount ?? params.amount;

      this.ctx.storage.sql.exec(
        'DELETE FROM powerup_purchases WHERE match_id = ? AND powerup = ?',
        params.matchId,
        params.powerup
      );

      this.ctx.storage.sql.exec(
        'UPDATE profiles SET coins = coins + ?',
        refundAmount
      );

      const profileRows = this.ctx.storage.sql.exec<ProfileRow>(
        'SELECT coins FROM profiles LIMIT 1'
      ).toArray();
      const currentCoins = profileRows.length > 0 ? profileRows[0].coins : 0;

      this.recordLedgerEntry(
        'coins',
        refundAmount,
        currentCoins,
        'powerup_refund',
        `${params.matchId}:${params.powerup}`,
        Date.now()
      );

      return { ok: true, refunded: true, coins: currentCoins };
    });
  }

  /**
   * Bir oyuncuyu engeller. Üst sınır kontrol edilir (varsayılan 100).
   * Engellenen oyuncu için opak bir ID (UUID) üretilerek kaydedilir.
   */
  async blockUser(params: {
    readonly blockedUid: string;
    readonly blockedNickname: string;
    readonly uid?: string;
  }): Promise<{ ok: true; id: string } | { ok: false; error: 'block_limit_reached' }> {
    this.ensureSchema();

    if (this.isDeleted()) {
      throw new Error('account_deleted');
    }

    // Profil yoksa önce oluştur
    await this.getProfile(params.uid);

    // Zaten engelliyse mevcut kaydın ID'sini döndür
    const existing = this.ctx.storage.sql.exec<BlockedUserRow>(
      'SELECT id FROM blocked_users WHERE blocked_uid = ? LIMIT 1',
      params.blockedUid
    ).toArray();

    if (existing.length > 0) {
      return { ok: true, id: existing[0].id };
    }

    // Üst sınır kontrolü (100)
    const maxBlocks = parseInt(this.env.MAX_BLOCKS_PER_USER ?? '100', 10);
    const limit = Number.isFinite(maxBlocks) && maxBlocks > 0 ? maxBlocks : 100;

    const countRes = this.ctx.storage.sql.exec<CountRow>(
      'SELECT COUNT(*) as cnt FROM blocked_users'
    ).toArray();
    const count = countRes.length > 0 ? Number(countRes[0].cnt) : 0;

    if (count >= limit) {
      return { ok: false, error: 'block_limit_reached' };
    }

    const opaqueId = crypto.randomUUID();
    const nowMs = Date.now();

    this.ctx.storage.sql.exec(
      'INSERT INTO blocked_users (id, blocked_uid, blocked_nickname, blocked_at) VALUES (?, ?, ?, ?)',
      opaqueId,
      params.blockedUid,
      params.blockedNickname,
      nowMs
    );

    return { ok: true, id: opaqueId };
  }

  /**
   * Opak kimlik (UUID) ile engeli kaldırır.
   */
  async unblockUser(id: string): Promise<{ ok: true }> {
    const res = await this.unblockUserWithTarget(id);
    return { ok: res.ok };
  }

  /**
   * Opak kimlik (UUID) ile engeli kaldırır ve varsa kaldırılan hedef UID'yi döner.
   */
  async unblockUserWithTarget(id: string): Promise<{ ok: true; removedUid?: string }> {
    this.ensureSchema();

    if (this.isDeleted()) {
      throw new Error('account_deleted');
    }

    const existing = this.ctx.storage.sql
      .exec<{ blocked_uid: string }>(
        'SELECT blocked_uid FROM blocked_users WHERE id = ? LIMIT 1',
        id
      )
      .toArray();
    const removedUid = existing.length > 0 ? existing[0].blocked_uid : undefined;

    this.ctx.storage.sql.exec(
      'DELETE FROM blocked_users WHERE id = ?',
      id
    );

    return removedUid ? { ok: true, removedUid } : { ok: true };
  }

  /**
   * Ters engel indeksi: başka bir kullanıcı bu profili engellediğinde kaydedilir.
   * Hesap silme (DELETE /me) sırasında karşı tarafın blocked_users kaydını temizlemek için kullanılır.
   */
  async addBlockedBy(blockerUid: string): Promise<{ readonly ok: true }> {
    this.ensureSchema();
    if (this.isDeleted()) {
      return { ok: true };
    }
    const trimmed = blockerUid.trim();
    if (!trimmed) return { ok: true };
    this.ctx.storage.sql.exec(
      'INSERT OR REPLACE INTO blocked_by_users (blocker_uid, created_at) VALUES (?, ?)',
      trimmed,
      Date.now()
    );
    return { ok: true };
  }

  /**
   * Ters engel indeksinden kaydı kaldırır (engel kaldırıldığında çağrılır).
   */
  async removeBlockedBy(blockerUid: string): Promise<{ readonly ok: true }> {
    this.ensureSchema();
    if (this.isDeleted()) {
      return { ok: true };
    }
    this.ctx.storage.sql.exec(
      'DELETE FROM blocked_by_users WHERE blocker_uid = ?',
      blockerUid
    );
    return { ok: true };
  }

  /**
   * Kullanıcının engellediği oyuncuları istemciye sunmak üzere döndürür.
   * GÜVENLİK / GİZLİLİK: Engellenen oyuncunun gerçek UID'si ASLA döndürülmez.
   */
  async getBlockedUsers(): Promise<BlockedUserItem[]> {
    this.ensureSchema();

    if (this.isDeleted()) {
      throw new Error('account_deleted');
    }

    const rows = this.ctx.storage.sql.exec<BlockedUserRow>(
      'SELECT id, blocked_uid, blocked_nickname, blocked_at FROM blocked_users ORDER BY blocked_at DESC'
    ).toArray();

    return rows.map((r) => ({
      id: r.id,
      nickname: resolveDisplayName({
        nickname: r.blocked_nickname,
        uid: r.blocked_uid,
      }),
      blockedAt: Number(r.blocked_at),
    }));
  }

  /**
   * Matchmaker tarafından dahili kullanım için engellenen UID listesini döndürür.
   */
  async getBlockedUids(): Promise<string[]> {
    this.ensureSchema();

    if (this.isDeleted()) {
      return [];
    }

    const rows = this.ctx.storage.sql.exec<BlockedUserRow>(
      'SELECT blocked_uid FROM blocked_users'
    ).toArray();

    return rows.map((r) => r.blocked_uid);
  }

  /**
   * İstek yapan kullanıcının verilen UID'yi engelleyip engellemediğini ve varsa blok UUID'sini döner.
   */
  async getBlockInfoForUid(blockedUid: string): Promise<{ isBlocked: boolean; blockId: string | null }> {
    this.ensureSchema();

    if (this.isDeleted()) {
      return { isBlocked: false, blockId: null };
    }

    const rows = this.ctx.storage.sql.exec<{ id: string }>(
      'SELECT id FROM blocked_users WHERE blocked_uid = ? LIMIT 1',
      blockedUid
    ).toArray();

    if (rows.length > 0) {
      return { isBlocked: true, blockId: rows[0].id };
    }

    return { isBlocked: false, blockId: null };
  }

  /**
   * UID bazında engeli kaldırır. İdempotenttir; kullanıcı engelli değilse de hata vermez.
   */
  async unblockUserByUid(blockedUid: string): Promise<{ ok: true }> {
    this.ensureSchema();

    if (this.isDeleted()) {
      throw new Error('account_deleted');
    }

    this.ctx.storage.sql.exec(
      'DELETE FROM blocked_users WHERE blocked_uid = ?',
      blockedUid
    );

    return { ok: true };
  }

  /**
   * Mağaza durumunu döndürür: güncel bakiye, kuşanılan çerçeve ve tüm katalog ürünlerinin
   * sahiplik/kuşanılma durumu.
   */
  async getStoreState(uid?: string, clientBuild = 0): Promise<StoreStateResult> {
    this.ensureSchema();

    if (this.isDeleted()) {
      throw new Error('account_deleted');
    }

    const profile = await this.getProfile(uid, clientBuild);

    const ownedRows = this.ctx.storage.sql
      .exec<{ item_id: string }>('SELECT item_id FROM owned_items')
      .toArray();
    const ownedSet = new Set(ownedRows.map((r) => r.item_id));
    ownedSet.add('classic'); // 'classic' her zaman ücretsiz ve sahiplenilmiştir

    const visibleCatalog = FRAME_CATALOG.filter((item) => {
      const minBuild = getMinClientBuildForFrame(item, this.env as any);
      if (minBuild > clientBuild) return false;
      if (isFrameRetiredForBuild(item, clientBuild, this.env as any)) return false;
      return true;
    });

    const items: StoreCatalogItem[] = visibleCatalog.map((item) => ({
      id: item.id,
      name: item.name,
      cost: item.cost,
      price: item.cost,
      description: item.description,
      order: item.order,
      isOwned: ownedSet.has(item.id),
      owned: ownedSet.has(item.id),
      isEquipped: profile.equippedFrame === item.id,
      kind: item.kind,
      ...(item.tier ? { tier: item.tier } : {}),
    }));

    return {
      coins: profile.coins,
      equippedFrame: profile.equippedFrame,
      items,
    };
  }

  /**
   * Jetonla bir avatar çerçevesi satın alır.
   * DO SQLite depolama kuralı: BEGIN/COMMIT yasak; ctx.storage.transactionSync kullanılır.
   * Atomik olarak:
   * 1. Ürün ve sahiplik kontrolü
   * 2. Bakiye kontrolü
   * 3. Bakiye düşme + owned_items tablosuna ekleme
   */
  async purchaseItem(
    itemId: string,
    uid?: string,
    clientBuild = 0
  ): Promise<PurchaseItemResult> {
    this.ensureSchema();

    if (this.isDeleted()) {
      throw new Error('account_deleted');
    }

    const catalogItem = getFrameCatalogItem(itemId);
    if (!catalogItem) {
      return { success: false, error: 'invalid_item' };
    }

    if (isFrameRetiredForBuild(catalogItem, clientBuild, this.env as any)) {
      return { success: false, error: 'item_retired' };
    }

    const minBuild = getMinClientBuildForFrame(catalogItem, this.env as any);
    if (minBuild > clientBuild) {
      return { success: false, error: 'unsupported_client_version' };
    }

    if (catalogItem.id === 'classic') {
      return { success: false, error: 'already_owned' };
    }

    await this.getProfile(uid);

    return this.ctx.storage.transactionSync(() => {
      // 1. Mükerrer alım kontrolü
      const existing = this.ctx.storage.sql
        .exec<{ item_id: string }>(
          'SELECT item_id FROM owned_items WHERE item_id = ? LIMIT 1',
          itemId
        )
        .toArray();
      if (existing.length > 0) {
        return { success: false, error: 'already_owned' as const };
      }

      // 2. Bakiye kontrolü
      const profileRows = this.ctx.storage.sql
        .exec<{ coins: number }>('SELECT coins FROM profiles LIMIT 1')
        .toArray();
      const currentCoins = profileRows.length > 0 ? profileRows[0].coins : 0;
      if (currentCoins < catalogItem.cost) {
        return {
          success: false,
          error: 'not_enough_coins' as const,
          coins: currentCoins,
        };
      }

      // 3. Bakiye düş ve sahiplik kaydet
      this.ctx.storage.sql.exec(
        'UPDATE profiles SET coins = coins - ? WHERE coins >= ?',
        catalogItem.cost,
        catalogItem.cost
      );

      this.ctx.storage.sql.exec(
        'INSERT INTO owned_items (item_id, purchased_at) VALUES (?, ?)',
        itemId,
        Date.now()
      );

      const updatedRows = this.ctx.storage.sql
        .exec<{ coins: number }>('SELECT coins FROM profiles LIMIT 1')
        .toArray();
      const finalCoins =
        updatedRows.length > 0 ? updatedRows[0].coins : currentCoins - catalogItem.cost;

      this.recordLedgerEntry(
        'coins',
        -catalogItem.cost,
        finalCoins,
        'store_purchase',
        itemId,
        Date.now()
      );

      return {
        success: true as const,
        itemId,
        coins: finalCoins,
      };
    });
  }

  /**
   * Oyuncunun avatar çerçevesini kuşandırır.
   * Klasik çerçeve her zaman kuşanılabilir; diğerleri için owned_items sahiplik doğrulaması yapılır.
   */
  async equipFrame(
    frameId: string,
    uid?: string,
    clientBuild = 0
  ): Promise<EquipFrameResult> {
    this.ensureSchema();

    if (this.isDeleted()) {
      throw new Error('account_deleted');
    }

    const normalizedFrameId = typeof frameId === 'string' ? frameId.trim().toLowerCase() : '';

    if (!isValidFrameId(normalizedFrameId)) {
      return { success: false, error: 'invalid_frame' };
    }

    const catalogItem = getFrameCatalogItem(normalizedFrameId);
    if (catalogItem && isFrameRetiredForBuild(catalogItem, clientBuild, this.env as any)) {
      return { success: false, error: 'item_retired' };
    }

    if (normalizedFrameId !== 'classic') {
      const owned = this.ctx.storage.sql
        .exec<{ item_id: string }>(
          'SELECT item_id FROM owned_items WHERE item_id = ? LIMIT 1',
          normalizedFrameId
        )
        .toArray();
      if (owned.length === 0) {
        return { success: false, error: 'item_not_owned' };
      }
    }

    await this.getProfile(uid, clientBuild);

    this.ctx.storage.sql.exec(
      'UPDATE profiles SET equipped_frame = ?',
      normalizedFrameId
    );

    return {
      success: true,
      equippedFrame: normalizedFrameId,
    };
  }

  /**
   * Kullanıcının gömülü avatar kimliğini günceller (misafirler dahil tüm kullanıcılar).
   * Misafir olmayan kullanıcı hazır avatar seçtiğinde Google fotoğrafı kullanımı kapanır (use_google_photo = 0).
   */
  async setAvatar(
    avatarId: unknown,
    uid?: string,
    clientBuild = 0,
    isGuest?: boolean
  ): Promise<
    | { ok: true; avatarId: AvatarId; useGooglePhoto: boolean; photoUrl: null }
    | { ok: false; error: 'invalid_avatar' }
  > {
    this.ensureSchema();

    if (this.isDeleted()) {
      throw new Error('account_deleted');
    }

    if (!isValidAvatarId(avatarId)) {
      return { ok: false, error: 'invalid_avatar' };
    }

    const profile = await this.getProfile(uid, clientBuild, isGuest);
    const isGuestUser = profile.isGuest === true;

    if (isGuestUser) {
      this.ctx.storage.sql.exec(
        'UPDATE profiles SET avatar_id = ?',
        avatarId
      );
    } else {
      this.ctx.storage.sql.exec(
        'UPDATE profiles SET avatar_id = ?, use_google_photo = 0',
        avatarId
      );
      if (profile.photoUrl !== null && this.env.LEADERBOARD) {
        try {
          const leaderboardStub = this.env.LEADERBOARD.get(
            this.env.LEADERBOARD.idFromName('global')
          );
          await leaderboardStub.updatePhotoUrl(profile.uid, null);
        } catch (lbErr) {
          console.error('Leaderboard updatePhotoUrl failed on setAvatar:', lbErr);
        }
      }
    }

    return {
      ok: true,
      avatarId,
      useGooglePhoto: isGuestUser ? profile.useGooglePhoto : false,
      photoUrl: null,
    };
  }

  /**
   * Google fotoğrafı kullanım tercihini ve bilgilendirme durumunu günceller.
   */
  async setPhotoSetting(params: {
    enabled?: boolean;
    noticeSeen?: boolean;
    uid?: string;
    isGuest?: boolean;
    tokenPictureUrl?: string;
  }): Promise<
    | {
        ok: true;
        useGooglePhoto: boolean;
        photoNoticeSeen: boolean;
        photoUrl: string | null;
      }
    | { ok: false; error: 'guest_photo_unavailable' }
  > {
    this.ensureSchema();

    if (this.isDeleted()) {
      throw new Error('account_deleted');
    }

    if (params.isGuest === true && params.enabled !== undefined) {
      return { ok: false, error: 'guest_photo_unavailable' };
    }

    const profile = await this.getProfile(
      params.uid,
      0,
      params.isGuest,
      Date.now(),
      params.tokenPictureUrl,
      Boolean(params.tokenPictureUrl)
    );

    if (profile.isGuest && params.enabled !== undefined) {
      return { ok: false, error: 'guest_photo_unavailable' };
    }

    const nextUseGooglePhoto =
      params.enabled !== undefined ? params.enabled : profile.useGooglePhoto;
    const nextNoticeSeen =
      params.noticeSeen !== undefined ? params.noticeSeen : profile.photoNoticeSeen;

    if (
      nextUseGooglePhoto !== profile.useGooglePhoto ||
      nextNoticeSeen !== profile.photoNoticeSeen
    ) {
      this.ctx.storage.sql.exec(
        'UPDATE profiles SET use_google_photo = ?, photo_notice_seen = ? WHERE uid = ?',
        nextUseGooglePhoto ? 1 : 0,
        nextNoticeSeen ? 1 : 0,
        profile.uid
      );
    }

    const row = this.ctx.storage.sql
      .exec<{ google_photo_url: string | null }>(
        'SELECT google_photo_url FROM profiles WHERE uid = ? LIMIT 1',
        profile.uid
      )
      .toArray()[0];
    const storedGooglePhoto = normalizeGooglePhotoUrl(row?.google_photo_url);
    const nextPhotoUrl =
      !profile.isGuest && nextUseGooglePhoto && !profile.photoBlocked
        ? storedGooglePhoto
        : null;

    if (nextPhotoUrl !== profile.photoUrl && this.env.LEADERBOARD) {
      try {
        const leaderboardStub = this.env.LEADERBOARD.get(
          this.env.LEADERBOARD.idFromName('global')
        );
        await leaderboardStub.updatePhotoUrl(profile.uid, nextPhotoUrl);
      } catch (lbErr) {
        console.error('Leaderboard updatePhotoUrl failed on setPhotoSetting:', lbErr);
      }
    }

    return {
      ok: true,
      useGooglePhoto: nextUseGooglePhoto,
      photoNoticeSeen: nextNoticeSeen,
      photoUrl: nextPhotoUrl,
    };
  }

  /**
   * Yönetici veya otomatik moderasyon tarafından profil fotoğrafı gizleme bayrağını günceller.
   */
  async setPhotoBlocked(
    blocked: boolean
  ): Promise<
    | { ok: true; photoBlocked: boolean; photoUrl: string | null }
    | { ok: false; error: 'not_found' | 'account_deleted' }
  > {
    this.ensureSchema();

    if (this.isDeleted()) {
      return { ok: false, error: 'account_deleted' };
    }

    const rows = this.ctx.storage.sql
      .exec<{
        uid: string;
        is_guest: number | null;
        use_google_photo: number | null;
        google_photo_url: string | null;
      }>(
        'SELECT uid, is_guest, use_google_photo, google_photo_url FROM profiles LIMIT 1'
      )
      .toArray();
    if (rows.length === 0) {
      return { ok: false, error: 'not_found' };
    }

    const row = rows[0];
    this.ctx.storage.sql.exec(
      'UPDATE profiles SET photo_blocked = ? WHERE uid = ?',
      blocked ? 1 : 0,
      row.uid
    );

    const isGuest = (row.is_guest ?? 0) === 1;
    const useGooglePhoto = (row.use_google_photo ?? 1) !== 0;
    const storedGooglePhoto = normalizeGooglePhotoUrl(row.google_photo_url);
    const effectivePhotoUrl =
      !isGuest && useGooglePhoto && !blocked ? storedGooglePhoto : null;

    if (this.env.LEADERBOARD) {
      try {
        const leaderboardStub = this.env.LEADERBOARD.get(
          this.env.LEADERBOARD.idFromName('global')
        );
        await leaderboardStub.updatePhotoUrl(row.uid, effectivePhotoUrl);
      } catch (lbErr) {
        console.error('Leaderboard updatePhotoUrl failed on setPhotoBlocked:', lbErr);
      }
    }

    return {
      ok: true,
      photoBlocked: blocked,
      photoUrl: effectivePhotoUrl,
    };
  }

  /**
   * Yönetici fotoğraf şikayet incelemesi için salt okunur profil özeti döndürür.
   * DO deposuna yazma yapmaz.
   */
  async getAdminPhotoSummary(): Promise<{
    exists: boolean;
    isDeleted: boolean;
    uid: string | null;
    nickname: string | null;
    photoUrl: string | null;
    useGooglePhoto: boolean;
    photoBlocked: boolean;
  }> {
    const empty = {
      exists: false,
      isDeleted: false,
      uid: null,
      nickname: null,
      photoUrl: null,
      useGooglePhoto: true,
      photoBlocked: false,
    };

    const deletedTable = this.ctx.storage.sql
      .exec<{ name: string }>(
        "SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'account_deleted' LIMIT 1"
      )
      .toArray();
    if (deletedTable.length > 0) {
      const deletedRows = this.ctx.storage.sql
        .exec<{ deleted_at: number }>('SELECT deleted_at FROM account_deleted LIMIT 1')
        .toArray();
      if (deletedRows.length > 0) {
        return { ...empty, isDeleted: true };
      }
    }

    const profilesTable = this.ctx.storage.sql
      .exec<{ name: string }>(
        "SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'profiles' LIMIT 1"
      )
      .toArray();
    if (profilesTable.length === 0) {
      return empty;
    }

    const rows = this.ctx.storage.sql
      .exec<Record<string, string | number | null>>('SELECT * FROM profiles LIMIT 1')
      .toArray();
    if (rows.length === 0) {
      return empty;
    }

    const row = rows[0];
    return {
      exists: true,
      isDeleted: false,
      uid: typeof row.uid === 'string' ? row.uid : null,
      nickname: typeof row.nickname === 'string' ? row.nickname : null,
      photoUrl: normalizeGooglePhotoUrl(
        typeof row.google_photo_url === 'string' ? row.google_photo_url : null
      ),
      useGooglePhoto: (row.use_google_photo ?? 1) !== 0,
      photoBlocked: (row.photo_blocked ?? 0) === 1,
    };
  }

  /**
   * Kullanıcının güncel enerji durumunu hesaplar ve döndürür.
   * Tembel (lazy) yenilenme hesabı ile zaman geçişinde kazanılan enerjiyi veritabanına yansıtır.
   */
  async getEnergyState(uid?: string, nowMs = Date.now()): Promise<EnergyState> {
    this.ensureSchema();

    if (this.isDeleted()) {
      throw new Error('account_deleted');
    }

    const profile = await this.getProfile(uid);
    const effectiveUid = profile.uid;
    const enabled = isEnergyEnabledForUser(this.env, effectiveUid);

    const maxEnergy = getEnergyMax(this.env);
    const regenMinutes = getEnergyRegenMinutes(this.env);

    const rows = this.ctx.storage.sql
      .exec<{ energy?: number; energy_updated_at?: number }>(
        'SELECT energy, energy_updated_at FROM profiles LIMIT 1'
      )
      .toArray();

    const savedEnergy =
      rows.length > 0 && rows[0].energy !== undefined && rows[0].energy !== null
        ? Number(rows[0].energy)
        : maxEnergy;
    const savedUpdatedAt =
      rows.length > 0 &&
      rows[0].energy_updated_at !== undefined &&
      rows[0].energy_updated_at !== null
        ? Number(rows[0].energy_updated_at)
        : 0;

    const regen = calculateRegeneratedEnergy(
      savedEnergy,
      savedUpdatedAt,
      nowMs,
      maxEnergy,
      regenMinutes
    );

    if (regen.gained > 0) {
      this.ctx.storage.sql.exec(
        'UPDATE profiles SET energy = ?, energy_updated_at = ?',
        regen.current,
        regen.updatedAtMs
      );
    }

    if (!enabled) {
      return {
        enabled: false,
        current: maxEnergy,
        max: maxEnergy,
        nextEnergyAtMs: null,
        regenSeconds: regenMinutes * 60,
        packs: [],
      };
    }

    const energyCfg = getEconomyConfig(this.env).energy;
    const dayKey = getIstanbulDayKey(nowMs);
    const dpRow = this.ctx.storage.sql
      .exec<{ energy_bought: number }>(
        'SELECT energy_bought FROM daily_progress WHERE day_key = ? LIMIT 1',
        dayKey
      )
      .toArray()[0];
    const boughtToday = dpRow?.energy_bought ?? 0;
    const remainingToday = Math.max(0, energyCfg.coinPurchaseDailyCap - boughtToday);

    return {
      enabled: true,
      current: regen.current,
      max: maxEnergy,
      nextEnergyAtMs: regen.nextEnergyAtMs,
      regenSeconds: regenMinutes * 60,
      packs: buildEnergyPacks(this.env, regen.current, remainingToday),
      coinPurchase: {
        remainingToday,
        cap: energyCfg.coinPurchaseDailyCap,
      },
    };
  }

  /**
   * Hızlı maç başlangıcında enerji harcamasını atomik ve idempotent olarak uygular.
   * Kural: Enerji tam iken (max) ilk harcamada yenilenme sayacı harcama anına (nowMs) ayarlanır.
   */
  async spendEnergy(params: {
    readonly matchId: string;
    readonly amount?: number;
    readonly uid?: string;
    readonly nowMs?: number;
  }): Promise<SpendEnergyResult> {
    this.ensureSchema();

    if (this.isDeleted()) {
      return { success: false, error: 'account_deleted', energy: 0 };
    }

    const profile = await this.getProfile(params.uid);
    const effectiveUid = profile.uid;
    const nowMs = params.nowMs ?? Date.now();
    const cost = params.amount ?? getEnergyCostPerMatch(this.env);

    return this.runInTransaction(() => {
      // 1. İdempotentlik kontrolü: bu maç için zaten enerji düşüldü mü?
      const existing = this.ctx.storage.sql
        .exec<{ match_id: string; amount: number }>(
          'SELECT match_id, amount FROM energy_spends WHERE match_id = ? AND uid = ? LIMIT 1',
          params.matchId,
          effectiveUid
        )
        .toArray();

      const maxEnergy = getEnergyMax(this.env);
      const regenMinutes = getEnergyRegenMinutes(this.env);

      const rows = this.ctx.storage.sql
        .exec<{ energy?: number; energy_updated_at?: number }>(
          'SELECT energy, energy_updated_at FROM profiles LIMIT 1'
        )
        .toArray();

      const savedEnergy =
        rows.length > 0 && rows[0].energy !== undefined && rows[0].energy !== null
          ? Number(rows[0].energy)
          : maxEnergy;
      const savedUpdatedAt =
        rows.length > 0 &&
        rows[0].energy_updated_at !== undefined &&
        rows[0].energy_updated_at !== null
          ? Number(rows[0].energy_updated_at)
          : 0;

      const regen = calculateRegeneratedEnergy(
        savedEnergy,
        savedUpdatedAt,
        nowMs,
        maxEnergy,
        regenMinutes
      );

      if (existing.length > 0) {
        return {
          success: true,
          alreadySpent: true,
          energy: regen.current,
          max: maxEnergy,
          nextEnergyAtMs: regen.current < maxEnergy ? regen.nextEnergyAtMs : null,
        };
      }

      // 2. Yeterli enerji var mı?
      if (regen.current < cost) {
        return {
          success: false,
          error: 'not_enough_energy',
          energy: regen.current,
          max: maxEnergy,
          nextEnergyAtMs: regen.nextEnergyAtMs,
        };
      }

      // 3. Enerji düşme & yenilenme zaman damgası belirleme:
      // KURAL: Eğer mevcut enerji tam enerji (max) idiyse veya tam dolduysa, sayaç harcama anına (nowMs) ayarlanır.
      // Eğer enerji zaten tamın altındaysa ve yenilenme döngüsü sürüyorsa, döngü ankeri (regen.updatedAtMs) korunur.
      const newEnergy = regen.current - cost;
      const newUpdatedAtMs = regen.current >= maxEnergy ? nowMs : regen.updatedAtMs;

      this.ctx.storage.sql.exec(
        'UPDATE profiles SET energy = ?, energy_updated_at = ?',
        newEnergy,
        newUpdatedAtMs
      );

      this.ctx.storage.sql.exec(
        'INSERT INTO energy_spends (match_id, uid, amount, created_at) VALUES (?, ?, ?, ?)',
        params.matchId,
        effectiveUid,
        cost,
        nowMs
      );

      this.recordLedgerEntry(
        'energy',
        -cost,
        newEnergy,
        'energy_spend',
        params.matchId,
        nowMs
      );

      const nextEnergyAtMs =
        newEnergy < maxEnergy ? newUpdatedAtMs + regenMinutes * 60 * 1000 : null;

      return {
        success: true,
        energy: newEnergy,
        max: maxEnergy,
        nextEnergyAtMs,
      };
    });
  }

  private refundEnergyInTransaction(params: {
    readonly matchId: string;
    readonly uid: string;
    readonly nowMs: number;
    readonly amount?: number;
  }): RefundEnergyResult {
    const existing = this.ctx.storage.sql
      .exec<{ amount: number; refunded_at: number | null }>(
        'SELECT amount, refunded_at FROM energy_spends WHERE match_id = ? AND uid = ? LIMIT 1',
        params.matchId,
        params.uid
      )
      .toArray();

    const maxEnergy = getEnergyMax(this.env);
    const regenMinutes = getEnergyRegenMinutes(this.env);

    const rows = this.ctx.storage.sql
      .exec<{ energy?: number; energy_updated_at?: number }>(
        'SELECT energy, energy_updated_at FROM profiles LIMIT 1'
      )
      .toArray();

    const savedEnergy =
      rows.length > 0 && rows[0].energy !== undefined && rows[0].energy !== null
        ? Number(rows[0].energy)
        : maxEnergy;
    const savedUpdatedAt =
      rows.length > 0 &&
      rows[0].energy_updated_at !== undefined &&
      rows[0].energy_updated_at !== null
        ? Number(rows[0].energy_updated_at)
        : 0;

    const regen = calculateRegeneratedEnergy(
      savedEnergy,
      savedUpdatedAt,
      params.nowMs,
      maxEnergy,
      regenMinutes
    );

    if (existing.length === 0 || existing[0].refunded_at !== null) {
      return { ok: true, refunded: false, energy: regen.current };
    }

    const refundAmount = existing[0].amount ?? params.amount ?? 1;

    this.ctx.storage.sql.exec(
      'UPDATE energy_spends SET refunded_at = ? WHERE match_id = ? AND uid = ?',
      params.nowMs,
      params.matchId,
      params.uid
    );

    const overflowMax = getEnergyOverflowMax(this.env);
    const newEnergy = Math.min(overflowMax, regen.current + refundAmount);
    const newUpdatedAtMs = newEnergy >= maxEnergy ? params.nowMs : regen.updatedAtMs;

    this.ctx.storage.sql.exec(
      'UPDATE profiles SET energy = ?, energy_updated_at = ?',
      newEnergy,
      newUpdatedAtMs
    );

    this.recordLedgerEntry(
      'energy',
      newEnergy - regen.current,
      newEnergy,
      'energy_refund',
      params.matchId,
      params.nowMs
    );

    return {
      ok: true,
      refunded: true,
      energy: newEnergy,
    };
  }

  /**
   * İptal veya eşleşme hatasında enerjiyi idempotent olarak iade eder.
   */
  async refundEnergy(params: {
    readonly matchId: string;
    readonly amount?: number;
    readonly uid?: string;
    readonly nowMs?: number;
  }): Promise<RefundEnergyResult> {
    this.ensureSchema();

    if (this.isDeleted()) {
      return { ok: true, refunded: false, energy: 0 };
    }

    const profile = await this.getProfile(params.uid);
    const effectiveUid = profile.uid;
    const nowMs = params.nowMs ?? Date.now();

    return this.runInTransaction(() =>
      this.refundEnergyInTransaction({
        matchId: params.matchId,
        uid: effectiveUid,
        nowMs,
        amount: params.amount,
      })
    );
  }

  /**
   * Jetonla enerji paketi satın alır.
   * Atomik olarak jeton düşer ve enerjiyi günceller.
   */
  async purchaseEnergy(params: {
    readonly pack: 'one' | 'full';
    readonly uid?: string;
    readonly nowMs?: number;
  }): Promise<PurchaseEnergyResult> {
    this.ensureSchema();

    if (this.isDeleted()) {
      throw new Error('account_deleted');
    }

    const profile = await this.getProfile(params.uid);
    const effectiveUid = profile.uid;
    const nowMs = params.nowMs ?? Date.now();

    if (!isEnergyEnabledForUser(this.env, effectiveUid)) {
      return { success: false, error: 'energy_disabled' };
    }

    if (params.pack !== 'one' && params.pack !== 'full') {
      return { success: false, error: 'invalid_pack' };
    }

    const energyCfg = getEconomyConfig(this.env).energy;
    const maxEnergy = energyCfg.max;
    const regenMinutes = energyCfg.regenMinutes;
    const perEnergyCost = getEnergyPerEnergyCost(this.env);
    const dayKey = getIstanbulDayKey(nowMs);

    return this.ctx.storage.transactionSync(() => {
      const rows = this.ctx.storage.sql
        .exec<{ coins: number; energy: number; energy_updated_at: number }>(
          'SELECT coins, energy, energy_updated_at FROM profiles LIMIT 1'
        )
        .toArray();

      const currentCoins = rows.length > 0 ? rows[0].coins : 0;
      const savedEnergy =
        rows.length > 0 && rows[0].energy !== undefined && rows[0].energy !== null
          ? Number(rows[0].energy)
          : maxEnergy;
      const savedUpdatedAt =
        rows.length > 0 &&
        rows[0].energy_updated_at !== undefined &&
        rows[0].energy_updated_at !== null
          ? Number(rows[0].energy_updated_at)
          : 0;

      const regen = calculateRegeneratedEnergy(
        savedEnergy,
        savedUpdatedAt,
        nowMs,
        maxEnergy,
        regenMinutes
      );

      if (regen.current >= maxEnergy) {
        return {
          success: false,
          error: 'energy_full',
          energy: regen.current,
        };
      }

      const dpRow = this.ctx.storage.sql
        .exec<{ energy_bought: number }>(
          'SELECT energy_bought FROM daily_progress WHERE day_key = ? LIMIT 1',
          dayKey
        )
        .toArray()[0];
      const boughtToday = dpRow?.energy_bought ?? 0;
      const remainingToday = Math.max(0, energyCfg.coinPurchaseDailyCap - boughtToday);

      if (remainingToday <= 0) {
        return {
          success: false,
          error: 'daily_limit_reached',
          energy: regen.current,
          coinPurchase: {
            remainingToday: 0,
            cap: energyCfg.coinPurchaseDailyCap,
          },
        };
      }

      const missing = maxEnergy - regen.current;
      const energyToAdd =
        params.pack === 'one'
          ? 1
          : Math.min(missing, remainingToday);
      const cost = energyToAdd * perEnergyCost;

      if (currentCoins < cost) {
        return {
          success: false,
          error: 'not_enough_coins',
          coins: currentCoins,
          energy: regen.current,
          coinPurchase: {
            remainingToday,
            cap: energyCfg.coinPurchaseDailyCap,
          },
        };
      }

      const newEnergy = Math.min(maxEnergy, regen.current + energyToAdd);
      const newUpdatedAtMs = newEnergy >= maxEnergy ? nowMs : regen.updatedAtMs;

      this.ctx.storage.sql.exec(
        'UPDATE profiles SET coins = coins - ?, energy = ?, energy_updated_at = ? WHERE coins >= ?',
        cost,
        newEnergy,
        newUpdatedAtMs,
        cost
      );

      this.ctx.storage.sql.exec(
        `INSERT INTO daily_progress (day_key, energy_bought)
         VALUES (?, ?)
         ON CONFLICT(day_key) DO UPDATE SET energy_bought = energy_bought + ?`,
        dayKey,
        energyToAdd,
        energyToAdd
      );

      const purchaseId = crypto.randomUUID();
      this.ctx.storage.sql.exec(
        'INSERT INTO energy_purchases (id, uid, pack, amount, cost, created_at) VALUES (?, ?, ?, ?, ?, ?)',
        purchaseId,
        effectiveUid,
        params.pack,
        energyToAdd,
        cost,
        nowMs
      );

      const refId = `${purchaseId}:${params.pack}`;
      this.recordLedgerEntry(
        'coins',
        -cost,
        currentCoins - cost,
        'energy_purchase',
        refId,
        nowMs
      );
      this.recordLedgerEntry(
        'energy',
        newEnergy - regen.current,
        newEnergy,
        'energy_purchase',
        refId,
        nowMs
      );

      const nextEnergyAtMs =
        newEnergy >= maxEnergy ? null : newUpdatedAtMs + regenMinutes * 60 * 1000;
      const newRemainingToday = Math.max(0, remainingToday - energyToAdd);

      return {
        success: true,
        pack: params.pack,
        coins: currentCoins - cost,
        energy: newEnergy,
        max: maxEnergy,
        nextEnergyAtMs,
        serverNowMs: nowMs,
        coinPurchase: {
          remainingToday: newRemainingToday,
          cap: energyCfg.coinPurchaseDailyCap,
        },
      };
    });
  }

  /**
   * Yönetici tarafından kullanıcıya jeton, çerçeve ve/veya enerji tanımlar.
   * Atomik (transactionSync), idempotent (INSERT OR IGNORE) ve silinmiş hesaplara kapalıdır.
   */
  async adminGrant(params: {
    uid?: string;
    coins?: number;
    frameIds?: readonly string[];
    energy?: number;
  }): Promise<AdminGrantResult> {
    this.ensureSchema();

    if (this.isDeleted()) {
      return { success: false, error: 'account_deleted' };
    }

    await this.getProfile(params.uid);

    return this.ctx.storage.transactionSync(() => {
      const nowMs = Date.now();
      const beforeRows = this.ctx.storage.sql
        .exec<{ coins: number; energy: number }>('SELECT coins, energy FROM profiles LIMIT 1')
        .toArray();
      const beforeCoins = beforeRows.length > 0 ? Number(beforeRows[0].coins) : 0;
      const beforeEnergy = beforeRows.length > 0 ? Number(beforeRows[0].energy) : 0;

      if (typeof params.coins === 'number' && Number.isFinite(params.coins) && params.coins !== 0) {
        this.ctx.storage.sql.exec(
          'UPDATE profiles SET coins = MAX(0, coins + ?)',
          Math.floor(params.coins)
        );
      }

      const grantedFrames: string[] = [];
      if (Array.isArray(params.frameIds)) {
        for (const rawId of params.frameIds) {
          const frameId = typeof rawId === 'string' ? rawId.trim().toLowerCase() : '';
          if (isValidFrameId(frameId) && frameId !== 'classic') {
            this.ctx.storage.sql.exec(
              'INSERT OR IGNORE INTO owned_items (item_id, purchased_at) VALUES (?, ?)',
              frameId,
              nowMs
            );
            grantedFrames.push(frameId);
          }
        }
      }

      let finalEnergy: number | undefined;
      if (typeof params.energy === 'number' && Number.isFinite(params.energy)) {
        const maxEnergy = getEnergyMax(this.env);
        finalEnergy = Math.max(0, Math.min(maxEnergy, Math.floor(params.energy)));
        this.ctx.storage.sql.exec(
          'UPDATE profiles SET energy = ?, energy_updated_at = ?',
          finalEnergy,
          nowMs
        );
      }

      const rows = this.ctx.storage.sql
        .exec<{ coins: number; energy: number }>('SELECT coins, energy FROM profiles LIMIT 1')
        .toArray();
      const finalCoins = rows.length > 0 ? rows[0].coins : 0;
      if (finalEnergy === undefined && rows.length > 0 && rows[0].energy !== undefined) {
        finalEnergy = Number(rows[0].energy);
      }

      this.recordLedgerEntry(
        'coins',
        finalCoins - beforeCoins,
        finalCoins,
        'admin_grant',
        undefined,
        nowMs
      );
      if (typeof params.energy === 'number' && Number.isFinite(params.energy) && finalEnergy !== undefined) {
        this.recordLedgerEntry(
          'energy',
          finalEnergy - beforeEnergy,
          finalEnergy,
          'admin_grant',
          undefined,
          nowMs
        );
      }

      return {
        success: true,
        coins: finalCoins,
        grantedFrames,
        ...(finalEnergy !== undefined ? { energy: finalEnergy } : {}),
      };
    });
  }

  /**
   * Yönetici için son N defter satırını ve para birimi bazlı toplamları döner.
   */
  async getEconomyLedger(params?: {
    readonly limit?: number;
  }): Promise<{
    readonly entries: readonly EconomyLedgerEntry[];
    readonly totals: { readonly coins: number; readonly energy: number };
  }> {
    this.ensureSchema();
    if (this.isDeleted()) {
      return { entries: [], totals: { coins: 0, energy: 0 } };
    }
    const rawLimit = params?.limit ?? 50;
    const limit = Number.isFinite(rawLimit)
      ? Math.max(1, Math.min(200, Math.floor(rawLimit)))
      : 50;

    const entryRows = this.ctx.storage.sql
      .exec<{
        id: number;
        currency: LedgerCurrency;
        delta: number;
        balance_after: number;
        reason: string;
        ref_id: string | null;
        created_at: number;
      }>(
        'SELECT id, currency, delta, balance_after, reason, ref_id, created_at FROM economy_ledger ORDER BY id DESC LIMIT ?',
        limit
      )
      .toArray();

    const totalRows = this.ctx.storage.sql
      .exec<{ currency: string; total: number }>(
        'SELECT currency, COALESCE(SUM(delta), 0) AS total FROM economy_ledger GROUP BY currency'
      )
      .toArray();

    let coinsTotal = 0;
    let energyTotal = 0;
    for (const r of totalRows) {
      if (r.currency === 'coins') coinsTotal = Number(r.total);
      if (r.currency === 'energy') energyTotal = Number(r.total);
    }

    return {
      entries: entryRows.map((r) => ({
        id: Number(r.id),
        currency: r.currency,
        delta: Number(r.delta),
        balanceAfter: Number(r.balance_after),
        reason: r.reason,
        refId: r.ref_id ?? null,
        createdAt: Number(r.created_at),
      })),
      totals: {
        coins: coinsTotal,
        energy: energyTotal,
      },
    };
  }

  /**
   * Güvenli WebSocket listesi döndürücü (ctx.getWebSockets yoksa veya test mock'larında boş dizi)
   */
  getWebSocketsSafe(tag?: string): WebSocket[] {
    if (typeof this.ctx?.getWebSockets === 'function') {
      return this.ctx.getWebSockets(tag) as WebSocket[];
    }
    return [];
  }

  isOnline(): boolean {
    return this.getWebSocketsSafe().length > 0;
  }

  isBlocked(targetUid: string): boolean {
    this.ensureSchema();
    const rows = this.ctx.storage.sql
      .exec<{ id: string }>(
        'SELECT id FROM blocked_users WHERE blocked_uid = ? LIMIT 1',
        targetUid
      )
      .toArray();
    return rows.length > 0;
  }

  getEffectiveUid(): string {
    try {
      const idObj = (this.ctx as any)?.id;
      if (idObj?.name && typeof idObj.name === 'string') {
        return idObj.name;
      }
    } catch {}
    const rows = this.ctx.storage.sql
      .exec<{ uid: string }>('SELECT uid FROM profiles LIMIT 1')
      .toArray();
    return rows.length > 0 ? rows[0].uid : 'unknown';
  }

  async scheduleNextAlarm(nowMs = Date.now()): Promise<void> {
    if (typeof this.ctx.storage.setAlarm !== 'function') return;

    const dueTimes: number[] = [];

    const tombstone = this.ctx.storage.sql
      .exec<{ deleted_at: number }>('SELECT deleted_at FROM tombstone LIMIT 1')
      .toArray();
    if (tombstone.length > 0) {
      const tombstoneDue = tombstone[0].deleted_at + 24 * 60 * 60 * 1000;
      dueTimes.push(tombstoneDue);
    }

    const incExp = this.ctx.storage.sql
      .exec<{ min_exp: number | null }>(
        "SELECT MIN(expires_at) as min_exp FROM incoming_requests WHERE status = 'pending'"
      )
      .toArray();
    if (incExp.length > 0 && typeof incExp[0].min_exp === 'number' && incExp[0].min_exp > 0) {
      dueTimes.push(incExp[0].min_exp);
    }

    const outExp = this.ctx.storage.sql
      .exec<{ min_exp: number | null }>(
        "SELECT MIN(expires_at) as min_exp FROM outgoing_requests WHERE status = 'pending'"
      )
      .toArray();
    if (outExp.length > 0 && typeof outExp[0].min_exp === 'number' && outExp[0].min_exp > 0) {
      dueTimes.push(outExp[0].min_exp);
    }

    if (dueTimes.length === 0) {
      if (typeof this.ctx.storage.deleteAlarm === 'function') {
        try {
          await this.ctx.storage.deleteAlarm();
        } catch {}
      }
      return;
    }

    const nextAlarm = Math.min(...dueTimes);
    await this.ctx.storage.setAlarm(nextAlarm);
  }

  async expirePendingIncomingRequests(nowMs = Date.now()): Promise<void> {
    const expired = this.ctx.storage.sql
      .exec<{
        id: string;
        from_uid: string;
      }>(
        "SELECT id, from_uid FROM incoming_requests WHERE status = 'pending' AND expires_at <= ?",
        nowMs
      )
      .toArray();

    for (const item of expired) {
      this.ctx.storage.sql.exec(
        "UPDATE incoming_requests SET status = 'expired' WHERE id = ?",
        item.id
      );
      this.broadcastToUser({ t: 'match_request_status', id: item.id, status: 'expired' });
      if (this.env.USER_PROFILE) {
        try {
          const senderStub = this.env.USER_PROFILE.get(
            this.env.USER_PROFILE.idFromName(item.from_uid)
          );
          await senderStub.notifyExpired(item.id, this.getEffectiveUid());
        } catch {}
      }
    }
  }

  async expirePendingOutgoingRequests(nowMs = Date.now()): Promise<void> {
    const expired = this.ctx.storage.sql
      .exec<{
        id: string;
        to_uid: string;
      }>(
        "SELECT id, to_uid FROM outgoing_requests WHERE status = 'pending' AND expires_at <= ?",
        nowMs
      )
      .toArray();

    for (const item of expired) {
      this.ctx.storage.sql.exec(
        "UPDATE outgoing_requests SET status = 'expired' WHERE id = ?",
        item.id
      );
      this.ctx.storage.sql.exec(
        'INSERT OR REPLACE INTO match_request_cooldowns (target_uid, cooldown_until) VALUES (?, ?)',
        item.to_uid,
        nowMs + 45_000
      );
      this.broadcastToUser({ t: 'match_request_status', id: item.id, status: 'expired' });
      if (this.env.USER_PROFILE) {
        try {
          const targetStub = this.env.USER_PROFILE.get(
            this.env.USER_PROFILE.idFromName(item.to_uid)
          );
          await targetStub.notifyExpired(item.id, this.getEffectiveUid());
        } catch {}
      }
    }
  }

  async notifyExpired(requestId: string, _otherUid: string): Promise<void> {
    this.ensureSchema();
    const nowMs = Date.now();
    const out = this.ctx.storage.sql
      .exec<{ id: string; to_uid: string; status: string }>(
        'SELECT id, to_uid, status FROM outgoing_requests WHERE id = ? LIMIT 1',
        requestId
      )
      .toArray();
    if (out.length > 0 && out[0].status === 'pending') {
      this.ctx.storage.sql.exec(
        "UPDATE outgoing_requests SET status = 'expired' WHERE id = ?",
        requestId
      );
      this.ctx.storage.sql.exec(
        'INSERT OR REPLACE INTO match_request_cooldowns (target_uid, cooldown_until) VALUES (?, ?)',
        out[0].to_uid,
        nowMs + 45_000
      );
      this.broadcastToUser({ t: 'match_request_status', id: requestId, status: 'expired' });
    }

    const inc = this.ctx.storage.sql
      .exec<{ id: string; status: string }>(
        'SELECT id, status FROM incoming_requests WHERE id = ? LIMIT 1',
        requestId
      )
      .toArray();
    if (inc.length > 0 && inc[0].status === 'pending') {
      this.ctx.storage.sql.exec(
        "UPDATE incoming_requests SET status = 'expired' WHERE id = ?",
        requestId
      );
      this.broadcastToUser({ t: 'match_request_status', id: requestId, status: 'expired' });
    }
  }

  async notifyDeclined(requestId: string, receiverUid: string): Promise<void> {
    this.ensureSchema();
    const now = Date.now();
    this.ctx.storage.sql.exec(
      "UPDATE outgoing_requests SET status = 'declined' WHERE id = ?",
      requestId
    );
    this.ctx.storage.sql.exec(
      'INSERT OR REPLACE INTO match_request_cooldowns (target_uid, cooldown_until) VALUES (?, ?)',
      receiverUid,
      now + 45_000
    );
    this.broadcastToUser({ t: 'match_request_status', id: requestId, status: 'declined' });
  }

  async notifyCancelled(requestId: string): Promise<void> {
    this.ensureSchema();
    const inc = this.ctx.storage.sql
      .exec<{ id: string; status: string }>(
        'SELECT id, status FROM incoming_requests WHERE id = ? LIMIT 1',
        requestId
      )
      .toArray();
    if (inc.length > 0 && inc[0].status === 'pending') {
      this.ctx.storage.sql.exec(
        "UPDATE incoming_requests SET status = 'cancelled' WHERE id = ?",
        requestId
      );
      this.broadcastToUser({ t: 'match_request_status', id: requestId, status: 'cancelled' });
    }
  }

  async notifyMatched(params: {
    matchId: string;
    opponentName: string;
    opponentFrame: string;
    opponentAvatarId?: string;
    opponentPhotoUrl?: string | null;
    opponentUid: string;
    isFriendly: boolean;
  }): Promise<void> {
    this.ensureSchema();
    const opponentPhotoUrl = normalizeGooglePhotoUrl(params.opponentPhotoUrl);
    this.broadcastToUser({
      t: 'matched',
      matchId: params.matchId,
      opponentName: params.opponentName,
      opponentFrame: params.opponentFrame,
      opponentAvatarId: normalizeAvatarId(params.opponentAvatarId),
      ...(opponentPhotoUrl ? { opponentPhotoUrl } : {}),
      opponentUid: params.opponentUid,
      isFriendly: params.isFriendly,
    });
  }

  async notifyCrossMatched(params: {
    matchId: string;
    opponentName: string;
    opponentFrame: string;
    opponentAvatarId?: string;
    opponentPhotoUrl?: string | null;
    opponentUid: string;
    isFriendly: boolean;
    crossRequestId: string;
  }): Promise<void> {
    this.ensureSchema();
    this.ctx.storage.sql.exec(
      "UPDATE outgoing_requests SET status = 'accepted' WHERE id = ?",
      params.crossRequestId
    );
    const opponentPhotoUrl = normalizeGooglePhotoUrl(params.opponentPhotoUrl);
    this.broadcastToUser({
      t: 'matched',
      matchId: params.matchId,
      opponentName: params.opponentName,
      opponentFrame: params.opponentFrame,
      opponentAvatarId: normalizeAvatarId(params.opponentAvatarId),
      ...(opponentPhotoUrl ? { opponentPhotoUrl } : {}),
      opponentUid: params.opponentUid,
      isFriendly: params.isFriendly,
    });
  }

  async notifyMatchError(
    requestId: string,
    code:
      | 'unavailable'
      | 'cooldown_active'
      | 'rate_limited'
      | 'invalid'
      | 'no_energy'
      | 'opponent_no_energy'
  ): Promise<void> {
    this.ensureSchema();
    this.ctx.storage.sql.exec(
      "UPDATE outgoing_requests SET status = 'cancelled' WHERE id = ?",
      requestId
    );
    this.ctx.storage.sql.exec(
      "UPDATE incoming_requests SET status = 'cancelled' WHERE id = ?",
      requestId
    );
    this.broadcastToUser({ t: 'match_request_error', code });
  }

  async updateSettings(settings: {
    allowMatchRequests?: boolean;
    uid?: string;
  }): Promise<{ allowMatchRequests: boolean }> {
    this.ensureSchema();
    if (this.isDeleted()) {
      throw new Error('account_deleted');
    }

    const existing = this.ctx.storage.sql
      .exec<{ uid: string }>('SELECT uid FROM profiles LIMIT 1')
      .toArray();
    if (existing.length === 0) {
      await this.getProfile(settings.uid);
    }

    if (typeof settings.allowMatchRequests === 'boolean') {
      const val = settings.allowMatchRequests ? 1 : 0;
      this.ctx.storage.sql.exec(
        'UPDATE profiles SET allow_match_requests = ?',
        val
      );
    }

    const rows = this.ctx.storage.sql
      .exec<{ allow_match_requests: number }>(
        'SELECT allow_match_requests FROM profiles LIMIT 1'
      )
      .toArray();
    const allow = rows.length > 0 ? rows[0].allow_match_requests !== 0 : true;

    return { allowMatchRequests: allow };
  }

  async isMatchRequestsAllowed(): Promise<boolean> {
    this.ensureSchema();
    const profile = this.ctx.storage.sql
      .exec<{ allow_match_requests: number }>(
        'SELECT allow_match_requests FROM profiles LIMIT 1'
      )
      .toArray();
    return profile.length > 0 ? profile[0].allow_match_requests !== 0 : true;
  }

  async isBusy(): Promise<boolean> {
    this.ensureSchema();
    const presence = this.ctx.storage.sql
      .exec<{ state: string }>(
        "SELECT state FROM user_presence WHERE key = 'current' LIMIT 1"
      )
      .toArray();
    return presence.length > 0 && presence[0].state === 'busy';
  }

  async hasPendingIncoming(nowMs = Date.now()): Promise<boolean> {
    this.ensureSchema();
    const rows = this.ctx.storage.sql
      .exec<{ id: string }>(
        "SELECT id FROM incoming_requests WHERE status = 'pending' AND expires_at > ? LIMIT 1",
        nowMs
      )
      .toArray();
    return rows.length > 0;
  }

  async checkMatchRequestAvailability(
    senderUid: string
  ): Promise<{ ok: boolean; reason?: string }> {
    this.ensureSchema();
    if (this.isDeleted()) return { ok: false, reason: 'account_deleted' };

    // 1. Engel: Alıcı göndereni engellemiş mi?
    if (this.isBlocked(senderUid)) {
      return { ok: false, reason: 'blocked' };
    }

    // 2. Ayar: allow_match_requests açık olmalı (1) - Çevrimiçi durumunu sızdırmamak için offline'dan önce kontrol edilir
    const profile = this.ctx.storage.sql
      .exec<{ allow_match_requests: number }>(
        'SELECT allow_match_requests FROM profiles LIMIT 1'
      )
      .toArray();
    if (profile.length > 0 && profile[0].allow_match_requests === 0) {
      return { ok: false, reason: 'settings_off' };
    }

    // 3. En az bir aktif soket bağlı olmalı (ön planda olmalı)
    if (!this.isOnline()) return { ok: false, reason: 'offline' };

    // 4. Durum: 'busy' olmamalı
    const presence = this.ctx.storage.sql
      .exec<{ state: string }>(
        "SELECT state FROM user_presence WHERE key = 'current' LIMIT 1"
      )
      .toArray();
    if (presence.length > 0 && presence[0].state === 'busy') {
      return { ok: false, reason: 'busy' };
    }

    // 5. Zaten bekleyen bir gelen istek olmamalı
    const now = Date.now();
    const activeIncoming = this.ctx.storage.sql
      .exec<{ id: string }>(
        "SELECT id FROM incoming_requests WHERE status = 'pending' AND expires_at > ? LIMIT 1",
        now
      )
      .toArray();
    if (activeIncoming.length > 0) {
      return { ok: false, reason: 'incoming_pending' };
    }

    return { ok: true };
  }

  async isAvailableForMatchRequest(senderUid: string): Promise<boolean> {
    return (await this.checkMatchRequestAvailability(senderUid)).ok;
  }

  async handleClientSendMatchRequest(
    senderUid: string,
    origin: 'rematch' | 'profile',
    toUid: string,
    matchId?: string
  ): Promise<void> {
    this.ensureSchema();
    if (this.isDeleted()) {
      try {
        this.broadcastToUser({ t: 'match_request_error', code: 'unavailable' });
      } catch {}
      return;
    }

    const now = Date.now();

    // 1. Kendine istek -> invalid
    if (senderUid === toUid) {
      console.warn(
        JSON.stringify({
          event: 'match_request_rejected',
          reason: 'self',
          origin,
          matchId,
        })
      );
      this.broadcastToUser({ t: 'match_request_error', code: 'invalid' });
      return;
    }

    if (!this.env.USER_PROFILE) {
      console.warn(
        JSON.stringify({
          event: 'match_request_rejected',
          reason: 'user_profile_binding_missing',
          origin,
          matchId,
        })
      );
      this.broadcastToUser({ t: 'match_request_error', code: 'unavailable' });
      return;
    }

    const targetStub = this.env.USER_PROFILE.get(this.env.USER_PROFILE.idFromName(toUid));

    // 2. Gönderen veya alıcı birbirini engellemiş VEYA alıcı hesabı silinmiş -> "offline"
    // (engel asla sızmasın; engelli gönderen, alıcı çevrimiçi olsa bile aynen çevrimdışı kullanıcı gibi görür)
    if (await targetStub.isDeleted()) {
      console.warn(
        JSON.stringify({
          event: 'match_request_rejected',
          reason: 'account_deleted',
          origin,
          matchId,
        })
      );
      this.broadcastToUser({ t: 'match_request_error', code: 'offline' });
      return;
    }

    if (this.isBlocked(toUid) || (await targetStub.isBlocked(senderUid))) {
      console.warn(
        JSON.stringify({
          event: 'match_request_rejected',
          reason: 'blocked',
          origin,
          matchId,
        })
      );
      this.broadcastToUser({ t: 'match_request_error', code: 'offline' });
      return;
    }

    // 3. Alıcının allow_match_requests kapalı -> "requests_disabled"
    // (çevrimdışı kontrolünden ÖNCE: ayar çevrimiçi durumunu sızdırmasın)
    const isTargetAllowed = await targetStub.isMatchRequestsAllowed();
    if (!isTargetAllowed) {
      console.warn(
        JSON.stringify({
          event: 'match_request_rejected',
          reason: 'settings_off',
          origin,
          matchId,
        })
      );
      this.broadcastToUser({ t: 'match_request_error', code: 'requests_disabled' });
      return;
    }

    // 4. Alıcının açık soketi yok -> "offline"
    const isTargetOnline = await targetStub.isOnline();
    if (!isTargetOnline) {
      console.warn(
        JSON.stringify({
          event: 'match_request_rejected',
          reason: 'offline',
          origin,
          matchId,
        })
      );
      this.broadcastToUser({ t: 'match_request_error', code: 'offline' });
      return;
    }

    // 5. Alıcı busy veya zaten bekleyen gelen isteği var -> "unavailable"
    const isTargetBusy = await targetStub.isBusy();
    if (isTargetBusy) {
      console.warn(
        JSON.stringify({
          event: 'match_request_rejected',
          reason: 'busy',
          origin,
          matchId,
        })
      );
      this.broadcastToUser({ t: 'match_request_error', code: 'unavailable' });
      return;
    }

    const targetHasPendingIncoming = await targetStub.hasPendingIncoming(now);
    if (targetHasPendingIncoming) {
      console.warn(
        JSON.stringify({
          event: 'match_request_rejected',
          reason: 'incoming_pending',
          origin,
          matchId,
        })
      );
      this.broadcastToUser({ t: 'match_request_error', code: 'unavailable' });
      return;
    }

    // 6. Gönderenin cooldown'u / rate limit'i / bekleyen giden isteği (mevcut sıra ve kodlar korunur)
    // 6a) Cooldown
    const cooldownRow = this.ctx.storage.sql
      .exec<{ cooldown_until: number }>(
        'SELECT cooldown_until FROM match_request_cooldowns WHERE target_uid = ? LIMIT 1',
        toUid
      )
      .toArray();
    if (cooldownRow.length > 0 && cooldownRow[0].cooldown_until > now) {
      const retryAfterSec = Math.max(
        1,
        Math.ceil((cooldownRow[0].cooldown_until - now) / 1000)
      );
      console.warn(
        JSON.stringify({
          event: 'match_request_rejected',
          reason: 'cooldown',
          origin,
          matchId,
        })
      );
      this.broadcastToUser({ t: 'match_request_error', code: 'cooldown_active', retryAfterSec });
      return;
    }

    // 6b) Rate limit (dakikada en fazla 3 istek)
    this.ctx.storage.sql.exec(
      'DELETE FROM match_request_rate_limits WHERE created_at <= ?',
      now - 60_000
    );
    const countRow = this.ctx.storage.sql
      .exec<{ cnt: number }>(
        'SELECT COUNT(*) as cnt FROM match_request_rate_limits WHERE created_at > ?',
        now - 60_000
      )
      .toArray()[0];
    if (countRow && countRow.cnt >= 3) {
      const oldestRow = this.ctx.storage.sql
        .exec<{ oldest: number }>(
          'SELECT MIN(created_at) as oldest FROM match_request_rate_limits WHERE created_at > ?',
          now - 60_000
        )
        .toArray()[0];
      const retryAfterSec = Math.max(
        1,
        Math.ceil(((oldestRow?.oldest ?? now) + 60_000 - now) / 1000)
      );
      console.warn(
        JSON.stringify({
          event: 'match_request_rejected',
          reason: 'rate_limited',
          origin,
          matchId,
        })
      );
      this.broadcastToUser({ t: 'match_request_error', code: 'rate_limited', retryAfterSec });
      return;
    }

    // 6c) Gönderenin bekleyen giden isteği
    const activeOut = this.ctx.storage.sql
      .exec<{ id: string }>(
        "SELECT id FROM outgoing_requests WHERE status = 'pending' AND expires_at > ? LIMIT 1",
        now
      )
      .toArray();
    if (activeOut.length > 0) {
      console.warn(
        JSON.stringify({
          event: 'match_request_rejected',
          reason: 'outgoing_pending',
          origin,
          matchId,
        })
      );
      this.broadcastToUser({ t: 'match_request_error', code: 'unavailable' });
      return;
    }

    // 7. Karşılıklı istek (hedef zaten bize istek atmış mı? Varsa doğrudan o isteği kabul et)
    const pendingIncomingFromTarget = this.ctx.storage.sql
      .exec<{ id: string }>(
        "SELECT id FROM incoming_requests WHERE from_uid = ? AND status = 'pending' AND expires_at > ? LIMIT 1",
        toUid,
        now
      )
      .toArray();
    if (pendingIncomingFromTarget.length > 0) {
      await this.handleClientAcceptMatchRequest(senderUid, pendingIncomingFromTarget[0].id);
      return;
    }

    // 8. Rematch ise MatchRoom doğrulaması
    let matchType: 'friendly' | 'ranked' = 'friendly';
    if (origin === 'rematch') {
      if (!matchId) {
        this.broadcastToUser({ t: 'match_request_error', code: 'invalid' });
        return;
      }
      if (!this.env.MATCH_ROOM) {
        console.warn(
          JSON.stringify({
            event: 'match_request_rejected',
            reason: 'room_binding_missing',
            origin,
            matchId,
          })
        );
        this.broadcastToUser({ t: 'match_request_error', code: 'unavailable' });
        return;
      }
      try {
        const roomStub = this.env.MATCH_ROOM.get(this.env.MATCH_ROOM.idFromName(matchId));
        const val = await roomStub.validateRematchRequest(senderUid, toUid);
        if (!val.ok) {
          console.warn(
            JSON.stringify({
              event: 'match_request_rejected',
              reason: val.error ?? 'room_validation_failed',
              origin,
              matchId,
            })
          );
          this.broadcastToUser({ t: 'match_request_error', code: 'unavailable' });
          return;
        }
        matchType = val.matchType ?? 'ranked';
      } catch (err) {
        console.warn(
          JSON.stringify({
            event: 'match_request_rejected',
            reason: 'room_exception',
            origin,
            matchId,
            err: err instanceof Error ? err.message : String(err),
          })
        );
        this.broadcastToUser({ t: 'match_request_error', code: 'unavailable' });
        return;
      }
    }

    // 9. Gönderenin profil bilgileri
    const myProfile = await this.getProfile(senderUid);
    const senderNickname = resolveDisplayName({
      nickname: myProfile.nickname,
      uid: senderUid,
      isGuest: myProfile.isGuest,
    });
    const senderFrame = myProfile.equippedFrame ?? 'classic';
    const senderAvatarId = normalizeAvatarId(myProfile.avatarId);
    const senderPhotoUrl = normalizeGooglePhotoUrl(myProfile.photoUrl);

    // 10. Alıcı DO'suna ilet
    try {
      const res = await targetStub.receiveMatchRequest({
        senderUid,
        senderNickname,
        senderFrame,
        senderAvatarId,
        senderPhotoUrl,
        type: matchType,
        origin,
        matchId,
      });

      if (!res.ok) {
        console.warn(
          JSON.stringify({
            event: 'match_request_rejected',
            reason: res.reason ?? 'target_rejected',
            origin,
            matchId,
          })
        );
        let errorCode: 'offline' | 'requests_disabled' | 'unavailable' = 'unavailable';
        if (
          res.reason === 'account_deleted' ||
          res.reason === 'blocked' ||
          res.reason === 'offline'
        ) {
          errorCode = 'offline';
        } else if (res.reason === 'settings_off') {
          errorCode = 'requests_disabled';
        }
        this.broadcastToUser({ t: 'match_request_error', code: errorCode });
        return;
      }

      if (res.crossAccepted) {
        // Karşılıklı istek sonucu maç anında kuruldu
        if (origin === 'rematch' && matchId && this.env.MATCH_ROOM) {
          try {
            const roomStub = this.env.MATCH_ROOM.get(
              this.env.MATCH_ROOM.idFromName(matchId)
            );
            await roomStub.markRematchRequestCreated();
          } catch (e) {
            console.warn(
              JSON.stringify({
                event: 'mark_rematch_request_created_failed',
                reason: 'mark_rematch_exception',
                matchId,
                origin,
                err: e instanceof Error ? e.message : String(e),
              })
            );
          }
        }
        return;
      }

      // İstek alıcıya başarıyla iletildi -> Artık bu maç için rövanş hakkı işaretlenir
      if (origin === 'rematch' && matchId && this.env.MATCH_ROOM) {
        try {
          const roomStub = this.env.MATCH_ROOM.get(
            this.env.MATCH_ROOM.idFromName(matchId)
          );
          await roomStub.markRematchRequestCreated();
        } catch (e) {
          console.warn(
            JSON.stringify({
              event: 'mark_rematch_request_created_failed',
              reason: 'mark_rematch_exception',
              matchId,
              origin,
              err: e instanceof Error ? e.message : String(e),
            })
          );
        }
      }

      const requestId = res.requestId!;
      const expiresAt = res.expiresAt!;
      const toNickname = resolveDisplayName({
        nickname: res.receiverNickname,
        uid: toUid,
      });

      this.ctx.storage.sql.exec(
        'INSERT INTO match_request_rate_limits (created_at) VALUES (?)',
        now
      );

      this.ctx.storage.sql.exec(
        "INSERT OR REPLACE INTO outgoing_requests (id, to_uid, to_nickname, type, origin, match_id, created_at, expires_at, status) VALUES (?, ?, ?, ?, ?, ?, ?, ?, 'pending')",
        requestId,
        toUid,
        toNickname,
        matchType,
        origin,
        matchId ?? null,
        now,
        expiresAt
      );

      await this.scheduleNextAlarm();

      this.broadcastToUser({
        t: 'match_request_sent',
        id: requestId,
        toUid,
        toNickname,
        type: matchType,
        origin,
        expiresAtMs: expiresAt,
      });
    } catch (err) {
      console.warn(
        JSON.stringify({
          event: 'match_request_rejected',
          reason: 'target_exception',
          origin,
          matchId,
          err: err instanceof Error ? err.message : String(err),
        })
      );
      this.broadcastToUser({ t: 'match_request_error', code: 'unavailable' });
    }
  }

  async receiveMatchRequest(params: {
    senderUid: string;
    senderNickname: string;
    senderFrame: string;
    senderAvatarId?: string;
    senderPhotoUrl?: string | null;
    type: 'friendly' | 'ranked';
    origin: 'rematch' | 'profile';
    matchId?: string;
  }): Promise<{
    ok: boolean;
    reason?: string;
    requestId?: string;
    expiresAt?: number;
    receiverNickname?: string;
    crossAccepted?: boolean;
  }> {
    this.ensureSchema();
    if (this.isDeleted()) {
      return { ok: false, reason: 'account_deleted' };
    }

    const now = Date.now();
    const receiverUid = this.getEffectiveUid();

    // 1. Engelleme kontrolü (karşılıklı engel durumunda cross-request veya yeni istek kabul edilmez)
    if (this.isBlocked(params.senderUid)) {
      return { ok: false, reason: 'blocked' };
    }

    // 2. Ayar kontrolü (maç istekleri kapalıysa cross-request veya yeni istek kabul edilmez)
    const profile = this.ctx.storage.sql
      .exec<{ allow_match_requests: number }>(
        'SELECT allow_match_requests FROM profiles LIMIT 1'
      )
      .toArray();
    if (profile.length > 0 && profile[0].allow_match_requests === 0) {
      return { ok: false, reason: 'settings_off' };
    }

    // 3. Karşılıklı istek (cross-request) kontrolü
    const crossOutgoing = this.ctx.storage.sql
      .exec<{
        id: string;
        type: string;
        origin: string;
        match_id: string | null;
      }>(
        "SELECT id, type, origin, match_id FROM outgoing_requests WHERE to_uid = ? AND status = 'pending' AND expires_at > ? LIMIT 1",
        params.senderUid,
        now
      )
      .toArray();

    if (crossOutgoing.length > 0) {
      const crossReq = crossOutgoing[0];
      const derivedType =
        crossReq.type === 'ranked' && params.type === 'ranked'
          ? 'ranked'
          : 'friendly';

      this.ctx.storage.sql.exec(
        "UPDATE outgoing_requests SET status = 'accepted' WHERE id = ?",
        crossReq.id
      );

      const myProfile = await this.getProfile(receiverUid);
      const myNickname = resolveDisplayName({
        nickname: myProfile.nickname,
        uid: receiverUid,
        isGuest: myProfile.isGuest,
      });
      const myFrame = myProfile.equippedFrame ?? 'classic';
      const myAvatarId = normalizeAvatarId(myProfile.avatarId);
      const myPhotoUrl = normalizeGooglePhotoUrl(myProfile.photoUrl);
      const senderAvatarId = normalizeAvatarId(params.senderAvatarId);
      const senderPhotoUrl = normalizeGooglePhotoUrl(params.senderPhotoUrl);

      if (this.env.MATCHMAKER) {
        const matchmaker = this.env.MATCHMAKER.get(
          this.env.MATCHMAKER.idFromName('global')
        );
        const createRes = await matchmaker.createDirectMatch({
          p1: {
            uid: params.senderUid,
            name: params.senderNickname,
            frame: params.senderFrame,
            avatarId: senderAvatarId,
            photoUrl: senderPhotoUrl,
          },
          p2: {
            uid: receiverUid,
            name: myNickname,
            frame: myFrame,
            avatarId: myAvatarId,
            photoUrl: myPhotoUrl,
          },
          matchType: derivedType,
          prevMatchId: params.matchId ?? crossReq.match_id ?? '',
          proposerUid: params.senderUid,
        });

        if (createRes.ok) {
          this.broadcastToUser({
            t: 'matched',
            matchId: createRes.matchId,
            opponentName: params.senderNickname,
            opponentFrame: params.senderFrame,
            opponentAvatarId: senderAvatarId,
            ...(senderPhotoUrl ? { opponentPhotoUrl: senderPhotoUrl } : {}),
            opponentUid: params.senderUid,
            isFriendly: createRes.isFriendly,
          });

          if (this.env.USER_PROFILE) {
            const senderStub = this.env.USER_PROFILE.get(
              this.env.USER_PROFILE.idFromName(params.senderUid)
            );
            await senderStub.notifyMatched({
              matchId: createRes.matchId,
              opponentName: myNickname,
              opponentFrame: myFrame,
              opponentAvatarId: myAvatarId,
              opponentPhotoUrl: myPhotoUrl,
              opponentUid: receiverUid,
              isFriendly: createRes.isFriendly,
            });
          }

          return { ok: true, crossAccepted: true };
        } else {
          const errorCode =
            createRes.error === 'no_energy' || createRes.error === 'opponent_no_energy'
              ? createRes.errorTargetUid === receiverUid
                ? 'no_energy'
                : 'opponent_no_energy'
              : 'unavailable';
          this.broadcastToUser({ t: 'match_request_error', code: errorCode });
          return { ok: false, reason: 'unavailable' };
        }
      }
      return { ok: false, reason: 'unavailable' };
    }

    // 4. Normal müsaitlik kontrolü
    const avail = await this.checkMatchRequestAvailability(params.senderUid);
    if (!avail.ok) {
      return { ok: false, reason: avail.reason ?? 'unavailable' };
    }

    const requestId = crypto.randomUUID();
    const expiresAt = now + 45_000;

    const senderAvatarId = normalizeAvatarId(params.senderAvatarId);
    const senderPhotoUrl = normalizeGooglePhotoUrl(params.senderPhotoUrl);

    this.ctx.storage.sql.exec(
      "INSERT OR REPLACE INTO incoming_requests (id, from_uid, from_nickname, from_frame, from_avatar_id, from_photo_url, type, origin, match_id, created_at, expires_at, status) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 'pending')",
      requestId,
      params.senderUid,
      params.senderNickname,
      params.senderFrame,
      senderAvatarId,
      senderPhotoUrl,
      params.type,
      params.origin,
      params.matchId ?? null,
      now,
      expiresAt
    );

    await this.scheduleNextAlarm();

    this.broadcastToUser({
      t: 'match_request_received',
      id: requestId,
      fromUid: params.senderUid,
      fromNickname: params.senderNickname,
      fromFrame: params.senderFrame,
      fromAvatarId: senderAvatarId,
      ...(senderPhotoUrl ? { fromPhotoUrl: senderPhotoUrl } : {}),
      type: params.type,
      origin: params.origin,
      expiresAtMs: expiresAt,
    });

    const myProfile = await this.getProfile(receiverUid);
    const myNickname = resolveDisplayName({
      nickname: myProfile.nickname,
      uid: receiverUid,
      isGuest: myProfile.isGuest,
    });

    return {
      ok: true,
      requestId,
      expiresAt,
      receiverNickname: myNickname,
    };
  }

  async handleClientAcceptMatchRequest(
    receiverUid: string,
    requestId: string
  ): Promise<void> {
    const now = Date.now();
    const row = this.ctx.storage.sql
      .exec<{
        id: string;
        from_uid: string;
        from_nickname: string;
        from_frame: string;
        type: 'friendly' | 'ranked';
        origin: 'rematch' | 'profile';
        match_id: string | null;
        expires_at: number;
        status: string;
      }>(
        'SELECT id, from_uid, from_nickname, from_frame, type, origin, match_id, expires_at, status FROM incoming_requests WHERE id = ? LIMIT 1',
        requestId
      )
      .toArray();

    if (row.length === 0) {
      this.broadcastToUser({ t: 'match_request_error', code: 'invalid' });
      return;
    }
    const inc = row[0];

    if (inc.status !== 'pending') return;
    if (now >= inc.expires_at) {
      this.ctx.storage.sql.exec(
        "UPDATE incoming_requests SET status = 'expired' WHERE id = ?",
        requestId
      );
      this.broadcastToUser({ t: 'match_request_status', id: requestId, status: 'expired' });
      return;
    }

    // Atomik geçiş: Yalnızca ilk kabul isteği 'accepted' yapabilir, ikinci kabul sessizce çıkar
    this.ctx.storage.sql.exec(
      "UPDATE incoming_requests SET status = 'accepted' WHERE id = ? AND status = 'pending'",
      requestId
    );
    const changes = this.ctx.storage.sql.exec<{ c: number }>('SELECT changes() as c').toArray()[0]?.c;
    if (!changes || changes === 0) {
      return;
    }

    if (!this.env.USER_PROFILE) {
      this.ctx.storage.sql.exec(
        "UPDATE incoming_requests SET status = 'cancelled' WHERE id = ?",
        requestId
      );
      this.broadcastToUser({ t: 'match_request_error', code: 'unavailable' });
      return;
    }

    const senderStub = this.env.USER_PROFILE.get(
      this.env.USER_PROFILE.idFromName(inc.from_uid)
    );
    let verifyRes;
    try {
      verifyRes = await senderStub.verifySenderForAccept(requestId, receiverUid);
    } catch (err) {
      console.warn(
        JSON.stringify({
          event: 'match_request_accept_failed',
          reason: 'sender_exception',
          requestId,
          err: err instanceof Error ? err.message : String(err),
        })
      );
      this.ctx.storage.sql.exec(
        "UPDATE incoming_requests SET status = 'cancelled' WHERE id = ?",
        requestId
      );
      this.broadcastToUser({ t: 'match_request_error', code: 'unavailable' });
      this.broadcastToUser({ t: 'match_request_status', id: requestId, status: 'cancelled' });
      return;
    }
    if (!verifyRes.ok) {
      this.ctx.storage.sql.exec(
        "UPDATE incoming_requests SET status = 'cancelled' WHERE id = ?",
        requestId
      );
      this.broadcastToUser({ t: 'match_request_error', code: 'unavailable' });
      this.broadcastToUser({ t: 'match_request_status', id: requestId, status: 'cancelled' });
      return;
    }

    const senderInfo = verifyRes.sender!;
    const myProfile = await this.getProfile(receiverUid);
    const myNickname = resolveDisplayName({
      nickname: myProfile.nickname,
      uid: receiverUid,
      isGuest: myProfile.isGuest,
    });
    const myFrame = myProfile.equippedFrame ?? 'classic';
    const myAvatarId = normalizeAvatarId(myProfile.avatarId);
    const myPhotoUrl = normalizeGooglePhotoUrl(myProfile.photoUrl);
    const senderAvatarId = normalizeAvatarId(senderInfo.avatarId);
    const senderPhotoUrl = normalizeGooglePhotoUrl(senderInfo.photoUrl);

    if (!this.env.MATCHMAKER) {
      this.broadcastToUser({ t: 'match_request_error', code: 'unavailable' });
      return;
    }

    const matchmaker = this.env.MATCHMAKER.get(
      this.env.MATCHMAKER.idFromName('global')
    );
    let createRes;
    try {
      createRes = await matchmaker.createDirectMatch({
        p1: { uid: senderInfo.uid, name: senderInfo.nickname, frame: senderInfo.frame, avatarId: senderAvatarId, photoUrl: senderPhotoUrl },
        p2: { uid: receiverUid, name: myNickname, frame: myFrame, avatarId: myAvatarId, photoUrl: myPhotoUrl },
        matchType: inc.type,
        prevMatchId: inc.match_id ?? '',
        proposerUid: senderInfo.uid,
      });
    } catch (err) {
      console.warn(
        JSON.stringify({
          event: 'match_request_accept_failed',
          reason: 'matchmaker_exception',
          requestId,
          err: err instanceof Error ? err.message : String(err),
        })
      );
      this.broadcastToUser({ t: 'match_request_error', code: 'unavailable' });
      return;
    }

    if (createRes.ok) {
      this.ctx.storage.sql.exec(
        "UPDATE incoming_requests SET status = 'accepted' WHERE id = ?",
        requestId
      );

      this.broadcastToUser({
        t: 'matched',
        matchId: createRes.matchId,
        opponentName: senderInfo.nickname,
        opponentFrame: senderInfo.frame,
        opponentAvatarId: senderAvatarId,
        ...(senderPhotoUrl ? { opponentPhotoUrl: senderPhotoUrl } : {}),
        opponentUid: senderInfo.uid,
        isFriendly: createRes.isFriendly,
      });

      try {
        await senderStub.notifyMatched({
          matchId: createRes.matchId,
          opponentName: myNickname,
          opponentFrame: myFrame,
          opponentAvatarId: myAvatarId,
          opponentPhotoUrl: myPhotoUrl,
          opponentUid: receiverUid,
          isFriendly: createRes.isFriendly,
        });
      } catch (err) {
        console.warn(
          JSON.stringify({
            event: 'match_request_notify_failed',
            reason: 'notify_matched_exception',
            requestId,
            err: err instanceof Error ? err.message : String(err),
          })
        );
      }
    } else {
      if (createRes.error === 'no_energy' || createRes.error === 'opponent_no_energy') {
        const isMyEnergyShortage = createRes.errorTargetUid === receiverUid;
        const myErrorCode = isMyEnergyShortage ? 'no_energy' : 'opponent_no_energy';
        const senderErrorCode = isMyEnergyShortage ? 'opponent_no_energy' : 'no_energy';

        this.broadcastToUser({ t: 'match_request_error', code: myErrorCode });
        try {
          await senderStub.notifyMatchError(requestId, senderErrorCode);
        } catch (err) {
          console.warn(
            JSON.stringify({
              event: 'match_request_notify_failed',
              reason: 'notify_match_error_exception',
              requestId,
              err: err instanceof Error ? err.message : String(err),
            })
          );
        }
      } else {
        this.broadcastToUser({ t: 'match_request_error', code: 'unavailable' });
        try {
          await senderStub.notifyMatchError(requestId, 'unavailable');
        } catch (err) {
          console.warn(
            JSON.stringify({
              event: 'match_request_notify_failed',
              reason: 'notify_match_error_exception',
              requestId,
              err: err instanceof Error ? err.message : String(err),
            })
          );
        }
      }
    }
  }

  async verifySenderForAccept(
    requestId: string,
    receiverUid: string
  ): Promise<{
    ok: boolean;
    reason?: string;
    sender?: { uid: string; nickname: string; frame: string; avatarId: string; photoUrl: string | null };
  }> {
    this.ensureSchema();
    if (this.isDeleted()) {
      return { ok: false, reason: 'unavailable' };
    }

    if (!this.isOnline()) {
      return { ok: false, reason: 'unavailable' };
    }

    if (this.isBlocked(receiverUid)) {
      return { ok: false, reason: 'unavailable' };
    }

    const prof = this.ctx.storage.sql
      .exec<{ allow_match_requests: number }>(
        'SELECT allow_match_requests FROM profiles LIMIT 1'
      )
      .toArray();
    if (prof.length > 0 && prof[0].allow_match_requests === 0) {
      return { ok: false, reason: 'unavailable' };
    }

    const presence = this.ctx.storage.sql
      .exec<{ state: string }>(
        "SELECT state FROM user_presence WHERE key = 'current' LIMIT 1"
      )
      .toArray();
    if (presence.length > 0 && presence[0].state === 'busy') {
      this.ctx.storage.sql.exec(
        "UPDATE outgoing_requests SET status = 'cancelled' WHERE id = ?",
        requestId
      );
      this.broadcastToUser({ t: 'match_request_status', id: requestId, status: 'cancelled' });
      return { ok: false, reason: 'busy' };
    }

    const now = Date.now();
    const row = this.ctx.storage.sql
      .exec<{
        id: string;
        to_uid: string;
        status: string;
        expires_at: number;
      }>(
        'SELECT id, to_uid, status, expires_at FROM outgoing_requests WHERE id = ? LIMIT 1',
        requestId
      )
      .toArray();

    if (row.length === 0) {
      return { ok: false, reason: 'cancelled' };
    }

    const out = row[0];
    if (out.status !== 'pending' || out.to_uid !== receiverUid || now >= out.expires_at) {
      return { ok: false, reason: out.status === 'cancelled' ? 'cancelled' : 'unavailable' };
    }

    this.ctx.storage.sql.exec(
      "UPDATE outgoing_requests SET status = 'accepted' WHERE id = ?",
      requestId
    );

    const senderUid = this.getEffectiveUid();
    const profile = await this.getProfile(senderUid);

    return {
      ok: true,
      sender: {
        uid: senderUid,
        nickname: resolveDisplayName({
          nickname: profile.nickname,
          uid: senderUid,
          isGuest: profile.isGuest,
        }),
        frame: profile.equippedFrame ?? 'classic',
        avatarId: normalizeAvatarId(profile.avatarId),
        photoUrl: normalizeGooglePhotoUrl(profile.photoUrl),
      },
    };
  }

  async handleClientDeclineMatchRequest(
    _receiverUid: string,
    requestId: string
  ): Promise<void> {
    const row = this.ctx.storage.sql
      .exec<{
        id: string;
        from_uid: string;
        status: string;
      }>(
        'SELECT id, from_uid, status FROM incoming_requests WHERE id = ? LIMIT 1',
        requestId
      )
      .toArray();

    if (row.length === 0) {
      this.broadcastToUser({ t: 'match_request_error', code: 'invalid' });
      return;
    }
    const inc = row[0];
    if (inc.status !== 'pending') return;

    this.ctx.storage.sql.exec(
      "UPDATE incoming_requests SET status = 'declined' WHERE id = ?",
      requestId
    );

    this.broadcastToUser({ t: 'match_request_status', id: requestId, status: 'declined' });

    if (this.env.USER_PROFILE) {
      try {
        const senderStub = this.env.USER_PROFILE.get(
          this.env.USER_PROFILE.idFromName(inc.from_uid)
        );
        await senderStub.notifyDeclined(requestId, this.getEffectiveUid());
      } catch (err) {
        console.warn(
          JSON.stringify({
            event: 'match_request_notify_failed',
            reason: 'notify_declined_exception',
            requestId,
            err: err instanceof Error ? err.message : String(err),
          })
        );
      }
    }
  }

  async handleClientCancelMatchRequest(
    _senderUid: string,
    requestId: string
  ): Promise<void> {
    const row = this.ctx.storage.sql
      .exec<{
        id: string;
        to_uid: string;
        status: string;
      }>(
        'SELECT id, to_uid, status FROM outgoing_requests WHERE id = ? LIMIT 1',
        requestId
      )
      .toArray();

    if (row.length === 0) {
      this.broadcastToUser({ t: 'match_request_error', code: 'invalid' });
      return;
    }
    const out = row[0];
    if (out.status !== 'pending') return;

    this.ctx.storage.sql.exec(
      "UPDATE outgoing_requests SET status = 'cancelled' WHERE id = ?",
      requestId
    );

    this.broadcastToUser({ t: 'match_request_status', id: requestId, status: 'cancelled' });

    if (this.env.USER_PROFILE) {
      try {
        const targetStub = this.env.USER_PROFILE.get(
          this.env.USER_PROFILE.idFromName(out.to_uid)
        );
        await targetStub.notifyCancelled(requestId);
      } catch (err) {
        console.warn(
          JSON.stringify({
            event: 'match_request_notify_failed',
            reason: 'notify_cancelled_exception',
            requestId,
            err: err instanceof Error ? err.message : String(err),
          })
        );
      }
    }
  }

  sendInitialSnapshots(ws: WebSocket, _uid: string): void {
    const now = Date.now();

    const incoming = this.ctx.storage.sql
      .exec<{
        id: string;
        from_uid: string;
        from_nickname: string;
        from_frame: string;
        from_avatar_id: string | null;
        from_photo_url: string | null;
        type: 'friendly' | 'ranked';
        origin: 'rematch' | 'profile';
        expires_at: number;
      }>(
        "SELECT id, from_uid, from_nickname, from_frame, from_avatar_id, from_photo_url, type, origin, expires_at FROM incoming_requests WHERE status = 'pending' AND expires_at > ? LIMIT 1",
        now
      )
      .toArray();

    if (incoming.length > 0) {
      const inc = incoming[0];
      const fromPhotoUrl = normalizeGooglePhotoUrl(inc.from_photo_url);
      const msg: UserServerMessage = {
        t: 'match_request_received',
        id: inc.id,
        fromUid: inc.from_uid,
        fromNickname: inc.from_nickname,
        fromFrame: inc.from_frame,
        fromAvatarId: normalizeAvatarId(inc.from_avatar_id),
        ...(fromPhotoUrl ? { fromPhotoUrl } : {}),
        type: inc.type,
        origin: inc.origin,
        expiresAtMs: inc.expires_at,
      };
      try {
        ws.send(JSON.stringify(msg));
      } catch {}
    }

    const outgoing = this.ctx.storage.sql
      .exec<{
        id: string;
        to_uid: string;
        to_nickname: string;
        type: 'friendly' | 'ranked';
        origin: 'rematch' | 'profile';
        expires_at: number;
      }>(
        "SELECT id, to_uid, to_nickname, type, origin, expires_at FROM outgoing_requests WHERE status = 'pending' AND expires_at > ? LIMIT 1",
        now
      )
      .toArray();

    if (outgoing.length > 0) {
      const out = outgoing[0];
      const msg: UserServerMessage = {
        t: 'match_request_sent',
        id: out.id,
        toUid: out.to_uid,
        toNickname: out.to_nickname,
        type: out.type,
        origin: out.origin,
        expiresAtMs: out.expires_at,
      };
      try {
        ws.send(JSON.stringify(msg));
      } catch {}
    }
  }

  broadcastToUser(msg: UserServerMessage): void {
    const sockets = this.getWebSocketsSafe();
    const raw = JSON.stringify(msg);
    for (const ws of sockets) {
      try {
        ws.send(raw);
      } catch {}
    }
  }

  async webSocketMessage(ws: WebSocket, message: string | ArrayBuffer): Promise<void> {
    this.ensureSchema();
    if (this.isDeleted()) {
      try {
        ws.close(4001, 'account_deleted');
      } catch {}
      return;
    }

    let uid = '';
    if (typeof this.ctx?.getTags === 'function') {
      const tags = this.ctx.getTags(ws);
      uid = tags[0] ?? '';
    }
    if (!uid) {
      uid = this.getEffectiveUid();
    }
    if (!uid) return;

    // Hız sınırı: saniyede en fazla 10 mesaj
    const nowMs = Date.now();
    const att = (typeof ws.deserializeAttachment === 'function'
      ? ws.deserializeAttachment()
      : null) as { count: number; windowStart: number } | null;
    let newAtt: { count: number; windowStart: number };
    if (!att || nowMs - att.windowStart >= 1000) {
      newAtt = { count: 1, windowStart: nowMs };
    } else {
      newAtt = { count: att.count + 1, windowStart: att.windowStart };
    }
    if (typeof ws.serializeAttachment === 'function') {
      ws.serializeAttachment(newAtt);
    }
    if (newAtt.count > 10) {
      return;
    }

    const rawStr =
      typeof message === 'string' ? message : new TextDecoder().decode(message);
    const byteLen =
      typeof message === 'string'
        ? new TextEncoder().encode(message).length
        : message.byteLength;
    if (byteLen > 4096) {
      try {
        ws.close(1009, 'message_too_big');
      } catch {}
      return;
    }

    const parsed = parseUserClientMessage(rawStr, byteLen);
    if (!parsed) return;

    if (parsed.t === 'ping') {
      try {
        ws.send(JSON.stringify({ t: 'pong' }));
      } catch {}
      return;
    }

    if (parsed.t === 'presence') {
      this.ctx.storage.sql.exec(
        "INSERT OR REPLACE INTO user_presence (key, state) VALUES ('current', ?)",
        parsed.state
      );
      return;
    }

    if (parsed.t === 'send_match_request') {
      await this.handleClientSendMatchRequest(
        uid,
        parsed.origin,
        parsed.toUid,
        parsed.matchId
      );
      return;
    }

    if (parsed.t === 'accept_match_request') {
      await this.handleClientAcceptMatchRequest(uid, parsed.id);
      return;
    }

    if (parsed.t === 'decline_match_request') {
      await this.handleClientDeclineMatchRequest(uid, parsed.id);
      return;
    }

    if (parsed.t === 'cancel_match_request') {
      await this.handleClientCancelMatchRequest(uid, parsed.id);
      return;
    }

    if (parsed.t === 'room_invite_send') {
      await this.handleClientRoomInviteSend(uid, parsed.toUid, parsed.roomCode);
      return;
    }
  }

  async webSocketClose(_ws: WebSocket, _code: number, _reason: string): Promise<void> {
    const remaining = this.getWebSocketsSafe();
    if (remaining.length === 0) {
      this.ctx.storage.sql.exec("DELETE FROM user_presence WHERE key = 'current'");
    }
  }

  async webSocketError(ws: WebSocket, _error: unknown): Promise<void> {
    try {
      ws.close(1011, 'internal_error');
    } catch {}
  }

  /**
   * HTTP Fetch arayüzü desteği
   */
  async fetch(request: Request): Promise<Response> {
    const url = new URL(request.url);
    const uid = request.headers.get('X-User-Id') ?? undefined;

    if (request.headers.get('Upgrade') === 'websocket') {
      const callerUid = uid ?? request.headers.get('X-User-Id');
      if (!callerUid) {
        return new Response('Unauthorized', { status: 401 });
      }

      this.ensureSchema();
      if (this.isDeleted()) {
        return new Response('Account Deleted', { status: 410 });
      }

      const pair = new WebSocketPair();
      const [client, server] = Object.values(pair);

      if (typeof this.ctx.acceptWebSocket === 'function') {
        this.ctx.acceptWebSocket(server, [callerUid]);
      }

      if (
        typeof (this.ctx as any).setWebSocketAutoResponse === 'function' &&
        typeof (globalThis as any).WebSocketRequestResponsePair !== 'undefined'
      ) {
        try {
          (this.ctx as any).setWebSocketAutoResponse(
            new (globalThis as any).WebSocketRequestResponsePair(
              JSON.stringify({ t: 'ping' }),
              JSON.stringify({ t: 'pong' })
            )
          );
        } catch {}
      }

      this.ctx.storage.sql.exec(
        "INSERT OR REPLACE INTO user_presence (key, state) VALUES ('current', 'idle')"
      );

      this.sendInitialSnapshots(server, callerUid);

      return new Response(null, { status: 101, webSocket: client });
    }

    if (
      request.method === 'PUT' &&
      (url.pathname === '/settings' || url.pathname === '/me/settings')
    ) {
      try {
        const body = (await request.json()) as { allowMatchRequests?: unknown };
        if (typeof body?.allowMatchRequests !== 'boolean') {
          return new Response(
            JSON.stringify({
              error: 'bad_request',
              message: 'allowMatchRequests alanı boolean olmalıdır',
            }),
            { status: 400, headers: { 'Content-Type': 'application/json' } }
          );
        }
        const res = await this.updateSettings({
          allowMatchRequests: body.allowMatchRequests,
        });
        return new Response(JSON.stringify({ ok: true, ...res }), {
          status: 200,
          headers: { 'Content-Type': 'application/json' },
        });
      } catch (err) {
        const msg = err instanceof Error ? err.message : String(err);
        if (msg === 'account_deleted') {
          return new Response(
            JSON.stringify({ error: 'account_deleted', message: 'Hesap silinmiş' }),
            { status: 410, headers: { 'Content-Type': 'application/json' } }
          );
        }
        return new Response(
          JSON.stringify({ error: 'internal_error', message: msg }),
          { status: 500, headers: { 'Content-Type': 'application/json' } }
        );
      }
    }

    if (request.method === 'DELETE' && (url.pathname === '/profile' || url.pathname === '/me')) {
      const res = await this.deleteProfile(uid);
      return new Response(JSON.stringify(res), {
        status: 200,
        headers: { 'Content-Type': 'application/json' },
      });
    }

    if (request.method === 'GET' && url.pathname === '/profile') {
      try {
        const data = await this.getProfile(uid);
        return new Response(JSON.stringify(data), {
          status: 200,
          headers: { 'Content-Type': 'application/json' },
        });
      } catch (err) {
        const msg = err instanceof Error ? err.message : String(err);
        if (msg === 'guest_nickname_locked') {
          return new Response(
            JSON.stringify({
              error: 'guest_nickname_locked',
              message:
                'Misafir hesaplar takma ad değiştiremez. Özel takma ad belirlemek için Google ile giriş yapmalısın.',
            }),
            { status: 403, headers: { 'Content-Type': 'application/json' } }
          );
        }
        if (msg === 'account_deleted') {
          return new Response(
            JSON.stringify({ error: 'account_deleted', message: 'Hesap silinmiş' }),
            { status: 410, headers: { 'Content-Type': 'application/json' } }
          );
        }
        return new Response(JSON.stringify({ error: 'internal_error', message: msg }), {
          status: 500,
          headers: { 'Content-Type': 'application/json' },
        });
      }
    }

    if (request.method === 'PUT' && url.pathname === '/nickname') {
      try {
        const body = (await request.json()) as { nickname?: unknown };
        if (typeof body?.nickname !== 'string') {
          return new Response(JSON.stringify({ error: 'invalid_nickname', message: 'Metin bekleniyor' }), {
            status: 400,
            headers: { 'Content-Type': 'application/json' },
          });
        }
        const res = await this.setNickname(body.nickname, uid);
        return new Response(JSON.stringify(res), {
          status: 200,
          headers: { 'Content-Type': 'application/json' },
        });
      } catch (err) {
        const msg = err instanceof Error ? err.message : String(err);
        if (msg === 'guest_nickname_locked') {
          return new Response(
            JSON.stringify({
              error: 'guest_nickname_locked',
              message:
                'Misafir hesaplar takma ad değiştiremez. Özel takma ad belirlemek için Google ile giriş yapmalısın.',
            }),
            { status: 403, headers: { 'Content-Type': 'application/json' } }
          );
        }
        if (msg === 'account_deleted') {
          return new Response(
            JSON.stringify({ error: 'account_deleted', message: 'Hesap silinmiş' }),
            { status: 410, headers: { 'Content-Type': 'application/json' } }
          );
        }
        if (msg === 'nickname_blocked') {
          return new Response(
            JSON.stringify({
              error: 'nickname_blocked',
              message: 'Bu takma ad kullanılamaz.',
            }),
            { status: 422, headers: { 'Content-Type': 'application/json' } }
          );
        }
        return new Response(JSON.stringify({ error: 'invalid_nickname', message: msg }), {
          status: 400,
          headers: { 'Content-Type': 'application/json' },
        });
      }
    }

    if (request.method === 'POST' && url.pathname === '/reward') {
      try {
        const body = (await request.json()) as {
          matchId?: unknown;
          outcome?: unknown;
        };
        if (typeof body?.matchId !== 'string' || typeof body?.outcome !== 'string') {
          return new Response(JSON.stringify({ error: 'bad_request' }), { status: 400 });
        }
        const res = await this.applyMatchReward({
          matchId: body.matchId,
          outcome: body.outcome as MatchRewardOutcome,
          uid,
        });
        return new Response(JSON.stringify(res), {
          status: 200,
          headers: { 'Content-Type': 'application/json' },
        });
      } catch (err) {
        const msg = err instanceof Error ? err.message : String(err);
        if (msg === 'guest_nickname_locked') {
          return new Response(
            JSON.stringify({
              error: 'guest_nickname_locked',
              message:
                'Misafir hesaplar takma ad değiştiremez. Özel takma ad belirlemek için Google ile giriş yapmalısın.',
            }),
            { status: 403, headers: { 'Content-Type': 'application/json' } }
          );
        }
        if (msg === 'account_deleted') {
          return new Response(
            JSON.stringify({ error: 'account_deleted', message: 'Hesap silinmiş' }),
            { status: 410, headers: { 'Content-Type': 'application/json' } }
          );
        }
        return new Response(JSON.stringify({ error: 'reward_error', message: msg }), {
          status: 500,
          headers: { 'Content-Type': 'application/json' },
        });
      }
    }

    if (request.method === 'POST' && url.pathname === '/admin/grant') {
      try {
        const body = (await request.json().catch(() => ({}))) as {
          uid?: unknown;
          coins?: unknown;
          frameIds?: unknown;
          energy?: unknown;
        };
        const res = await this.adminGrant({
          uid: typeof body.uid === 'string' ? body.uid : uid,
          coins: typeof body.coins === 'number' ? body.coins : undefined,
          frameIds: Array.isArray(body.frameIds) ? (body.frameIds as string[]) : undefined,
          energy: typeof body.energy === 'number' ? body.energy : undefined,
        });
        if (!res.success) {
          if (res.error === 'account_deleted') {
            return new Response(JSON.stringify({ error: 'account_deleted', message: 'Hesap silinmiş' }), {
              status: 410,
              headers: { 'Content-Type': 'application/json' },
            });
          }
          return new Response(JSON.stringify({ error: res.error }), {
            status: 400,
            headers: { 'Content-Type': 'application/json' },
          });
        }
        return new Response(JSON.stringify(res), {
          status: 200,
          headers: { 'Content-Type': 'application/json' },
        });
      } catch (err) {
        const msg = err instanceof Error ? err.message : String(err);
        return new Response(JSON.stringify({ error: 'internal_error', message: msg }), {
          status: 500,
          headers: { 'Content-Type': 'application/json' },
        });
      }
    }

    return new Response('Not Found', { status: 404 });
  }

  private getAdRewardsStatusInternal(nowMs: number): AdRewardsStatus {
    const adsCfg = getEconomyConfig(this.env).ads;
    const minIntervalMs = adsCfg.minIntervalSeconds * 1000;
    const dayKey = getAdRewardDayKey(nowMs);

    const dailyRows = this.ctx.storage.sql
      .exec<{ reward_type: string; count: number }>(
        'SELECT reward_type, count FROM ad_rewards_daily WHERE day_key = ?',
        dayKey
      )
      .toArray();

    const usedByPlacement: Record<AdPlacement, number> = {
      win_double: 0,
      loss_breath: 0,
      wall_energy: 0,
      store_coins: 0,
    };

    for (const r of dailyRows) {
      const count = Number(r.count ?? 0);
      if (isValidAdPlacement(r.reward_type)) {
        usedByPlacement[r.reward_type] = count;
      }
    }

    const totalUsed = AD_PLACEMENTS.reduce(
      (sum, p) => sum + usedByPlacement[p],
      0
    );
    const totalRemaining = Math.max(0, adsCfg.totalDailyCap - totalUsed);

    const lastRows = this.ctx.storage.sql
      .exec<{ reward_type: string; last_created_at: number | null }>(
        'SELECT reward_type, MAX(created_at) AS last_created_at FROM processed_ad_rewards GROUP BY reward_type'
      )
      .toArray();

    let lastCreatedAt: number | null = null;
    let lastStoreCoinsAt: number | null = null;
    for (const r of lastRows) {
      if (r.last_created_at === null) continue;
      const ts = Number(r.last_created_at);
      if (lastCreatedAt === null || ts > lastCreatedAt) {
        lastCreatedAt = ts;
      }
      if (r.reward_type === 'store_coins' || r.reward_type === 'coins') {
        if (lastStoreCoinsAt === null || ts > lastStoreCoinsAt) {
          lastStoreCoinsAt = ts;
        }
      }
    }

    const storeCoinsCooldownMs =
      adsCfg.placementCooldownSeconds.store_coins * 1000;
    const storeCoinsNextClaimAtMs =
      lastStoreCoinsAt !== null &&
      storeCoinsCooldownMs > 0 &&
      lastStoreCoinsAt + storeCoinsCooldownMs > nowMs
        ? lastStoreCoinsAt + storeCoinsCooldownMs
        : null;

    const placements = {
      win_double: {
        remaining: Math.max(0, adsCfg.placements.win_double - usedByPlacement.win_double),
        cap: adsCfg.placements.win_double,
        nextClaimAtMs: null,
      },
      loss_breath: {
        remaining: Math.max(0, adsCfg.placements.loss_breath - usedByPlacement.loss_breath),
        cap: adsCfg.placements.loss_breath,
        nextClaimAtMs: null,
      },
      wall_energy: {
        remaining: Math.max(0, adsCfg.placements.wall_energy - usedByPlacement.wall_energy),
        cap: adsCfg.placements.wall_energy,
        nextClaimAtMs: null,
      },
      store_coins: {
        remaining: Math.max(0, adsCfg.placements.store_coins - usedByPlacement.store_coins),
        cap: adsCfg.placements.store_coins,
        nextClaimAtMs: storeCoinsNextClaimAtMs,
      },
    };

    const nextClaimAtMs =
      lastCreatedAt !== null && minIntervalMs > 0 && lastCreatedAt + minIntervalMs > nowMs
        ? lastCreatedAt + minIntervalMs
        : null;

    return {
      enabled: adsCfg.enabled,
      energy: {
        remaining: placements.wall_energy.remaining,
        cap: placements.wall_energy.cap,
      },
      coins: {
        remaining: placements.store_coins.remaining,
        cap: placements.store_coins.cap,
      },
      nextClaimAtMs,
      energyAmount: adsCfg.amounts.wallEnergy,
      coinsAmount: adsCfg.amounts.storeCoins,
      totalRemaining,
      totalCap: adsCfg.totalDailyCap,
      placements,
      amounts: {
        wallEnergy: adsCfg.amounts.wallEnergy,
        storeCoins: adsCfg.amounts.storeCoins,
        lossBreathCoins: adsCfg.amounts.lossBreathCoins,
        lossBreathEnergy: adsCfg.amounts.lossBreathEnergy,
      },
      minViewSeconds: adsCfg.minViewSeconds,
      ssvRequired: isAdSsvRequired(this.env),
    };
  }

  private buildEnergyStateInTransaction(effectiveUid: string, nowMs: number): EnergyState {
    const enabled = isEnergyEnabledForUser(this.env, effectiveUid);
    const maxEnergy = getEnergyMax(this.env);
    const regenMinutes = getEnergyRegenMinutes(this.env);

    const rows = this.ctx.storage.sql
      .exec<{ energy?: number; energy_updated_at?: number }>(
        'SELECT energy, energy_updated_at FROM profiles LIMIT 1'
      )
      .toArray();

    const savedEnergy =
      rows.length > 0 && rows[0].energy !== undefined && rows[0].energy !== null
        ? Number(rows[0].energy)
        : maxEnergy;
    const savedUpdatedAt =
      rows.length > 0 &&
      rows[0].energy_updated_at !== undefined &&
      rows[0].energy_updated_at !== null
        ? Number(rows[0].energy_updated_at)
        : 0;

    const regen = calculateRegeneratedEnergy(
      savedEnergy,
      savedUpdatedAt,
      nowMs,
      maxEnergy,
      regenMinutes
    );

    if (regen.gained > 0) {
      this.ctx.storage.sql.exec(
        'UPDATE profiles SET energy = ?, energy_updated_at = ?',
        regen.current,
        regen.updatedAtMs
      );
    }

    if (!enabled) {
      return {
        enabled: false,
        current: maxEnergy,
        max: maxEnergy,
        nextEnergyAtMs: null,
        regenSeconds: regenMinutes * 60,
        packs: [],
      };
    }

    const energyCfg = getEconomyConfig(this.env).energy;
    const dayKey = getIstanbulDayKey(nowMs);
    const dpRow = this.ctx.storage.sql
      .exec<{ energy_bought: number }>(
        'SELECT energy_bought FROM daily_progress WHERE day_key = ? LIMIT 1',
        dayKey
      )
      .toArray()[0];
    const boughtToday = dpRow?.energy_bought ?? 0;
    const remainingToday = Math.max(0, energyCfg.coinPurchaseDailyCap - boughtToday);

    return {
      enabled: true,
      current: regen.current,
      max: maxEnergy,
      nextEnergyAtMs: regen.nextEnergyAtMs,
      regenSeconds: regenMinutes * 60,
      packs: buildEnergyPacks(this.env, regen.current, remainingToday),
      coinPurchase: {
        remainingToday,
        cap: energyCfg.coinPurchaseDailyCap,
      },
    };
  }

  private verifyMatchAdEligibilityInTransaction(params: {
    readonly placement: 'win_double' | 'loss_breath';
    readonly matchId: string | null | undefined;
    readonly nowMs: number;
  }):
    | { readonly ok: true; readonly coinsAmount?: number }
    | {
        readonly ok: false;
        readonly error:
          | 'match_required'
          | 'match_not_eligible'
          | 'match_window_expired'
          | 'already_claimed';
      } {
    const matchId = typeof params.matchId === 'string' ? params.matchId.trim() : '';
    if (!matchId) {
      return { ok: false, error: 'match_required' };
    }

    const existingClaim = this.ctx.storage.sql
      .exec<{ match_id: string }>(
        'SELECT match_id FROM ad_match_claims WHERE match_id = ? AND placement = ? LIMIT 1',
        matchId,
        params.placement
      )
      .toArray();
    if (existingClaim.length > 0) {
      return { ok: false, error: 'already_claimed' };
    }

    const adsCfg = getEconomyConfig(this.env).ads;
    const reasons =
      params.placement === 'win_double'
        ? "('match_win', 'solo_win', 'match_disconnect_win')"
        : "('match_loss', 'solo_loss')";

    const row = this.ctx.storage.sql
      .exec<{ delta: number; created_at: number }>(
        `SELECT delta, created_at FROM economy_ledger
         WHERE currency = 'coins' AND ref_id = ? AND reason IN ${reasons}
         ORDER BY id DESC LIMIT 1`,
        matchId
      )
      .toArray()[0];

    if (!row) {
      return { ok: false, error: 'match_not_eligible' };
    }

    const ageMs = params.nowMs - Number(row.created_at);
    if (ageMs > adsCfg.matchWindowSeconds * 1000) {
      return { ok: false, error: 'match_window_expired' };
    }

    if (params.placement === 'win_double') {
      const coinsAmount = Math.min(
        adsCfg.amounts.winDoubleMaxCoins,
        Math.max(0, Number(row.delta))
      );
      if (coinsAmount <= 0) {
        return { ok: false, error: 'match_not_eligible' };
      }
      return { ok: true, coinsAmount };
    }

    return { ok: true };
  }

  private checkEnergyNotFullInTransaction(nowMs: number): boolean {
    const maxEnergy = getEnergyMax(this.env);
    const regenMinutes = getEnergyRegenMinutes(this.env);
    const energyRows = this.ctx.storage.sql
      .exec<{ energy?: number; energy_updated_at?: number }>(
        'SELECT energy, energy_updated_at FROM profiles LIMIT 1'
      )
      .toArray();

    const savedEnergy =
      energyRows.length > 0 &&
      energyRows[0].energy !== undefined &&
      energyRows[0].energy !== null
        ? Number(energyRows[0].energy)
        : maxEnergy;
    const savedUpdatedAt =
      energyRows.length > 0 &&
      energyRows[0].energy_updated_at !== undefined &&
      energyRows[0].energy_updated_at !== null
        ? Number(energyRows[0].energy_updated_at)
        : 0;

    const regen = calculateRegeneratedEnergy(
      savedEnergy,
      savedUpdatedAt,
      nowMs,
      maxEnergy,
      regenMinutes
    );

    return regen.current < maxEnergy;
  }

  private addAdEnergyInTransaction(params: {
    readonly addAmount: number;
    readonly reason: LedgerReason;
    readonly refId: string;
    readonly nowMs: number;
  }): { readonly ok: true; readonly gained: number } | { readonly ok: false; readonly error: 'energy_full' } {
    const maxEnergy = getEnergyMax(this.env);
    const regenMinutes = getEnergyRegenMinutes(this.env);
    const energyRows = this.ctx.storage.sql
      .exec<{ energy?: number; energy_updated_at?: number }>(
        'SELECT energy, energy_updated_at FROM profiles LIMIT 1'
      )
      .toArray();

    const savedEnergy =
      energyRows.length > 0 &&
      energyRows[0].energy !== undefined &&
      energyRows[0].energy !== null
        ? Number(energyRows[0].energy)
        : maxEnergy;
    const savedUpdatedAt =
      energyRows.length > 0 &&
      energyRows[0].energy_updated_at !== undefined &&
      energyRows[0].energy_updated_at !== null
        ? Number(energyRows[0].energy_updated_at)
        : 0;

    const regen = calculateRegeneratedEnergy(
      savedEnergy,
      savedUpdatedAt,
      params.nowMs,
      maxEnergy,
      regenMinutes
    );

    if (regen.current >= maxEnergy) {
      return { ok: false, error: 'energy_full' };
    }

    const newEnergy = Math.min(maxEnergy, regen.current + params.addAmount);
    const newUpdatedAtMs = newEnergy >= maxEnergy ? params.nowMs : regen.updatedAtMs;
    this.ctx.storage.sql.exec(
      'UPDATE profiles SET energy = ?, energy_updated_at = ?',
      newEnergy,
      newUpdatedAtMs
    );
    const gained = newEnergy - regen.current;
    this.recordLedgerEntry(
      'energy',
      gained,
      newEnergy,
      params.reason,
      params.refId,
      params.nowMs
    );
    return { ok: true, gained };
  }

  /**
   * Ödüllü reklam oturumu başlatır (nonce token üretir ve ön kontrolleri yapar).
   */
  async startAdSession(params: {
    readonly placement: AdPlacement;
    readonly matchId?: string;
    readonly rewardKind?: AdRewardKind;
    readonly uid?: string;
    readonly nowMs?: number;
  }): Promise<StartAdSessionResult> {
    const nowMs = params.nowMs ?? Date.now();
    this.ensureSchema(nowMs);

    if (this.isDeleted()) {
      throw new Error('account_deleted');
    }

    if (!isValidAdPlacement(params.placement)) {
      return { ok: false, error: 'invalid_placement' };
    }

    const profile = await this.getProfile(params.uid, 0, undefined, nowMs);
    const effectiveUid = profile.uid;

    return this.runInTransaction(() => {
      const adsCfg = getEconomyConfig(this.env).ads;
      if (!adsCfg.enabled) {
        return { ok: false, error: 'ads_disabled' };
      }

      const status = this.getAdRewardsStatusInternal(nowMs);
      const placementQuota = status.placements[params.placement];
      const effectiveNextClaimAtMs = Math.max(
        status.nextClaimAtMs ?? 0,
        placementQuota.nextClaimAtMs ?? 0
      );
      if (effectiveNextClaimAtMs > nowMs) {
        const retryAfterSeconds = Math.max(
          1,
          Math.ceil((effectiveNextClaimAtMs - nowMs) / 1000)
        );
        return {
          ok: false,
          error: 'too_soon',
          retryAfterSeconds,
          nextClaimAtMs: effectiveNextClaimAtMs,
          adRewards: status,
        };
      }

      if (status.totalRemaining <= 0 || placementQuota.remaining <= 0) {
        return {
          ok: false,
          error: 'daily_limit_reached',
          adRewards: status,
        };
      }

      if (params.placement === 'win_double' || params.placement === 'loss_breath') {
        const elig = this.verifyMatchAdEligibilityInTransaction({
          placement: params.placement,
          matchId: params.matchId,
          nowMs,
        });
        if (!elig.ok) {
          return { ok: false, error: elig.error, adRewards: status };
        }
        if (
          params.placement === 'loss_breath' &&
          params.rewardKind === 'energy' &&
          !this.checkEnergyNotFullInTransaction(nowMs)
        ) {
          return { ok: false, error: 'energy_full', adRewards: status };
        }
      } else if (
        params.placement === 'wall_energy' &&
        !this.checkEnergyNotFullInTransaction(nowMs)
      ) {
        return { ok: false, error: 'energy_full', adRewards: status };
      }

      const chars = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-';
      const bytes = new Uint8Array(24);
      crypto.getRandomValues(bytes);
      let rand = '';
      for (let i = 0; i < 24; i++) {
        rand += chars[bytes[i] % chars.length];
      }
      const token = `ad_${rand}`;
      const expiresAtMs = nowMs + adsCfg.tokenTtlSeconds * 1000;
      const refId =
        typeof params.matchId === 'string' && params.matchId.trim().length > 0
          ? params.matchId.trim()
          : null;

      this.ctx.storage.sql.exec(
        'INSERT INTO ad_sessions (token, uid, placement, ref_id, issued_at, used) VALUES (?, ?, ?, ?, ?, 0)',
        token,
        effectiveUid,
        params.placement,
        refId,
        nowMs
      );

      // Süresi geçmiş eski oturumları temizle
      this.ctx.storage.sql.exec(
        'DELETE FROM ad_sessions WHERE issued_at < ?',
        nowMs - adsCfg.tokenTtlSeconds * 2000
      );

      return {
        ok: true,
        token,
        expiresAtMs,
        placement: params.placement,
      };
    });
  }

  /**
   * AdMob SSV callback doğrulaması sonrası oturumu `ssv_verified = 1` olarak işaretler.
   * Aynı transaction_id tekrar gelirse yan etki olmadan `duplicate_tx` döner.
   */
  async markAdSessionSsvVerified(params: {
    readonly token: string;
    readonly uid: string;
    readonly transactionId: string;
    readonly timestampMs: number;
    readonly nowMs?: number;
  }): Promise<{
    readonly ok: boolean;
    readonly status:
      | 'verified'
      | 'duplicate_tx'
      | 'account_deleted'
      | 'unknown_token'
      | 'uid_mismatch'
      | 'token_expired'
      | 'timestamp_out_of_range';
  }> {
    const nowMs = params.nowMs ?? Date.now();
    this.ensureSchema(nowMs);

    if (this.isDeleted()) {
      return { ok: false, status: 'account_deleted' };
    }

    return this.runInTransaction(() => {
      const existingTx = this.ctx.storage.sql
        .exec<{ transaction_id: string }>(
          'SELECT transaction_id FROM processed_ssv_transactions WHERE transaction_id = ? LIMIT 1',
          params.transactionId
        )
        .toArray();
      if (existingTx.length > 0) {
        return { ok: true, status: 'duplicate_tx' as const };
      }

      const toleranceMs = getAdSsvTimestampToleranceSeconds(this.env) * 1000;
      if (
        !Number.isFinite(params.timestampMs) ||
        Math.abs(nowMs - params.timestampMs) > toleranceMs
      ) {
        return { ok: false, status: 'timestamp_out_of_range' as const };
      }

      const session = this.ctx.storage.sql
        .exec<{
          token: string;
          uid: string;
          issued_at: number;
          ssv_verified: number | null;
        }>(
          'SELECT token, uid, issued_at, ssv_verified FROM ad_sessions WHERE token = ? LIMIT 1',
          params.token
        )
        .toArray()[0];

      if (!session) {
        return { ok: false, status: 'unknown_token' as const };
      }

      if (session.uid !== params.uid) {
        return { ok: false, status: 'uid_mismatch' as const };
      }

      const adsCfg = getEconomyConfig(this.env).ads;
      if (nowMs > Number(session.issued_at) + adsCfg.tokenTtlSeconds * 1000) {
        return { ok: false, status: 'token_expired' as const };
      }

      this.ctx.storage.sql.exec(
        `UPDATE ad_sessions
         SET ssv_verified = 1,
             ssv_transaction_id = COALESCE(ssv_transaction_id, ?),
             ssv_verified_at = COALESCE(ssv_verified_at, ?)
         WHERE token = ?`,
        params.transactionId,
        nowMs,
        params.token
      );

      this.ctx.storage.sql.exec(
        'INSERT OR IGNORE INTO processed_ssv_transactions (transaction_id, processed_at) VALUES (?, ?)',
        params.transactionId,
        nowMs
      );

      // 7 günden eski işlenmiş SSV transaction kayıtlarını buda
      const pruneCutoffMs = nowMs - 7 * 24 * 60 * 60 * 1000;
      this.ctx.storage.sql.exec(
        'DELETE FROM processed_ssv_transactions WHERE processed_at < ?',
        pruneCutoffMs
      );

      return { ok: true, status: 'verified' as const };
    });
  }

  /**
   * Ödüllü reklam talebini hem yeni nonce token (`{ token, rewardKind? }`)
   * hem de geriye dönük uyumlu eski biçim (`{ type, claimId }`) ile atomik olarak işler.
   */
  async claimAdReward(params: {
    readonly token?: string;
    readonly rewardKind?: AdRewardKind;
    readonly type?: AdRewardType;
    readonly claimId?: string;
    readonly uid?: string;
    readonly nowMs?: number;
  }): Promise<ClaimAdRewardResult> {
    const nowMs = params.nowMs ?? Date.now();
    this.ensureSchema(nowMs);

    if (this.isDeleted()) {
      throw new Error('account_deleted');
    }

    const isTokenFlow = params.token !== undefined;
    if (isTokenFlow) {
      if (!isValidAdToken(params.token)) {
        return { ok: false, error: 'invalid_token' };
      }
    } else {
      if (!isAdLegacyClaimEnabled(this.env)) {
        return { ok: false, error: 'legacy_flow_deprecated' };
      }
      if (params.type !== 'energy' && params.type !== 'coins') {
        return { ok: false, error: 'invalid_type' };
      }
      if (!isValidAdClaimId(params.claimId)) {
        return { ok: false, error: 'invalid_claim_id' };
      }
    }

    const profile = await this.getProfile(params.uid, 0, undefined, nowMs);
    const effectiveUid = profile.uid;

    return this.runInTransaction(() => {
      const adsCfg = getEconomyConfig(this.env).ads;
      if (!adsCfg.enabled) {
        return { ok: false, error: 'ads_disabled' };
      }

      let placement: AdPlacement;
      let matchId: string | null = null;
      let idempotencyKey: string;

      if (isTokenFlow) {
        const session = this.ctx.storage.sql
          .exec<{
            token: string;
            uid: string;
            placement: string;
            ref_id: string | null;
            issued_at: number;
            used: number;
            result_json: string | null;
            ssv_verified: number | null;
          }>(
            'SELECT token, uid, placement, ref_id, issued_at, used, result_json, ssv_verified FROM ad_sessions WHERE token = ? LIMIT 1',
            params.token!
          )
          .toArray()[0];

        if (!session || session.uid !== effectiveUid || !isValidAdPlacement(session.placement)) {
          return { ok: false, error: 'invalid_token' };
        }

        if (session.used === 1) {
          let prevReward = { coins: 0, energy: 0 };
          if (session.result_json) {
            try {
              const parsed = JSON.parse(session.result_json) as {
                coins?: number;
                energy?: number;
              };
              prevReward = {
                coins: Number(parsed.coins ?? 0),
                energy: Number(parsed.energy ?? 0),
              };
            } catch {}
          }
          const coinRows = this.ctx.storage.sql
            .exec<{ coins: number }>('SELECT coins FROM profiles LIMIT 1')
            .toArray();
          const currentCoins = coinRows.length > 0 ? Number(coinRows[0].coins) : 0;
          const energyState = this.buildEnergyStateInTransaction(effectiveUid, nowMs);
          const status = this.getAdRewardsStatusInternal(nowMs);
          return {
            ok: true,
            placement: session.placement,
            granted: false,
            alreadyProcessed: true,
            reward: prevReward,
            coins: currentCoins,
            energy: energyState,
            adRewards: status,
            remainingToday: {
              energy: status.energy.remaining,
              coins: status.coins.remaining,
            },
            nextClaimAtMs: status.nextClaimAtMs,
          };
        }

        if (nowMs > Number(session.issued_at) + adsCfg.tokenTtlSeconds * 1000) {
          return { ok: false, error: 'token_expired' };
        }

        if (isAdSsvRequired(this.env) && Number(session.ssv_verified ?? 0) !== 1) {
          return {
            ok: false,
            error: 'ssv_pending',
            retryAfterSeconds: 2,
          };
        }

        const minViewMs = adsCfg.minViewSeconds * 1000;
        if (minViewMs > 0 && nowMs - Number(session.issued_at) < minViewMs) {
          const retryAfterSeconds = Math.max(
            1,
            Math.ceil((Number(session.issued_at) + minViewMs - nowMs) / 1000)
          );
          return { ok: false, error: 'too_early', retryAfterSeconds };
        }

        placement = session.placement;
        matchId = session.ref_id;
        idempotencyKey = session.token;
      } else {
        placement = params.type === 'energy' ? 'wall_energy' : 'store_coins';
        idempotencyKey = params.claimId!;

        const existing = this.ctx.storage.sql
          .exec<{ reward_type: string; amount: number }>(
            'SELECT reward_type, amount FROM processed_ad_rewards WHERE reward_id = ? LIMIT 1',
            idempotencyKey
          )
          .toArray();

        if (existing.length > 0) {
          const coinRows = this.ctx.storage.sql
            .exec<{ coins: number }>('SELECT coins FROM profiles LIMIT 1')
            .toArray();
          const currentCoins = coinRows.length > 0 ? Number(coinRows[0].coins) : 0;
          const energyState = this.buildEnergyStateInTransaction(effectiveUid, nowMs);
          const status = this.getAdRewardsStatusInternal(nowMs);
          const prevAmt = Number(existing[0].amount ?? 0);
          return {
            ok: true,
            type: params.type,
            placement,
            granted: false,
            alreadyProcessed: true,
            reward:
              params.type === 'energy'
                ? { coins: 0, energy: prevAmt }
                : { coins: prevAmt, energy: 0 },
            coins: currentCoins,
            energy: energyState,
            adRewards: status,
            remainingToday: {
              energy: status.energy.remaining,
              coins: status.coins.remaining,
            },
            nextClaimAtMs: status.nextClaimAtMs,
          };
        }
      }

      const statusBefore = this.getAdRewardsStatusInternal(nowMs);
      const placementQuota = statusBefore.placements[placement];
      const effectiveNextClaimAtMs = Math.max(
        statusBefore.nextClaimAtMs ?? 0,
        placementQuota.nextClaimAtMs ?? 0
      );
      if (effectiveNextClaimAtMs > nowMs) {
        const retryAfterSeconds = Math.max(
          1,
          Math.ceil((effectiveNextClaimAtMs - nowMs) / 1000)
        );
        return {
          ok: false,
          error: 'too_soon',
          retryAfterSeconds,
          nextClaimAtMs: effectiveNextClaimAtMs,
          adRewards: statusBefore,
        };
      }

      if (statusBefore.totalRemaining <= 0 || placementQuota.remaining <= 0) {
        return {
          ok: false,
          error: 'daily_limit_reached',
          remainingToday: {
            energy: statusBefore.energy.remaining,
            coins: statusBefore.coins.remaining,
          },
          adRewards: statusBefore,
        };
      }

      let coinsDelta = 0;
      let energyDelta = 0;
      const ledgerRefId = matchId ? `${idempotencyKey}:${matchId}` : idempotencyKey;

      if (placement === 'win_double') {
        const elig = this.verifyMatchAdEligibilityInTransaction({
          placement: 'win_double',
          matchId,
          nowMs,
        });
        if (!elig.ok) {
          return { ok: false, error: elig.error, adRewards: statusBefore };
        }
        coinsDelta = elig.coinsAmount ?? 0;
        this.ctx.storage.sql.exec(
          'UPDATE profiles SET coins = coins + ?',
          coinsDelta
        );
        const coinRows = this.ctx.storage.sql
          .exec<{ coins: number }>('SELECT coins FROM profiles LIMIT 1')
          .toArray();
        const balanceAfter = coinRows.length > 0 ? coinRows[0].coins : coinsDelta;
        this.recordLedgerEntry(
          'coins',
          coinsDelta,
          balanceAfter,
          'ad_win_double',
          ledgerRefId,
          nowMs
        );
      } else if (placement === 'loss_breath') {
        if (params.rewardKind !== 'coins' && params.rewardKind !== 'energy') {
          return { ok: false, error: 'invalid_reward_kind', adRewards: statusBefore };
        }
        const elig = this.verifyMatchAdEligibilityInTransaction({
          placement: 'loss_breath',
          matchId,
          nowMs,
        });
        if (!elig.ok) {
          return { ok: false, error: elig.error, adRewards: statusBefore };
        }
        if (params.rewardKind === 'energy') {
          const energyRes = this.addAdEnergyInTransaction({
            addAmount: adsCfg.amounts.lossBreathEnergy,
            reason: 'ad_loss_breath_energy',
            refId: ledgerRefId,
            nowMs,
          });
          if (!energyRes.ok) {
            return { ok: false, error: energyRes.error, adRewards: statusBefore };
          }
          energyDelta = energyRes.gained;
        } else {
          coinsDelta = adsCfg.amounts.lossBreathCoins;
          this.ctx.storage.sql.exec(
            'UPDATE profiles SET coins = coins + ?',
            coinsDelta
          );
          const coinRows = this.ctx.storage.sql
            .exec<{ coins: number }>('SELECT coins FROM profiles LIMIT 1')
            .toArray();
          const balanceAfter = coinRows.length > 0 ? coinRows[0].coins : coinsDelta;
          this.recordLedgerEntry(
            'coins',
            coinsDelta,
            balanceAfter,
            'ad_loss_breath_coins',
            ledgerRefId,
            nowMs
          );
        }
      } else if (placement === 'wall_energy') {
        const energyRes = this.addAdEnergyInTransaction({
          addAmount: adsCfg.amounts.wallEnergy,
          reason: 'ad_wall_energy',
          refId: ledgerRefId,
          nowMs,
        });
        if (!energyRes.ok) {
          return { ok: false, error: energyRes.error, adRewards: statusBefore };
        }
        energyDelta = energyRes.gained;
      } else {
        coinsDelta = adsCfg.amounts.storeCoins;
        this.ctx.storage.sql.exec(
          'UPDATE profiles SET coins = coins + ?',
          coinsDelta
        );
        const coinRows = this.ctx.storage.sql
          .exec<{ coins: number }>('SELECT coins FROM profiles LIMIT 1')
          .toArray();
        const balanceAfter = coinRows.length > 0 ? coinRows[0].coins : coinsDelta;
        this.recordLedgerEntry(
          'coins',
          coinsDelta,
          balanceAfter,
          'ad_store_coins',
          ledgerRefId,
          nowMs
        );
      }

      this.pruneEconomyLedgerIfDue(nowMs);

      const dayKey = getAdRewardDayKey(nowMs);
      this.ctx.storage.sql.exec(
        `INSERT INTO ad_rewards_daily (day_key, reward_type, count) VALUES (?, ?, 1)
         ON CONFLICT(day_key, reward_type) DO UPDATE SET count = count + 1`,
        dayKey,
        placement
      );

      if ((placement === 'win_double' || placement === 'loss_breath') && matchId) {
        this.ctx.storage.sql.exec(
          'INSERT OR IGNORE INTO ad_match_claims (match_id, placement, claimed_at) VALUES (?, ?, ?)',
          matchId,
          placement,
          nowMs
        );
      }

      const grantedAmount = coinsDelta > 0 ? coinsDelta : energyDelta;
      this.ctx.storage.sql.exec(
        'INSERT INTO processed_ad_rewards (reward_id, reward_type, amount, created_at) VALUES (?, ?, ?, ?)',
        idempotencyKey,
        placement,
        grantedAmount,
        nowMs
      );

      if (isTokenFlow) {
        this.ctx.storage.sql.exec(
          'UPDATE ad_sessions SET used = 1, result_json = ? WHERE token = ?',
          JSON.stringify({ coins: coinsDelta, energy: energyDelta }),
          idempotencyKey
        );
      }

      this.ctx.storage.sql.exec(
        `DELETE FROM processed_ad_rewards
         WHERE reward_id NOT IN (
           SELECT reward_id FROM processed_ad_rewards ORDER BY created_at DESC LIMIT 100
         )`
      );

      const cutoffDayKey = getAdRewardDayKey(nowMs - 7 * 24 * 60 * 60 * 1000);
      this.ctx.storage.sql.exec(
        'DELETE FROM ad_rewards_daily WHERE day_key < ?',
        cutoffDayKey
      );

      const coinRows = this.ctx.storage.sql
        .exec<{ coins: number }>('SELECT coins FROM profiles LIMIT 1')
        .toArray();
      const updatedCoins = coinRows.length > 0 ? Number(coinRows[0].coins) : 0;
      const updatedEnergy = this.buildEnergyStateInTransaction(effectiveUid, nowMs);
      const updatedStatus = this.getAdRewardsStatusInternal(nowMs);

      return {
        ok: true,
        ...(params.type ? { type: params.type } : {}),
        placement,
        granted: true,
        reward: { coins: coinsDelta, energy: energyDelta },
        coins: updatedCoins,
        energy: updatedEnergy,
        adRewards: updatedStatus,
        remainingToday: {
          energy: updatedStatus.energy.remaining,
          coins: updatedStatus.coins.remaining,
        },
        nextClaimAtMs: updatedStatus.nextClaimAtMs,
      };
    });
  }

  private getDailyCalendarStatusInternal(nowMs: number): DailyCalendarStatus {
    const calCfg = getEconomyConfig(this.env).dailyCalendar;
    const rows = this.ctx.storage.sql
      .exec<{ calendar_day_index: number | null; last_calendar_claim_day_key: string | null }>(
        'SELECT calendar_day_index, last_calendar_claim_day_key FROM profiles LIMIT 1'
      )
      .toArray();
    const rawIndex = rows.length > 0 ? Number(rows[0].calendar_day_index ?? 0) : 0;
    const dayIndex = ((rawIndex % 7) + 7) % 7;
    const lastClaimDayKey = rows.length > 0 ? rows[0].last_calendar_claim_day_key : null;
    const todayKey = getIstanbulDayKey(nowMs);
    const claimedToday = lastClaimDayKey === todayKey;
    const canClaimToday = calCfg.enabled && !claimedToday;
    const todayReward = calCfg.rewards[dayIndex] ?? calCfg.rewards[0];

    return {
      enabled: calCfg.enabled,
      dayIndex,
      canClaimToday,
      claimedToday,
      todayReward,
      rewards: calCfg.rewards,
      nextResetAtMs: getNextIstanbulMidnightMs(nowMs),
    };
  }

  async claimDailyCalendar(params: {
    uid?: string;
    nowMs?: number;
  } = {}): Promise<ClaimDailyCalendarResult> {
    const nowMs = params.nowMs ?? Date.now();
    this.ensureSchema(nowMs);
    if (this.isDeleted()) {
      throw new Error('account_deleted');
    }
    const effectiveUid =
      params.uid && params.uid.trim().length > 0 ? params.uid.trim() : 'unknown';

    const existing = this.ctx.storage.sql
      .exec<{ uid: string }>('SELECT uid FROM profiles LIMIT 1')
      .toArray();
    if (existing.length === 0) {
      await this.getProfile(effectiveUid, 0, false, nowMs);
    }

    return this.runInTransaction(() => {
      const calCfg = getEconomyConfig(this.env).dailyCalendar;
      if (!calCfg.enabled) {
        return {
          ok: false,
          error: 'calendar_disabled',
          dailyCalendar: this.getDailyCalendarStatusInternal(nowMs),
        };
      }

      const statusBefore = this.getDailyCalendarStatusInternal(nowMs);
      if (statusBefore.claimedToday) {
        return {
          ok: false,
          error: 'already_claimed',
          dailyCalendar: statusBefore,
        };
      }

      const todayKey = getIstanbulDayKey(nowMs);
      const reward = statusBefore.todayReward;
      let grantedCoins = 0;
      let grantedEnergy = 0;

      if (reward.coins > 0) {
        this.ctx.storage.sql.exec(
          'UPDATE profiles SET coins = coins + ?',
          reward.coins
        );
        const coinRows = this.ctx.storage.sql
          .exec<{ coins: number }>('SELECT coins FROM profiles LIMIT 1')
          .toArray();
        const newCoins = coinRows.length > 0 ? Number(coinRows[0].coins) : 0;
        grantedCoins = reward.coins;
        this.recordLedgerEntry(
          'coins',
          grantedCoins,
          newCoins,
          'calendar_coins',
          todayKey,
          nowMs
        );
      }

      if (reward.energy > 0) {
        const granted = this.grantEnergyInTransaction({
          uid: effectiveUid,
          amount: reward.energy,
          reason: 'calendar_energy',
          refId: todayKey,
          nowMs,
        });
        grantedEnergy = granted.gained;
      }

      const dayIndexAfter = (statusBefore.dayIndex + 1) % 7;
      this.ctx.storage.sql.exec(
        'UPDATE profiles SET calendar_day_index = ?, last_calendar_claim_day_key = ?',
        dayIndexAfter,
        todayKey
      );

      const finalCoinRows = this.ctx.storage.sql
        .exec<{ coins: number }>('SELECT coins FROM profiles LIMIT 1')
        .toArray();
      const balance = finalCoinRows.length > 0 ? Number(finalCoinRows[0].coins) : 0;
      const energyState = this.buildEnergyStateInTransaction(effectiveUid, nowMs);
      const dailyCalendar = this.getDailyCalendarStatusInternal(nowMs);

      return {
        ok: true,
        coins: grantedCoins,
        energy: grantedEnergy,
        dayIndexAfter,
        balance,
        energyState,
        dailyCalendar,
      };
    });
  }

  /**
   * Kimliksiz itiraz/öneri için kullanıcı bazlı günlük kota ve gün içi tekrar kontrolü.
   * Eski günlerin kayıtları her çağrıda temizlenir; bu veri yalnızca gün içi spam/tekrar engeli içindir.
   */
  async recordDailyObjection(params: {
    readonly objectionKey: string;
    readonly maxDaily: number;
    readonly nowMs?: number;
  }): Promise<
    | { readonly ok: true; readonly duplicate: boolean }
    | { readonly ok: false; readonly error: 'daily_limit_exceeded' | 'account_deleted' }
  > {
    this.ensureSchema();

    const tombstoneRows = this.ctx.storage.sql
      .exec<{ uid: string }>('SELECT uid FROM tombstone LIMIT 1')
      .toArray();
    if (tombstoneRows.length > 0) {
      return { ok: false, error: 'account_deleted' };
    }

    const nowMs = params.nowMs ?? Date.now();
    const todayKey = getIstanbulDayKey(nowMs);
    const maxDaily = Number.isFinite(params.maxDaily) && params.maxDaily > 0
      ? Math.floor(params.maxDaily)
      : 20;

    return this.ctx.storage.transactionSync(() => {
      // Önceki günlerin kısa süreli tekrar kayıtlarını temizle
      this.ctx.storage.sql.exec(
        'DELETE FROM daily_objections WHERE day_key != ?',
        todayKey
      );

      // Aynı gün içinde aynı (questionId, normalizedWord, type) zaten gönderildiyse
      // sayaca ikinci kez yansıtma ve kotadan düşme
      const existing = this.ctx.storage.sql
        .exec<{ objection_key: string }>(
          'SELECT objection_key FROM daily_objections WHERE day_key = ? AND objection_key = ? LIMIT 1',
          todayKey,
          params.objectionKey
        )
        .toArray();
      if (existing.length > 0) {
        return { ok: true, duplicate: true };
      }

      const countRows = this.ctx.storage.sql
        .exec<{ cnt: number }>(
          'SELECT COUNT(*) as cnt FROM daily_objections WHERE day_key = ?',
          todayKey
        )
        .toArray();
      const todayCount = countRows.length > 0 ? Number(countRows[0].cnt) : 0;
      if (todayCount >= maxDaily) {
        return { ok: false, error: 'daily_limit_exceeded' };
      }

      this.ctx.storage.sql.exec(
        'INSERT INTO daily_objections (day_key, objection_key, created_at) VALUES (?, ?, ?)',
        todayKey,
        params.objectionKey,
        nowMs
      );

      return { ok: true, duplicate: false };
    });
  }

  // ==================== ARKADAŞLIK SİSTEMİ ====================

  private pruneExpiredFriendRecords(nowMs = Date.now()): void {
    const limits = getFriendsLimits(this.env);
    const requestCutoff = nowMs - limits.requestTtlMs;
    const rateLimitCutoff = nowMs - 24 * 60 * 60 * 1000;
    const codeAttemptCutoff = nowMs - 60 * 60 * 1000;

    this.ctx.storage.sql.exec(
      'DELETE FROM friend_requests_in WHERE created_at <= ?',
      requestCutoff
    );
    this.ctx.storage.sql.exec(
      'DELETE FROM friend_requests_out WHERE created_at <= ?',
      requestCutoff
    );
    this.ctx.storage.sql.exec(
      'DELETE FROM friend_request_cooldowns WHERE cooldown_until <= ?',
      nowMs
    );
    this.ctx.storage.sql.exec(
      'DELETE FROM friend_request_rate_limits WHERE created_at <= ?',
      rateLimitCutoff
    );
    this.ctx.storage.sql.exec(
      'DELETE FROM friend_code_attempts WHERE created_at <= ?',
      codeAttemptCutoff
    );
  }

  /**
   * Mevcut getPublicProfile() çıktısını yeniden kullanarak arkadaş özetini ve
   * isteğe bağlı olarak requesterUid ile arkadaşlık durumunu döndürür.
   */
  async getFriendProfileSnapshot(requesterUid?: string): Promise<
    | { readonly kind: 'deleted' }
    | { readonly kind: 'not_found' }
    | {
        readonly kind: 'ok';
        readonly isFriendWithRequester: boolean;
        readonly summary: FriendProfileSummary;
      }
  > {
    const pub = await this.getPublicProfile();
    if (pub.kind !== 'ok') {
      return pub;
    }

    let isFriendWithRequester = false;
    if (requesterUid) {
      const rows = this.ctx.storage.sql
        .exec<{ friend_uid: string }>(
          'SELECT friend_uid FROM friends WHERE friend_uid = ? LIMIT 1',
          requesterUid
        )
        .toArray();
      isFriendWithRequester = rows.length > 0;
    }

    return {
      kind: 'ok',
      isFriendWithRequester,
      summary: {
        nickname: pub.profile.nickname,
        frame: pub.profile.equippedFrame,
        avatarId: pub.profile.avatarId,
        photoUrl: pub.profile.photoUrl,
        wins: pub.profile.stats.won,
        isGuest: pub.profile.isGuest,
      },
    };
  }

  /**
   * Kalıcı (misafir olmayan) hesap için profiles.friend_code kolonunu tembel olarak üretir/döndürür.
   */
  async ensureFriendCode(uid: string, nowMs = Date.now()): Promise<string> {
    this.ensureSchema(nowMs);
    if (this.isDeleted()) {
      throw new Error('account_deleted');
    }

    await this.getProfile(uid, 0, false, nowMs);

    const rows = this.ctx.storage.sql
      .exec<{ friend_code: string | null }>('SELECT friend_code FROM profiles LIMIT 1')
      .toArray();
    if (rows.length > 0 && rows[0].friend_code && rows[0].friend_code.trim().length > 0) {
      return rows[0].friend_code;
    }

    if (!this.env.FRIEND_DIRECTORY) {
      throw new Error('friend_directory_unavailable');
    }

    const dirStub = this.env.FRIEND_DIRECTORY.get(this.env.FRIEND_DIRECTORY.idFromName('global'));
    const code = await dirStub.getOrCreateCode(uid, nowMs);

    this.ctx.storage.sql.exec('UPDATE profiles SET friend_code = ?', code);
    return code;
  }

  /**
   * Arkadaş kodu arama hız sınırını kontrol eder ve denemeyi kaydeder (varsayılan: 10/saat).
   */
  async checkAndRecordFriendCodeAttempt(
    nowMs = Date.now()
  ): Promise<{ readonly ok: true } | { readonly ok: false; readonly retryAfterSeconds: number }> {
    this.ensureSchema(nowMs);
    if (this.isDeleted()) {
      throw new Error('account_deleted');
    }

    const limits = getFriendsLimits(this.env);
    const windowMs = 60 * 60 * 1000;
    const cutoff = nowMs - windowMs;

    this.ctx.storage.sql.exec(
      'DELETE FROM friend_code_attempts WHERE created_at <= ?',
      cutoff
    );

    const rows = this.ctx.storage.sql
      .exec<{ created_at: number }>(
        'SELECT created_at FROM friend_code_attempts WHERE created_at > ? ORDER BY created_at ASC',
        cutoff
      )
      .toArray();

    if (rows.length >= limits.maxCodeAttemptsPerHour) {
      const oldest = rows[0].created_at;
      const retryAfterSeconds = Math.max(1, Math.ceil((oldest + windowMs - nowMs) / 1000));
      return { ok: false, retryAfterSeconds };
    }

    this.ctx.storage.sql.exec(
      'INSERT INTO friend_code_attempts (created_at) VALUES (?)',
      nowMs
    );
    return { ok: true };
  }

  /**
   * GET /friends yanıtını üretir.
   * updated_at 1 saatten eski en fazla 10 arkadaş için paralel (hata toleranslı) tazeleme ve onarım yapar.
   */
  async getFriendsList(uid: string, nowMs = Date.now()): Promise<FriendsListResponse> {
    this.ensureSchema(nowMs);
    if (this.isDeleted()) {
      throw new Error('account_deleted');
    }

    await this.getProfile(uid, 0, false, nowMs);
    this.pruneExpiredFriendRecords(nowMs);

    const friendCode = await this.ensureFriendCode(uid, nowMs);
    const limits = getFriendsLimits(this.env);

    const friendRows = this.ctx.storage.sql
      .exec<{
        friend_uid: string;
        nickname: string;
        frame: string;
        avatar_id: string;
        photo_url: string | null;
        wins: number;
        created_at: number;
        updated_at: number;
      }>(
        'SELECT friend_uid, nickname, frame, avatar_id, photo_url, wins, created_at, updated_at FROM friends ORDER BY created_at DESC'
      )
      .toArray();

    const staleCutoff = nowMs - limits.refreshStaleMs;
    const staleFriends = friendRows
      .filter((r) => r.updated_at <= staleCutoff)
      .sort((a, b) => a.updated_at - b.updated_at)
      .slice(0, limits.refreshMaxPerCall);

    const repairedDeletedUids = new Set<string>();
    const refreshedByUid = new Map<string, FriendProfileSummary>();

    if (staleFriends.length > 0 && this.env.USER_PROFILE) {
      const results = await Promise.allSettled(
        staleFriends.map(async (f) => {
          const stub = this.env.USER_PROFILE.get(this.env.USER_PROFILE.idFromName(f.friend_uid));
          const snap = await stub.getFriendProfileSnapshot(uid);
          return { friendUid: f.friend_uid, snap };
        })
      );

      for (const res of results) {
        if (res.status !== 'fulfilled') {
          continue; // RPC başarısız -> eski snapshot korunur
        }
        const { friendUid, snap } = res.value;
        if (snap.kind !== 'ok' || !snap.isFriendWithRequester) {
          // Karşı taraf artık arkadaş değil veya hesap silinmiş/yok -> yerel kaydı onar (sil)
          this.ctx.storage.sql.exec('DELETE FROM friends WHERE friend_uid = ?', friendUid);
          repairedDeletedUids.add(friendUid);
        } else {
          const s = snap.summary;
          this.ctx.storage.sql.exec(
            'UPDATE friends SET nickname = ?, frame = ?, avatar_id = ?, photo_url = ?, wins = ?, updated_at = ? WHERE friend_uid = ?',
            s.nickname,
            s.frame,
            s.avatarId,
            s.photoUrl,
            s.wins,
            nowMs,
            friendUid
          );
          refreshedByUid.set(friendUid, s);
        }
      }
    }

    const friends: FriendListItem[] = [];
    for (const r of friendRows) {
      if (repairedDeletedUids.has(r.friend_uid)) continue;
      const refreshed = refreshedByUid.get(r.friend_uid);
      if (refreshed) {
        friends.push({
          uid: r.friend_uid,
          nickname: refreshed.nickname,
          avatarId: refreshed.avatarId,
          photoUrl: refreshed.photoUrl,
          frame: refreshed.frame,
          wins: refreshed.wins,
        });
      } else {
        friends.push({
          uid: r.friend_uid,
          nickname: r.nickname,
          avatarId: normalizeAvatarId(r.avatar_id),
          photoUrl: normalizeGooglePhotoUrl(r.photo_url),
          frame: r.frame || 'classic',
          wins: Math.max(0, Number(r.wins ?? 0)),
        });
      }
    }

    const incomingRows = this.ctx.storage.sql
      .exec<{
        id: string;
        from_uid: string;
        from_nickname: string;
        from_frame: string;
        from_avatar_id: string;
        from_photo_url: string | null;
        created_at: number;
      }>(
        "SELECT id, from_uid, from_nickname, from_frame, from_avatar_id, from_photo_url, created_at FROM friend_requests_in WHERE status = 'pending' ORDER BY created_at DESC"
      )
      .toArray();

    const incomingRequests: IncomingFriendRequestItem[] = incomingRows.map((r) => ({
      id: r.id,
      fromUid: r.from_uid,
      nickname: r.from_nickname,
      avatarId: normalizeAvatarId(r.from_avatar_id),
      photoUrl: normalizeGooglePhotoUrl(r.from_photo_url),
      frame: r.from_frame || 'classic',
      createdAtMs: Number(r.created_at),
    }));

    const outgoingRows = this.ctx.storage.sql
      .exec<{
        id: string;
        to_uid: string;
        to_nickname: string;
        to_frame: string | null;
        to_avatar_id: string | null;
        to_photo_url: string | null;
        created_at: number;
      }>(
        "SELECT id, to_uid, to_nickname, to_frame, to_avatar_id, to_photo_url, created_at FROM friend_requests_out WHERE status = 'pending' ORDER BY created_at DESC"
      )
      .toArray();

    // 1 saatten eski en fazla 10 bekleyen giden istek için karşı DO'da salt okunur onarım kontrolü
    const staleOutgoing = outgoingRows
      .filter((r) => r.created_at <= staleCutoff)
      .sort((a, b) => a.created_at - b.created_at)
      .slice(0, limits.refreshMaxPerCall);

    const repairedDeletedOutgoingIds = new Set<string>();
    if (staleOutgoing.length > 0 && this.env.USER_PROFILE) {
      const outResults = await Promise.allSettled(
        staleOutgoing.map(async (outReq) => {
          const stub = this.env.USER_PROFILE.get(
            this.env.USER_PROFILE.idFromName(outReq.to_uid)
          );
          const check = await stub.hasPendingIncomingFriendRequest(outReq.id, uid, nowMs);
          return { id: outReq.id, exists: check.exists };
        })
      );

      for (const res of outResults) {
        if (res.status !== 'fulfilled') {
          continue; // RPC başarısız -> giden kayıt korunur
        }
        if (!res.value.exists) {
          // Reddedilmiş / silinmiş / geçersiz -> sessiz temizlik (reddedildi bilgisi sızdırılmaz)
          this.ctx.storage.sql.exec(
            'DELETE FROM friend_requests_out WHERE id = ?',
            res.value.id
          );
          repairedDeletedOutgoingIds.add(res.value.id);
        }
      }
    }

    const outgoingRequests: OutgoingFriendRequestItem[] = outgoingRows
      .filter((r) => !repairedDeletedOutgoingIds.has(r.id))
      .map((r) => ({
        id: r.id,
        toUid: r.to_uid,
        nickname: r.to_nickname,
        avatarId: normalizeAvatarId(r.to_avatar_id),
        photoUrl: normalizeGooglePhotoUrl(r.to_photo_url),
        frame: r.to_frame || 'classic',
        createdAtMs: Number(r.created_at),
      }));

    return {
      friendCode,
      friends,
      incomingRequests,
      outgoingRequests,
    };
  }

  /**
   * Arkadaşlık isteği gönderir (POST /friends/requests).
   * Karşılıklı bekleyen istek varsa otomatik kabul eder.
   */
  async sendFriendRequest(params: {
    readonly senderUid: string;
    readonly toUid: string;
    readonly nowMs?: number;
  }): Promise<
    | { readonly ok: true; readonly status: 'pending'; readonly id: string }
    | { readonly ok: true; readonly status: 'accepted'; readonly friend: FriendListItem }
    | {
        readonly ok: false;
        readonly status: number;
        readonly error: string;
        readonly message: string;
        readonly retryAfterSeconds?: number;
      }
  > {
    const nowMs = params.nowMs ?? Date.now();
    this.ensureSchema(nowMs);
    if (this.isDeleted()) {
      throw new Error('account_deleted');
    }

    const { senderUid, toUid } = params;
    if (senderUid === toUid) {
      return {
        ok: false,
        status: 400,
        error: 'cannot_add_self',
        message: 'Kendine arkadaşlık isteği gönderemezsin.',
      };
    }

    await this.getProfile(senderUid, 0, false, nowMs);
    this.pruneExpiredFriendRecords(nowMs);
    const limits = getFriendsLimits(this.env);

    // 1. Zaten arkadaş mı?
    const existingFriend = this.ctx.storage.sql
      .exec<{ friend_uid: string }>(
        'SELECT friend_uid FROM friends WHERE friend_uid = ? LIMIT 1',
        toUid
      )
      .toArray();
    if (existingFriend.length > 0) {
      return {
        ok: false,
        status: 409,
        error: 'already_friends',
        message: 'Bu oyuncu zaten arkadaşın.',
      };
    }

    // 2. Zaten bekleyen giden istek var mı?
    const existingOut = this.ctx.storage.sql
      .exec<{ id: string }>(
        "SELECT id FROM friend_requests_out WHERE to_uid = ? AND status = 'pending' LIMIT 1",
        toUid
      )
      .toArray();
    if (existingOut.length > 0) {
      return {
        ok: false,
        status: 409,
        error: 'request_pending',
        message: 'Bu oyuncuya zaten bekleyen bir arkadaşlık isteğin var.',
      };
    }

    // 3. Gönderen tarafında engel kontrolü (bilgi sızdırmayan nötr hata)
    if (this.isBlocked(toUid)) {
      return {
        ok: false,
        status: 400,
        error: 'friend_request_unavailable',
        message: 'Bu oyuncuya şu anda arkadaşlık isteği gönderilemiyor.',
      };
    }

    // 4. Karşılıklı bekleyen gelen istek varsa -> otomatik kabul
    const existingIn = this.ctx.storage.sql
      .exec<{ id: string }>(
        "SELECT id FROM friend_requests_in WHERE from_uid = ? AND status = 'pending' LIMIT 1",
        toUid
      )
      .toArray();
    if (existingIn.length > 0) {
      const acceptRes = await this.acceptFriendRequest(senderUid, existingIn[0].id, nowMs);
      if (acceptRes.ok) {
        // Karşılıklı otomatik kabulde kabul eden tarafa da best-effort bildirim
        this.broadcastToUser({
          t: 'friend_request_accepted',
          uid: acceptRes.friend.uid,
          nickname: acceptRes.friend.nickname,
          avatarId: acceptRes.friend.avatarId,
          photoUrl: acceptRes.friend.photoUrl,
          frame: acceptRes.friend.frame,
        });
        return { ok: true, status: 'accepted', friend: acceptRes.friend };
      }
      return acceptRes;
    }

    // 5. Gönderen arkadaş üst sınırı
    const friendCount = Number(
      this.ctx.storage.sql.exec<CountRow>('SELECT COUNT(*) as cnt FROM friends').toArray()[0]
        ?.cnt ?? 0
    );
    if (friendCount >= limits.maxFriendsPerUser) {
      return {
        ok: false,
        status: 409,
        error: 'friend_limit_reached',
        message: `En fazla ${limits.maxFriendsPerUser} arkadaş ekleyebilirsin.`,
      };
    }

    // 6. Bekleyen giden istek üst sınırı
    const pendingOutCount = Number(
      this.ctx.storage.sql
        .exec<CountRow>(
          "SELECT COUNT(*) as cnt FROM friend_requests_out WHERE status = 'pending'"
        )
        .toArray()[0]?.cnt ?? 0
    );
    if (pendingOutCount >= limits.maxPendingOutgoing) {
      return {
        ok: false,
        status: 429,
        error: 'outgoing_request_limit_reached',
        message: `En fazla ${limits.maxPendingOutgoing} bekleyen arkadaşlık isteği gönderebilirsin.`,
      };
    }

    // 7. Günlük hız sınırı (varsayılan 20/24s)
    const dayWindowMs = 24 * 60 * 60 * 1000;
    const rateRows = this.ctx.storage.sql
      .exec<{ created_at: number }>(
        'SELECT created_at FROM friend_request_rate_limits WHERE created_at > ? ORDER BY created_at ASC',
        nowMs - dayWindowMs
      )
      .toArray();
    if (rateRows.length >= limits.maxRequestsPerDay) {
      const retryAfterSeconds = Math.max(
        1,
        Math.ceil((rateRows[0].created_at + dayWindowMs - nowMs) / 1000)
      );
      return {
        ok: false,
        status: 429,
        error: 'friend_request_rate_limited',
        message: 'Günlük arkadaşlık isteği sınırına ulaştın.',
        retryAfterSeconds,
      };
    }

    if (!this.env.USER_PROFILE) {
      return {
        ok: false,
        status: 503,
        error: 'service_unavailable',
        message: 'Hizmet şu anda kullanılamıyor.',
      };
    }

    const senderSnap = await this.getFriendProfileSnapshot();
    if (senderSnap.kind !== 'ok') {
      return {
        ok: false,
        status: 400,
        error: 'friend_request_unavailable',
        message: 'Bu oyuncuya şu anda arkadaşlık isteği gönderilemiyor.',
      };
    }

    const targetStub = this.env.USER_PROFILE.get(this.env.USER_PROFILE.idFromName(toUid));
    let remoteRes: Awaited<ReturnType<UserProfile['receiveFriendRequest']>>;
    try {
      remoteRes = await targetStub.receiveFriendRequest({
        fromUid: senderUid,
        fromSummary: senderSnap.summary,
        nowMs,
      });
    } catch {
      return {
        ok: false,
        status: 503,
        error: 'service_unavailable',
        message: 'İstek şu anda iletilemedi. Lütfen tekrar dene.',
      };
    }

    if (!remoteRes.ok) {
      return remoteRes;
    }

    if (remoteRes.crossAccepted) {
      const f = remoteRes.friend;
      this.ctx.storage.transactionSync(() => {
        this.ctx.storage.sql.exec(
          'INSERT OR REPLACE INTO friends (friend_uid, nickname, frame, avatar_id, photo_url, wins, created_at, updated_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?)',
          f.uid,
          f.nickname,
          f.frame,
          f.avatarId,
          f.photoUrl,
          f.wins,
          nowMs,
          nowMs
        );
        this.ctx.storage.sql.exec(
          "UPDATE friend_requests_in SET status = 'accepted' WHERE from_uid = ? AND status = 'pending'",
          toUid
        );
      });
      this.broadcastToUser({
        t: 'friend_request_accepted',
        uid: f.uid,
        nickname: f.nickname,
        avatarId: f.avatarId,
        photoUrl: f.photoUrl,
        frame: f.frame,
      });
      return { ok: true, status: 'accepted', friend: f };
    }

    this.ctx.storage.transactionSync(() => {
      this.ctx.storage.sql.exec(
        'INSERT INTO friend_request_rate_limits (created_at) VALUES (?)',
        nowMs
      );
      this.ctx.storage.sql.exec(
        "INSERT OR REPLACE INTO friend_requests_out (id, to_uid, to_nickname, to_frame, to_avatar_id, to_photo_url, created_at, status) VALUES (?, ?, ?, ?, ?, ?, ?, 'pending')",
        remoteRes.id,
        toUid,
        remoteRes.toNickname,
        remoteRes.toFrame || 'classic',
        normalizeAvatarId(remoteRes.toAvatarId),
        normalizeGooglePhotoUrl(remoteRes.toPhotoUrl),
        nowMs
      );
    });

    return { ok: true, status: 'pending', id: remoteRes.id };
  }

  /**
   * Karşı DO'dan gelen arkadaşlık isteğini doğrular ve kaydeder.
   */
  async receiveFriendRequest(params: {
    readonly fromUid: string;
    readonly fromSummary: FriendProfileSummary;
    readonly nowMs?: number;
  }): Promise<
    | {
        readonly ok: true;
        readonly crossAccepted: false;
        readonly id: string;
        readonly toNickname: string;
        readonly toFrame: string;
        readonly toAvatarId: string;
        readonly toPhotoUrl: string | null;
      }
    | { readonly ok: true; readonly crossAccepted: true; readonly friend: FriendListItem }
    | {
        readonly ok: false;
        readonly status: number;
        readonly error: string;
        readonly message: string;
        readonly retryAfterSeconds?: number;
      }
  > {
    const nowMs = params.nowMs ?? Date.now();
    this.ensureSchema(nowMs);
    this.pruneExpiredFriendRecords(nowMs);

    if (this.isDeleted()) {
      return {
        ok: false,
        status: 400,
        error: 'friend_request_unavailable',
        message: 'Bu oyuncuya şu anda arkadaşlık isteği gönderilemiyor.',
      };
    }

    const mySnap = await this.getFriendProfileSnapshot();
    if (mySnap.kind !== 'ok') {
      return {
        ok: false,
        status: 400,
        error: 'friend_request_unavailable',
        message: 'Bu oyuncuya şu anda arkadaşlık isteği gönderilemiyor.',
      };
    }

    if (mySnap.summary.isGuest) {
      return {
        ok: false,
        status: 403,
        error: 'guest_friends_unavailable',
        message: 'Misafir hesaplar arkadaşlık özelliğini kullanamaz.',
      };
    }

    // Alıcı göndereni engellemişse bilgi sızdırmayan nötr hata
    if (this.isBlocked(params.fromUid)) {
      return {
        ok: false,
        status: 400,
        error: 'friend_request_unavailable',
        message: 'Bu oyuncuya şu anda arkadaşlık isteği gönderilemiyor.',
      };
    }

    // Zaten arkadaş mı?
    const existingFriend = this.ctx.storage.sql
      .exec<{ friend_uid: string }>(
        'SELECT friend_uid FROM friends WHERE friend_uid = ? LIMIT 1',
        params.fromUid
      )
      .toArray();
    if (existingFriend.length > 0) {
      return {
        ok: false,
        status: 409,
        error: 'already_friends',
        message: 'Bu oyuncu zaten arkadaşın.',
      };
    }

    // Red sonrası 24 saat cooldown kontrolü
    const cooldownRows = this.ctx.storage.sql
      .exec<{ cooldown_until: number }>(
        'SELECT cooldown_until FROM friend_request_cooldowns WHERE target_uid = ? LIMIT 1',
        params.fromUid
      )
      .toArray();
    if (cooldownRows.length > 0 && cooldownRows[0].cooldown_until > nowMs) {
      const retryAfterSeconds = Math.max(
        1,
        Math.ceil((cooldownRows[0].cooldown_until - nowMs) / 1000)
      );
      return {
        ok: false,
        status: 429,
        error: 'request_cooldown',
        message: 'Bu oyuncuya tekrar istek göndermeden önce beklemelisin.',
        retryAfterSeconds,
      };
    }

    const limits = getFriendsLimits(this.env);
    const myFriendCount = Number(
      this.ctx.storage.sql.exec<CountRow>('SELECT COUNT(*) as cnt FROM friends').toArray()[0]
        ?.cnt ?? 0
    );
    if (myFriendCount >= limits.maxFriendsPerUser) {
      return {
        ok: false,
        status: 409,
        error: 'friend_limit_reached',
        message: 'Oyuncunun arkadaş listesi dolu.',
      };
    }

    // Karşılıklı istek yarışı: bu kullanıcı zaten fromUid'ye bekleyen giden istek atmışsa otomatik kabul
    const crossOut = this.ctx.storage.sql
      .exec<{ id: string }>(
        "SELECT id FROM friend_requests_out WHERE to_uid = ? AND status = 'pending' LIMIT 1",
        params.fromUid
      )
      .toArray();
    if (crossOut.length > 0) {
      const myUid = this.getEffectiveUid();
      const fs = params.fromSummary;
      this.ctx.storage.transactionSync(() => {
        this.ctx.storage.sql.exec(
          "UPDATE friend_requests_out SET status = 'accepted' WHERE id = ?",
          crossOut[0].id
        );
        this.ctx.storage.sql.exec(
          'INSERT OR REPLACE INTO friends (friend_uid, nickname, frame, avatar_id, photo_url, wins, created_at, updated_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?)',
          params.fromUid,
          fs.nickname,
          fs.frame,
          fs.avatarId,
          fs.photoUrl,
          fs.wins,
          nowMs,
          nowMs
        );
      });
      this.broadcastToUser({
        t: 'friend_request_accepted',
        uid: params.fromUid,
        nickname: fs.nickname,
        avatarId: fs.avatarId,
        photoUrl: fs.photoUrl,
        frame: fs.frame,
      });
      return {
        ok: true,
        crossAccepted: true,
        friend: {
          uid: myUid,
          nickname: mySnap.summary.nickname,
          avatarId: mySnap.summary.avatarId,
          photoUrl: mySnap.summary.photoUrl,
          frame: mySnap.summary.frame,
          wins: mySnap.summary.wins,
        },
      };
    }

    // Zaten bekleyen gelen istek var mı?
    const existingIn = this.ctx.storage.sql
      .exec<{ id: string }>(
        "SELECT id FROM friend_requests_in WHERE from_uid = ? AND status = 'pending' LIMIT 1",
        params.fromUid
      )
      .toArray();
    if (existingIn.length > 0) {
      return {
        ok: false,
        status: 409,
        error: 'request_pending',
        message: 'Bu oyuncuya zaten bekleyen bir arkadaşlık isteğin var.',
      };
    }

    // Bekleyen gelen istek üst sınırı (varsayılan 50)
    const pendingInCount = Number(
      this.ctx.storage.sql
        .exec<CountRow>(
          "SELECT COUNT(*) as cnt FROM friend_requests_in WHERE status = 'pending'"
        )
        .toArray()[0]?.cnt ?? 0
    );
    if (pendingInCount >= limits.maxPendingIncoming) {
      return {
        ok: false,
        status: 409,
        error: 'incoming_request_limit_reached',
        message: 'Oyuncunun bekleyen arkadaşlık istekleri dolu.',
      };
    }

    const requestId = crypto.randomUUID();
    const fs = params.fromSummary;
    this.ctx.storage.sql.exec(
      "INSERT INTO friend_requests_in (id, from_uid, from_nickname, from_frame, from_avatar_id, from_photo_url, created_at, status) VALUES (?, ?, ?, ?, ?, ?, ?, 'pending')",
      requestId,
      params.fromUid,
      fs.nickname,
      fs.frame,
      fs.avatarId,
      fs.photoUrl,
      nowMs
    );

    // Kalıcı yazım tamamlandıktan sonra best-effort /ws/user bildirimi
    this.broadcastToUser({
      t: 'friend_request_received',
      id: requestId,
      fromUid: params.fromUid,
      nickname: fs.nickname,
      avatarId: fs.avatarId,
      photoUrl: fs.photoUrl,
      frame: fs.frame,
      createdAtMs: nowMs,
    });

    return {
      ok: true,
      crossAccepted: false,
      id: requestId,
      toNickname: mySnap.summary.nickname,
      toFrame: mySnap.summary.frame,
      toAvatarId: mySnap.summary.avatarId,
      toPhotoUrl: mySnap.summary.photoUrl,
    };
  }

  /**
   * Gelen arkadaşlık isteğini kabul eder (POST /friends/requests/:id/accept).
   * Sıra: (a) yerel pending doğrula -> (b) ÖNCE karşı DO'ya idempotent RPC -> (c) yerel atomik UPDATE + friends ekle.
   */
  async acceptFriendRequest(
    receiverUid: string,
    requestId: string,
    nowMs = Date.now()
  ): Promise<
    | { readonly ok: true; readonly friend: FriendListItem }
    | { readonly ok: false; readonly status: number; readonly error: string; readonly message: string }
  > {
    this.ensureSchema(nowMs);
    if (this.isDeleted()) {
      throw new Error('account_deleted');
    }

    await this.getProfile(receiverUid, 0, false, nowMs);
    this.pruneExpiredFriendRecords(nowMs);

    // (a) Yerel istek kontrolü
    const rows = this.ctx.storage.sql
      .exec<{
        id: string;
        from_uid: string;
        from_nickname: string;
        from_frame: string;
        from_avatar_id: string;
        from_photo_url: string | null;
        status: string;
      }>(
        'SELECT id, from_uid, from_nickname, from_frame, from_avatar_id, from_photo_url, status FROM friend_requests_in WHERE id = ? LIMIT 1',
        requestId
      )
      .toArray();

    if (rows.length === 0) {
      return {
        ok: false,
        status: 404,
        error: 'request_not_found',
        message: 'Arkadaşlık isteği bulunamadı.',
      };
    }

    const req = rows[0];
    if (req.status === 'accepted') {
      const existingFriend = this.ctx.storage.sql
        .exec<{
          friend_uid: string;
          nickname: string;
          frame: string;
          avatar_id: string;
          photo_url: string | null;
          wins: number;
        }>(
          'SELECT friend_uid, nickname, frame, avatar_id, photo_url, wins FROM friends WHERE friend_uid = ? LIMIT 1',
          req.from_uid
        )
        .toArray();
      if (existingFriend.length > 0) {
        const f = existingFriend[0];
        return {
          ok: true,
          friend: {
            uid: f.friend_uid,
            nickname: f.nickname,
            avatarId: normalizeAvatarId(f.avatar_id),
            photoUrl: normalizeGooglePhotoUrl(f.photo_url),
            frame: f.frame || 'classic',
            wins: Math.max(0, Number(f.wins ?? 0)),
          },
        };
      }
      return {
        ok: false,
        status: 404,
        error: 'request_not_found',
        message: 'Arkadaşlık isteği bulunamadı.',
      };
    }

    if (req.status !== 'pending') {
      return {
        ok: false,
        status: 404,
        error: 'request_not_found',
        message: 'Arkadaşlık isteği bulunamadı.',
      };
    }

    if (this.isBlocked(req.from_uid)) {
      return {
        ok: false,
        status: 400,
        error: 'friend_request_unavailable',
        message: 'Bu arkadaşlık isteği şu anda kabul edilemiyor.',
      };
    }

    const limits = getFriendsLimits(this.env);
    const alreadyFriendsLocal =
      this.ctx.storage.sql
        .exec<{ friend_uid: string }>(
          'SELECT friend_uid FROM friends WHERE friend_uid = ? LIMIT 1',
          req.from_uid
        )
        .toArray().length > 0;

    if (!alreadyFriendsLocal) {
      const myFriendCount = Number(
        this.ctx.storage.sql.exec<CountRow>('SELECT COUNT(*) as cnt FROM friends').toArray()[0]
          ?.cnt ?? 0
      );
      if (myFriendCount >= limits.maxFriendsPerUser) {
        return {
          ok: false,
          status: 409,
          error: 'friend_limit_reached',
          message: `En fazla ${limits.maxFriendsPerUser} arkadaş ekleyebilirsin.`,
        };
      }
    }

    if (!this.env.USER_PROFILE) {
      return {
        ok: false,
        status: 503,
        error: 'service_unavailable',
        message: 'Hizmet şu anda kullanılamıyor.',
      };
    }

    const mySnap = await this.getFriendProfileSnapshot();
    if (mySnap.kind !== 'ok') {
      return {
        ok: false,
        status: 400,
        error: 'friend_request_unavailable',
        message: 'Bu arkadaşlık isteği şu anda kabul edilemiyor.',
      };
    }

    // (b) ÖNCE karşı DO'ya idempotent addFriend + giden isteği accepted yap RPC'si
    const senderStub = this.env.USER_PROFILE.get(this.env.USER_PROFILE.idFromName(req.from_uid));
    let remoteRes: Awaited<ReturnType<UserProfile['completeOutgoingFriendAccept']>>;
    try {
      remoteRes = await senderStub.completeOutgoingFriendAccept({
        requestId,
        friendUid: receiverUid,
        friendSummary: mySnap.summary,
        nowMs,
      });
    } catch {
      // Karşı DO hatası: yerel durum DEĞİŞMEZ (pending kalır)
      return {
        ok: false,
        status: 503,
        error: 'service_unavailable',
        message: 'İstek kabul edilemedi. Lütfen tekrar dene.',
      };
    }

    if (!remoteRes.ok) {
      return remoteRes;
    }

    const senderSummary = remoteRes.senderSummary;

    // (c) Yerelde atomik UPDATE ... WHERE status = 'pending' (changes kontrolü) + friends kaydı
    const friendItem: FriendListItem = {
      uid: req.from_uid,
      nickname: senderSummary.nickname,
      avatarId: senderSummary.avatarId,
      photoUrl: senderSummary.photoUrl,
      frame: senderSummary.frame,
      wins: senderSummary.wins,
    };

    this.ctx.storage.transactionSync(() => {
      this.ctx.storage.sql.exec(
        "UPDATE friend_requests_in SET status = 'accepted' WHERE id = ? AND status = 'pending'",
        requestId
      );
      const changed = Number(
        this.ctx.storage.sql.exec<{ c: number }>('SELECT changes() as c').toArray()[0]?.c ?? 0
      );
      if (changed > 0 || !alreadyFriendsLocal) {
        this.ctx.storage.sql.exec(
          'INSERT OR REPLACE INTO friends (friend_uid, nickname, frame, avatar_id, photo_url, wins, created_at, updated_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?)',
          friendItem.uid,
          friendItem.nickname,
          friendItem.frame,
          friendItem.avatarId,
          friendItem.photoUrl,
          friendItem.wins,
          nowMs,
          nowMs
        );
      }
      this.ctx.storage.sql.exec(
        "UPDATE friend_requests_out SET status = 'accepted' WHERE to_uid = ? AND status = 'pending'",
        req.from_uid
      );
    });

    return { ok: true, friend: friendItem };
  }

  /**
   * Kabul sırasında gönderen DO'da çağrılan idempotent RPC.
   */
  async completeOutgoingFriendAccept(params: {
    readonly requestId: string;
    readonly friendUid: string;
    readonly friendSummary: FriendProfileSummary;
    readonly nowMs?: number;
  }): Promise<
    | { readonly ok: true; readonly senderSummary: FriendProfileSummary }
    | { readonly ok: false; readonly status: number; readonly error: string; readonly message: string }
  > {
    const nowMs = params.nowMs ?? Date.now();
    this.ensureSchema(nowMs);
    this.pruneExpiredFriendRecords(nowMs);

    if (this.isDeleted()) {
      return {
        ok: false,
        status: 400,
        error: 'friend_request_unavailable',
        message: 'Bu arkadaşlık isteği artık geçerli değil.',
      };
    }

    if (this.isBlocked(params.friendUid)) {
      return {
        ok: false,
        status: 400,
        error: 'friend_request_unavailable',
        message: 'Bu arkadaşlık isteği şu anda kabul edilemiyor.',
      };
    }

    const mySnap = await this.getFriendProfileSnapshot();
    if (mySnap.kind !== 'ok') {
      return {
        ok: false,
        status: 400,
        error: 'friend_request_unavailable',
        message: 'Bu arkadaşlık isteği artık geçerli değil.',
      };
    }

    // Gönderen isteği iptal etmişse kabul reddedilir
    const outRows = this.ctx.storage.sql
      .exec<{ status: string }>(
        'SELECT status FROM friend_requests_out WHERE id = ? LIMIT 1',
        params.requestId
      )
      .toArray();
    if (outRows.length > 0 && outRows[0].status === 'cancelled') {
      return {
        ok: false,
        status: 404,
        error: 'request_not_found',
        message: 'Arkadaşlık isteği iptal edilmiş.',
      };
    }

    const alreadyFriends =
      this.ctx.storage.sql
        .exec<{ friend_uid: string }>(
          'SELECT friend_uid FROM friends WHERE friend_uid = ? LIMIT 1',
          params.friendUid
        )
        .toArray().length > 0;

    if (!alreadyFriends) {
      const limits = getFriendsLimits(this.env);
      const count = Number(
        this.ctx.storage.sql.exec<CountRow>('SELECT COUNT(*) as cnt FROM friends').toArray()[0]
          ?.cnt ?? 0
      );
      if (count >= limits.maxFriendsPerUser) {
        return {
          ok: false,
          status: 409,
          error: 'friend_limit_reached',
          message: 'Oyuncunun arkadaş listesi dolu.',
        };
      }
    }

    const fs = params.friendSummary;
    let shouldNotify = false;
    this.ctx.storage.transactionSync(() => {
      this.ctx.storage.sql.exec(
        'INSERT OR REPLACE INTO friends (friend_uid, nickname, frame, avatar_id, photo_url, wins, created_at, updated_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?)',
        params.friendUid,
        fs.nickname,
        fs.frame,
        fs.avatarId,
        fs.photoUrl,
        fs.wins,
        nowMs,
        nowMs
      );
      this.ctx.storage.sql.exec(
        "UPDATE friend_requests_out SET status = 'accepted' WHERE id = ? AND status = 'pending'",
        params.requestId
      );
      const changed = Number(
        this.ctx.storage.sql.exec<{ c: number }>('SELECT changes() as c').toArray()[0]?.c ?? 0
      );
      if (changed > 0 || !alreadyFriends) {
        shouldNotify = true;
      }
    });

    if (shouldNotify) {
      this.broadcastToUser({
        t: 'friend_request_accepted',
        uid: params.friendUid,
        nickname: fs.nickname,
        avatarId: fs.avatarId,
        photoUrl: fs.photoUrl,
        frame: fs.frame,
      });
    }

    return { ok: true, senderSummary: mySnap.summary };
  }

  /**
   * Gelen arkadaşlık isteğini reddeder (POST /friends/requests/:id/decline).
   * Reddeden tarafın DO'sunda 24 saat cooldown kaydeder; karşı tarafa bilgi verilmez.
   */
  async declineFriendRequest(
    requestId: string,
    nowMs = Date.now()
  ): Promise<
    | { readonly ok: true }
    | { readonly ok: false; readonly status: number; readonly error: string; readonly message: string }
  > {
    this.ensureSchema(nowMs);
    if (this.isDeleted()) {
      throw new Error('account_deleted');
    }

    this.pruneExpiredFriendRecords(nowMs);

    const rows = this.ctx.storage.sql
      .exec<{ id: string; from_uid: string; status: string }>(
        'SELECT id, from_uid, status FROM friend_requests_in WHERE id = ? LIMIT 1',
        requestId
      )
      .toArray();

    if (rows.length === 0 || rows[0].status !== 'pending') {
      return {
        ok: false,
        status: 404,
        error: 'request_not_found',
        message: 'Arkadaşlık isteği bulunamadı.',
      };
    }

    const limits = getFriendsLimits(this.env);
    const cooldownUntil = nowMs + limits.cooldownMs;

    this.ctx.storage.transactionSync(() => {
      this.ctx.storage.sql.exec(
        "UPDATE friend_requests_in SET status = 'declined' WHERE id = ? AND status = 'pending'",
        requestId
      );
      this.ctx.storage.sql.exec(
        'INSERT OR REPLACE INTO friend_request_cooldowns (target_uid, cooldown_until) VALUES (?, ?)',
        rows[0].from_uid,
        cooldownUntil
      );
    });

    return { ok: true };
  }

  /**
   * Giden arkadaşlık isteğini iptal eder (DELETE /friends/requests/:id).
   * Cooldown başlatmaz. Karşı taraftaki gelen isteği best-effort iptal eder.
   */
  async cancelOutgoingFriendRequest(
    requestId: string,
    nowMs = Date.now()
  ): Promise<
    | { readonly ok: true }
    | { readonly ok: false; readonly status: number; readonly error: string; readonly message: string }
  > {
    this.ensureSchema(nowMs);
    if (this.isDeleted()) {
      throw new Error('account_deleted');
    }

    this.pruneExpiredFriendRecords(nowMs);

    const rows = this.ctx.storage.sql
      .exec<{ id: string; to_uid: string; status: string }>(
        'SELECT id, to_uid, status FROM friend_requests_out WHERE id = ? LIMIT 1',
        requestId
      )
      .toArray();

    if (rows.length === 0 || rows[0].status !== 'pending') {
      return {
        ok: false,
        status: 404,
        error: 'request_not_found',
        message: 'Arkadaşlık isteği bulunamadı.',
      };
    }

    this.ctx.storage.sql.exec(
      "UPDATE friend_requests_out SET status = 'cancelled' WHERE id = ? AND status = 'pending'",
      requestId
    );

    if (this.env.USER_PROFILE) {
      try {
        const targetStub = this.env.USER_PROFILE.get(
          this.env.USER_PROFILE.idFromName(rows[0].to_uid)
        );
        await targetStub.cancelIncomingFriendRequest(requestId);
      } catch {
        // Best-effort
      }
    }

    return { ok: true };
  }

  async cancelIncomingFriendRequest(requestId: string): Promise<{ readonly ok: true }> {
    this.ensureSchema();
    if (this.isDeleted()) {
      return { ok: true };
    }
    this.ctx.storage.sql.exec(
      "UPDATE friend_requests_in SET status = 'cancelled' WHERE id = ? AND status = 'pending'",
      requestId
    );
    return { ok: true };
  }

  /**
   * Arkadaşlıktan çıkarır (DELETE /friends/:uid).
   * Yerelde siler, karşı tarafa best-effort removeFriendLocal RPC atar.
   */
  async removeFriend(uid: string, friendUid: string): Promise<{ readonly ok: true }> {
    this.ensureSchema();
    if (this.isDeleted()) {
      throw new Error('account_deleted');
    }

    this.ctx.storage.sql.exec('DELETE FROM friends WHERE friend_uid = ?', friendUid);

    if (this.env.USER_PROFILE) {
      try {
        const remoteStub = this.env.USER_PROFILE.get(this.env.USER_PROFILE.idFromName(friendUid));
        await remoteStub.removeFriendLocal(uid);
      } catch {
        // Best-effort; karşı taraf bir sonraki GET /friends tazelemesinde onarır
      }
    }

    return { ok: true };
  }

  async removeFriendLocal(friendUid: string): Promise<{ readonly ok: true }> {
    this.ensureSchema();
    if (this.isDeleted()) {
      return { ok: true };
    }
    this.ctx.storage.sql.exec('DELETE FROM friends WHERE friend_uid = ?', friendUid);
    return { ok: true };
  }

  /**
   * Engelleme veya hesap silme sırasında iki kullanıcı arasındaki arkadaşlık ve bekleyen istekleri temizler.
   */
  async clearRelationshipWith(otherUid: string): Promise<{ readonly ok: true }> {
    this.ensureSchema();
    if (this.isDeleted()) {
      return { ok: true };
    }

    this.ctx.storage.transactionSync(() => {
      this.ctx.storage.sql.exec('DELETE FROM friends WHERE friend_uid = ?', otherUid);
      this.ctx.storage.sql.exec(
        "UPDATE friend_requests_in SET status = 'cancelled' WHERE from_uid = ? AND status = 'pending'",
        otherUid
      );
      this.ctx.storage.sql.exec(
        "UPDATE friend_requests_out SET status = 'cancelled' WHERE to_uid = ? AND status = 'pending'",
        otherUid
      );
    });

    // Bellek içi bekleyen oda davetlerini de temizle
    for (const [key] of this.sentRoomInvites.entries()) {
      if (key.startsWith(`${otherUid}:`)) {
        this.sentRoomInvites.delete(key);
      }
    }
    for (const [invId, inv] of this.pendingIncomingRoomInvites.entries()) {
      if (inv.fromUid === otherUid) {
        this.pendingIncomingRoomInvites.delete(invId);
      }
    }

    return { ok: true };
  }

  /**
   * Hesap silme (DELETE /me) sırasında karşı tarafın DO'sundaki silinen kullanıcıya
   * ait TÜM referansları (arkadaşlık, tüm durumlardaki gelen/giden arkadaş istekleri,
   * maç istekleri, engel kayıtları, bekleme süreleri ve bellek içi oda davetleri) kalıcı siler.
   * İdempotenttir.
   */
  async purgeDeletedUserReferences(deletedUid: string): Promise<{ readonly ok: true }> {
    this.ensureSchema();
    if (this.isDeleted()) {
      return { ok: true };
    }

    this.ctx.storage.transactionSync(() => {
      this.ctx.storage.sql.exec('DELETE FROM friends WHERE friend_uid = ?', deletedUid);
      this.ctx.storage.sql.exec('DELETE FROM friend_requests_in WHERE from_uid = ?', deletedUid);
      this.ctx.storage.sql.exec('DELETE FROM friend_requests_out WHERE to_uid = ?', deletedUid);
      this.ctx.storage.sql.exec(
        'DELETE FROM friend_request_cooldowns WHERE target_uid = ?',
        deletedUid
      );
      this.ctx.storage.sql.exec('DELETE FROM incoming_requests WHERE from_uid = ?', deletedUid);
      this.ctx.storage.sql.exec('DELETE FROM outgoing_requests WHERE to_uid = ?', deletedUid);
      this.ctx.storage.sql.exec(
        'DELETE FROM match_request_cooldowns WHERE target_uid = ?',
        deletedUid
      );
      this.ctx.storage.sql.exec('DELETE FROM blocked_users WHERE blocked_uid = ?', deletedUid);
      this.ctx.storage.sql.exec('DELETE FROM blocked_by_users WHERE blocker_uid = ?', deletedUid);
    });

    for (const [key] of this.sentRoomInvites.entries()) {
      if (key.startsWith(`${deletedUid}:`)) {
        this.sentRoomInvites.delete(key);
      }
    }
    for (const [invId, inv] of this.pendingIncomingRoomInvites.entries()) {
      if (inv.fromUid === deletedUid) {
        this.pendingIncomingRoomInvites.delete(invId);
      }
    }

    return { ok: true };
  }

  /**
   * Salt okunur RPC: Gönderen tarafın giden istek onarımı için alıcıda aynı id'li
   * bekleyen gelen istek hâlâ var mı kontrol eder.
   */
  async hasPendingIncomingFriendRequest(
    requestId: string,
    fromUid: string,
    nowMs = Date.now()
  ): Promise<{ readonly exists: boolean }> {
    this.ensureSchema();
    if (this.isDeleted()) {
      return { exists: false };
    }
    const limits = getFriendsLimits(this.env);
    const cutoff = nowMs - limits.requestTtlMs;
    const rows = this.ctx.storage.sql
      .exec<{ id: string }>(
        "SELECT id FROM friend_requests_in WHERE id = ? AND from_uid = ? AND status = 'pending' AND created_at > ? LIMIT 1",
        requestId,
        fromUid,
        cutoff
      )
      .toArray();
    return { exists: rows.length > 0 };
  }

  // ==================== ARKADAŞ ODA DAVETİ (/ws/user, EPHEMERAL) ====================

  private pruneEphemeralRoomInvites(nowMs: number): void {
    const rateCutoff = nowMs - 60_000;
    this.roomInviteRateTimestamps = this.roomInviteRateTimestamps.filter((ts) => ts > rateCutoff);
    for (const [key, entry] of this.sentRoomInvites.entries()) {
      if (entry.expiresAtMs <= nowMs) {
        this.sentRoomInvites.delete(key);
      }
    }
    for (const [id, entry] of this.pendingIncomingRoomInvites.entries()) {
      if (entry.expiresAtMs <= nowMs) {
        this.pendingIncomingRoomInvites.delete(id);
      }
    }
  }

  /**
   * İstemciden gelen room_invite_send mesajını işler.
   * Ephemeral (bellek içi): kalıcı SQLite yazımı yapılmaz.
   */
  async handleClientRoomInviteSend(
    senderUid: string,
    toUid: string,
    roomCode: string,
    nowMs = Date.now()
  ): Promise<void> {
    this.ensureSchema();

    const emitError = (code: RoomInviteErrorCode) => {
      this.broadcastToUser({ t: 'room_invite_error', toUid, code });
    };

    if (this.isDeleted() || senderUid === toUid) {
      emitError('invite_unavailable');
      return;
    }

    const senderSnap = await this.getFriendProfileSnapshot();
    if (senderSnap.kind !== 'ok' || senderSnap.summary.isGuest) {
      emitError('invite_unavailable');
      return;
    }

    // 1. Yerel engel kontrolü (nötr hata)
    if (this.isBlocked(toUid)) {
      emitError('invite_unavailable');
      return;
    }

    // 2. Yerel arkadaşlık kontrolü
    const isFriendLocal =
      this.ctx.storage.sql
        .exec<{ friend_uid: string }>(
          'SELECT friend_uid FROM friends WHERE friend_uid = ? LIMIT 1',
          toUid
        )
        .toArray().length > 0;
    if (!isFriendLocal) {
      emitError('not_friends');
      return;
    }

    // 3. Matchmaker salt okunur oda doğrulaması
    if (!this.env.MATCHMAKER || !this.env.USER_PROFILE) {
      emitError('invite_unavailable');
      return;
    }

    let roomStatus: {
      readonly hostUid: string;
      readonly status: string;
      readonly expiresAt: number;
    } | null = null;
    try {
      const mmStub = this.env.MATCHMAKER.get(this.env.MATCHMAKER.idFromName('global'));
      roomStatus = await mmStub.getFriendRoomStatus(roomCode);
    } catch {
      emitError('room_not_active');
      return;
    }

    if (
      !roomStatus ||
      roomStatus.hostUid !== senderUid ||
      roomStatus.status !== 'waiting_for_guest' ||
      roomStatus.expiresAt <= nowMs
    ) {
      emitError('room_not_active');
      return;
    }

    const expiresAtMs = Math.min(roomStatus.expiresAt, nowMs + 5 * 60 * 1000);
    this.pruneEphemeralRoomInvites(nowMs);

    // 4. Aynı alıcıya aynı oda için idempotent kontrol (mevcut inviteId döndürülür, tekrar push yapılmaz)
    const dedupeKey = `${toUid}:${roomCode}`;
    const existingInvite = this.sentRoomInvites.get(dedupeKey);
    if (existingInvite && existingInvite.expiresAtMs > nowMs) {
      this.broadcastToUser({
        t: 'room_invite_sent',
        inviteId: existingInvite.inviteId,
        toUid,
      });
      return;
    }

    // 5. Hız sınırı: gönderen başına dakikada en fazla 5 davet (bellek içi)
    if (this.roomInviteRateTimestamps.length >= 5) {
      emitError('invite_rate_limited');
      return;
    }

    // 6. Alıcı DO'ya ilet
    const targetStub = this.env.USER_PROFILE.get(this.env.USER_PROFILE.idFromName(toUid));
    let remoteRes: Awaited<ReturnType<UserProfile['receiveRoomInvite']>>;
    try {
      remoteRes = await targetStub.receiveRoomInvite({
        fromUid: senderUid,
        fromSummary: senderSnap.summary,
        roomCode,
        expiresAtMs,
        nowMs,
      });
    } catch {
      emitError('invite_unavailable');
      return;
    }

    if (!remoteRes.ok) {
      emitError(remoteRes.code);
      return;
    }

    this.roomInviteRateTimestamps.push(nowMs);
    this.sentRoomInvites.set(dedupeKey, {
      inviteId: remoteRes.inviteId,
      expiresAtMs,
    });

    this.broadcastToUser({
      t: 'room_invite_sent',
      inviteId: remoteRes.inviteId,
      toUid,
    });
  }

  /**
   * Alıcı DO'da arkadaştan gelen oda davetini doğrular ve anlık olarak /ws/user soketlerine iletir.
   * allowMatchRequests ayarına BAĞLI DEĞİLDİR (yalnızca karşılıklı arkadaşlar gönderebilir).
   */
  async receiveRoomInvite(params: {
    readonly fromUid: string;
    readonly fromSummary: FriendProfileSummary;
    readonly roomCode: string;
    readonly expiresAtMs: number;
    readonly nowMs?: number;
  }): Promise<
    | { readonly ok: true; readonly inviteId: string }
    | { readonly ok: false; readonly code: RoomInviteErrorCode }
  > {
    const nowMs = params.nowMs ?? Date.now();
    this.ensureSchema();

    if (this.isDeleted()) {
      return { ok: false, code: 'invite_unavailable' };
    }

    const mySnap = await this.getFriendProfileSnapshot();
    if (mySnap.kind !== 'ok' || mySnap.summary.isGuest) {
      return { ok: false, code: 'invite_unavailable' };
    }

    if (this.isBlocked(params.fromUid)) {
      return { ok: false, code: 'invite_unavailable' };
    }

    const isFriendLocal =
      this.ctx.storage.sql
        .exec<{ friend_uid: string }>(
          'SELECT friend_uid FROM friends WHERE friend_uid = ? LIMIT 1',
          params.fromUid
        )
        .toArray().length > 0;
    if (!isFriendLocal) {
      return { ok: false, code: 'not_friends' };
    }

    if (!this.isOnline()) {
      return { ok: false, code: 'friend_offline' };
    }

    if (await this.isBusy()) {
      return { ok: false, code: 'friend_busy' };
    }

    this.pruneEphemeralRoomInvites(nowMs);

    const inviteId = crypto.randomUUID();
    this.pendingIncomingRoomInvites.set(inviteId, {
      inviteId,
      fromUid: params.fromUid,
      roomCode: params.roomCode,
      expiresAtMs: params.expiresAtMs,
    });

    // Alıcı belleğinde en fazla 5 aktif davet kaydı tutulur (eskisi çıkarılır)
    while (this.pendingIncomingRoomInvites.size > 5) {
      const oldestKey = this.pendingIncomingRoomInvites.keys().next().value;
      if (oldestKey !== undefined) {
        this.pendingIncomingRoomInvites.delete(oldestKey);
      } else {
        break;
      }
    }

    const fs = params.fromSummary;
    this.broadcastToUser({
      t: 'room_invite_received',
      inviteId,
      fromUid: params.fromUid,
      nickname: fs.nickname,
      avatarId: fs.avatarId,
      photoUrl: fs.photoUrl,
      frame: fs.frame,
      roomCode: params.roomCode,
      expiresAtMs: params.expiresAtMs,
    });

    return { ok: true, inviteId };
  }

  /**
   * Hesap silme (DELETE /me) öncesi temizlenecek tüm karşı taraf UID listesini döndürür
   * (arkadaşlar, tüm durumlardaki arkadaş istekleri, maç istekleri, engeller, ters engeller, oda davetleri).
   */
  async getFriendCleanupTargets(): Promise<string[]> {
    this.ensureSchema();
    if (this.isDeleted()) {
      return [];
    }

    const targets = new Set<string>();
    const fRows = this.ctx.storage.sql
      .exec<{ friend_uid: string }>('SELECT friend_uid FROM friends')
      .toArray();
    for (const r of fRows) targets.add(r.friend_uid);

    const inRows = this.ctx.storage.sql
      .exec<{ from_uid: string }>('SELECT from_uid FROM friend_requests_in')
      .toArray();
    for (const r of inRows) targets.add(r.from_uid);

    const outRows = this.ctx.storage.sql
      .exec<{ to_uid: string }>('SELECT to_uid FROM friend_requests_out')
      .toArray();
    for (const r of outRows) targets.add(r.to_uid);

    const matchInRows = this.ctx.storage.sql
      .exec<{ from_uid: string }>('SELECT from_uid FROM incoming_requests')
      .toArray();
    for (const r of matchInRows) targets.add(r.from_uid);

    const matchOutRows = this.ctx.storage.sql
      .exec<{ to_uid: string }>('SELECT to_uid FROM outgoing_requests')
      .toArray();
    for (const r of matchOutRows) targets.add(r.to_uid);

    const blockedByRows = this.ctx.storage.sql
      .exec<{ blocker_uid: string }>('SELECT blocker_uid FROM blocked_by_users')
      .toArray();
    for (const r of blockedByRows) targets.add(r.blocker_uid);

    const blockedRows = this.ctx.storage.sql
      .exec<{ blocked_uid: string }>('SELECT blocked_uid FROM blocked_users')
      .toArray();
    for (const r of blockedRows) targets.add(r.blocked_uid);

    for (const key of this.sentRoomInvites.keys()) {
      const sepIdx = key.indexOf(':');
      if (sepIdx > 0) targets.add(key.slice(0, sepIdx));
    }
    for (const inv of this.pendingIncomingRoomInvites.values()) {
      if (inv.fromUid) targets.add(inv.fromUid);
    }

    return Array.from(targets);
  }

  /**
   * GET /users/:uid/public için izleyen kullanıcının hedef kullanıcıyla arkadaşlık durumunu döndürür.
   */
  async getFriendshipStatusForViewer(
    targetUid: string,
    nowMs = Date.now()
  ): Promise<{ readonly friendshipStatus: FriendshipStatus; readonly requestId?: string }> {
    this.ensureSchema(nowMs);
    if (this.isDeleted()) {
      return { friendshipStatus: 'unavailable' };
    }

    this.pruneExpiredFriendRecords(nowMs);

    const fRows = this.ctx.storage.sql
      .exec<{ friend_uid: string }>(
        'SELECT friend_uid FROM friends WHERE friend_uid = ? LIMIT 1',
        targetUid
      )
      .toArray();
    if (fRows.length > 0) {
      return { friendshipStatus: 'friends' };
    }

    const outRows = this.ctx.storage.sql
      .exec<{ id: string }>(
        "SELECT id FROM friend_requests_out WHERE to_uid = ? AND status = 'pending' LIMIT 1",
        targetUid
      )
      .toArray();
    if (outRows.length > 0) {
      return { friendshipStatus: 'pending_out', requestId: outRows[0].id };
    }

    const inRows = this.ctx.storage.sql
      .exec<{ id: string }>(
        "SELECT id FROM friend_requests_in WHERE from_uid = ? AND status = 'pending' LIMIT 1",
        targetUid
      )
      .toArray();
    if (inRows.length > 0) {
      return { friendshipStatus: 'pending_in', requestId: inRows[0].id };
    }

    return { friendshipStatus: 'none' };
  }
}
