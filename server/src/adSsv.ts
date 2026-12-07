export const ADMOB_VERIFIER_KEYS_URL =
  'https://www.gstatic.com/admob/reward/verifier-keys.json';
export const ADMOB_KEY_CACHE_TTL_MS = 6 * 60 * 60 * 1000; // 6 saat (Google 1-24 saat önerisi)
export const ADMOB_UNKNOWN_KEY_REFRESH_COOLDOWN_MS = 5 * 60 * 1000; // 5 dk
export const ADMOB_KEY_FETCH_TIMEOUT_MS = 4000; // 4 sn

interface VerifierKeyEntry {
  readonly keyId?: number | string;
  readonly pem?: string;
  readonly base64?: string;
}

interface VerifierKeysPayload {
  readonly keys?: readonly VerifierKeyEntry[];
}

export type AdSsvVerifyResult =
  | {
      readonly ok: true;
      readonly keyId: string;
      readonly userId: string | null;
      readonly customData: string | null;
      readonly transactionId: string;
      readonly timestampMs: number;
    }
  | {
      readonly ok: false;
      readonly status: 400 | 403;
      readonly error:
        | 'missing_params'
        | 'invalid_timestamp'
        | 'unknown_key_id'
        | 'invalid_signature_format'
        | 'invalid_signature';
    };

let cachedKeys: Map<string, CryptoKey> = new Map();
let cachedAtMs = 0;
let lastForceRefreshAtMs = 0;

export function resetAdMobKeyCacheForTests(): void {
  cachedKeys = new Map();
  cachedAtMs = 0;
  lastForceRefreshAtMs = 0;
}

export function decodeBase64Url(input: string): Uint8Array | null {
  if (!input || !/^[A-Za-z0-9_-]+=*$/.test(input)) {
    return null;
  }
  let base64 = input.replace(/-/g, '+').replace(/_/g, '/');
  while (base64.length % 4 !== 0) {
    base64 += '=';
  }
  try {
    const bin = atob(base64);
    const out = new Uint8Array(bin.length);
    for (let i = 0; i < bin.length; i++) {
      out[i] = bin.charCodeAt(i);
    }
    return out;
  } catch {
    return null;
  }
}

function decodeStandardBase64(input: string): Uint8Array | null {
  try {
    const bin = atob(input);
    const out = new Uint8Array(bin.length);
    for (let i = 0; i < bin.length; i++) {
      out[i] = bin.charCodeAt(i);
    }
    return out;
  } catch {
    return null;
  }
}

function normalizeP256Scalar(raw: Uint8Array): Uint8Array | null {
  if (raw.length === 0) return null;
  // ASN.1 INTEGER pozitif işaret baytları: baştaki fazladan 0x00 baytlarını at
  let start = 0;
  while (start < raw.length - 1 && raw[start] === 0x00) {
    start++;
  }
  const trimmed = raw.subarray(start);
  if (trimmed.length > 32) {
    return null;
  }
  const out = new Uint8Array(32);
  // 32 bayttan kısaysa sola 0x00 doldur
  out.set(trimmed, 32 - trimmed.length);
  return out;
}

/**
 * AdMob ASN.1 DER ECDSA imzasını WebCrypto'nun beklediği 64 baytlık ham IEEE P1363 (r || s) biçimine çevirir.
 */
export function derToP1363(der: Uint8Array): Uint8Array | null {
  if (der.length < 8 || der[0] !== 0x30) {
    return null;
  }

  let offset = 1;
  let seqLen = der[offset++];
  if (seqLen & 0x80) {
    const lenBytes = seqLen & 0x7f;
    if (lenBytes !== 1 || offset >= der.length) return null;
    seqLen = der[offset++];
  }
  if (offset + seqLen !== der.length) {
    return null;
  }

  // r INTEGER
  if (offset + 2 > der.length || der[offset++] !== 0x02) return null;
  const rLen = der[offset++];
  if (rLen === 0 || offset + rLen > der.length) return null;
  const rRaw = der.subarray(offset, offset + rLen);
  offset += rLen;

  // s INTEGER
  if (offset + 2 > der.length || der[offset++] !== 0x02) return null;
  const sLen = der[offset++];
  if (sLen === 0 || offset + sLen > der.length) return null;
  const sRaw = der.subarray(offset, offset + sLen);
  offset += sLen;

  if (offset !== der.length) {
    return null;
  }

  const r32 = normalizeP256Scalar(rRaw);
  const s32 = normalizeP256Scalar(sRaw);
  if (!r32 || !s32) {
    return null;
  }

  const out = new Uint8Array(64);
  out.set(r32, 0);
  out.set(s32, 32);
  return out;
}

export async function importAdMobSpkiKey(entry: VerifierKeyEntry): Promise<CryptoKey | null> {
  let base64Body = '';
  if (typeof entry.base64 === 'string' && entry.base64.trim().length > 0) {
    base64Body = entry.base64.replace(/\s+/g, '');
  } else if (typeof entry.pem === 'string' && entry.pem.trim().length > 0) {
    base64Body = entry.pem
      .replace(/-----BEGIN PUBLIC KEY-----/g, '')
      .replace(/-----END PUBLIC KEY-----/g, '')
      .replace(/\s+/g, '');
  }
  if (!base64Body) return null;

  const spkiBytes = decodeStandardBase64(base64Body);
  if (!spkiBytes) return null;

  try {
    return await crypto.subtle.importKey(
      'spki',
      spkiBytes.buffer as ArrayBuffer,
      { name: 'ECDSA', namedCurve: 'P-256' },
      false,
      ['verify']
    );
  } catch {
    return null;
  }
}

async function fetchAndImportKeys(fetchFn: typeof fetch): Promise<Map<string, CryptoKey> | null> {
  try {
    const controller = new AbortController();
    const timer = setTimeout(() => controller.abort(), ADMOB_KEY_FETCH_TIMEOUT_MS);
    let response: Response;
    try {
      response = await fetchFn(ADMOB_VERIFIER_KEYS_URL, {
        signal: controller.signal,
      });
    } finally {
      clearTimeout(timer);
    }

    if (!response.ok) {
      return null;
    }

    const payload = (await response.json()) as VerifierKeysPayload;
    if (!payload || !Array.isArray(payload.keys)) {
      return null;
    }

    const nextMap = new Map<string, CryptoKey>();
    for (const entry of payload.keys) {
      if (entry.keyId === undefined || entry.keyId === null) continue;
      const cryptoKey = await importAdMobSpkiKey(entry);
      if (cryptoKey) {
        nextMap.set(String(entry.keyId), cryptoKey);
      }
    }

    return nextMap.size > 0 ? nextMap : null;
  } catch {
    return null;
  }
}

async function getAdMobVerifierKey(
  keyId: string,
  fetchFn: typeof fetch,
  nowMs: number
): Promise<CryptoKey | null> {
  const isCacheStale =
    cachedKeys.size === 0 || nowMs - cachedAtMs >= ADMOB_KEY_CACHE_TTL_MS;

  if (isCacheStale) {
    const fresh = await fetchAndImportKeys(fetchFn);
    if (fresh) {
      cachedKeys = fresh;
      cachedAtMs = nowMs;
    }
  }

  const found = cachedKeys.get(keyId);
  if (found) return found;

  // Bilinmeyen key_id: en fazla 5 dakikada bir zorla yenile
  if (nowMs - lastForceRefreshAtMs >= ADMOB_UNKNOWN_KEY_REFRESH_COOLDOWN_MS) {
    lastForceRefreshAtMs = nowMs;
    const refreshed = await fetchAndImportKeys(fetchFn);
    if (refreshed) {
      cachedKeys = refreshed;
      cachedAtMs = nowMs;
    }
  }

  return cachedKeys.get(keyId) ?? null;
}

/**
 * URLSearchParams kullanmadan ham sorgu dizesinin `&signature=` öncesi kısmını çıkarır.
 */
export function extractSignedQueryParts(rawUrl: string): {
  readonly rawQuery: string;
  readonly message: string;
  readonly signatureEncoded: string;
} | null {
  const qIdx = rawUrl.indexOf('?');
  if (qIdx === -1) return null;
  const hashIdx = rawUrl.indexOf('#', qIdx + 1);
  const rawQuery = hashIdx === -1
    ? rawUrl.slice(qIdx + 1)
    : rawUrl.slice(qIdx + 1, hashIdx);

  const sigMarker = '&signature=';
  const sigIdx = rawQuery.indexOf(sigMarker);
  if (sigIdx <= 0) {
    return null;
  }

  const message = rawQuery.slice(0, sigIdx);
  const afterMarker = rawQuery.slice(sigIdx + sigMarker.length);
  const nextAmp = afterMarker.indexOf('&');
  const signatureEncoded = nextAmp === -1 ? afterMarker : afterMarker.slice(0, nextAmp);
  if (!signatureEncoded) {
    return null;
  }

  return { rawQuery, message, signatureEncoded };
}

function getRawParam(rawQuery: string, targetName: string): string | null {
  const pairs = rawQuery.split('&');
  for (const pair of pairs) {
    const eqIdx = pair.indexOf('=');
    if (eqIdx === -1) continue;
    const name = pair.slice(0, eqIdx);
    if (name === targetName) {
      const val = pair.slice(eqIdx + 1);
      try {
        return decodeURIComponent(val.replace(/\+/g, ' '));
      } catch {
        return val;
      }
    }
  }
  return null;
}

export async function verifyAdMobSsvRequest(
  rawUrl: string,
  opts?: { readonly fetchFn?: typeof fetch; readonly nowMs?: number }
): Promise<AdSsvVerifyResult> {
  const parts = extractSignedQueryParts(rawUrl);
  if (!parts) {
    return { ok: false, status: 400, error: 'missing_params' };
  }

  const keyId = getRawParam(parts.rawQuery, 'key_id');
  const transactionId = getRawParam(parts.rawQuery, 'transaction_id');
  const timestampRaw = getRawParam(parts.rawQuery, 'timestamp');
  const userId = getRawParam(parts.rawQuery, 'user_id');
  const customData = getRawParam(parts.rawQuery, 'custom_data');

  if (!keyId || !transactionId || !timestampRaw) {
    return { ok: false, status: 400, error: 'missing_params' };
  }

  const timestampMs = Number(timestampRaw);
  if (!Number.isFinite(timestampMs) || timestampMs <= 0) {
    return { ok: false, status: 400, error: 'invalid_timestamp' };
  }

  const sigClean = parts.signatureEncoded.replace(/%3D/gi, '=');
  const derSig = decodeBase64Url(sigClean);
  if (!derSig) {
    return { ok: false, status: 403, error: 'invalid_signature_format' };
  }

  const p1363Sig = derToP1363(derSig);
  if (!p1363Sig) {
    return { ok: false, status: 403, error: 'invalid_signature_format' };
  }

  const fetchFn = opts?.fetchFn ?? fetch;
  const nowMs = opts?.nowMs ?? Date.now();
  const key = await getAdMobVerifierKey(keyId, fetchFn, nowMs);
  if (!key) {
    return { ok: false, status: 403, error: 'unknown_key_id' };
  }

  try {
    const messageBytes = new TextEncoder().encode(parts.message);
    const valid = await crypto.subtle.verify(
      { name: 'ECDSA', hash: { name: 'SHA-256' } },
      key,
      p1363Sig.buffer as ArrayBuffer,
      messageBytes.buffer as ArrayBuffer
    );
    if (!valid) {
      return { ok: false, status: 403, error: 'invalid_signature' };
    }
  } catch {
    return { ok: false, status: 403, error: 'invalid_signature' };
  }

  return {
    ok: true,
    keyId,
    userId: userId && userId.length > 0 ? userId : null,
    customData: customData && customData.length > 0 ? customData : null,
    transactionId,
    timestampMs,
  };
}
