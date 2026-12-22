export type Align = 'left' | 'center' | 'right';
export type Glow = 'off' | 'on' | 'pulse' | 'rainbow';

export type TextLayer = {
  k: 'text';
  text: string;
  x: number;
  y: number;
  size: number;
  rot: number;
  font: string;
  color: string;
  align: Align;
  shadow: boolean;
};

export type ImageLayer = {
  k: 'img';
  url: string;
  x: number;
  y: number;
  w: number;
  rot: number;
  opacity: number;
};

export type Layer = TextLayer | ImageLayer;

export type Transform = {
  ox: number;
  oy: number;
  scale: number;
  rot: number;
  fit: 'cover' | 'contain';
  filter?: string;
  layers?: Layer[];
};

export type GalleryItem = {
  id: number;
  url: string;
  createdAt?: string;
};

export type GalleryPage = {
  items: GalleryItem[];
  total: number;
  page: number;
  perPage: number;
  cap: number;
};

export type EditorData = {
  frameId: number;
  kind: string;
  style: string;
  aspect: number;
  url?: string;
  transform?: Transform;
  color?: string;
  glow?: string;
  gallery: GalleryPage;
  isAdmin: boolean;
  colors?: {
    presets: string[];
    allowCustom: boolean;
    allowGlow: boolean;
    default: string;
  };
  features: { text: boolean; stickers: boolean };
  limits: { max: number; maxImage: number; textLength: number };
  filters: string[];
  signature: string;
  place: string;
};

export type ShopItem = {
  key: string;
  price: number;
};

export type ShopData = {
  shop: number;
  name: string;
  items: ShopItem[];
  methods: { cash: boolean; card: boolean };
  maxItems: number;
  cooldown: number;
  wait: number;
  balance: { cash: number; card: number };
  selected: string;
};

export type AdminStats = {
  total: number;
  withPhotos: number;
  owners: number;
  buckets: number;
};

export type AdminData = {
  stats: AdminStats;
  perPage: number;
  kinds: string[];
};

export type AdminRow = {
  id: number;
  owner: string;
  ownerName?: string;
  kind: string;
  model: string;
  bucket: number;
  x: number;
  y: number;
  z: number;
  photo?: string;
  carried: boolean;
  createdAt: string;
  updatedAt: string;
};

export type AdminPage = {
  rows: AdminRow[];
  total: number;
  page: number;
  perPage: number;
  stats: AdminStats;
};

export type LegendData = {
  title: string;
  keys: { key: string; label: string }[];
} | null;

export function defaultTransform(): Transform {
  return { ox: 0, oy: 0, scale: 1, rot: 0, fit: 'cover' };
}

export function kindLabel(kind: string, styleName: (style: string) => string): string {
  const match = /^(?:([a-z]+)_)?(\d+)x(\d+)$/.exec(kind);
  if (!match) {
    return kind;
  }
  const [, style = 'canvas', width, height] = match;
  return `${styleName(style)} ${width} × ${height}`;
}

export function kindStyle(kind: string): string {
  const match = /^([a-z]+)_\d+x\d+$/.exec(kind);
  return match ? match[1] : 'canvas';
}
