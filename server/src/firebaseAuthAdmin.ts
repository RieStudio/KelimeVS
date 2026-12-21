import {
  ServiceAccountTokenProvider,
  type FetchFunction,
} from './content/serviceAccountAuth';
import { hashUidForLog, sanitizeErrorForLog } from './logSanitizer';

const IDENTITY_TOOLKIT_SCOPE = 'https://www.googleapis.com/auth/identitytoolkit';

export type FirebaseAuthDeleteResult =
  | { readonly ok: true; readonly status: 'deleted' | 'already_deleted' | 'skipped' }
  | { readonly ok: false; readonly status: 'failed'; readonly reason: string };

export interface FirebaseAuthDeleteEnv {
  readonly FIREBASE_PROJECT_ID?: string;
  readonly FIREBASE_SERVICE_ACCOUNT_B64?: string;
}

export interface DeleteFirebaseAuthUserOptions {
  readonly fetchFn?: FetchFunction;
  readonly tokenProvider?: { getAccessToken(): Promise<string> };
}

let cachedProviderSecret: string | null = null;
let cachedProvider: ServiceAccountTokenProvider | null = null;
let testDeleteOverride:
  | ((uid: string, env: FirebaseAuthDeleteEnv) => Promise<FirebaseAuthDeleteResult>)
  | null = null;

/** Testlerde Firebase Auth silme davranışını sahtelemek için kullanılır. */
export function setDeleteFirebaseAuthUserForTest(
  fn: ((uid: string, env: FirebaseAuthDeleteEnv) => Promise<FirebaseAuthDeleteResult>) | null
): void {
  testDeleteOverride = fn;
}

function getOrCreateTokenProvider(
  serviceAccountB64: string,
  fetchFn?: FetchFunction
): ServiceAccountTokenProvider {
  if (!fetchFn && cachedProvider && cachedProviderSecret === serviceAccountB64) {
    return cachedProvider;
  }
  const provider = new ServiceAccountTokenProvider(serviceAccountB64, {
    scope: IDENTITY_TOOLKIT_SCOPE,
    fetchFn,
  });
  if (!fetchFn) {
    cachedProviderSecret = serviceAccountB64;
    cachedProvider = provider;
  }
  return provider;
}

/**
 * Mevcut `FIREBASE_SERVICE_ACCOUNT_B64` ve `FIREBASE_PROJECT_ID` kullanarak
 * Firebase Authentication kullanıcısını Identity Toolkit REST API üzerinden siler.
 *
 * - İdempotenttir: `USER_NOT_FOUND` (400) başarı (`already_deleted`) sayılır.
 * - Servis hesabı veya proje kimliği yapılandırılmamışsa `skipped` döner.
 * - Hata durumunda istisna fırlatmaz; ham UID içermeyen güvenli log yazar.
 */
export async function deleteFirebaseAuthUser(
  uid: string,
  env: FirebaseAuthDeleteEnv,
  options?: DeleteFirebaseAuthUserOptions
): Promise<FirebaseAuthDeleteResult> {
  if (testDeleteOverride) {
    return testDeleteOverride(uid, env);
  }
  const projectId = env.FIREBASE_PROJECT_ID?.trim();
  const serviceAccountB64 = env.FIREBASE_SERVICE_ACCOUNT_B64?.trim();

  if (!projectId || (!serviceAccountB64 && !options?.tokenProvider)) {
    return { ok: true, status: 'skipped' };
  }

  const effectiveFetch: FetchFunction =
    options?.fetchFn ?? ((url: string, init?: RequestInit) => fetch(url, init));

  try {
    const tokenProvider =
      options?.tokenProvider ??
      getOrCreateTokenProvider(serviceAccountB64!, options?.fetchFn);
    const accessToken = await tokenProvider.getAccessToken();

    const url = `https://identitytoolkit.googleapis.com/v1/projects/${encodeURIComponent(
      projectId
    )}/accounts:delete`;

    const res = await effectiveFetch(url, {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${accessToken}`,
        'Content-Type': 'application/json',
        Accept: 'application/json',
      },
      body: JSON.stringify({ localId: uid }),
    });

    if (res.ok) {
      return { ok: true, status: 'deleted' };
    }

    let errorCode = `http_${res.status}`;
    try {
      const body = (await res.json()) as {
        error?: { message?: string };
      };
      const apiMsg = body?.error?.message?.trim();
      if (apiMsg) {
        errorCode = apiMsg;
      }
    } catch {
      // JSON gövdesi yoksa HTTP durumu yeterli
    }

    if (res.status === 400 && errorCode.includes('USER_NOT_FOUND')) {
      return { ok: true, status: 'already_deleted' };
    }

    const uidHash = await hashUidForLog(uid);
    console.error(
      `Firebase Auth delete failed (uidHash=${uidHash}, status=${res.status}, code=${sanitizeErrorForLog(errorCode, [uid])})`
    );
    return { ok: false, status: 'failed', reason: errorCode };
  } catch (err) {
    const uidHash = await hashUidForLog(uid);
    const safeMsg = sanitizeErrorForLog(err, [uid]);
    console.error(`Firebase Auth delete error (uidHash=${uidHash}):`, safeMsg);
    return { ok: false, status: 'failed', reason: safeMsg };
  }
}
