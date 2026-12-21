/**
 * Sunucu loglarından kişisel verilerin (özellikle ham UID) sızmasını önleyen yardımcılar.
 */

const textEncoder = new TextEncoder();

/**
 * Bir UID'nin SHA-256 özetinin ilk 8 hex karakterini döndürür (geri çevrilemez).
 */
export async function hashUidForLog(uid: string): Promise<string> {
  const normalized = uid.trim();
  if (!normalized) return 'empty';
  const digest = await crypto.subtle.digest('SHA-256', textEncoder.encode(normalized));
  const bytes = new Uint8Array(digest);
  let hex = '';
  for (let i = 0; i < 4; i++) {
    hex += bytes[i].toString(16).padStart(2, '0');
  }
  return hex;
}

/**
 * Hata nesnesini tek satırlık güvenli mesaj olarak çıkarır ve verilen hassas
 * değerleri (ör. ham UID) maskeler.
 */
export function sanitizeErrorForLog(
  err: unknown,
  sensitiveValues: readonly string[] = []
): string {
  let message = err instanceof Error ? err.message : String(err);
  for (const val of sensitiveValues) {
    const trimmed = val.trim();
    if (trimmed.length >= 3) {
      message = message.split(trimmed).join('[redacted]');
    }
  }
  return message;
}
