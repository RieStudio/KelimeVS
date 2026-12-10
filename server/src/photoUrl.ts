const MAX_PHOTO_URL_LENGTH = 512;
const TARGET_SIZE_SUFFIX = '=s128-c';

/**
 * Firebase ID token'dan gelen Google profil fotoğrafı URL'sini doğrular ve
 * boyut ekini `=s128-c` olarak normalize eder.
 *
 * Kurallar:
 * - Yalnızca `https:` protokolü
 * - `username`, `password` (userinfo) ve açık `port` içeremez
 * - Hostname yalnızca `lh3.googleusercontent.com` veya `*.googleusercontent.com` olabilir
 * - Ham uzunluk 512 karakteri aşamaz
 * - Geçersiz her durumda `null` döner
 */
export function normalizeGooglePhotoUrl(raw: unknown): string | null {
  if (typeof raw !== 'string') return null;
  const trimmed = raw.trim();
  if (!trimmed || trimmed.length > MAX_PHOTO_URL_LENGTH) return null;

  let parsed: URL;
  try {
    parsed = new URL(trimmed);
  } catch {
    return null;
  }

  if (parsed.protocol !== 'https:') return null;
  if (parsed.username !== '' || parsed.password !== '') return null;
  if (parsed.port !== '') return null;

  const host = parsed.hostname.toLowerCase();
  if (host !== 'lh3.googleusercontent.com' && !host.endsWith('.googleusercontent.com')) {
    return null;
  }

  // Sondaki Google boyut ekini (=s96-c, =s400, =w100-h100-c vb.) =s128-c yap; yoksa ekle
  const pathname = parsed.pathname;
  if (!pathname || pathname === '/') return null;

  const lastSlashIdx = pathname.lastIndexOf('/');
  const lastSegment = pathname.slice(lastSlashIdx + 1);
  if (!lastSegment) return null;

  const eqIdx = lastSegment.indexOf('=');
  if (eqIdx !== -1) {
    const baseSegment = lastSegment.slice(0, eqIdx);
    if (!baseSegment) return null;
    parsed.pathname = pathname.slice(0, lastSlashIdx + 1) + baseSegment + TARGET_SIZE_SUFFIX;
  } else {
    parsed.pathname = pathname + TARGET_SIZE_SUFFIX;
  }

  const normalized = parsed.toString();
  if (normalized.length > MAX_PHOTO_URL_LENGTH) return null;
  return normalized;
}
