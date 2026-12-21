import { authenticateRequest, authenticateAuth, type AuthEnv, type AuthContext } from './auth';
import { deleteFirebaseAuthUser } from './firebaseAuthAdmin';
import { sanitizeErrorForLog } from './logSanitizer';
import {
  isAdSsvEnabled,
  isValidAdClaimId,
  isValidAdPlacement,
  isValidAdToken,
  type AdRewardKind,
  type AdRewardsEnv,
} from './adRewards';
import { verifyAdMobSsvRequest } from './adSsv';
import type { EnergyEnv } from './energy';
import {
  getExtraTimeConfig,
  getGiveAnswerConfig,
  isValidBotMatchId,
  isSupportedPowerup,
  type PowerupEnv,
} from './powerup';
import { validateSoloMatchResult } from './soloMatch';
import { Matchmaker } from './matchmaker';
import { MatchRoom } from './matchRoom';
import { UserProfile, GUEST_NICKNAME_LOCK_MIN_BUILD, getGuestNicknameLockMinBuild, getNicknameCooldownMessage } from './userProfile';
import { resolveDisplayName } from './displayName';
import { isValidAvatarId } from './avatars';
import { Leaderboard, type LeaderboardSeedEntry } from './leaderboard';
import { getEconomyConfig, toPublicEconomyConfig } from './economyConfig';
import {
  ReportStore,
  VALID_USER_REPORT_REASONS,
  sanitizeReportDetails,
  type UserReportOtherDetail,
  type UserReportReason,
  type UserReportReasonCounts,
} from './reportStore';
import {
  buildDailyObjectionKey,
  getMaxObjectionsPerDay,
  isValidObjectionType,
  validateDeleteObjectionInput,
  validateObjectionBody,
  type ObjectionsEnv,
} from './objections';
import {
  FriendDirectory,
  normalizeFriendCode,
  type FriendsLimitsEnv,
} from './friendDirectory';

export {
  Matchmaker,
  MatchRoom,
  UserProfile,
  Leaderboard,
  ReportStore,
  FriendDirectory,
};

export interface Env extends AuthEnv, EnergyEnv, PowerupEnv, AdRewardsEnv, ObjectionsEnv, FriendsLimitsEnv {
  readonly MATCHMAKER: DurableObjectNamespace<Matchmaker>;
  readonly MATCH_ROOM: DurableObjectNamespace<MatchRoom>;
  readonly USER_PROFILE: DurableObjectNamespace<UserProfile>;
  readonly LEADERBOARD?: DurableObjectNamespace<Leaderboard>;
  readonly REPORT_STORE?: DurableObjectNamespace<ReportStore>;
  readonly FRIEND_DIRECTORY?: DurableObjectNamespace<FriendDirectory>;
  readonly ADMIN_TOKEN?: string;
  readonly MAX_REPORTS_PER_DAY?: string;
  readonly MAX_BLOCKS_PER_USER?: string;
  readonly FAST_TIMERS?: string;
  readonly TURN_GRACE_MS?: string;
  readonly CONTENT_SOURCE?: string;
  readonly FIREBASE_DATABASE_URL?: string;
  readonly FIREBASE_SERVICE_ACCOUNT_B64?: string;
  readonly CONTENT_TTL_SECONDS?: string;
  readonly CONTENT_VERSION_CHECK_SECONDS?: string;
  readonly START_COINS?: string;
  readonly WIN_COINS?: string;
  readonly LOSS_COINS?: string;
  readonly DISCONNECT_WIN_COINS?: string;
  readonly DISCONNECT_LOSS_COINS?: string;
  readonly DAILY_MATCH_COIN_CAP?: string;
  readonly EXTRA_TIME_COST?: string;
  readonly EXTRA_TIME_SECONDS?: string;
  readonly GIVE_ANSWER_COST?: string;
  readonly VISUAL_FRAMES_MIN_BUILD?: string;
  readonly RETIRED_FRAMES_BUILD?: string;
  readonly GUEST_NICKNAME_LOCK_MIN_BUILD?: string;
  readonly LEADERBOARD_PAIR_WIN_CAP?: string;
  readonly PHOTO_AUTO_BLOCK_REPORTS?: string;
}

function parseClientBuild(request: Request): number {
  const header = request.headers.get('x-app-build');
  if (!header) return 0;
  const parsed = parseInt(header.trim(), 10);
  if (!Number.isFinite(parsed) || parsed < 0) return 0;
  return parsed;
}

function isValidUid(uid: unknown): uid is string {
  return typeof uid === 'string' && /^[a-zA-Z0-9_-]{1,128}$/.test(uid);
}

const jsonHeaders = {
  'Content-Type': 'application/json; charset=utf-8',
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Methods': 'GET, PUT, POST, DELETE, OPTIONS',
  'Access-Control-Allow-Headers': 'Authorization, Content-Type',
};

function isValidAdminToken(token: string, expected?: string): boolean {
  if (!expected || token.length === 0) return false;
  const enc = new TextEncoder();
  const aBuf = enc.encode(token);
  const bBuf = enc.encode(expected);
  if (aBuf.byteLength !== bBuf.byteLength) return false;

  let mismatch = 0;
  for (let i = 0; i < aBuf.byteLength; i++) {
    mismatch |= aBuf[i] ^ bBuf[i];
  }
  return mismatch === 0;
}

export default {
  async fetch(request: Request, env: Env): Promise<Response> {
    const url = new URL(request.url);
    const pathname = url.pathname;

    // CORS preflight desteği
    if (request.method === 'OPTIONS') {
      return new Response(null, {
        status: 204,
        headers: jsonHeaders,
      });
    }

    // Sağlık kontrolü rotası
    if (request.method === 'GET' && pathname === '/health') {
      return new Response('ok', {
        status: 200,
        headers: { 'Content-Type': 'text/plain; charset=utf-8' },
      });
    }

    // Profil sorgulama rotası: GET /me
    if (request.method === 'GET' && pathname === '/me') {
      const auth = await authenticateAuth(request, env);
      if (!auth) {
        return new Response(JSON.stringify({ error: 'unauthorized' }), {
          status: 401,
          headers: jsonHeaders,
        });
      }
      const uid = auth.uid;

      const clientBuild = parseClientBuild(request);

      try {
        const profileStub = env.USER_PROFILE.get(env.USER_PROFILE.idFromName(uid));
        const profile = await profileStub.getProfile(
          uid,
          clientBuild,
          auth.isGuest,
          Date.now(),
          auth.pictureUrl,
          true
        );
        const serverNowMs = Date.now();
        const energyState = await profileStub.getEnergyState(uid, serverNowMs);
        return new Response(
          JSON.stringify({
            ...profile,
            isGuest: profile.isGuest !== undefined ? profile.isGuest : auth.isGuest,
            serverNowMs,
            energy: energyState,
            economy: toPublicEconomyConfig(getEconomyConfig(env)),
          }),
          {
            status: 200,
            headers: jsonHeaders,
          }
        );
      } catch (err) {
        const msg = err instanceof Error ? err.message : String(err);
        if (msg === 'account_deleted') {
          return new Response(
            JSON.stringify({ error: 'account_deleted', message: 'Hesap silinmiş' }),
            {
              status: 410,
              headers: jsonHeaders,
            }
          );
        }
        return new Response(JSON.stringify({ error: 'internal_error', message: msg }), {
          status: 500,
          headers: jsonHeaders,
        });
      }
    }

    // Takma ad güncelleme rotası: PUT /me/nickname
    if (request.method === 'PUT' && pathname === '/me/nickname') {
      const auth = await authenticateAuth(request, env);
      if (!auth) {
        return new Response(JSON.stringify({ error: 'unauthorized' }), {
          status: 401,
          headers: jsonHeaders,
        });
      }

      if (auth.isGuest) {
        const clientBuild = parseClientBuild(request);
        const lockMinBuild = getGuestNicknameLockMinBuild(env);

        if (clientBuild < lockMinBuild) {
          // Uyum katmanı (eski istemci: build < 13 veya eksik başlık):
          // Gönderilen adı yok say, profili DEĞİŞTİRME, normal başarılı yanıtı mevcut M-#### adıyla 200 dön.
          const uid = auth.uid;
          try {
            const profileStub = env.USER_PROFILE.get(env.USER_PROFILE.idFromName(uid));
            const profile = await profileStub.getProfile(uid, 0, true);
            return new Response(
              JSON.stringify({
                ok: true,
                nickname: profile.nickname,
              }),
              {
                status: 200,
                headers: jsonHeaders,
              }
            );
          } catch (err) {
            const msg = err instanceof Error ? err.message : String(err);
            if (msg === 'account_deleted') {
              return new Response(
                JSON.stringify({ error: 'account_deleted', message: 'Hesap silinmiş' }),
                {
                  status: 410,
                  headers: jsonHeaders,
                }
              );
            }
            return new Response(
              JSON.stringify({ error: 'internal_error', message: msg }),
              {
                status: 500,
                headers: jsonHeaders,
              }
            );
          }
        }

        return new Response(
          JSON.stringify({
            error: 'guest_nickname_locked',
            message:
              'Misafir hesaplar takma ad değiştiremez. Özel takma ad belirlemek için Google ile giriş yapmalısın.',
          }),
          {
            status: 403,
            headers: jsonHeaders,
          }
        );
      }

      const uid = auth.uid;

      let body: unknown;
      try {
        body = await request.json();
      } catch {
        return new Response(
          JSON.stringify({ error: 'bad_request', message: 'Geçersiz JSON gövdesi' }),
          {
            status: 400,
            headers: jsonHeaders,
          }
        );
      }

      const nickname = (body as { nickname?: unknown })?.nickname;
      if (typeof nickname !== 'string') {
        return new Response(
          JSON.stringify({ error: 'invalid_nickname', message: 'nickname alanı dize olmalıdır' }),
          {
            status: 400,
            headers: jsonHeaders,
          }
        );
      }

      try {
        const profileStub = env.USER_PROFILE.get(env.USER_PROFILE.idFromName(uid));
        if (await profileStub.isDeleted()) {
          return new Response(
            JSON.stringify({ error: 'account_deleted', message: 'Hesap silinmiş' }),
            {
              status: 410,
              headers: jsonHeaders,
            }
          );
        }
        const result = await profileStub.setNickname(nickname, uid, Date.now(), auth.isGuest);

        // Leaderboard tablosundaki eski takma adı da güncelle
        if (env.LEADERBOARD) {
          try {
            const leaderboardStub = env.LEADERBOARD.get(env.LEADERBOARD.idFromName('global'));
            await leaderboardStub.updateNickname(uid, result.nickname);
          } catch (lbErr) {
            console.error('Leaderboard updateNickname failed:', lbErr);
          }
        }

        return new Response(JSON.stringify(result), {
          status: 200,
          headers: jsonHeaders,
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
            {
              status: 403,
              headers: jsonHeaders,
            }
          );
        }
        if (msg === 'account_deleted') {
          return new Response(
            JSON.stringify({ error: 'account_deleted', message: 'Hesap silinmiş' }),
            {
              status: 410,
              headers: jsonHeaders,
            }
          );
        }
        if (msg === 'nickname_cooldown') {
          const remainingSeconds =
            (err as { remainingSeconds?: number }).remainingSeconds ?? 86400;
          return new Response(
            JSON.stringify({
              error: 'nickname_cooldown',
              message: getNicknameCooldownMessage(remainingSeconds),
              remainingSeconds,
            }),
            {
              status: 429,
              headers: {
                ...jsonHeaders,
                'Retry-After': String(remainingSeconds),
              },
            }
          );
        }
        if (msg === 'reserved_nickname') {
          return new Response(
            JSON.stringify({
              error: 'reserved_nickname',
              message: 'Bu takma ad sistem tarafından ayrılmıştır, lütfen başka bir ad seçin.',
            }),
            {
              status: 400,
              headers: jsonHeaders,
            }
          );
        }
        if (msg === 'nickname_blocked') {
          return new Response(
            JSON.stringify({
              error: 'nickname_blocked',
              message: 'Bu takma ad kullanılamaz.',
            }),
            {
              status: 422,
              headers: jsonHeaders,
            }
          );
        }
        return new Response(
          JSON.stringify({ error: 'invalid_nickname', message: msg }),
          {
            status: 400,
            headers: jsonHeaders,
          }
        );
      }
    }

    // Avatar çerçevesi kuşanma rotası: PUT /me/frame
    if (request.method === 'PUT' && pathname === '/me/frame') {
      const uid = await authenticateRequest(request, env);
      if (!uid) {
        return new Response(JSON.stringify({ error: 'unauthorized' }), {
          status: 401,
          headers: jsonHeaders,
        });
      }

      let body: { frameId?: unknown; frame?: unknown };
      try {
        body = (await request.json()) as { frameId?: unknown; frame?: unknown };
      } catch {
        return new Response(
          JSON.stringify({ error: 'bad_request', message: 'Geçersiz JSON gövdesi' }),
          { status: 400, headers: jsonHeaders }
        );
      }

      const rawFrame =
        typeof body?.frameId === 'string' && body.frameId.trim().length > 0
          ? body.frameId
          : typeof body?.frame === 'string' && body.frame.trim().length > 0
            ? body.frame
            : null;

      if (!rawFrame) {
        return new Response(
          JSON.stringify({ error: 'bad_request', message: 'frameId veya frame alanı dize olmalıdır' }),
          { status: 400, headers: jsonHeaders }
        );
      }

      const frameId = rawFrame.trim().toLowerCase();

      const clientBuild = parseClientBuild(request);

      try {
        const profileStub = env.USER_PROFILE.get(env.USER_PROFILE.idFromName(uid));
        if (await profileStub.isDeleted()) {
          return new Response(
            JSON.stringify({ error: 'account_deleted', message: 'Hesap silinmiş' }),
            { status: 410, headers: jsonHeaders }
          );
        }
        const res = await profileStub.equipFrame(frameId, uid, clientBuild);
        if (!res.success) {
          if (res.error === 'item_retired') {
            return new Response(
              JSON.stringify({ error: 'item_retired', message: 'Bu çerçeve emekliye ayrılmıştır ve kuşanılamaz' }),
              { status: 400, headers: jsonHeaders }
            );
          }
          if (res.error === 'item_not_owned') {
            return new Response(
              JSON.stringify({ error: 'item_not_owned', message: 'Bu çerçeveye sahip değilsiniz' }),
              { status: 400, headers: jsonHeaders }
            );
          }
          return new Response(
            JSON.stringify({ error: 'invalid_frame', message: 'Geçersiz çerçeve kimliği' }),
            { status: 400, headers: jsonHeaders }
          );
        }

        // Leaderboard tablosundaki çerçeveyi de güncelle (hata verirse kuşanma başarısız sayılmaz)
        if (env.LEADERBOARD) {
          try {
            const leaderboardStub = env.LEADERBOARD.get(env.LEADERBOARD.idFromName('global'));
            await leaderboardStub.updateFrame(uid, frameId);
          } catch (lbErr) {
            console.error('Leaderboard updateFrame failed:', lbErr);
          }
        }

        return new Response(JSON.stringify(res), {
          status: 200,
          headers: jsonHeaders,
        });
      } catch (err) {
        console.error('PUT /me/frame error:', err);
        const msg = err instanceof Error ? err.message : String(err);
        if (msg === 'account_deleted') {
          return new Response(
            JSON.stringify({ error: 'account_deleted', message: 'Hesap silinmiş' }),
            { status: 410, headers: jsonHeaders }
          );
        }
        return new Response(JSON.stringify({ error: 'internal_error', message: msg }), {
          status: 500,
          headers: jsonHeaders,
        });
      }
    }

    // Avatar seçme rotası: POST /me/avatar (misafirler dahil tüm kimliği doğrulanmış kullanıcılar)
    if (request.method === 'POST' && pathname === '/me/avatar') {
      const auth = await authenticateAuth(request, env);
      if (!auth) {
        return new Response(JSON.stringify({ error: 'unauthorized' }), {
          status: 401,
          headers: jsonHeaders,
        });
      }

      let body: { avatarId?: unknown };
      try {
        body = (await request.json()) as { avatarId?: unknown };
      } catch {
        return new Response(
          JSON.stringify({ error: 'bad_request', message: 'Geçersiz JSON gövdesi' }),
          { status: 400, headers: jsonHeaders }
        );
      }

      const rawAvatarId = body?.avatarId;
      if (!isValidAvatarId(rawAvatarId)) {
        return new Response(
          JSON.stringify({ error: 'invalid_avatar', message: 'Geçersiz avatar kimliği' }),
          { status: 400, headers: jsonHeaders }
        );
      }

      const clientBuild = parseClientBuild(request);

      try {
        const profileStub = env.USER_PROFILE.get(env.USER_PROFILE.idFromName(auth.uid));
        if (await profileStub.isDeleted()) {
          return new Response(
            JSON.stringify({ error: 'account_deleted', message: 'Hesap silinmiş' }),
            { status: 410, headers: jsonHeaders }
          );
        }

        const res = await profileStub.setAvatar(rawAvatarId, auth.uid, clientBuild, auth.isGuest);
        if (!res.ok) {
          return new Response(
            JSON.stringify({ error: 'invalid_avatar', message: 'Geçersiz avatar kimliği' }),
            { status: 400, headers: jsonHeaders }
          );
        }

        if (env.LEADERBOARD) {
          try {
            const leaderboardStub = env.LEADERBOARD.get(env.LEADERBOARD.idFromName('global'));
            await leaderboardStub.updateAvatar(auth.uid, res.avatarId);
          } catch (lbErr) {
            console.error('Leaderboard updateAvatar failed:', lbErr);
          }
        }

        return new Response(JSON.stringify(res), {
          status: 200,
          headers: jsonHeaders,
        });
      } catch (err) {
        const msg = err instanceof Error ? err.message : String(err);
        if (msg === 'account_deleted') {
          return new Response(
            JSON.stringify({ error: 'account_deleted', message: 'Hesap silinmiş' }),
            { status: 410, headers: jsonHeaders }
          );
        }
        return new Response(JSON.stringify({ error: 'internal_error', message: msg }), {
          status: 500,
          headers: jsonHeaders,
        });
      }
    }

    // Google fotoğrafı tercihi ve bilgilendirme rotası: POST /me/photo-setting
    if (request.method === 'POST' && pathname === '/me/photo-setting') {
      const auth = await authenticateAuth(request, env);
      if (!auth) {
        return new Response(JSON.stringify({ error: 'unauthorized' }), {
          status: 401,
          headers: jsonHeaders,
        });
      }

      let body: { enabled?: unknown; noticeSeen?: unknown };
      try {
        body = (await request.json()) as { enabled?: unknown; noticeSeen?: unknown };
      } catch {
        return new Response(
          JSON.stringify({ error: 'bad_request', message: 'Geçersiz JSON gövdesi' }),
          { status: 400, headers: jsonHeaders }
        );
      }

      const hasEnabled = body?.enabled !== undefined;
      const hasNoticeSeen = body?.noticeSeen !== undefined;
      if (
        (!hasEnabled && !hasNoticeSeen) ||
        (hasEnabled && typeof body.enabled !== 'boolean') ||
        (hasNoticeSeen && typeof body.noticeSeen !== 'boolean')
      ) {
        return new Response(
          JSON.stringify({ error: 'bad_request', message: 'enabled veya noticeSeen boolean olmalıdır' }),
          { status: 400, headers: jsonHeaders }
        );
      }

      try {
        const profileStub = env.USER_PROFILE.get(env.USER_PROFILE.idFromName(auth.uid));
        if (await profileStub.isDeleted()) {
          return new Response(
            JSON.stringify({ error: 'account_deleted', message: 'Hesap silinmiş' }),
            { status: 410, headers: jsonHeaders }
          );
        }

        const res = await profileStub.setPhotoSetting({
          enabled: hasEnabled ? (body.enabled as boolean) : undefined,
          noticeSeen: hasNoticeSeen ? (body.noticeSeen as boolean) : undefined,
          uid: auth.uid,
          isGuest: auth.isGuest,
          tokenPictureUrl: auth.pictureUrl,
        });

        if (!res.ok) {
          return new Response(
            JSON.stringify({
              error: 'guest_photo_unavailable',
              message: 'Misafir hesaplarda Google fotoğrafı kullanılamaz',
            }),
            { status: 403, headers: jsonHeaders }
          );
        }

        return new Response(JSON.stringify(res), {
          status: 200,
          headers: jsonHeaders,
        });
      } catch (err) {
        const msg = err instanceof Error ? err.message : String(err);
        if (msg === 'account_deleted') {
          return new Response(
            JSON.stringify({ error: 'account_deleted', message: 'Hesap silinmiş' }),
            { status: 410, headers: jsonHeaders }
          );
        }
        return new Response(JSON.stringify({ error: 'internal_error', message: msg }), {
          status: 500,
          headers: jsonHeaders,
        });
      }
    }

    // Kullanıcı Ayarları Güncelleme rotası: PUT /me/settings
    if (request.method === 'PUT' && pathname === '/me/settings') {
      const uid = await authenticateRequest(request, env);
      if (!uid) {
        return new Response(JSON.stringify({ error: 'unauthorized' }), {
          status: 401,
          headers: jsonHeaders,
        });
      }

      let body: { allowMatchRequests?: unknown };
      try {
        body = await request.json();
      } catch {
        return new Response(
          JSON.stringify({ error: 'bad_request', message: 'Geçersiz JSON gövdesi' }),
          { status: 400, headers: jsonHeaders }
        );
      }

      if (typeof body?.allowMatchRequests !== 'boolean') {
        return new Response(
          JSON.stringify({
            error: 'bad_request',
            message: 'allowMatchRequests alanı boolean olmalıdır',
          }),
          { status: 400, headers: jsonHeaders }
        );
      }

      try {
        const profileStub = env.USER_PROFILE.get(env.USER_PROFILE.idFromName(uid));
        if (await profileStub.isDeleted()) {
          return new Response(
            JSON.stringify({ error: 'account_deleted', message: 'Hesap silinmiş' }),
            { status: 410, headers: jsonHeaders }
          );
        }
        const updated = await profileStub.updateSettings({
          allowMatchRequests: body.allowMatchRequests,
        });
        return new Response(JSON.stringify({ ok: true, ...updated }), {
          status: 200,
          headers: jsonHeaders,
        });
      } catch (err) {
        console.error('PUT /me/settings error:', err);
        const msg = err instanceof Error ? err.message : String(err);
        if (msg === 'account_deleted') {
          return new Response(
            JSON.stringify({ error: 'account_deleted', message: 'Hesap silinmiş' }),
            { status: 410, headers: jsonHeaders }
          );
        }
        return new Response(JSON.stringify({ error: 'internal_error', message: msg }), {
          status: 500,
          headers: jsonHeaders,
        });
      }
    }

    // Mağaza katalog ve durum rotası: GET /store
    if (request.method === 'GET' && pathname === '/store') {
      const uid = await authenticateRequest(request, env);
      if (!uid) {
        return new Response(JSON.stringify({ error: 'unauthorized' }), {
          status: 401,
          headers: jsonHeaders,
        });
      }

      const clientBuild = parseClientBuild(request);

      try {
        const profileStub = env.USER_PROFILE.get(env.USER_PROFILE.idFromName(uid));
        const storeData = await profileStub.getStoreState(uid, clientBuild);
        const serverNowMs = Date.now();
        const energyState = await profileStub.getEnergyState(uid, serverNowMs);
        return new Response(
          JSON.stringify({
            ...storeData,
            serverNowMs,
            energy: energyState,
          }),
          {
            status: 200,
            headers: jsonHeaders,
          }
        );
      } catch (err) {
        const msg = err instanceof Error ? err.message : String(err);
        if (msg === 'account_deleted') {
          return new Response(
            JSON.stringify({ error: 'account_deleted', message: 'Hesap silinmiş' }),
            {
              status: 410,
              headers: jsonHeaders,
            }
          );
        }
        return new Response(JSON.stringify({ error: 'internal_error', message: msg }), {
          status: 500,
          headers: jsonHeaders,
        });
      }
    }

    // Mağazadan çerçeve satın alma: POST /store/purchase
    if (request.method === 'POST' && pathname === '/store/purchase') {
      const uid = await authenticateRequest(request, env);
      if (!uid) {
        return new Response(JSON.stringify({ error: 'unauthorized' }), {
          status: 401,
          headers: jsonHeaders,
        });
      }

      let body: { itemId?: unknown };
      try {
        body = (await request.json()) as { itemId?: unknown };
      } catch {
        return new Response(
          JSON.stringify({ error: 'bad_request', message: 'Geçersiz JSON gövdesi' }),
          { status: 400, headers: jsonHeaders }
        );
      }

      if (typeof body?.itemId !== 'string' || body.itemId.trim().length === 0) {
        return new Response(
          JSON.stringify({ error: 'bad_request', message: 'itemId alanı dize olmalıdır' }),
          { status: 400, headers: jsonHeaders }
        );
      }

      const clientBuild = parseClientBuild(request);

      try {
        const profileStub = env.USER_PROFILE.get(env.USER_PROFILE.idFromName(uid));
        if (await profileStub.isDeleted()) {
          return new Response(
            JSON.stringify({ error: 'account_deleted', message: 'Hesap silinmiş' }),
            { status: 410, headers: jsonHeaders }
          );
        }
        const res = await profileStub.purchaseItem(body.itemId.trim(), uid, clientBuild);
        if (!res.success) {
          if (res.error === 'item_retired') {
            return new Response(
              JSON.stringify({
                error: 'item_retired',
                message: 'Bu çerçeve emekliye ayrılmıştır ve artık satın alınamaz',
              }),
              { status: 400, headers: jsonHeaders }
            );
          }
          if (res.error === 'not_enough_coins') {
            return new Response(
              JSON.stringify({ error: 'not_enough_coins', message: 'Yetersiz jeton', coins: res.coins }),
              { status: 402, headers: jsonHeaders }
            );
          }
          if (res.error === 'already_owned') {
            return new Response(
              JSON.stringify({ error: 'already_owned', message: 'Bu çerçeveye zaten sahipsiniz' }),
              { status: 400, headers: jsonHeaders }
            );
          }
          if (res.error === 'unsupported_client_version') {
            return new Response(
              JSON.stringify({
                error: 'unsupported_client_version',
                message: 'Bu çerçeveyi satın almak için uygulamanızı güncelleyin',
              }),
              { status: 400, headers: jsonHeaders }
            );
          }
          return new Response(
            JSON.stringify({ error: 'invalid_item', message: 'Geçersiz çerçeve öğesi' }),
            { status: 400, headers: jsonHeaders }
          );
        }

        return new Response(JSON.stringify(res), {
          status: 200,
          headers: jsonHeaders,
        });
      } catch (err) {
        const msg = err instanceof Error ? err.message : String(err);
        if (msg === 'account_deleted') {
          return new Response(
            JSON.stringify({ error: 'account_deleted', message: 'Hesap silinmiş' }),
            { status: 410, headers: jsonHeaders }
          );
        }
        return new Response(JSON.stringify({ error: 'internal_error', message: msg }), {
          status: 500,
          headers: jsonHeaders,
        });
      }
    }

    // Enerji paketi satın alma: POST /store/energy
    if (request.method === 'POST' && pathname === '/store/energy') {
      const uid = await authenticateRequest(request, env);
      if (!uid) {
        return new Response(JSON.stringify({ error: 'unauthorized' }), {
          status: 401,
          headers: jsonHeaders,
        });
      }

      let body: { pack?: unknown };
      try {
        body = (await request.json()) as { pack?: unknown };
      } catch {
        return new Response(
          JSON.stringify({ error: 'bad_request', message: 'Geçersiz JSON gövdesi' }),
          { status: 400, headers: jsonHeaders }
        );
      }

      if (body?.pack !== 'one' && body?.pack !== 'full') {
        return new Response(
          JSON.stringify({ error: 'invalid_pack', message: "pack alanı 'one' veya 'full' olmalıdır" }),
          { status: 400, headers: jsonHeaders }
        );
      }

      try {
        const profileStub = env.USER_PROFILE.get(env.USER_PROFILE.idFromName(uid));
        if (await profileStub.isDeleted()) {
          return new Response(
            JSON.stringify({ error: 'account_deleted', message: 'Hesap silinmiş' }),
            { status: 410, headers: jsonHeaders }
          );
        }
        const res = await profileStub.purchaseEnergy({ pack: body.pack, uid });
        if (!res.success) {
          if (res.error === 'energy_disabled') {
            return new Response(
              JSON.stringify({ error: 'energy_disabled', message: 'Enerji sistemi şu anda aktif değil' }),
              { status: 400, headers: jsonHeaders }
            );
          }
          if (res.error === 'energy_full') {
            return new Response(
              JSON.stringify({ error: 'energy_full', message: 'Enerjiniz zaten dolu' }),
              { status: 400, headers: jsonHeaders }
            );
          }
          if (res.error === 'daily_limit_reached') {
            return new Response(
              JSON.stringify({
                error: 'daily_limit_reached',
                message: 'Bugünkü enerji satın alma sınırına ulaştın',
                coinPurchase: res.coinPurchase,
              }),
              { status: 429, headers: jsonHeaders }
            );
          }
          if (res.error === 'not_enough_coins') {
            return new Response(
              JSON.stringify({ error: 'not_enough_coins', message: 'Yetersiz jeton', coins: res.coins }),
              { status: 402, headers: jsonHeaders }
            );
          }
          return new Response(
            JSON.stringify({ error: 'invalid_pack', message: 'Geçersiz paket' }),
            { status: 400, headers: jsonHeaders }
          );
        }

        return new Response(JSON.stringify(res), {
          status: 200,
          headers: jsonHeaders,
        });
      } catch (err) {
        const msg = err instanceof Error ? err.message : String(err);
        if (msg === 'account_deleted') {
          return new Response(
            JSON.stringify({ error: 'account_deleted', message: 'Hesap silinmiş' }),
            { status: 410, headers: jsonHeaders }
          );
        }
        return new Response(JSON.stringify({ error: 'internal_error', message: msg }), {
          status: 500,
          headers: jsonHeaders,
        });
      }
    }

    // Günlük giriş takvimi ödülü talep etme: POST /calendar/claim
    if (request.method === 'POST' && pathname === '/calendar/claim') {
      const uid = await authenticateRequest(request, env);
      if (!uid) {
        return new Response(JSON.stringify({ error: 'unauthorized' }), {
          status: 401,
          headers: jsonHeaders,
        });
      }

      try {
        const profileStub = env.USER_PROFILE.get(env.USER_PROFILE.idFromName(uid));
        if (await profileStub.isDeleted()) {
          return new Response(
            JSON.stringify({ error: 'account_deleted', message: 'Hesap silinmiş' }),
            { status: 410, headers: jsonHeaders }
          );
        }

        const res = await profileStub.claimDailyCalendar({ uid });
        if (!res.ok) {
          if (res.error === 'calendar_disabled') {
            return new Response(
              JSON.stringify({
                ok: false,
                error: 'calendar_disabled',
                dailyCalendar: res.dailyCalendar,
              }),
              { status: 503, headers: jsonHeaders }
            );
          }
          return new Response(
            JSON.stringify({
              ok: false,
              error: 'already_claimed',
              dailyCalendar: res.dailyCalendar,
            }),
            { status: 409, headers: jsonHeaders }
          );
        }

        return new Response(JSON.stringify(res), {
          status: 200,
          headers: jsonHeaders,
        });
      } catch (err) {
        const msg = err instanceof Error ? err.message : String(err);
        if (msg === 'account_deleted') {
          return new Response(
            JSON.stringify({ error: 'account_deleted', message: 'Hesap silinmiş' }),
            { status: 410, headers: jsonHeaders }
          );
        }
        return new Response(JSON.stringify({ error: 'internal_error', message: msg }), {
          status: 500,
          headers: jsonHeaders,
        });
      }
    }

    // Ödüllü reklam oturumu başlatma: POST /ads/start
    if (request.method === 'POST' && pathname === '/ads/start') {
      const uid = await authenticateRequest(request, env);
      if (!uid) {
        return new Response(JSON.stringify({ error: 'unauthorized' }), {
          status: 401,
          headers: jsonHeaders,
        });
      }

      let rawBody = '';
      try {
        rawBody = await request.text();
      } catch {
        return new Response(
          JSON.stringify({ error: 'bad_request', message: 'Geçersiz istek gövdesi' }),
          { status: 400, headers: jsonHeaders }
        );
      }

      if (new TextEncoder().encode(rawBody).byteLength > 4096) {
        return new Response(
          JSON.stringify({ error: 'payload_too_large', message: 'İstek gövdesi 4 KB sınırını aşıyor' }),
          { status: 413, headers: jsonHeaders }
        );
      }

      let body: { placement?: unknown; matchId?: unknown; rewardKind?: unknown };
      try {
        body = JSON.parse(rawBody) as { placement?: unknown; matchId?: unknown; rewardKind?: unknown };
      } catch {
        return new Response(
          JSON.stringify({ error: 'bad_request', message: 'Geçersiz JSON gövdesi' }),
          { status: 400, headers: jsonHeaders }
        );
      }

      if (!isValidAdPlacement(body?.placement)) {
        return new Response(
          JSON.stringify({ error: 'invalid_placement', message: 'Geçersiz reklam yeri' }),
          { status: 400, headers: jsonHeaders }
        );
      }

      if (
        body?.rewardKind !== undefined &&
        body.rewardKind !== 'coins' &&
        body.rewardKind !== 'energy'
      ) {
        return new Response(
          JSON.stringify({ error: 'invalid_reward_kind', message: "rewardKind 'coins' veya 'energy' olmalıdır" }),
          { status: 400, headers: jsonHeaders }
        );
      }

      try {
        const profileStub = env.USER_PROFILE.get(env.USER_PROFILE.idFromName(uid));
        if (await profileStub.isDeleted()) {
          return new Response(
            JSON.stringify({ error: 'account_deleted', message: 'Hesap silinmiş' }),
            { status: 410, headers: jsonHeaders }
          );
        }

        const res = await profileStub.startAdSession({
          placement: body.placement,
          matchId: typeof body?.matchId === 'string' ? body.matchId : undefined,
          rewardKind: body?.rewardKind as AdRewardKind | undefined,
          uid,
        });

        if (!res.ok) {
          if (res.error === 'legacy_flow_deprecated') {
            return new Response(
              JSON.stringify({
                error: 'legacy_flow_deprecated',
                message: 'Eski reklam ödül akışı artık desteklenmiyor',
              }),
              { status: 400, headers: jsonHeaders }
            );
          }
          if (res.error === 'ssv_pending') {
            return new Response(
              JSON.stringify({
                ok: false,
                error: 'ssv_pending',
                retryAfterSeconds: res.retryAfterSeconds ?? 2,
              }),
              { status: 409, headers: jsonHeaders }
            );
          }
          if (res.error === 'ads_disabled') {
            return new Response(
              JSON.stringify({ error: 'ads_disabled', message: 'Ödüllü reklamlar şu anda aktif değil' }),
              { status: 503, headers: jsonHeaders }
            );
          }
          if (res.error === 'energy_full' || res.error === 'already_claimed') {
            return new Response(
              JSON.stringify({ error: res.error }),
              { status: 409, headers: jsonHeaders }
            );
          }
          if (res.error === 'too_soon') {
            return new Response(
              JSON.stringify({
                error: 'too_soon',
                message: 'Lütfen yeni bir reklam ödülü için biraz bekle',
                retryAfterSeconds: res.retryAfterSeconds,
                nextClaimAtMs: res.nextClaimAtMs,
              }),
              { status: 429, headers: jsonHeaders }
            );
          }
          if (res.error === 'daily_limit_reached') {
            return new Response(
              JSON.stringify({
                error: 'daily_limit_reached',
                message: 'Bugünkü reklam ödülü sınırına ulaştın',
              }),
              { status: 429, headers: jsonHeaders }
            );
          }
          return new Response(
            JSON.stringify({ error: res.error }),
            { status: 400, headers: jsonHeaders }
          );
        }

        return new Response(
          JSON.stringify({
            token: res.token,
            expiresAtMs: res.expiresAtMs,
            placement: res.placement,
          }),
          { status: 200, headers: jsonHeaders }
        );
      } catch (err) {
        const msg = err instanceof Error ? err.message : String(err);
        if (msg === 'account_deleted') {
          return new Response(
            JSON.stringify({ error: 'account_deleted', message: 'Hesap silinmiş' }),
            { status: 410, headers: jsonHeaders }
          );
        }
        return new Response(JSON.stringify({ error: 'internal_error', message: msg }), {
          status: 500,
          headers: jsonHeaders,
        });
      }
    }

    // AdMob Server-Side Verification (SSV) callback uç noktası: GET /ads/ssv
    if (request.method === 'GET' && pathname === '/ads/ssv') {
      if (!isAdSsvEnabled(env)) {
        console.log('ad_ssv_disabled');
        return new Response('ok', { status: 200 });
      }

      const verified = await verifyAdMobSsvRequest(request.url);
      if (!verified.ok) {
        return new Response(
          JSON.stringify({ error: verified.error }),
          { status: verified.status, headers: jsonHeaders }
        );
      }

      if (
        !verified.userId ||
        !isValidUid(verified.userId) ||
        !verified.customData ||
        !isValidAdToken(verified.customData)
      ) {
        console.log('ad_ssv_ignored:missing_or_invalid_user_or_token');
        return new Response('ok', { status: 200 });
      }

      try {
        const profileStub = env.USER_PROFILE.get(
          env.USER_PROFILE.idFromName(verified.userId)
        );
        const markRes = await profileStub.markAdSessionSsvVerified({
          token: verified.customData,
          uid: verified.userId,
          transactionId: verified.transactionId,
          timestampMs: verified.timestampMs,
        });
        console.log(`ad_ssv_${markRes.status}`);
      } catch (err) {
        const msg = err instanceof Error ? err.message : String(err);
        console.error('GET /ads/ssv error:', msg);
      }

      return new Response('ok', { status: 200 });
    }

    // Ödüllü reklam talebi: POST /ads/reward (token oturumu veya geriye uyumlu type+claimId)
    if (request.method === 'POST' && pathname === '/ads/reward') {
      const uid = await authenticateRequest(request, env);
      if (!uid) {
        return new Response(JSON.stringify({ error: 'unauthorized' }), {
          status: 401,
          headers: jsonHeaders,
        });
      }

      let rawBody = '';
      try {
        rawBody = await request.text();
      } catch {
        return new Response(
          JSON.stringify({ error: 'bad_request', message: 'Geçersiz istek gövdesi' }),
          { status: 400, headers: jsonHeaders }
        );
      }

      if (new TextEncoder().encode(rawBody).byteLength > 4096) {
        return new Response(
          JSON.stringify({ error: 'payload_too_large', message: 'İstek gövdesi 4 KB sınırını aşıyor' }),
          { status: 413, headers: jsonHeaders }
        );
      }

      let body: { token?: unknown; rewardKind?: unknown; type?: unknown; claimId?: unknown };
      try {
        body = JSON.parse(rawBody) as {
          token?: unknown;
          rewardKind?: unknown;
          type?: unknown;
          claimId?: unknown;
        };
      } catch {
        return new Response(
          JSON.stringify({ error: 'bad_request', message: 'Geçersiz JSON gövdesi' }),
          { status: 400, headers: jsonHeaders }
        );
      }

      const hasToken = body?.token !== undefined;
      if (hasToken) {
        if (!isValidAdToken(body.token)) {
          return new Response(
            JSON.stringify({ error: 'invalid_token', message: 'Geçersiz reklam oturumu' }),
            { status: 400, headers: jsonHeaders }
          );
        }
        if (
          body?.rewardKind !== undefined &&
          body.rewardKind !== 'coins' &&
          body.rewardKind !== 'energy'
        ) {
          return new Response(
            JSON.stringify({ error: 'invalid_reward_kind', message: "rewardKind 'coins' veya 'energy' olmalıdır" }),
            { status: 400, headers: jsonHeaders }
          );
        }
      } else {
        if (body?.type !== 'energy' && body?.type !== 'coins') {
          return new Response(
            JSON.stringify({ error: 'invalid_type', message: "type alanı 'energy' veya 'coins' olmalıdır" }),
            { status: 400, headers: jsonHeaders }
          );
        }

        if (!isValidAdClaimId(body?.claimId)) {
          return new Response(
            JSON.stringify({
              error: 'invalid_claim_id',
              message: 'claimId 8-64 karakter uzunluğunda [A-Za-z0-9_-] olmalıdır',
            }),
            { status: 400, headers: jsonHeaders }
          );
        }
      }

      try {
        const profileStub = env.USER_PROFILE.get(env.USER_PROFILE.idFromName(uid));
        if (await profileStub.isDeleted()) {
          return new Response(
            JSON.stringify({ error: 'account_deleted', message: 'Hesap silinmiş' }),
            { status: 410, headers: jsonHeaders }
          );
        }

        const res = await profileStub.claimAdReward(
          hasToken
            ? {
                token: body.token as string,
                rewardKind: body.rewardKind as AdRewardKind | undefined,
                uid,
              }
            : {
                type: body.type as 'energy' | 'coins',
                claimId: body.claimId as string,
                uid,
              }
        );

        if (!res.ok) {
          if (res.error === 'legacy_flow_deprecated') {
            return new Response(
              JSON.stringify({
                error: 'legacy_flow_deprecated',
                message: 'Eski reklam ödül akışı artık desteklenmiyor',
              }),
              { status: 400, headers: jsonHeaders }
            );
          }
          if (res.error === 'ssv_pending') {
            return new Response(
              JSON.stringify({
                ok: false,
                error: 'ssv_pending',
                retryAfterSeconds: res.retryAfterSeconds ?? 2,
              }),
              { status: 409, headers: jsonHeaders }
            );
          }
          if (res.error === 'ads_disabled') {
            return new Response(
              JSON.stringify({ error: 'ads_disabled', message: 'Ödüllü reklamlar şu anda aktif değil' }),
              { status: 503, headers: jsonHeaders }
            );
          }
          if (res.error === 'energy_full') {
            return new Response(
              JSON.stringify({ error: 'energy_full', message: 'Enerjin zaten dolu' }),
              { status: 409, headers: jsonHeaders }
            );
          }
          if (res.error === 'already_claimed') {
            return new Response(
              JSON.stringify({ error: 'already_claimed' }),
              { status: 409, headers: jsonHeaders }
            );
          }
          if (res.error === 'too_early') {
            return new Response(
              JSON.stringify({
                error: 'too_early',
                retryAfterSeconds: res.retryAfterSeconds,
              }),
              { status: 429, headers: jsonHeaders }
            );
          }
          if (res.error === 'too_soon') {
            return new Response(
              JSON.stringify({
                error: 'too_soon',
                message: 'Lütfen yeni bir reklam ödülü için biraz bekle',
                retryAfterSeconds: res.retryAfterSeconds,
                nextClaimAtMs: res.nextClaimAtMs,
              }),
              { status: 429, headers: jsonHeaders }
            );
          }
          if (res.error === 'daily_limit_reached') {
            return new Response(
              JSON.stringify({
                error: 'daily_limit_reached',
                message: 'Bugünkü reklam ödülü sınırına ulaştın',
                remainingToday: res.remainingToday,
              }),
              { status: 429, headers: jsonHeaders }
            );
          }
          return new Response(
            JSON.stringify({ error: res.error }),
            { status: 400, headers: jsonHeaders }
          );
        }

        return new Response(JSON.stringify(res), {
          status: 200,
          headers: jsonHeaders,
        });
      } catch (err) {
        const msg = err instanceof Error ? err.message : String(err);
        if (msg === 'account_deleted') {
          return new Response(
            JSON.stringify({ error: 'account_deleted', message: 'Hesap silinmiş' }),
            { status: 410, headers: jsonHeaders }
          );
        }
        return new Response(JSON.stringify({ error: 'internal_error', message: msg }), {
          status: 500,
          headers: jsonHeaders,
        });
      }
    }

    // Güçlendirici harcama rotası: POST /powerups/spend
    if (request.method === 'POST' && pathname === '/powerups/spend') {
      const auth = await authenticateAuth(request, env);
      if (!auth) {
        return new Response(JSON.stringify({ ok: false, error: 'unauthorized' }), {
          status: 401,
          headers: jsonHeaders,
        });
      }
      const uid = auth.uid;

      // X-App-Build başlığı ayrıştırılır (kimlikli endpoint desen uyumu)
      parseClientBuild(request);

      let body: { matchId?: unknown; powerup?: unknown };
      try {
        body = (await request.json()) as { matchId?: unknown; powerup?: unknown };
      } catch {
        return new Response(
          JSON.stringify({ ok: false, error: 'bad_request', message: 'Geçersiz JSON gövdesi' }),
          { status: 400, headers: jsonHeaders }
        );
      }

      if (!body || typeof body !== 'object') {
        return new Response(
          JSON.stringify({ ok: false, error: 'bad_request', message: 'Geçersiz istek gövdesi' }),
          { status: 400, headers: jsonHeaders }
        );
      }

      if (!isValidBotMatchId(body.matchId)) {
        return new Response(
          JSON.stringify({ ok: false, error: 'bad_request', message: "Geçersiz matchId: 'bot:' öneki zorunludur" }),
          { status: 400, headers: jsonHeaders }
        );
      }

      if (!isSupportedPowerup(body.powerup)) {
        return new Response(
          JSON.stringify({ ok: false, error: 'bad_request', message: 'Geçersiz veya bilinmeyen powerup' }),
          { status: 400, headers: jsonHeaders }
        );
      }

      // Fiyatı SUNUCU belirler (istemcinin gönderdiği fazladan alanlar yok sayılır)
      const cost = body.powerup === 'extra_time'
        ? getExtraTimeConfig(env).cost
        : getGiveAnswerConfig(env).cost;

      try {
        const profileStub = env.USER_PROFILE.get(env.USER_PROFILE.idFromName(uid));
        if (await profileStub.isDeleted()) {
          return new Response(
            JSON.stringify({ ok: false, error: 'account_deleted' }),
            { status: 410, headers: jsonHeaders }
          );
        }
        const res = await profileStub.spendCoins({
          matchId: body.matchId,
          powerup: body.powerup,
          amount: cost,
          uid,
        });

        if (!res.success) {
          if (res.error === 'not_enough_coins') {
            return new Response(
              JSON.stringify({ ok: false, error: 'not_enough_coins', coins: res.coins }),
              { status: 402, headers: jsonHeaders }
            );
          }
          if (res.error === 'account_deleted') {
            return new Response(
              JSON.stringify({ ok: false, error: 'account_deleted' }),
              { status: 410, headers: jsonHeaders }
            );
          }
          return new Response(
            JSON.stringify({ ok: false, error: 'internal_error' }),
            { status: 500, headers: jsonHeaders }
          );
        }

        return new Response(
          JSON.stringify({
            ok: true,
            coins: res.coins,
            alreadySpent: !!res.alreadySpent,
          }),
          { status: 200, headers: jsonHeaders }
        );
      } catch (err) {
        const msg = err instanceof Error ? err.message : String(err);
        if (msg === 'account_deleted') {
          return new Response(
            JSON.stringify({ ok: false, error: 'account_deleted' }),
            { status: 410, headers: jsonHeaders }
          );
        }
        return new Response(
          JSON.stringify({ ok: false, error: 'internal_error', message: msg }),
          { status: 500, headers: jsonHeaders }
        );
      }
    }

    // Solo maç sonucu rotası: POST /matches/solo (veya POST /matches/solo/result)
    if (request.method === 'POST' && (pathname === '/matches/solo' || pathname === '/matches/solo/result')) {
      const auth = await authenticateAuth(request, env);
      if (!auth) {
        return new Response(JSON.stringify({ ok: false, error: 'unauthorized' }), {
          status: 401,
          headers: jsonHeaders,
        });
      }
      const uid = auth.uid;

      // Sıra 1: Tombstone kontrolü (silinmiş hesap -> 410)
      const profileStub = env.USER_PROFILE.get(env.USER_PROFILE.idFromName(uid));
      if (await profileStub.isDeleted()) {
        return new Response(
          JSON.stringify({ ok: false, error: 'account_deleted' }),
          { status: 410, headers: jsonHeaders }
        );
      }

      // X-App-Build başlığı ayrıştırılır (kimlikli endpoint desen uyumu)
      parseClientBuild(request);

      // Gövde boyutu sınırı (maksimum 4KB)
      const contentLength = parseInt(request.headers.get('content-length') ?? '0', 10);
      if (contentLength > 4096) {
        return new Response(
          JSON.stringify({ ok: false, error: 'bad_request', message: 'Payload too large' }),
          { status: 400, headers: jsonHeaders }
        );
      }

      let rawText: string;
      try {
        rawText = await request.text();
      } catch {
        return new Response(
          JSON.stringify({ ok: false, error: 'bad_request', message: 'Geçersiz istek gövdesi' }),
          { status: 400, headers: jsonHeaders }
        );
      }

      if (rawText.length > 4096) {
        return new Response(
          JSON.stringify({ ok: false, error: 'bad_request', message: 'Payload too large' }),
          { status: 400, headers: jsonHeaders }
        );
      }

      let body: unknown;
      try {
        body = JSON.parse(rawText);
      } catch {
        return new Response(
          JSON.stringify({ ok: false, error: 'bad_request', message: 'Geçersiz JSON gövdesi' }),
          { status: 400, headers: jsonHeaders }
        );
      }

      const validation = validateSoloMatchResult(body);
      if (!validation.isValid || !validation.data) {
        return new Response(
          JSON.stringify({ ok: false, error: validation.error ?? 'bad_request' }),
          { status: 400, headers: jsonHeaders }
        );
      }

      try {
        const res = await profileStub.applyBotMatchReward({
          ...validation.data,
          uid,
        });

        return new Response(JSON.stringify(res), {
          status: 200,
          headers: jsonHeaders,
        });
      } catch (err: any) {
        const msg = err instanceof Error ? err.message : String(err);
        if (msg === 'account_deleted') {
          return new Response(
            JSON.stringify({ ok: false, error: 'account_deleted' }),
            { status: 410, headers: jsonHeaders }
          );
        }
        if (
          msg === 'bad_request' ||
          msg === 'ticket_required' ||
          msg === 'ticket_invalid' ||
          msg === 'ticket_already_used' ||
          msg === 'ticket_expired' ||
          msg === 'match_too_fast'
        ) {
          return new Response(
            JSON.stringify({ ok: false, error: msg }),
            { status: 400, headers: jsonHeaders }
          );
        }
        return new Response(
          JSON.stringify({ ok: false, error: 'internal_error' }),
          { status: 500, headers: jsonHeaders }
        );
      }
    }

    // Hesap silme rotası: DELETE /me
    if (request.method === 'DELETE' && pathname === '/me') {
      const uid = await authenticateRequest(request, env);
      if (!uid) {
        return new Response(JSON.stringify({ error: 'unauthorized' }), {
          status: 401,
          headers: jsonHeaders,
        });
      }

      // 1. Eşleştirmedeyse kuyruktan çıkar, bekleyen enerji iadesini ve açık soketi kapat
      if (env.MATCHMAKER) {
        try {
          const matchmaker = env.MATCHMAKER.get(env.MATCHMAKER.idFromName('global'));
          await matchmaker.removeFromQueue(uid);
        } catch (mmErr) {
          console.error('Matchmaker removeFromQueue failed:', sanitizeErrorForLog(mmErr, [uid]));
        }
      }

      // 2. Leaderboard tablosundaki week_wins ve pair_wins kayıtlarını temizle
      if (env.LEADERBOARD) {
        try {
          const leaderboardStub = env.LEADERBOARD.get(env.LEADERBOARD.idFromName('global'));
          await leaderboardStub.deleteUserData(uid);
        } catch (lbErr) {
          console.error('Leaderboard deleteUserData failed:', sanitizeErrorForLog(lbErr, [uid]));
        }
      }

      // 3. Karşı taraflardaki arkadaşlık, tüm arkadaş/maç istekleri, bloklar ve oda davetlerini temizle
      // (en fazla 10 eşzamanlı, geçici hatada 1 tekrar deneme, idempotent)
      const profileStub = env.USER_PROFILE.get(env.USER_PROFILE.idFromName(uid));
      try {
        const cleanupTargets = await profileStub.getFriendCleanupTargets();
        const BATCH_SIZE = 10;
        const purgePeer = async (targetUid: string): Promise<void> => {
          const targetStub = env.USER_PROFILE.get(env.USER_PROFILE.idFromName(targetUid));
          const runOnce = async (): Promise<void> => {
            if (typeof targetStub.purgeDeletedUserReferences === 'function') {
              await targetStub.purgeDeletedUserReferences(uid);
            } else {
              await targetStub.clearRelationshipWith(uid);
            }
          };
          try {
            await runOnce();
          } catch {
            // Geçici DO hatasında bir kez daha dene (idempotent)
            await runOnce();
          }
        };
        for (let i = 0; i < cleanupTargets.length; i += BATCH_SIZE) {
          const batch = cleanupTargets.slice(i, i + BATCH_SIZE);
          await Promise.allSettled(batch.map((targetUid) => purgePeer(targetUid)));
        }
      } catch (friendCleanErr) {
        console.error(
          'Peer relationship cleanup failed during account deletion:',
          sanitizeErrorForLog(friendCleanErr, [uid])
        );
      }

      // 4. FriendDirectory içindeki kalıcı arkadaş kodunu sil
      if (env.FRIEND_DIRECTORY) {
        try {
          const dirStub = env.FRIEND_DIRECTORY.get(env.FRIEND_DIRECTORY.idFromName('global'));
          await dirStub.deleteByUid(uid);
        } catch (dirErr) {
          console.error('FriendDirectory deleteByUid failed:', sanitizeErrorForLog(dirErr, [uid]));
        }
      }

      // 4b. ReportStore: raporlayan kimliğini/detayını anonimleştir, raporlanan takma adını temizle
      if (env.REPORT_STORE) {
        try {
          const reportStore = env.REPORT_STORE.get(env.REPORT_STORE.idFromName('global'));
          if (typeof reportStore.anonymizeDeletedUser === 'function') {
            await reportStore.anonymizeDeletedUser(uid);
          } else {
            await reportStore.clearDetailsByReporter(uid);
          }
        } catch {
          // Hesap silmeyi engelleme; serbest metin veya hassas bilgi günlüğe yazılmaz
        }
      }

      // 5. UserProfile DO verilerini temizle ve 24h tombstone kaydı bırak
      await profileStub.deleteProfile(uid);

      // 6. Firebase Auth kullanıcısını sil (mevcut servis hesabı ile; idempotent, hata hesap silmeyi engellemez)
      await deleteFirebaseAuthUser(uid, env);

      return new Response(JSON.stringify({ ok: true, deleted: true }), {
        status: 200,
        headers: jsonHeaders,
      });
    }

    // Liderlik tablosu rotası: GET /leaderboard
    if (request.method === 'GET' && pathname === '/leaderboard') {
      const uid = await authenticateRequest(request, env);
      if (!uid) {
        return new Response(JSON.stringify({ error: 'unauthorized' }), {
          status: 401,
          headers: jsonHeaders,
        });
      }

      if (!env.LEADERBOARD) {
        return new Response(JSON.stringify({ error: 'service_unavailable' }), {
          status: 503,
          headers: jsonHeaders,
        });
      }

      const leaderboardStub = env.LEADERBOARD.get(env.LEADERBOARD.idFromName('global'));
      const data = await leaderboardStub.getLeaderboard(uid);
      return new Response(JSON.stringify(data), {
        status: 200,
        headers: jsonHeaders,
      });
    }

    // Eşleştirme WebSocket yükseltmesi: /ws/matchmaking
    if (pathname === '/ws/matchmaking') {
      if (request.headers.get('Upgrade') !== 'websocket') {
        return new Response('Expected WebSocket Upgrade', { status: 400 });
      }

      const uid = await authenticateRequest(request, env);
      if (!uid) {
        return new Response('Unauthorized', { status: 401 });
      }

      const matchmaker = env.MATCHMAKER.get(env.MATCHMAKER.idFromName('global'));
      const forwardReq = new Request(request.url, request);
      forwardReq.headers.set('X-User-Id', uid);
      return matchmaker.fetch(forwardReq);
    }

    // Maç odası WebSocket yükseltmesi: /ws/match/:matchId
    const matchMatch = pathname.match(/^\/ws\/match\/([a-zA-Z0-9_-]+)$/);
    if (matchMatch) {
      const matchId = matchMatch[1];
      if (request.headers.get('Upgrade') !== 'websocket') {
        return new Response('Expected WebSocket Upgrade', { status: 400 });
      }

      const uid = await authenticateRequest(request, env);
      if (!uid) {
        return new Response('Unauthorized', { status: 401 });
      }

      const room = env.MATCH_ROOM.get(env.MATCH_ROOM.idFromName(matchId));
      const forwardReq = new Request(request.url, request);
      forwardReq.headers.set('X-User-Id', uid);
      return room.fetch(forwardReq);
    }

    // Kullanıcı Bildirim ve Maç İsteği WebSocket yükseltmesi: /ws/user
    if (pathname === '/ws/user') {
      if (request.headers.get('Upgrade') !== 'websocket') {
        return new Response('Expected WebSocket Upgrade', { status: 400 });
      }

      const uid = await authenticateRequest(request, env);
      if (!uid) {
        return new Response('Unauthorized', { status: 401 });
      }

      if (env.USER_PROFILE) {
        const profileStub = env.USER_PROFILE.get(env.USER_PROFILE.idFromName(uid));
        if (await profileStub.isDeleted()) {
          return new Response(
            JSON.stringify({ error: 'account_deleted', message: 'Hesap silinmiş' }),
            { status: 410, headers: jsonHeaders }
          );
        }
        const forwardReq = new Request(request.url, request);
        forwardReq.headers.set('X-User-Id', uid);
        return profileStub.fetch(forwardReq);
      }

      return new Response('Service Unavailable', { status: 503 });
    }

    // Oyuncu Bildirme rotası: POST /matches/:matchId/report
    const reportMatch = pathname.match(/^\/matches\/([a-zA-Z0-9_-]+)\/report$/);
    if (request.method === 'POST' && reportMatch) {
      const matchId = reportMatch[1];
      const uid = await authenticateRequest(request, env);
      if (!uid) {
        return new Response(JSON.stringify({ error: 'unauthorized' }), {
          status: 401,
          headers: jsonHeaders,
        });
      }

      // 3. Kural: Tombstone kontrolü (silinmiş hesap 410 alır)
      try {
        const profileStub = env.USER_PROFILE.get(env.USER_PROFILE.idFromName(uid));
        if (await profileStub.isDeleted()) {
          return new Response(
            JSON.stringify({ error: 'account_deleted', message: 'Hesap silinmiş' }),
            { status: 410, headers: jsonHeaders }
          );
        }
      } catch {}

      let body: any;
      try {
        body = await request.json();
      } catch {
        return new Response(
          JSON.stringify({ error: 'bad_request', message: 'Geçersiz JSON gövdesi' }),
          { status: 400, headers: jsonHeaders }
        );
      }

      const validReasons = [
        'inappropriate_nickname',
        'inappropriate_content',
        'cheating',
        'other',
      ];
      if (typeof body?.reason !== 'string' || !validReasons.includes(body.reason)) {
        return new Response(
          JSON.stringify({ error: 'invalid_reason', message: 'Geçersiz bildirim sebebi' }),
          { status: 400, headers: jsonHeaders }
        );
      }

      if (!env.MATCH_ROOM) {
        return new Response(JSON.stringify({ error: 'service_unavailable' }), {
          status: 503,
          headers: jsonHeaders,
        });
      }

      const room = env.MATCH_ROOM.get(env.MATCH_ROOM.idFromName(matchId));
      const matchCtx = await room.getMatchReportContext(uid);

      if (matchCtx === null) {
        return new Response(
          JSON.stringify({
            error: 'match_expired',
            message: 'Maç süresi dolduğu için bildirim yapılamıyor. Bildirimler maç bittikten sonraki 10 dakika içinde yapılabilir.',
          }),
          { status: 410, headers: jsonHeaders }
        );
      }

      if (!matchCtx.ok) {
        return new Response(
          JSON.stringify({ error: 'forbidden', message: 'Bu maçın tarafı değilsin' }),
          { status: 403, headers: jsonHeaders }
        );
      }

      if (!env.REPORT_STORE) {
        return new Response(JSON.stringify({ error: 'service_unavailable' }), {
          status: 503,
          headers: jsonHeaders,
        });
      }

      const reportStore = env.REPORT_STORE.get(env.REPORT_STORE.idFromName('global'));
      const addRes = await reportStore.addReport({
        reporterUid: uid,
        reportedUid: matchCtx.context.reportedUid,
        matchId,
        reason: body.reason,
        reportedNickname: resolveDisplayName({
          nickname: matchCtx.context.reportedNickname,
          uid: matchCtx.context.reportedUid,
        }),
        answers: matchCtx.context.answers,
      });

      if (!addRes.ok) {
        if (addRes.error === 'already_reported') {
          return new Response(
            JSON.stringify({ error: 'already_reported', message: 'Bu maç için zaten bildirim yaptın.' }),
            { status: 409, headers: jsonHeaders }
          );
        }
        if (addRes.error === 'daily_limit_exceeded') {
          return new Response(
            JSON.stringify({ error: 'daily_limit_exceeded', message: 'Günlük bildirim sınırına ulaştın.' }),
            { status: 429, headers: jsonHeaders }
          );
        }
      }

      return new Response(JSON.stringify({ ok: true }), {
        status: 200,
        headers: jsonHeaders,
      });
    }

    // Oyuncu Engelleme rotası: POST /matches/:matchId/block
    const blockMatch = pathname.match(/^\/matches\/([a-zA-Z0-9_-]+)\/block$/);
    if (request.method === 'POST' && blockMatch) {
      const matchId = blockMatch[1];
      const uid = await authenticateRequest(request, env);
      if (!uid) {
        return new Response(JSON.stringify({ error: 'unauthorized' }), {
          status: 401,
          headers: jsonHeaders,
        });
      }

      // 3. Kural: Tombstone kontrolü
      try {
        const profileStub = env.USER_PROFILE.get(env.USER_PROFILE.idFromName(uid));
        if (await profileStub.isDeleted()) {
          return new Response(
            JSON.stringify({ error: 'account_deleted', message: 'Hesap silinmiş' }),
            { status: 410, headers: jsonHeaders }
          );
        }
      } catch {}

      if (!env.MATCH_ROOM) {
        return new Response(JSON.stringify({ error: 'service_unavailable' }), {
          status: 503,
          headers: jsonHeaders,
        });
      }

      const room = env.MATCH_ROOM.get(env.MATCH_ROOM.idFromName(matchId));
      const matchCtx = await room.getMatchReportContext(uid);

      if (matchCtx === null) {
        return new Response(
          JSON.stringify({
            error: 'match_expired',
            message: 'Maç süresi dolduğu için engelleme yapılamıyor.',
          }),
          { status: 410, headers: jsonHeaders }
        );
      }

      if (!matchCtx.ok) {
        return new Response(
          JSON.stringify({ error: 'forbidden', message: 'Bu maçın tarafı değilsin' }),
          { status: 403, headers: jsonHeaders }
        );
      }

      const profileStub = env.USER_PROFILE.get(env.USER_PROFILE.idFromName(uid));
      const blockRes = await profileStub.blockUser({
        blockedUid: matchCtx.context.reportedUid,
        blockedNickname: resolveDisplayName({
          nickname: matchCtx.context.reportedNickname,
          uid: matchCtx.context.reportedUid,
        }),
        uid,
      });

      if (!blockRes.ok) {
        return new Response(
          JSON.stringify({ error: 'block_limit_reached', message: 'En fazla 100 oyuncu engelleyebilirsin.' }),
          { status: 400, headers: jsonHeaders }
        );
      }

      // Ters engel indeksini hedef profilde güncelle (best-effort)
      try {
        const blockedTargetStub = env.USER_PROFILE.get(
          env.USER_PROFILE.idFromName(matchCtx.context.reportedUid)
        );
        if (typeof blockedTargetStub.addBlockedBy === 'function') {
          await blockedTargetStub.addBlockedBy(uid);
        }
      } catch {
        // Best-effort
      }

      return new Response(JSON.stringify({ ok: true, id: blockRes.id }), {
        status: 200,
        headers: jsonHeaders,
      });
    }

    // ==================== ARKADAŞLIK SİSTEMİ UÇ NOKTALARI ====================

    // Arkadaş Listesi ve Bekleyen İstekler: GET /friends
    if (request.method === 'GET' && pathname === '/friends') {
      const auth = await authenticateAuth(request, env);
      if (!auth) {
        return new Response(JSON.stringify({ error: 'unauthorized' }), {
          status: 401,
          headers: jsonHeaders,
        });
      }
      if (auth.isGuest) {
        return new Response(
          JSON.stringify({
            error: 'guest_friends_unavailable',
            message: 'Misafir hesaplar arkadaşlık özelliğini kullanamaz.',
          }),
          { status: 403, headers: jsonHeaders }
        );
      }

      try {
        const profileStub = env.USER_PROFILE.get(env.USER_PROFILE.idFromName(auth.uid));
        if (await profileStub.isDeleted()) {
          return new Response(
            JSON.stringify({ error: 'account_deleted', message: 'Hesap silinmiş' }),
            { status: 410, headers: jsonHeaders }
          );
        }
        const data = await profileStub.getFriendsList(auth.uid);
        return new Response(JSON.stringify(data), {
          status: 200,
          headers: jsonHeaders,
        });
      } catch (err) {
        const msg = err instanceof Error ? err.message : String(err);
        if (msg === 'account_deleted') {
          return new Response(
            JSON.stringify({ error: 'account_deleted', message: 'Hesap silinmiş' }),
            { status: 410, headers: jsonHeaders }
          );
        }
        if (msg === 'friend_directory_unavailable') {
          return new Response(
            JSON.stringify({ error: 'service_unavailable', message: 'Arkadaşlık hizmeti kullanılamıyor' }),
            { status: 503, headers: jsonHeaders }
          );
        }
        return new Response(JSON.stringify({ error: 'internal_error', message: msg }), {
          status: 500,
          headers: jsonHeaders,
        });
      }
    }

    // Arkadaşlık İsteği Gönderme: POST /friends/requests
    if (request.method === 'POST' && pathname === '/friends/requests') {
      const auth = await authenticateAuth(request, env);
      if (!auth) {
        return new Response(JSON.stringify({ error: 'unauthorized' }), {
          status: 401,
          headers: jsonHeaders,
        });
      }
      if (auth.isGuest) {
        return new Response(
          JSON.stringify({
            error: 'guest_friends_unavailable',
            message: 'Misafir hesaplar arkadaşlık özelliğini kullanamaz.',
          }),
          { status: 403, headers: jsonHeaders }
        );
      }

      let body: { toUid?: unknown; friendCode?: unknown };
      try {
        body = (await request.json()) as { toUid?: unknown; friendCode?: unknown };
      } catch {
        return new Response(
          JSON.stringify({ error: 'bad_request', message: 'Geçersiz JSON gövdesi' }),
          { status: 400, headers: jsonHeaders }
        );
      }

      const hasToUid = body?.toUid !== undefined && body?.toUid !== null && body?.toUid !== '';
      const hasFriendCode =
        body?.friendCode !== undefined && body?.friendCode !== null && body?.friendCode !== '';

      if ((hasToUid && hasFriendCode) || (!hasToUid && !hasFriendCode)) {
        return new Response(
          JSON.stringify({
            error: 'invalid_request',
            message: 'toUid veya friendCode alanlarından tam olarak biri gönderilmelidir.',
          }),
          { status: 400, headers: jsonHeaders }
        );
      }

      try {
        const profileStub = env.USER_PROFILE.get(env.USER_PROFILE.idFromName(auth.uid));
        if (await profileStub.isDeleted()) {
          return new Response(
            JSON.stringify({ error: 'account_deleted', message: 'Hesap silinmiş' }),
            { status: 410, headers: jsonHeaders }
          );
        }

        let targetUid: string;
        if (hasFriendCode) {
          const normalized = normalizeFriendCode(body.friendCode);
          if (!normalized) {
            return new Response(
              JSON.stringify({
                error: 'invalid_friend_code',
                message: 'Geçersiz arkadaş kodu biçimi.',
              }),
              { status: 400, headers: jsonHeaders }
            );
          }

          const attemptRes = await profileStub.checkAndRecordFriendCodeAttempt();
          if (!attemptRes.ok) {
            return new Response(
              JSON.stringify({
                error: 'friend_code_rate_limited',
                message: 'Çok fazla arkadaş kodu denemesi yaptın. Lütfen biraz bekle.',
                retryAfterSeconds: attemptRes.retryAfterSeconds,
              }),
              { status: 429, headers: jsonHeaders }
            );
          }

          if (!env.FRIEND_DIRECTORY) {
            return new Response(
              JSON.stringify({ error: 'service_unavailable', message: 'Arkadaşlık hizmeti kullanılamıyor' }),
              { status: 503, headers: jsonHeaders }
            );
          }

          const dirStub = env.FRIEND_DIRECTORY.get(env.FRIEND_DIRECTORY.idFromName('global'));
          const resolvedUid = await dirStub.resolve(normalized);
          if (!resolvedUid) {
            return new Response(
              JSON.stringify({
                error: 'friend_code_not_found',
                message: 'Bu arkadaş koduna sahip bir oyuncu bulunamadı.',
              }),
              { status: 404, headers: jsonHeaders }
            );
          }
          targetUid = resolvedUid;
        } else {
          if (!isValidUid(body.toUid) || body.toUid === 'bot' || body.toUid.startsWith('bot_')) {
            return new Response(
              JSON.stringify({ error: 'invalid_uid', message: 'Geçersiz kullanıcı kimliği' }),
              { status: 400, headers: jsonHeaders }
            );
          }
          targetUid = body.toUid;
        }

        const res = await profileStub.sendFriendRequest({
          senderUid: auth.uid,
          toUid: targetUid,
        });

        if (!res.ok) {
          return new Response(
            JSON.stringify({
              error: res.error,
              message: res.message,
              ...(res.retryAfterSeconds !== undefined
                ? { retryAfterSeconds: res.retryAfterSeconds }
                : {}),
            }),
            { status: res.status, headers: jsonHeaders }
          );
        }

        if (res.status === 'accepted') {
          return new Response(
            JSON.stringify({ status: 'accepted', friend: res.friend }),
            { status: 200, headers: jsonHeaders }
          );
        }

        return new Response(
          JSON.stringify({ id: res.id, status: 'pending' }),
          { status: 201, headers: jsonHeaders }
        );
      } catch (err) {
        const msg = err instanceof Error ? err.message : String(err);
        if (msg === 'account_deleted') {
          return new Response(
            JSON.stringify({ error: 'account_deleted', message: 'Hesap silinmiş' }),
            { status: 410, headers: jsonHeaders }
          );
        }
        return new Response(JSON.stringify({ error: 'internal_error', message: msg }), {
          status: 500,
          headers: jsonHeaders,
        });
      }
    }

    // Arkadaşlık İsteğini Kabul Etme: POST /friends/requests/:id/accept
    const acceptFriendReqMatch = pathname.match(/^\/friends\/requests\/([a-zA-Z0-9_-]+)\/accept$/);
    if (request.method === 'POST' && acceptFriendReqMatch) {
      const requestId = acceptFriendReqMatch[1];
      const auth = await authenticateAuth(request, env);
      if (!auth) {
        return new Response(JSON.stringify({ error: 'unauthorized' }), {
          status: 401,
          headers: jsonHeaders,
        });
      }
      if (auth.isGuest) {
        return new Response(
          JSON.stringify({
            error: 'guest_friends_unavailable',
            message: 'Misafir hesaplar arkadaşlık özelliğini kullanamaz.',
          }),
          { status: 403, headers: jsonHeaders }
        );
      }

      try {
        const profileStub = env.USER_PROFILE.get(env.USER_PROFILE.idFromName(auth.uid));
        if (await profileStub.isDeleted()) {
          return new Response(
            JSON.stringify({ error: 'account_deleted', message: 'Hesap silinmiş' }),
            { status: 410, headers: jsonHeaders }
          );
        }

        const res = await profileStub.acceptFriendRequest(auth.uid, requestId);
        if (!res.ok) {
          return new Response(
            JSON.stringify({ error: res.error, message: res.message }),
            { status: res.status, headers: jsonHeaders }
          );
        }

        return new Response(
          JSON.stringify({ ok: true, friend: res.friend }),
          { status: 200, headers: jsonHeaders }
        );
      } catch (err) {
        const msg = err instanceof Error ? err.message : String(err);
        if (msg === 'account_deleted') {
          return new Response(
            JSON.stringify({ error: 'account_deleted', message: 'Hesap silinmiş' }),
            { status: 410, headers: jsonHeaders }
          );
        }
        return new Response(JSON.stringify({ error: 'internal_error', message: msg }), {
          status: 500,
          headers: jsonHeaders,
        });
      }
    }

    // Arkadaşlık İsteğini Reddetme: POST /friends/requests/:id/decline
    const declineFriendReqMatch = pathname.match(/^\/friends\/requests\/([a-zA-Z0-9_-]+)\/decline$/);
    if (request.method === 'POST' && declineFriendReqMatch) {
      const requestId = declineFriendReqMatch[1];
      const auth = await authenticateAuth(request, env);
      if (!auth) {
        return new Response(JSON.stringify({ error: 'unauthorized' }), {
          status: 401,
          headers: jsonHeaders,
        });
      }
      if (auth.isGuest) {
        return new Response(
          JSON.stringify({
            error: 'guest_friends_unavailable',
            message: 'Misafir hesaplar arkadaşlık özelliğini kullanamaz.',
          }),
          { status: 403, headers: jsonHeaders }
        );
      }

      try {
        const profileStub = env.USER_PROFILE.get(env.USER_PROFILE.idFromName(auth.uid));
        if (await profileStub.isDeleted()) {
          return new Response(
            JSON.stringify({ error: 'account_deleted', message: 'Hesap silinmiş' }),
            { status: 410, headers: jsonHeaders }
          );
        }

        const res = await profileStub.declineFriendRequest(requestId);
        if (!res.ok) {
          return new Response(
            JSON.stringify({ error: res.error, message: res.message }),
            { status: res.status, headers: jsonHeaders }
          );
        }

        return new Response(JSON.stringify({ ok: true }), {
          status: 200,
          headers: jsonHeaders,
        });
      } catch (err) {
        const msg = err instanceof Error ? err.message : String(err);
        if (msg === 'account_deleted') {
          return new Response(
            JSON.stringify({ error: 'account_deleted', message: 'Hesap silinmiş' }),
            { status: 410, headers: jsonHeaders }
          );
        }
        return new Response(JSON.stringify({ error: 'internal_error', message: msg }), {
          status: 500,
          headers: jsonHeaders,
        });
      }
    }

    // Giden Arkadaşlık İsteğini İptal Etme: DELETE /friends/requests/:id
    const cancelFriendReqMatch = pathname.match(/^\/friends\/requests\/([a-zA-Z0-9_-]+)$/);
    if (request.method === 'DELETE' && cancelFriendReqMatch) {
      const requestId = cancelFriendReqMatch[1];
      const auth = await authenticateAuth(request, env);
      if (!auth) {
        return new Response(JSON.stringify({ error: 'unauthorized' }), {
          status: 401,
          headers: jsonHeaders,
        });
      }
      if (auth.isGuest) {
        return new Response(
          JSON.stringify({
            error: 'guest_friends_unavailable',
            message: 'Misafir hesaplar arkadaşlık özelliğini kullanamaz.',
          }),
          { status: 403, headers: jsonHeaders }
        );
      }

      try {
        const profileStub = env.USER_PROFILE.get(env.USER_PROFILE.idFromName(auth.uid));
        if (await profileStub.isDeleted()) {
          return new Response(
            JSON.stringify({ error: 'account_deleted', message: 'Hesap silinmiş' }),
            { status: 410, headers: jsonHeaders }
          );
        }

        const res = await profileStub.cancelOutgoingFriendRequest(requestId);
        if (!res.ok) {
          return new Response(
            JSON.stringify({ error: res.error, message: res.message }),
            { status: res.status, headers: jsonHeaders }
          );
        }

        return new Response(JSON.stringify({ ok: true }), {
          status: 200,
          headers: jsonHeaders,
        });
      } catch (err) {
        const msg = err instanceof Error ? err.message : String(err);
        if (msg === 'account_deleted') {
          return new Response(
            JSON.stringify({ error: 'account_deleted', message: 'Hesap silinmiş' }),
            { status: 410, headers: jsonHeaders }
          );
        }
        return new Response(JSON.stringify({ error: 'internal_error', message: msg }), {
          status: 500,
          headers: jsonHeaders,
        });
      }
    }

    // Arkadaşlıktan Çıkarma: DELETE /friends/:uid
    const removeFriendMatch = pathname.match(/^\/friends\/([^/]+)$/);
    if (request.method === 'DELETE' && removeFriendMatch) {
      const targetUid = removeFriendMatch[1];
      const auth = await authenticateAuth(request, env);
      if (!auth) {
        return new Response(JSON.stringify({ error: 'unauthorized' }), {
          status: 401,
          headers: jsonHeaders,
        });
      }
      if (auth.isGuest) {
        return new Response(
          JSON.stringify({
            error: 'guest_friends_unavailable',
            message: 'Misafir hesaplar arkadaşlık özelliğini kullanamaz.',
          }),
          { status: 403, headers: jsonHeaders }
        );
      }

      if (!isValidUid(targetUid)) {
        return new Response(
          JSON.stringify({ error: 'invalid_uid', message: 'Geçersiz kullanıcı kimliği' }),
          { status: 400, headers: jsonHeaders }
        );
      }

      try {
        const profileStub = env.USER_PROFILE.get(env.USER_PROFILE.idFromName(auth.uid));
        if (await profileStub.isDeleted()) {
          return new Response(
            JSON.stringify({ error: 'account_deleted', message: 'Hesap silinmiş' }),
            { status: 410, headers: jsonHeaders }
          );
        }

        const res = await profileStub.removeFriend(auth.uid, targetUid);
        return new Response(JSON.stringify(res), {
          status: 200,
          headers: jsonHeaders,
        });
      } catch (err) {
        const msg = err instanceof Error ? err.message : String(err);
        if (msg === 'account_deleted') {
          return new Response(
            JSON.stringify({ error: 'account_deleted', message: 'Hesap silinmiş' }),
            { status: 410, headers: jsonHeaders }
          );
        }
        return new Response(JSON.stringify({ error: 'internal_error', message: msg }), {
          status: 500,
          headers: jsonHeaders,
        });
      }
    }

    // Engellenenleri Listeleme: GET /me/blocks
    if (request.method === 'GET' && pathname === '/me/blocks') {
      const uid = await authenticateRequest(request, env);
      if (!uid) {
        return new Response(JSON.stringify({ error: 'unauthorized' }), {
          status: 401,
          headers: jsonHeaders,
        });
      }

      try {
        const profileStub = env.USER_PROFILE.get(env.USER_PROFILE.idFromName(uid));
        if (await profileStub.isDeleted()) {
          return new Response(
            JSON.stringify({ error: 'account_deleted', message: 'Hesap silinmiş' }),
            { status: 410, headers: jsonHeaders }
          );
        }
        const blocks = await profileStub.getBlockedUsers();
        return new Response(JSON.stringify(blocks), {
          status: 200,
          headers: jsonHeaders,
        });
      } catch (err) {
        const msg = err instanceof Error ? err.message : String(err);
        if (msg === 'account_deleted') {
          return new Response(
            JSON.stringify({ error: 'account_deleted', message: 'Hesap silinmiş' }),
            { status: 410, headers: jsonHeaders }
          );
        }
        return new Response(JSON.stringify({ error: 'internal_error', message: msg }), {
          status: 500,
          headers: jsonHeaders,
        });
      }
    }

    // Engeli Kaldırma: DELETE /me/blocks/:id
    const unblockMatch = pathname.match(/^\/me\/blocks\/([a-zA-Z0-9_-]+)$/);
    if (request.method === 'DELETE' && unblockMatch) {
      const blockId = unblockMatch[1];
      const uid = await authenticateRequest(request, env);
      if (!uid) {
        return new Response(JSON.stringify({ error: 'unauthorized' }), {
          status: 401,
          headers: jsonHeaders,
        });
      }

      try {
        const profileStub = env.USER_PROFILE.get(env.USER_PROFILE.idFromName(uid));
        if (await profileStub.isDeleted()) {
          return new Response(
            JSON.stringify({ error: 'account_deleted', message: 'Hesap silinmiş' }),
            { status: 410, headers: jsonHeaders }
          );
        }
        const res =
          typeof profileStub.unblockUserWithTarget === 'function'
            ? await profileStub.unblockUserWithTarget(blockId)
            : await profileStub.unblockUser(blockId);
        const removedUid =
          'removedUid' in res && typeof res.removedUid === 'string'
            ? res.removedUid
            : undefined;
        if (removedUid) {
          try {
            const unblockedTargetStub = env.USER_PROFILE.get(
              env.USER_PROFILE.idFromName(removedUid)
            );
            if (typeof unblockedTargetStub.removeBlockedBy === 'function') {
              await unblockedTargetStub.removeBlockedBy(uid);
            }
          } catch {
            // Best-effort
          }
        }
        return new Response(JSON.stringify({ ok: res.ok }), {
          status: 200,
          headers: jsonHeaders,
        });
      } catch (err) {
        const msg = err instanceof Error ? err.message : String(err);
        if (msg === 'account_deleted') {
          return new Response(
            JSON.stringify({ error: 'account_deleted', message: 'Hesap silinmiş' }),
            { status: 410, headers: jsonHeaders }
          );
        }
        return new Response(JSON.stringify({ error: 'internal_error', message: msg }), {
          status: 500,
          headers: jsonHeaders,
        });
      }
    }

    // Herkese Açık Oyuncu Profili: GET /users/:uid/public
    const userPublicMatch = pathname.match(/^\/users\/([^/]+)\/public$/);
    if (request.method === 'GET' && userPublicMatch) {
      const targetUid = userPublicMatch[1];
      const callerAuth = await authenticateAuth(request, env);
      if (!callerAuth) {
        return new Response(JSON.stringify({ error: 'unauthorized' }), {
          status: 401,
          headers: jsonHeaders,
        });
      }
      const callerUid = callerAuth.uid;

      if (!isValidUid(targetUid)) {
        return new Response(
          JSON.stringify({ error: 'invalid_uid', message: 'Geçersiz kullanıcı kimliği' }),
          { status: 400, headers: jsonHeaders }
        );
      }

      if (targetUid === 'bot' || targetUid.startsWith('bot_')) {
        return new Response(
          JSON.stringify({ error: 'not_found', message: 'Kullanıcı bulunamadı' }),
          { status: 404, headers: jsonHeaders }
        );
      }

      if (!env.USER_PROFILE) {
        return new Response(JSON.stringify({ error: 'service_unavailable' }), {
          status: 503,
          headers: jsonHeaders,
        });
      }

      try {
        const callerProfileStub = env.USER_PROFILE.get(env.USER_PROFILE.idFromName(callerUid));
        if (await callerProfileStub.isDeleted()) {
          return new Response(
            JSON.stringify({ error: 'account_deleted', message: 'Hesap silinmiş' }),
            { status: 410, headers: jsonHeaders }
          );
        }

        const targetProfileStub = env.USER_PROFILE.get(env.USER_PROFILE.idFromName(targetUid));
        const pubResult = await targetProfileStub.getPublicProfile();

        if (pubResult.kind === 'deleted') {
          return new Response(
            JSON.stringify({ error: 'deleted', message: 'Hesap silinmiş' }),
            { status: 410, headers: jsonHeaders }
          );
        }

        if (pubResult.kind === 'not_found') {
          return new Response(
            JSON.stringify({ error: 'not_found', message: 'Kullanıcı bulunamadı' }),
            { status: 404, headers: jsonHeaders }
          );
        }

        let isBlocked = false;
        let blockId: string | null = null;
        let friendshipStatus: 'none' | 'pending_out' | 'pending_in' | 'friends' | 'unavailable' =
          'unavailable';
        let requestId: string | undefined;

        if (callerUid !== targetUid) {
          const blockInfo = await callerProfileStub.getBlockInfoForUid(targetUid);
          isBlocked = blockInfo.isBlocked;
          blockId = blockInfo.blockId;

          if (!callerAuth.isGuest && !pubResult.profile.isGuest && !isBlocked) {
            const rel = await callerProfileStub.getFriendshipStatusForViewer(targetUid);
            friendshipStatus = rel.friendshipStatus;
            requestId = rel.requestId;
          }
        }

        return new Response(
          JSON.stringify({
            uid: targetUid,
            nickname: pubResult.profile.nickname,
            equippedFrame: pubResult.profile.equippedFrame,
            avatarId: pubResult.profile.avatarId,
            photoUrl: pubResult.profile.photoUrl,
            stats: pubResult.profile.stats,
            isBlocked,
            blockId,
            isGuest: pubResult.profile.isGuest,
            achievements: pubResult.profile.achievements,
            friendshipStatus,
            ...(requestId ? { requestId } : {}),
          }),
          { status: 200, headers: jsonHeaders }
        );
      } catch (err) {
        const msg = err instanceof Error ? err.message : String(err);
        return new Response(JSON.stringify({ error: 'internal_error', message: msg }), {
          status: 500,
          headers: jsonHeaders,
        });
      }
    }

    // Profil Üzerinden Oyuncu Engelleme: POST /users/:uid/block
    const userBlockMatch = pathname.match(/^\/users\/([^/]+)\/block$/);
    if (request.method === 'POST' && userBlockMatch) {
      const targetUid = userBlockMatch[1];
      const callerUid = await authenticateRequest(request, env);
      if (!callerUid) {
        return new Response(JSON.stringify({ error: 'unauthorized' }), {
          status: 401,
          headers: jsonHeaders,
        });
      }

      if (!isValidUid(targetUid)) {
        return new Response(
          JSON.stringify({ error: 'invalid_uid', message: 'Geçersiz kullanıcı kimliği' }),
          { status: 400, headers: jsonHeaders }
        );
      }

      if (targetUid === 'bot' || targetUid.startsWith('bot_')) {
        return new Response(
          JSON.stringify({ error: 'not_found', message: 'Kullanıcı bulunamadı' }),
          { status: 404, headers: jsonHeaders }
        );
      }

      if (callerUid === targetUid) {
        return new Response(
          JSON.stringify({ error: 'cannot_block_self', message: 'Kendini engelleyemezsin' }),
          { status: 400, headers: jsonHeaders }
        );
      }

      if (!env.USER_PROFILE) {
        return new Response(JSON.stringify({ error: 'service_unavailable' }), {
          status: 503,
          headers: jsonHeaders,
        });
      }

      try {
        const callerProfileStub = env.USER_PROFILE.get(env.USER_PROFILE.idFromName(callerUid));
        if (await callerProfileStub.isDeleted()) {
          return new Response(
            JSON.stringify({ error: 'account_deleted', message: 'Hesap silinmiş' }),
            { status: 410, headers: jsonHeaders }
          );
        }

        const targetProfileStub = env.USER_PROFILE.get(env.USER_PROFILE.idFromName(targetUid));
        const pubResult = await targetProfileStub.getPublicProfile();

        if (pubResult.kind === 'deleted') {
          return new Response(
            JSON.stringify({ error: 'deleted', message: 'Hesap silinmiş' }),
            { status: 410, headers: jsonHeaders }
          );
        }

        if (pubResult.kind === 'not_found') {
          return new Response(
            JSON.stringify({ error: 'not_found', message: 'Kullanıcı bulunamadı' }),
            { status: 404, headers: jsonHeaders }
          );
        }

        const blockRes = await callerProfileStub.blockUser({
          blockedUid: targetUid,
          blockedNickname: resolveDisplayName({
            nickname: pubResult.profile.nickname,
            uid: targetUid,
            isGuest: pubResult.profile.isGuest,
          }),
          uid: callerUid,
        });

        if (!blockRes.ok) {
          return new Response(
            JSON.stringify({
              error: 'block_limit_reached',
              message: 'En fazla 100 oyuncu engelleyebilirsin.',
            }),
            { status: 400, headers: jsonHeaders }
          );
        }

        // Engelleme sonrası iki yönlü arkadaşlık ve bekleyen istek temizliği + ters engel kaydı (best-effort)
        await callerProfileStub.clearRelationshipWith(targetUid);
        try {
          await targetProfileStub.clearRelationshipWith(callerUid);
          if (typeof targetProfileStub.addBlockedBy === 'function') {
            await targetProfileStub.addBlockedBy(callerUid);
          }
        } catch {
          // Best-effort
        }

        return new Response(JSON.stringify({ ok: true, blockId: blockRes.id }), {
          status: 200,
          headers: jsonHeaders,
        });
      } catch (err) {
        const msg = err instanceof Error ? err.message : String(err);
        if (msg === 'account_deleted') {
          return new Response(
            JSON.stringify({ error: 'account_deleted', message: 'Hesap silinmiş' }),
            { status: 410, headers: jsonHeaders }
          );
        }
        return new Response(JSON.stringify({ error: 'internal_error', message: msg }), {
          status: 500,
          headers: jsonHeaders,
        });
      }
    }

    // Profil Üzerinden Engeli Kaldırma: DELETE /users/:uid/block
    if (request.method === 'DELETE' && userBlockMatch) {
      const targetUid = userBlockMatch[1];
      const callerUid = await authenticateRequest(request, env);
      if (!callerUid) {
        return new Response(JSON.stringify({ error: 'unauthorized' }), {
          status: 401,
          headers: jsonHeaders,
        });
      }

      if (!isValidUid(targetUid)) {
        return new Response(
          JSON.stringify({ error: 'invalid_uid', message: 'Geçersiz kullanıcı kimliği' }),
          { status: 400, headers: jsonHeaders }
        );
      }

      if (targetUid === 'bot' || targetUid.startsWith('bot_')) {
        return new Response(
          JSON.stringify({ error: 'not_found', message: 'Kullanıcı bulunamadı' }),
          { status: 404, headers: jsonHeaders }
        );
      }

      if (!env.USER_PROFILE) {
        return new Response(JSON.stringify({ error: 'service_unavailable' }), {
          status: 503,
          headers: jsonHeaders,
        });
      }

      try {
        const callerProfileStub = env.USER_PROFILE.get(env.USER_PROFILE.idFromName(callerUid));
        if (await callerProfileStub.isDeleted()) {
          return new Response(
            JSON.stringify({ error: 'account_deleted', message: 'Hesap silinmiş' }),
            { status: 410, headers: jsonHeaders }
          );
        }
        const res = await callerProfileStub.unblockUserByUid(targetUid);
        try {
          const targetProfileStub = env.USER_PROFILE.get(env.USER_PROFILE.idFromName(targetUid));
          if (typeof targetProfileStub.removeBlockedBy === 'function') {
            await targetProfileStub.removeBlockedBy(callerUid);
          }
        } catch {
          // Best-effort
        }
        return new Response(JSON.stringify(res), {
          status: 200,
          headers: jsonHeaders,
        });
      } catch (err) {
        const msg = err instanceof Error ? err.message : String(err);
        if (msg === 'account_deleted') {
          return new Response(
            JSON.stringify({ error: 'account_deleted', message: 'Hesap silinmiş' }),
            { status: 410, headers: jsonHeaders }
          );
        }
        return new Response(JSON.stringify({ error: 'internal_error', message: msg }), {
          status: 500,
          headers: jsonHeaders,
        });
      }
    }

    // Profil Üzerinden Oyuncuyu Bildirme: POST /users/:uid/report
    const userReportMatch = pathname.match(/^\/users\/([^/]+)\/report$/);
    if (request.method === 'POST' && userReportMatch) {
      const targetUid = userReportMatch[1];
      const callerUid = await authenticateRequest(request, env);
      if (!callerUid) {
        return new Response(JSON.stringify({ error: 'unauthorized' }), {
          status: 401,
          headers: jsonHeaders,
        });
      }

      if (!isValidUid(targetUid)) {
        return new Response(
          JSON.stringify({ error: 'invalid_uid', message: 'Geçersiz kullanıcı kimliği' }),
          { status: 400, headers: jsonHeaders }
        );
      }

      if (targetUid === 'bot' || targetUid.startsWith('bot_')) {
        return new Response(
          JSON.stringify({ error: 'not_found', message: 'Kullanıcı bulunamadı' }),
          { status: 404, headers: jsonHeaders }
        );
      }

      if (callerUid === targetUid) {
        return new Response(
          JSON.stringify({ error: 'cannot_report_self', message: 'Kendini bildiremezsin' }),
          { status: 400, headers: jsonHeaders }
        );
      }

      let body: any;
      try {
        body = await request.json();
      } catch {
        return new Response(
          JSON.stringify({ error: 'bad_request', message: 'Geçersiz JSON gövdesi' }),
          { status: 400, headers: jsonHeaders }
        );
      }

      const validReasons = ['inappropriate_nickname', 'cheating', 'profile_photo', 'other'];
      if (typeof body?.reason !== 'string' || !validReasons.includes(body.reason)) {
        return new Response(
          JSON.stringify({ error: 'invalid_reason', message: 'Geçersiz bildirim sebebi' }),
          { status: 400, headers: jsonHeaders }
        );
      }

      let sanitizedDetails: string | null = null;
      if (body.reason === 'other') {
        const detailsRes = sanitizeReportDetails(body?.details);
        if (!detailsRes.ok) {
          return new Response(
            JSON.stringify({ error: 'invalid_details', message: 'Geçersiz açıklama metni' }),
            { status: 400, headers: jsonHeaders }
          );
        }
        sanitizedDetails = detailsRes.value;
      }

      if (!env.USER_PROFILE || !env.REPORT_STORE) {
        return new Response(JSON.stringify({ error: 'service_unavailable' }), {
          status: 503,
          headers: jsonHeaders,
        });
      }

      try {
        const callerProfileStub = env.USER_PROFILE.get(env.USER_PROFILE.idFromName(callerUid));
        if (await callerProfileStub.isDeleted()) {
          return new Response(
            JSON.stringify({ error: 'account_deleted', message: 'Hesap silinmiş' }),
            { status: 410, headers: jsonHeaders }
          );
        }

        const targetProfileStub = env.USER_PROFILE.get(env.USER_PROFILE.idFromName(targetUid));
        const pubResult = await targetProfileStub.getPublicProfile();

        if (pubResult.kind === 'deleted') {
          return new Response(
            JSON.stringify({ error: 'deleted', message: 'Hesap silinmiş' }),
            { status: 410, headers: jsonHeaders }
          );
        }

        if (pubResult.kind === 'not_found') {
          return new Response(
            JSON.stringify({ error: 'not_found', message: 'Kullanıcı bulunamadı' }),
            { status: 404, headers: jsonHeaders }
          );
        }

        const isPhotoReport = body.reason === 'profile_photo';
        const reportStore = env.REPORT_STORE.get(env.REPORT_STORE.idFromName('global'));
        const addRes = await reportStore.addReport({
          reporterUid: callerUid,
          reportedUid: targetUid,
          matchId: isPhotoReport ? `photo_${targetUid}` : `profile_${targetUid}`,
          reason: body.reason,
          reportedNickname: resolveDisplayName({
            nickname: pubResult.profile.nickname,
            uid: targetUid,
            isGuest: pubResult.profile.isGuest,
          }),
          answers: [],
          details: sanitizedDetails,
        });

        if (!addRes.ok) {
          if (addRes.error === 'already_reported') {
            return new Response(
              JSON.stringify({
                error: 'already_reported',
                message: 'Bu oyuncuyu daha önce bildirdin.',
              }),
              { status: 409, headers: jsonHeaders }
            );
          }
          if (addRes.error === 'daily_limit_exceeded') {
            return new Response(
              JSON.stringify({
                error: 'daily_limit_exceeded',
                message: 'Günlük bildirim sınırına ulaştın.',
              }),
              { status: 429, headers: jsonHeaders }
            );
          }
        }

        if (addRes.ok && isPhotoReport) {
          const parsedThreshold = parseInt(env.PHOTO_AUTO_BLOCK_REPORTS ?? '3', 10);
          const threshold =
            Number.isFinite(parsedThreshold) && parsedThreshold > 0
              ? parsedThreshold
              : 3;
          if ((addRes.distinctPhotoReporters ?? 0) >= threshold) {
            await targetProfileStub.setPhotoBlocked(true);
          }
        }

        return new Response(JSON.stringify({ ok: true }), {
          status: 200,
          headers: jsonHeaders,
        });
      } catch (err) {
        const msg = err instanceof Error ? err.message : String(err);
        return new Response(JSON.stringify({ error: 'internal_error', message: msg }), {
          status: 500,
          headers: jsonHeaders,
        });
      }
    }

    // Yönetici Bildirimleri İnceleme: GET /admin/reports
    if (request.method === 'GET' && pathname === '/admin/reports') {
      const authHeader = request.headers.get('Authorization') ?? '';
      const token = authHeader.startsWith('Bearer ') ? authHeader.slice(7).trim() : '';

      if (!isValidAdminToken(token, env.ADMIN_TOKEN)) {
        return new Response(JSON.stringify({ error: 'unauthorized' }), {
          status: 401,
          headers: jsonHeaders,
        });
      }

      if (!env.REPORT_STORE) {
        return new Response(JSON.stringify({ error: 'service_unavailable' }), {
          status: 503,
          headers: jsonHeaders,
        });
      }

      const reportStore = env.REPORT_STORE.get(env.REPORT_STORE.idFromName('global'));
      const view = url.searchParams.get('view');

      if (view === 'summary') {
        const limit = parseInt(url.searchParams.get('limit') ?? '50', 10);
        const summary = await reportStore.getSummary(limit);
        return new Response(JSON.stringify({ summary }), {
          status: 200,
          headers: jsonHeaders,
        });
      }

      const limit = parseInt(url.searchParams.get('limit') ?? '50', 10);
      const offset = parseInt(url.searchParams.get('offset') ?? '0', 10);
      const reportedUid = url.searchParams.get('reportedUid') ?? undefined;

      const data = await reportStore.getReports({ limit, offset, reportedUid });
      let photoBlocked: boolean | undefined;
      if (reportedUid && isValidUid(reportedUid) && env.USER_PROFILE) {
        try {
          const targetStub = env.USER_PROFILE.get(env.USER_PROFILE.idFromName(reportedUid));
          const targetProfile = await targetStub.getProfile(reportedUid);
          photoBlocked = targetProfile.photoBlocked;
        } catch {}
      }
      return new Response(
        JSON.stringify({
          ...data,
          ...(photoBlocked !== undefined ? { photoBlocked } : {}),
        }),
        {
          status: 200,
          headers: jsonHeaders,
        }
      );
    }

    // Yönetici Profil Fotoğrafı Gizleme: POST /admin/users/:uid/photo-block
    const adminPhotoBlockMatch = pathname.match(/^\/admin\/users\/([^/]+)\/photo-block$/);
    if (request.method === 'POST' && adminPhotoBlockMatch) {
      const authHeader = request.headers.get('Authorization') ?? '';
      const token = authHeader.startsWith('Bearer ') ? authHeader.slice(7).trim() : '';

      if (!isValidAdminToken(token, env.ADMIN_TOKEN)) {
        return new Response(JSON.stringify({ error: 'unauthorized' }), {
          status: 401,
          headers: jsonHeaders,
        });
      }

      const targetUid = adminPhotoBlockMatch[1];
      if (!isValidUid(targetUid)) {
        return new Response(
          JSON.stringify({ error: 'invalid_uid', message: 'Geçersiz kullanıcı kimliği' }),
          { status: 400, headers: jsonHeaders }
        );
      }

      let body: { blocked?: unknown };
      try {
        body = (await request.json()) as { blocked?: unknown };
      } catch {
        return new Response(
          JSON.stringify({ error: 'bad_request', message: 'Geçersiz JSON gövdesi' }),
          { status: 400, headers: jsonHeaders }
        );
      }

      if (typeof body?.blocked !== 'boolean') {
        return new Response(
          JSON.stringify({ error: 'bad_request', message: 'blocked alanı boolean olmalıdır' }),
          { status: 400, headers: jsonHeaders }
        );
      }

      if (!env.USER_PROFILE) {
        return new Response(JSON.stringify({ error: 'service_unavailable' }), {
          status: 503,
          headers: jsonHeaders,
        });
      }

      const targetStub = env.USER_PROFILE.get(env.USER_PROFILE.idFromName(targetUid));
      const res = await targetStub.setPhotoBlocked(body.blocked);
      if (!res.ok) {
        if (res.error === 'account_deleted') {
          return new Response(
            JSON.stringify({ error: 'account_deleted', message: 'Hesap silinmiş' }),
            { status: 410, headers: jsonHeaders }
          );
        }
        return new Response(
          JSON.stringify({ error: 'not_found', message: 'Kullanıcı bulunamadı' }),
          { status: 404, headers: jsonHeaders }
        );
      }

      return new Response(JSON.stringify({ ok: true, photoBlocked: res.photoBlocked }), {
        status: 200,
        headers: jsonHeaders,
      });
    }

    // Yönetici Fotoğraf Şikayetleri Listesi: GET /admin/photo-reports
    if (request.method === 'GET' && pathname === '/admin/photo-reports') {
      const authHeader = request.headers.get('Authorization') ?? '';
      const token = authHeader.startsWith('Bearer ') ? authHeader.slice(7).trim() : '';

      if (!isValidAdminToken(token, env.ADMIN_TOKEN)) {
        return new Response(JSON.stringify({ error: 'unauthorized' }), {
          status: 401,
          headers: jsonHeaders,
        });
      }

      const rawLimit = parseInt(url.searchParams.get('limit') ?? '50', 10);
      const limit = Number.isFinite(rawLimit)
        ? Math.min(200, Math.max(1, rawLimit))
        : 50;

      const blockedParam = url.searchParams.get('blocked') ?? 'all';
      if (blockedParam !== 'all' && blockedParam !== 'true' && blockedParam !== 'false') {
        return new Response(
          JSON.stringify({
            error: 'bad_request',
            message: 'blocked parametresi all, true veya false olmalıdır',
          }),
          { status: 400, headers: jsonHeaders }
        );
      }

      if (!env.REPORT_STORE || !env.USER_PROFILE) {
        return new Response(JSON.stringify({ error: 'service_unavailable' }), {
          status: 503,
          headers: jsonHeaders,
        });
      }

      const reportStore = env.REPORT_STORE.get(env.REPORT_STORE.idFromName('global'));
      const aggregates = (await reportStore.getPhotoReportSummaries()).filter((agg) =>
        isValidUid(agg.uid)
      );

      interface AdminPhotoReportItem {
        uid: string;
        nickname: string | null;
        photoUrl: string | null;
        useGooglePhoto: boolean;
        photoBlocked: boolean;
        reportCount: number;
        lastReportedAtMs: number;
      }

      const matched: AdminPhotoReportItem[] = [];
      for (let i = 0; i < aggregates.length; i += limit) {
        const chunk = aggregates.slice(i, i + limit);
        const resolved = await Promise.all(
          chunk.map(async (agg): Promise<AdminPhotoReportItem | null> => {
            try {
              const targetStub = env.USER_PROFILE!.get(env.USER_PROFILE!.idFromName(agg.uid));
              const profile = await targetStub.getAdminPhotoSummary();
              if (!profile.exists || profile.isDeleted) {
                return null;
              }
              if (blockedParam === 'true' && !profile.photoBlocked) {
                return null;
              }
              if (blockedParam === 'false' && profile.photoBlocked) {
                return null;
              }
              return {
                uid: agg.uid,
                nickname: profile.nickname,
                photoUrl: profile.photoUrl,
                useGooglePhoto: profile.useGooglePhoto,
                photoBlocked: profile.photoBlocked,
                reportCount: agg.reportCount,
                lastReportedAtMs: agg.lastReportedAtMs,
              };
            } catch {
              return null;
            }
          })
        );
        for (const item of resolved) {
          if (item !== null) {
            matched.push(item);
          }
        }
      }

      return new Response(
        JSON.stringify({
          reports: matched.slice(0, limit),
          total: matched.length,
        }),
        { status: 200, headers: jsonHeaders }
      );
    }

    // Yönetici Fotoğraf Şikayetlerini Kapatma/Silme: DELETE /admin/photo-reports/:uid
    const adminPhotoReportsDeleteMatch = pathname.match(/^\/admin\/photo-reports\/([^/]+)$/);
    if (request.method === 'DELETE' && adminPhotoReportsDeleteMatch) {
      const authHeader = request.headers.get('Authorization') ?? '';
      const token = authHeader.startsWith('Bearer ') ? authHeader.slice(7).trim() : '';

      if (!isValidAdminToken(token, env.ADMIN_TOKEN)) {
        return new Response(JSON.stringify({ error: 'unauthorized' }), {
          status: 401,
          headers: jsonHeaders,
        });
      }

      const targetUid = adminPhotoReportsDeleteMatch[1];
      if (!isValidUid(targetUid)) {
        return new Response(
          JSON.stringify({ error: 'invalid_uid', message: 'Geçersiz kullanıcı kimliği' }),
          { status: 400, headers: jsonHeaders }
        );
      }

      if (!env.REPORT_STORE) {
        return new Response(JSON.stringify({ error: 'service_unavailable' }), {
          status: 503,
          headers: jsonHeaders,
        });
      }

      const reportStore = env.REPORT_STORE.get(env.REPORT_STORE.idFromName('global'));
      const res = await reportStore.deletePhotoReportsForUser(targetUid);
      return new Response(
        JSON.stringify({ ok: true, deleted: res.deleted }),
        { status: 200, headers: jsonHeaders }
      );
    }

    // Yönetici Birleşik Kullanıcı Şikayetleri Listesi: GET /admin/user-reports
    if (request.method === 'GET' && pathname === '/admin/user-reports') {
      const authHeader = request.headers.get('Authorization') ?? '';
      const token = authHeader.startsWith('Bearer ') ? authHeader.slice(7).trim() : '';

      if (!isValidAdminToken(token, env.ADMIN_TOKEN)) {
        return new Response(JSON.stringify({ error: 'unauthorized' }), {
          status: 401,
          headers: jsonHeaders,
        });
      }

      const rawLimit = parseInt(url.searchParams.get('limit') ?? '50', 10);
      const limit = Number.isFinite(rawLimit)
        ? Math.min(200, Math.max(1, rawLimit))
        : 50;

      const reasonParam = url.searchParams.get('reason') ?? 'all';
      if (
        reasonParam !== 'all' &&
        !(VALID_USER_REPORT_REASONS as readonly string[]).includes(reasonParam)
      ) {
        return new Response(
          JSON.stringify({
            error: 'bad_request',
            message:
              'reason parametresi all, inappropriate_nickname, cheating, profile_photo veya other olmalıdır',
          }),
          { status: 400, headers: jsonHeaders }
        );
      }

      const blockedParam = url.searchParams.get('blocked') ?? 'all';
      if (blockedParam !== 'all' && blockedParam !== 'true' && blockedParam !== 'false') {
        return new Response(
          JSON.stringify({
            error: 'bad_request',
            message: 'blocked parametresi all, true veya false olmalıdır',
          }),
          { status: 400, headers: jsonHeaders }
        );
      }

      if (!env.REPORT_STORE || !env.USER_PROFILE) {
        return new Response(JSON.stringify({ error: 'service_unavailable' }), {
          status: 503,
          headers: jsonHeaders,
        });
      }

      const reportStore = env.REPORT_STORE.get(env.REPORT_STORE.idFromName('global'));
      const aggregates = (
        await reportStore.getUserReportSummaries(reasonParam as UserReportReason | 'all')
      ).filter((agg) => isValidUid(agg.uid));

      interface AdminUserReportItem {
        uid: string;
        nickname: string | null;
        photoUrl: string | null;
        useGooglePhoto: boolean;
        photoBlocked: boolean;
        reporterCount: number;
        totalReports: number;
        byReason: UserReportReasonCounts;
        lastReportedAtMs: number;
        otherDetails: readonly UserReportOtherDetail[];
      }

      const matched: AdminUserReportItem[] = [];
      for (let i = 0; i < aggregates.length; i += limit) {
        const chunk = aggregates.slice(i, i + limit);
        const resolved = await Promise.all(
          chunk.map(async (agg): Promise<AdminUserReportItem | null> => {
            try {
              const targetStub = env.USER_PROFILE!.get(env.USER_PROFILE!.idFromName(agg.uid));
              const profile = await targetStub.getAdminPhotoSummary();
              if (!profile.exists || profile.isDeleted) {
                return null;
              }
              if (blockedParam === 'true' && !profile.photoBlocked) {
                return null;
              }
              if (blockedParam === 'false' && profile.photoBlocked) {
                return null;
              }
              return {
                uid: agg.uid,
                nickname: profile.nickname,
                photoUrl: profile.photoUrl,
                useGooglePhoto: profile.useGooglePhoto,
                photoBlocked: profile.photoBlocked,
                reporterCount: agg.reporterCount,
                totalReports: agg.totalReports,
                byReason: agg.byReason,
                lastReportedAtMs: agg.lastReportedAtMs,
                otherDetails: agg.otherDetails,
              };
            } catch {
              return null;
            }
          })
        );
        for (const item of resolved) {
          if (item !== null) {
            matched.push(item);
          }
        }
      }

      return new Response(
        JSON.stringify({
          reports: matched.slice(0, limit),
          total: matched.length,
        }),
        { status: 200, headers: jsonHeaders }
      );
    }

    // Yönetici Birleşik Kullanıcı Şikayetlerini Kapatma/Silme: DELETE /admin/user-reports/:uid
    const adminUserReportsDeleteMatch = pathname.match(/^\/admin\/user-reports\/([^/]+)$/);
    if (request.method === 'DELETE' && adminUserReportsDeleteMatch) {
      const authHeader = request.headers.get('Authorization') ?? '';
      const token = authHeader.startsWith('Bearer ') ? authHeader.slice(7).trim() : '';

      if (!isValidAdminToken(token, env.ADMIN_TOKEN)) {
        return new Response(JSON.stringify({ error: 'unauthorized' }), {
          status: 401,
          headers: jsonHeaders,
        });
      }

      const targetUid = adminUserReportsDeleteMatch[1];
      if (!isValidUid(targetUid)) {
        return new Response(
          JSON.stringify({ error: 'invalid_uid', message: 'Geçersiz kullanıcı kimliği' }),
          { status: 400, headers: jsonHeaders }
        );
      }

      let reasonFilter: UserReportReason | undefined;
      if (url.searchParams.has('reason')) {
        const rawReason = url.searchParams.get('reason') ?? '';
        if (!(VALID_USER_REPORT_REASONS as readonly string[]).includes(rawReason)) {
          return new Response(
            JSON.stringify({
              error: 'bad_request',
              message:
                'reason parametresi inappropriate_nickname, cheating, profile_photo veya other olmalıdır',
            }),
            { status: 400, headers: jsonHeaders }
          );
        }
        reasonFilter = rawReason as UserReportReason;
      }

      if (!env.REPORT_STORE) {
        return new Response(JSON.stringify({ error: 'service_unavailable' }), {
          status: 503,
          headers: jsonHeaders,
        });
      }

      const reportStore = env.REPORT_STORE.get(env.REPORT_STORE.idFromName('global'));
      const res = await reportStore.deleteUserReports(targetUid, reasonFilter);
      return new Response(
        JSON.stringify({ ok: true, deleted: res.deleted }),
        { status: 200, headers: jsonHeaders }
      );
    }

    // Kimliksiz Cevap İtirazı / Öneri Gönderme: POST /objections
    if (request.method === 'POST' && pathname === '/objections') {
      const uid = await authenticateRequest(request, env);
      if (!uid) {
        return new Response(JSON.stringify({ error: 'unauthorized' }), {
          status: 401,
          headers: jsonHeaders,
        });
      }

      let rawBody: unknown;
      try {
        rawBody = await request.json();
      } catch {
        return new Response(
          JSON.stringify({ error: 'invalid_json', message: 'Geçersiz JSON gövdesi.' }),
          {
            status: 400,
            headers: jsonHeaders,
          }
        );
      }

      const validated = validateObjectionBody(rawBody);
      if (!validated.ok) {
        return new Response(
          JSON.stringify({ error: validated.error, message: validated.message }),
          {
            status: 400,
            headers: jsonHeaders,
          }
        );
      }

      if (!env.USER_PROFILE || !env.REPORT_STORE) {
        return new Response(JSON.stringify({ error: 'service_unavailable' }), {
          status: 503,
          headers: jsonHeaders,
        });
      }

      const { questionId, displayWord, normalizedWord, type } = validated.data;
      const maxDaily = getMaxObjectionsPerDay(env);
      const objectionKey = await buildDailyObjectionKey(questionId, normalizedWord, type);

      const profileStub = env.USER_PROFILE.get(env.USER_PROFILE.idFromName(uid));
      const dailyRes = await profileStub.recordDailyObjection({
        objectionKey,
        maxDaily,
      });

      if (!dailyRes.ok) {
        if (dailyRes.error === 'account_deleted') {
          return new Response(JSON.stringify({ error: 'account_deleted' }), {
            status: 410,
            headers: jsonHeaders,
          });
        }
        return new Response(
          JSON.stringify({
            error: 'daily_limit_exceeded',
            message: 'Günlük bildirim limitine ulaştın. Yarın tekrar deneyebilirsin.',
          }),
          {
            status: 429,
            headers: jsonHeaders,
          }
        );
      }

      if (dailyRes.duplicate) {
        return new Response(JSON.stringify({ ok: true, duplicate: true }), {
          status: 200,
          headers: jsonHeaders,
        });
      }

      const reportStore = env.REPORT_STORE.get(env.REPORT_STORE.idFromName('global'));
      await reportStore.recordObjection({
        questionId,
        normalizedWord,
        displayWord,
        type,
      });

      return new Response(JSON.stringify({ ok: true, duplicate: false }), {
        status: 200,
        headers: jsonHeaders,
      });
    }

    // Yönetici Cevap İtirazlarını İnceleme: GET /admin/objections
    if (request.method === 'GET' && pathname === '/admin/objections') {
      const authHeader = request.headers.get('Authorization') ?? '';
      const token = authHeader.startsWith('Bearer ') ? authHeader.slice(7).trim() : '';

      if (!isValidAdminToken(token, env.ADMIN_TOKEN)) {
        return new Response(JSON.stringify({ error: 'unauthorized' }), {
          status: 401,
          headers: jsonHeaders,
        });
      }

      if (!env.REPORT_STORE) {
        return new Response(JSON.stringify({ error: 'service_unavailable' }), {
          status: 503,
          headers: jsonHeaders,
        });
      }

      const limitParam = parseInt(url.searchParams.get('limit') ?? '50', 10);
      const limit = Number.isFinite(limitParam) ? limitParam : 50;
      const questionId = url.searchParams.get('questionId') ?? undefined;
      const rawType = url.searchParams.get('type');
      if (rawType !== null && !isValidObjectionType(rawType)) {
        return new Response(
          JSON.stringify({ error: 'invalid_type', message: 'Geçersiz bildirim türü.' }),
          {
            status: 400,
            headers: jsonHeaders,
          }
        );
      }

      const reportStore = env.REPORT_STORE.get(env.REPORT_STORE.idFromName('global'));
      const data = await reportStore.getObjectionsAdmin({
        limit,
        questionId,
        type: rawType ?? undefined,
      });

      return new Response(JSON.stringify(data), {
        status: 200,
        headers: jsonHeaders,
      });
    }

    // Yönetici Cevap İtirazı Silme: DELETE /admin/objections
    if (request.method === 'DELETE' && pathname === '/admin/objections') {
      const authHeader = request.headers.get('Authorization') ?? '';
      const token = authHeader.startsWith('Bearer ') ? authHeader.slice(7).trim() : '';

      if (!isValidAdminToken(token, env.ADMIN_TOKEN)) {
        return new Response(JSON.stringify({ error: 'unauthorized' }), {
          status: 401,
          headers: jsonHeaders,
        });
      }

      if (!env.REPORT_STORE) {
        return new Response(JSON.stringify({ error: 'service_unavailable' }), {
          status: 503,
          headers: jsonHeaders,
        });
      }

      let candidateInput: unknown = null;
      const rawText = await request.text();
      if (rawText.trim().length > 0) {
        try {
          candidateInput = JSON.parse(rawText);
        } catch {
          return new Response(
            JSON.stringify({ error: 'invalid_json', message: 'Geçersiz JSON gövdesi.' }),
            {
              status: 400,
              headers: jsonHeaders,
            }
          );
        }
      } else {
        candidateInput = {
          questionId: url.searchParams.get('questionId'),
          normalizedWord: url.searchParams.get('normalizedWord'),
          type: url.searchParams.get('type'),
        };
      }

      const validated = validateDeleteObjectionInput(candidateInput);
      if (!validated.ok) {
        return new Response(
          JSON.stringify({ error: validated.error, message: validated.message }),
          {
            status: 400,
            headers: jsonHeaders,
          }
        );
      }

      const reportStore = env.REPORT_STORE.get(env.REPORT_STORE.idFromName('global'));
      const result = await reportStore.deleteObjection(validated.data);

      return new Response(JSON.stringify(result), {
        status: 200,
        headers: jsonHeaders,
      });
    }

    // Yönetici Jeton / Çerçeve Tanımlama: POST /admin/grant
    if (request.method === 'POST' && pathname === '/admin/grant') {
      const authHeader = request.headers.get('Authorization') ?? '';
      const token = authHeader.startsWith('Bearer ') ? authHeader.slice(7).trim() : '';

      if (!isValidAdminToken(token, env.ADMIN_TOKEN)) {
        return new Response(JSON.stringify({ error: 'unauthorized' }), {
          status: 401,
          headers: jsonHeaders,
        });
      }

      if (!env.USER_PROFILE) {
        return new Response(JSON.stringify({ error: 'service_unavailable' }), {
          status: 503,
          headers: jsonHeaders,
        });
      }

      const body = (await request.json().catch(() => ({}))) as {
        uid?: unknown;
        coins?: unknown;
        frameIds?: unknown;
        energy?: unknown;
      };

      const targetUid = typeof body.uid === 'string' ? body.uid.trim() : '';
      if (!targetUid) {
        return new Response(
          JSON.stringify({ error: 'invalid_request', message: 'uid is required' }),
          { status: 400, headers: jsonHeaders }
        );
      }

      try {
        const profileStub = env.USER_PROFILE.get(env.USER_PROFILE.idFromName(targetUid));
        const res = await profileStub.adminGrant({
          uid: targetUid,
          coins: typeof body.coins === 'number' ? body.coins : undefined,
          frameIds: Array.isArray(body.frameIds) ? (body.frameIds as string[]) : undefined,
          energy: typeof body.energy === 'number' ? body.energy : undefined,
        });

        if (!res.success) {
          if (res.error === 'account_deleted') {
            return new Response(
              JSON.stringify({ error: 'account_deleted', message: 'Hesap silinmiş' }),
              { status: 410, headers: jsonHeaders }
            );
          }
          return new Response(
            JSON.stringify({ error: 'bad_request', message: res.error }),
            { status: 400, headers: jsonHeaders }
          );
        }

        return new Response(
          JSON.stringify({
            success: true,
            uid: targetUid,
            coins: res.coins,
            grantedFrames: res.grantedFrames,
          }),
          { status: 200, headers: jsonHeaders }
        );
      } catch (err) {
        const msg = err instanceof Error ? err.message : String(err);
        return new Response(
          JSON.stringify({ error: 'internal_error', message: msg }),
          { status: 500, headers: jsonHeaders }
        );
      }
    }

    // Yönetici Ekonomi Defteri İnceleme: GET /admin/ledger?uid=...&limit=50
    if (request.method === 'GET' && pathname === '/admin/ledger') {
      const authHeader = request.headers.get('Authorization') ?? '';
      const token = authHeader.startsWith('Bearer ') ? authHeader.slice(7).trim() : '';

      if (!isValidAdminToken(token, env.ADMIN_TOKEN)) {
        return new Response(JSON.stringify({ error: 'unauthorized' }), {
          status: 401,
          headers: jsonHeaders,
        });
      }

      if (!env.USER_PROFILE) {
        return new Response(JSON.stringify({ error: 'service_unavailable' }), {
          status: 503,
          headers: jsonHeaders,
        });
      }

      const targetUid = (url.searchParams.get('uid') ?? '').trim();
      if (!targetUid) {
        return new Response(
          JSON.stringify({ error: 'invalid_request', message: 'uid is required' }),
          { status: 400, headers: jsonHeaders }
        );
      }

      const rawLimit = url.searchParams.get('limit');
      const limit = rawLimit ? parseInt(rawLimit, 10) : 50;

      try {
        const profileStub = env.USER_PROFILE.get(env.USER_PROFILE.idFromName(targetUid));
        if (await profileStub.isDeleted()) {
          return new Response(
            JSON.stringify({ error: 'account_deleted', message: 'Hesap silinmiş' }),
            { status: 410, headers: jsonHeaders }
          );
        }
        const ledger = await profileStub.getEconomyLedger({ limit });
        return new Response(
          JSON.stringify({
            uid: targetUid,
            ...ledger,
          }),
          { status: 200, headers: jsonHeaders }
        );
      } catch (err) {
        const msg = err instanceof Error ? err.message : String(err);
        return new Response(
          JSON.stringify({ error: 'internal_error', message: msg }),
          { status: 500, headers: jsonHeaders }
        );
      }
    }

    // Yerel Test Liderlik Tablosu Seed: POST /admin/leaderboard/seed
    if (request.method === 'POST' && pathname === '/admin/leaderboard/seed') {
      if (env.ALLOW_DEV_AUTH !== 'true') {
        return new Response('Not Found', { status: 404 });
      }

      console.log(`[leaderboard:seed] hostname=${url.hostname}, pathname=${pathname}`);

      if (!env.LEADERBOARD) {
        return new Response(JSON.stringify({ error: 'service_unavailable' }), {
          status: 503,
          headers: jsonHeaders,
        });
      }

      const body = (await request.json().catch(() => ({}))) as {
        entries?: LeaderboardSeedEntry[];
        meUid?: unknown;
      };

      if (!Array.isArray(body.entries) || body.entries.length === 0) {
        return new Response(
          JSON.stringify({ error: 'invalid_request', message: 'entries array is required' }),
          { status: 400, headers: jsonHeaders }
        );
      }

      const meUid =
        typeof body.meUid === 'string' && body.meUid.trim().length > 0
          ? body.meUid.trim()
          : undefined;

      const leaderboardStub = env.LEADERBOARD.get(env.LEADERBOARD.idFromName('global'));
      const result = await leaderboardStub.seedUsers(body.entries, undefined, meUid);
      return new Response(JSON.stringify({ success: true, ...result }), {
        status: 200,
        headers: jsonHeaders,
      });
    }

    // Yerel Test Liderlik Tablosu Temizleme: POST /admin/leaderboard/clear
    if (request.method === 'POST' && pathname === '/admin/leaderboard/clear') {
      if (env.ALLOW_DEV_AUTH !== 'true') {
        return new Response('Not Found', { status: 404 });
      }

      console.log(`[leaderboard:clear] hostname=${url.hostname}, pathname=${pathname}`);

      if (!env.LEADERBOARD) {
        return new Response(JSON.stringify({ error: 'service_unavailable' }), {
          status: 503,
          headers: jsonHeaders,
        });
      }

      const body = (await request.json().catch(() => ({}))) as {
        clearMeUid?: unknown;
      };

      const clearMeUid =
        typeof body?.clearMeUid === 'string' && body.clearMeUid.trim().length > 0
          ? body.clearMeUid.trim()
          : undefined;

      const leaderboardStub = env.LEADERBOARD.get(env.LEADERBOARD.idFromName('global'));
      const result = clearMeUid
        ? await leaderboardStub.clearMeUser(clearMeUid)
        : await leaderboardStub.clearSeedUsers();
      return new Response(JSON.stringify({ success: true, ...result }), {
        status: 200,
        headers: jsonHeaders,
      });
    }

    return new Response('Not Found', { status: 404 });
  },
} satisfies ExportedHandler<Env>;
