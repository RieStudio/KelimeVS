// Saf TypeScript - Harici ağ bağımlılığı yoktur.
import { normalize } from './normalizer';
import { PROFANITY_WORDS } from './profanityWords';
import { isNicknameBlocked } from './nicknameFilter';

export interface NicknameValidationResult {
  readonly isValid: boolean;
  readonly normalized: string | null;
  readonly error?: 'invalid_length' | 'invalid_chars' | 'profanity' | 'reserved';
  readonly errorMessage?: string;
}

const ALLOWED_CHARS_REGEX = /^[a-zA-Z0-9_ çÇğĞıIİiöÖşŞüÜ]+$/;

export const RESERVED_NICKNAMES: readonly string[] = [
  'admin',
  'administrator',
  'moderator',
  'sistem',
  'system',
  'destek',
  'support',
  'kelimevs',
  'kelimego',
  'riestudio',
  'yetkili',
  'official',
  'resmi',
];

/**
 * M-#### ve M-###### misafir takma ad kalıbını (büyük/küçük harf, boşluk/tire/alt çizgi varyasyonları) kontrol eder.
 * Örn: M-4821, M-482193, m-4821, M 482193, M_4821, m482193
 */
export function isGuestPatternNickname(raw: string): boolean {
  const stripped = raw.replace(/[\s\-_]/g, '').toLowerCase();
  return /^m(\d{4}|\d{6})$/.test(stripped);
}

export function isReservedNickname(raw: string): boolean {
  const normalized = normalize(raw);
  const stripped = normalized.replace(/[^a-z0-9]/g, '');

  for (const reserved of RESERVED_NICKNAMES) {
    if (stripped.includes(reserved)) {
      return true;
    }
  }
  return false;
}

export function validateNickname(raw: unknown): NicknameValidationResult {
  if (typeof raw !== 'string') {
    return { isValid: false, normalized: null };
  }

  // 1. Başta/sonda boşluk sil ve ardışık boşlukları tek boşluğa indir
  const trimmed = raw.trim().replace(/\s+/g, ' ');

  // 2. 3–16 karakter sınırı
  if (trimmed.length < 3 || trimmed.length > 16) {
    return {
      isValid: false,
      normalized: null,
      error: 'invalid_length',
      errorMessage: 'Takma ad 3 ile 16 karakter arasında olmalıdır.',
    };
  }

  // 3. Misafir oyuncu kalıbı (M-####) kontrolü (özel karakter/tire filtrelemesinden önce kontrol edilir)
  if (isGuestPatternNickname(trimmed)) {
    return {
      isValid: false,
      normalized: null,
      error: 'reserved',
      errorMessage: 'Bu takma ad kalıbı (M-####) misafir oyuncular için ayrılmıştır.',
    };
  }

  // 4. İzin verilen karakterler (Türkçe harfler, rakamlar, boşluk, alt çizgi)
  if (!ALLOWED_CHARS_REGEX.test(trimmed)) {
    return {
      isValid: false,
      normalized: null,
      error: 'invalid_chars',
      errorMessage: 'Yalnızca harf, rakam, boşluk ve alt çizgi (_) kullanabilirsin.',
    };
  }

  // 5. Yasaklı / Sistem rezervli unvan kontrolü (Normalizasyonlu ve boşluk/özel karakter dayanıklı)
  if (isReservedNickname(trimmed)) {
    return {
      isValid: false,
      normalized: null,
      error: 'reserved',
      errorMessage: 'Bu takma ad sistem tarafından ayrılmıştır, lütfen başka bir ad seçin.',
    };
  }

  // 6. Küfür ve uygunsuz kelime kontrolü (gelişmiş normalizasyonlu ve çok katmanlı blok listesi)
  if (isNicknameBlocked(trimmed)) {
    return {
      isValid: false,
      normalized: null,
      error: 'profanity',
      errorMessage: 'Bu takma ad uygunsuz ifadeler içeriyor.',
    };
  }

  // Geriye dönük uyumluluk için PROFANITY_WORDS kontrolü
  const normalizedText = normalize(trimmed);
  for (const badWord of PROFANITY_WORDS) {
    if (normalizedText.includes(badWord)) {
      return {
        isValid: false,
        normalized: null,
        error: 'profanity',
        errorMessage: 'Bu takma ad uygunsuz ifadeler içeriyor.',
      };
    }
  }

  return { isValid: true, normalized: trimmed };
}

