export const VALID_AVATAR_IDS = [
  'm1',
  'm2',
  'm3',
  'm4',
  'f1',
  'f2',
  'f3',
  'f4',
] as const;

export type AvatarId = (typeof VALID_AVATAR_IDS)[number];

export const DEFAULT_AVATAR_ID: AvatarId = 'm1';

const VALID_AVATAR_SET = new Set<string>(VALID_AVATAR_IDS);

export function isValidAvatarId(value: unknown): value is AvatarId {
  return typeof value === 'string' && VALID_AVATAR_SET.has(value);
}

export function normalizeAvatarId(value: unknown): AvatarId {
  if (typeof value !== 'string') return DEFAULT_AVATAR_ID;
  const trimmed = value.trim();
  return VALID_AVATAR_SET.has(trimmed) ? (trimmed as AvatarId) : DEFAULT_AVATAR_ID;
}
