import { normalize } from './engine/normalizer';

export const OBJECTION_TYPES = [
  'typo_in_answer',
  'should_accept',
  'suggestion',
] as const;

export type ObjectionType = (typeof OBJECTION_TYPES)[number];

export interface ValidatedObjectionInput {
  readonly questionId: string;
  readonly displayWord: string;
  readonly normalizedWord: string;
  readonly type: ObjectionType;
}

export interface ObjectionsEnv {
  readonly MAX_OBJECTIONS_PER_DAY?: string;
  readonly OBJECTIONS_TTL_DAYS?: string;
  readonly OBJECTIONS_MAX_RECORDS?: string;
}

export const DEFAULT_MAX_OBJECTIONS_PER_DAY = 20;
export const DEFAULT_OBJECTIONS_TTL_DAYS = 90;
export const DEFAULT_OBJECTIONS_MAX_RECORDS = 10_000;
export const MAX_OBJECTION_WORD_LENGTH = 40;
export const MAX_OBJECTION_QUESTION_ID_LENGTH = 128;

const CONTROL_CHARS_REGEX = /[\u0000-\u001F\u007F]/;
const MULTI_SPACE_REGEX = /\s+/g;

export function isValidObjectionType(value: unknown): value is ObjectionType {
  return (
    typeof value === 'string' &&
    (OBJECTION_TYPES as readonly string[]).includes(value)
  );
}

export function getMaxObjectionsPerDay(env?: ObjectionsEnv): number {
  const raw = env?.MAX_OBJECTIONS_PER_DAY;
  if (!raw) return DEFAULT_MAX_OBJECTIONS_PER_DAY;
  const parsed = parseInt(raw, 10);
  return Number.isFinite(parsed) && parsed > 0
    ? parsed
    : DEFAULT_MAX_OBJECTIONS_PER_DAY;
}

export function getObjectionsTtlDays(env?: ObjectionsEnv): number {
  const raw = env?.OBJECTIONS_TTL_DAYS;
  if (!raw) return DEFAULT_OBJECTIONS_TTL_DAYS;
  const parsed = parseInt(raw, 10);
  return Number.isFinite(parsed) && parsed > 0
    ? parsed
    : DEFAULT_OBJECTIONS_TTL_DAYS;
}

export function getObjectionsMaxRecords(env?: ObjectionsEnv): number {
  const raw = env?.OBJECTIONS_MAX_RECORDS;
  if (!raw) return DEFAULT_OBJECTIONS_MAX_RECORDS;
  const parsed = parseInt(raw, 10);
  return Number.isFinite(parsed) && parsed > 0
    ? parsed
    : DEFAULT_OBJECTIONS_MAX_RECORDS;
}

export interface ValidatedDeleteObjectionInput {
  readonly questionId: string;
  readonly normalizedWord: string;
  readonly type: ObjectionType;
}

export async function buildDailyObjectionKey(
  questionId: string,
  normalizedWord: string,
  type: ObjectionType
): Promise<string> {
  const payload = new TextEncoder().encode(
    `${questionId}\u0000${normalizedWord}\u0000${type}`
  );
  const digest = await crypto.subtle.digest('SHA-256', payload);
  const bytes = new Uint8Array(digest);
  // 128-bit (32 hex karakter) özet: ham kelime ve questionId geri çıkarılamaz
  let hex = '';
  for (let i = 0; i < 16; i++) {
    hex += bytes[i].toString(16).padStart(2, '0');
  }
  return hex;
}

export function validateDeleteObjectionInput(
  input: unknown
):
  | { readonly ok: true; readonly data: ValidatedDeleteObjectionInput }
  | { readonly ok: false; readonly error: string; readonly message: string } {
  if (!input || typeof input !== 'object' || Array.isArray(input)) {
    return {
      ok: false,
      error: 'invalid_body',
      message: 'Geçersiz istek parametreleri.',
    };
  }

  const record = input as Record<string, unknown>;

  if (typeof record.questionId !== 'string') {
    return {
      ok: false,
      error: 'invalid_question_id',
      message: 'Geçersiz soru kimliği.',
    };
  }
  const questionId = record.questionId.trim();
  if (
    questionId.length === 0 ||
    questionId.length > MAX_OBJECTION_QUESTION_ID_LENGTH ||
    CONTROL_CHARS_REGEX.test(questionId)
  ) {
    return {
      ok: false,
      error: 'invalid_question_id',
      message: 'Geçersiz soru kimliği.',
    };
  }

  if (!isValidObjectionType(record.type)) {
    return {
      ok: false,
      error: 'invalid_type',
      message: 'Geçersiz bildirim türü.',
    };
  }

  if (typeof record.normalizedWord !== 'string') {
    return {
      ok: false,
      error: 'invalid_word',
      message: 'Geçersiz kelime.',
    };
  }
  const normalizedWord = record.normalizedWord.trim();
  if (
    normalizedWord.length === 0 ||
    normalizedWord.length > MAX_OBJECTION_WORD_LENGTH ||
    CONTROL_CHARS_REGEX.test(normalizedWord)
  ) {
    return {
      ok: false,
      error: 'invalid_word',
      message: 'Geçersiz kelime.',
    };
  }

  return {
    ok: true,
    data: {
      questionId,
      normalizedWord,
      type: record.type,
    },
  };
}

export function validateObjectionBody(
  body: unknown
):
  | { readonly ok: true; readonly data: ValidatedObjectionInput }
  | { readonly ok: false; readonly error: string; readonly message: string } {
  if (!body || typeof body !== 'object' || Array.isArray(body)) {
    return {
      ok: false,
      error: 'invalid_body',
      message: 'Geçersiz istek gövdesi.',
    };
  }

  const record = body as Record<string, unknown>;

  if (typeof record.questionId !== 'string') {
    return {
      ok: false,
      error: 'invalid_question_id',
      message: 'Geçersiz soru kimliği.',
    };
  }
  const questionId = record.questionId.trim();
  if (
    questionId.length === 0 ||
    questionId.length > MAX_OBJECTION_QUESTION_ID_LENGTH ||
    CONTROL_CHARS_REGEX.test(questionId)
  ) {
    return {
      ok: false,
      error: 'invalid_question_id',
      message: 'Geçersiz soru kimliği.',
    };
  }

  if (!isValidObjectionType(record.type)) {
    return {
      ok: false,
      error: 'invalid_type',
      message: 'Geçersiz bildirim türü.',
    };
  }

  if (typeof record.word !== 'string') {
    return {
      ok: false,
      error: 'invalid_word',
      message: 'Geçersiz kelime.',
    };
  }

  const displayWord = record.word.trim().replace(MULTI_SPACE_REGEX, ' ');
  if (
    displayWord.length === 0 ||
    displayWord.length > MAX_OBJECTION_WORD_LENGTH ||
    CONTROL_CHARS_REGEX.test(displayWord)
  ) {
    return {
      ok: false,
      error: 'invalid_word',
      message: 'Kelime 1 ile 40 karakter arasında olmalıdır.',
    };
  }

  const normalizedWord = normalize(displayWord);
  if (normalizedWord.length === 0) {
    return {
      ok: false,
      error: 'invalid_word',
      message: 'Kelime en az bir harf veya rakam içermelidir.',
    };
  }

  return {
    ok: true,
    data: {
      questionId,
      displayWord,
      normalizedWord,
      type: record.type,
    },
  };
}
