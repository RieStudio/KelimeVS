export type FrameKind = 'procedural' | 'visual';
export type FrameTier = 'basic' | 'medium' | 'premium';

export const DEFAULT_VISUAL_FRAMES_MIN_BUILD = 11;
export const DEFAULT_NEW_VISUAL_FRAMES_MIN_BUILD = 23;
export const DEFAULT_RETIRED_FRAMES_BUILD = 11;

export interface FrameCatalogItem {
  readonly id: string;
  readonly name: string;
  readonly cost: number;
  readonly description: string;
  readonly order: number;
  readonly kind: FrameKind;
  readonly tier?: FrameTier;
  readonly minClientBuild?: number;
  readonly retiredFromBuild?: number;
}

export const RETIRED_FRAME_IDS: readonly string[] = [
  'mint',
  'sunset',
  'ocean',
  'gold',
  'neon',
  'rainbow',
  'diamond',
];

export const FRAME_CATALOG: readonly FrameCatalogItem[] = [
  { id: 'classic', name: 'Klasik', cost: 0, description: 'Sade ve şık orijinal kenarlık', order: 1, kind: 'procedural' },
  { id: 'mint', name: 'Nane', cost: 100, description: 'Taze nane yeşili canlı çerçeve', order: 2, kind: 'procedural', retiredFromBuild: DEFAULT_RETIRED_FRAMES_BUILD },
  { id: 'sunset', name: 'Gün Batımı', cost: 150, description: 'Sıcak gün batımı renkleri', order: 3, kind: 'procedural', retiredFromBuild: DEFAULT_RETIRED_FRAMES_BUILD },
  { id: 'ocean', name: 'Okyanus', cost: 150, description: 'Derin mavi okyanus esintisi', order: 4, kind: 'procedural', retiredFromBuild: DEFAULT_RETIRED_FRAMES_BUILD },
  { id: 'gold', name: 'Altın', cost: 300, description: 'Parıltılı şampiyon altını', order: 5, kind: 'procedural', retiredFromBuild: DEFAULT_RETIRED_FRAMES_BUILD },
  { id: 'neon', name: 'Neon', cost: 300, description: 'Göz alıcı elektrik neonu', order: 6, kind: 'procedural', retiredFromBuild: DEFAULT_RETIRED_FRAMES_BUILD },
  { id: 'rainbow', name: 'Gökkuşağı', cost: 500, description: 'Büyüleyici renk tayfı', order: 7, kind: 'procedural', retiredFromBuild: DEFAULT_RETIRED_FRAMES_BUILD },
  { id: 'diamond', name: 'Elmas', cost: 800, description: 'Eşsiz kristal elmas ışıltısı', order: 8, kind: 'procedural', retiredFromBuild: DEFAULT_RETIRED_FRAMES_BUILD },
  // Görsel (PNG) Çerçeveler — Basic (150 -> 550)
  {
    id: 'wood',
    name: 'Ahşap',
    cost: 150,
    description: 'Sıcak meşe dokulu ve pirinç perçinli çerçeve',
    order: 9,
    kind: 'visual',
    tier: 'basic',
    minClientBuild: DEFAULT_NEW_VISUAL_FRAMES_MIN_BUILD,
  },
  {
    id: 'rope',
    name: 'Denizci Halatı',
    cost: 220,
    description: 'Örgülü halat dokulu ve çapa rozetli çerçeve',
    order: 10,
    kind: 'visual',
    tier: 'basic',
    minClientBuild: DEFAULT_NEW_VISUAL_FRAMES_MIN_BUILD,
  },
  {
    id: 'gear',
    name: 'Dişli',
    cost: 300,
    description: 'Mekanik hassasiyetli dişli çerçeve',
    order: 11,
    kind: 'visual',
    tier: 'basic',
    minClientBuild: DEFAULT_VISUAL_FRAMES_MIN_BUILD,
  },
  {
    id: 'bronze_engraved',
    name: 'Bronz Oyma',
    cost: 420,
    description: 'Özel oyma bronz sanatsal çerçeve',
    order: 12,
    kind: 'visual',
    tier: 'basic',
    minClientBuild: DEFAULT_VISUAL_FRAMES_MIN_BUILD,
    retiredFromBuild: DEFAULT_NEW_VISUAL_FRAMES_MIN_BUILD,
  },
  {
    id: 'carbon',
    name: 'Karbon',
    cost: 420,
    description: 'Mat karbon fiber dokulu ve titanyum vidalı çerçeve',
    order: 12,
    kind: 'visual',
    tier: 'basic',
    minClientBuild: DEFAULT_NEW_VISUAL_FRAMES_MIN_BUILD,
  },
  {
    id: 'silver_engraved',
    name: 'Gümüş Oyma',
    cost: 550,
    description: 'Zarif gümüş oyma görsel çerçeve',
    order: 13,
    kind: 'visual',
    tier: 'basic',
    minClientBuild: DEFAULT_VISUAL_FRAMES_MIN_BUILD,
  },
  // Görsel (PNG) Çerçeveler — Medium (750 -> 2400)
  {
    id: 'ice',
    name: 'Buz',
    cost: 750,
    description: 'Soğuk ve keskin kristal buz çerçevesi',
    order: 14,
    kind: 'visual',
    tier: 'medium',
    minClientBuild: DEFAULT_VISUAL_FRAMES_MIN_BUILD,
  },
  {
    id: 'iznik',
    name: 'İznik Çini',
    cost: 950,
    description: 'Kobalt ve turkuaz sırlı geleneksel çini çerçeve',
    order: 15,
    kind: 'visual',
    tier: 'medium',
    minClientBuild: DEFAULT_NEW_VISUAL_FRAMES_MIN_BUILD,
  },
  {
    id: 'emerald',
    name: 'Zümrüt',
    cost: 1200,
    description: 'Zarif zümrüt ışıltılı görsel çerçeve',
    order: 16,
    kind: 'visual',
    tier: 'medium',
    minClientBuild: DEFAULT_VISUAL_FRAMES_MIN_BUILD,
  },
  {
    id: 'amethyst',
    name: 'Ametist',
    cost: 1500,
    description: 'Kesim ametist taşlı mor kristal çerçeve',
    order: 17,
    kind: 'visual',
    tier: 'medium',
    minClientBuild: DEFAULT_NEW_VISUAL_FRAMES_MIN_BUILD,
  },
  {
    id: 'nazar',
    name: 'Nazar Boncuğu',
    cost: 1800,
    description: 'Geleneksel koruyucu nazar boncuğu çerçevesi',
    order: 18,
    kind: 'visual',
    tier: 'medium',
    minClientBuild: DEFAULT_VISUAL_FRAMES_MIN_BUILD,
  },
  {
    id: 'celestial',
    name: 'Gece',
    cost: 2100,
    description: 'Hilal, yıldız ve takımyıldız işlemeli gece çerçevesi',
    order: 19,
    kind: 'visual',
    tier: 'medium',
    minClientBuild: DEFAULT_NEW_VISUAL_FRAMES_MIN_BUILD,
  },
  {
    id: 'gold_leaf',
    name: 'Altın Yaprak',
    cost: 2400,
    description: 'Görkemli altın yaprak süslemeli çerçeve',
    order: 20,
    kind: 'visual',
    tier: 'medium',
    minClientBuild: DEFAULT_VISUAL_FRAMES_MIN_BUILD,
  },
  // Görsel (PNG) Çerçeveler — Premium (3000 -> 6500)
  {
    id: 'sakura',
    name: 'Kiraz Çiçeği',
    cost: 3000,
    description: 'Bahar esintili zarif sakura çerçevesi',
    order: 21,
    kind: 'visual',
    tier: 'premium',
    minClientBuild: DEFAULT_VISUAL_FRAMES_MIN_BUILD,
  },
  {
    id: 'vine',
    name: 'Sarmaşık',
    cost: 3600,
    description: 'Doğal sarmaşık işlemeli prestijli çerçeve',
    order: 22,
    kind: 'visual',
    tier: 'premium',
    minClientBuild: DEFAULT_VISUAL_FRAMES_MIN_BUILD,
  },
  {
    id: 'flame',
    name: 'Alev',
    cost: 4400,
    description: 'Obsidyen halkalı ve yükselen alevli kor çerçevesi',
    order: 23,
    kind: 'visual',
    tier: 'premium',
    minClientBuild: DEFAULT_NEW_VISUAL_FRAMES_MIN_BUILD,
  },
  {
    id: 'cyber',
    name: 'Siber',
    cost: 5200,
    description: 'Neon devre hatlı fütüristik zırhlı çerçeve',
    order: 24,
    kind: 'visual',
    tier: 'premium',
    minClientBuild: DEFAULT_NEW_VISUAL_FRAMES_MIN_BUILD,
  },
  {
    id: 'laurel',
    name: 'Şampiyon Defnesi',
    cost: 6500,
    description: 'Altın defne çelengi ve kraliyet taçlı prestij çerçevesi',
    order: 25,
    kind: 'visual',
    tier: 'premium',
    minClientBuild: DEFAULT_NEW_VISUAL_FRAMES_MIN_BUILD,
  },
];

export function isValidFrameId(id: string): boolean {
  return FRAME_CATALOG.some((item) => item.id === id);
}

export function getFrameCatalogItem(id: string): FrameCatalogItem | undefined {
  return FRAME_CATALOG.find((item) => item.id === id);
}

export function getMinClientBuildForFrame(
  item: FrameCatalogItem,
  env?: { VISUAL_FRAMES_MIN_BUILD?: string }
): number {
  if (item.kind === 'visual' && env?.VISUAL_FRAMES_MIN_BUILD) {
    const parsed = parseInt(env.VISUAL_FRAMES_MIN_BUILD, 10);
    if (Number.isFinite(parsed) && parsed >= 0) {
      return Math.max(parsed, item.minClientBuild ?? 0);
    }
  }
  return item.minClientBuild ?? 0;
}

export function getRetiredFromBuildForFrame(
  item: FrameCatalogItem,
  env?: { RETIRED_FRAMES_BUILD?: string }
): number | undefined {
  if (
    item.retiredFromBuild === DEFAULT_RETIRED_FRAMES_BUILD &&
    env?.RETIRED_FRAMES_BUILD
  ) {
    const parsed = parseInt(env.RETIRED_FRAMES_BUILD, 10);
    if (Number.isFinite(parsed) && parsed >= 0) return parsed;
  }
  return item.retiredFromBuild;
}

export function isFrameRetiredForBuild(
  item: FrameCatalogItem,
  clientBuild: number,
  env?: { RETIRED_FRAMES_BUILD?: string }
): boolean {
  const retiredBuild = getRetiredFromBuildForFrame(item, env);
  if (retiredBuild === undefined) return false;
  return clientBuild >= retiredBuild;
}
