import type { Layer, Transform } from './types';

export const filterLooks: Record<string, { css: string; tone: string | null; vignette: boolean }> = {
  bw: { css: 'grayscale(1) contrast(1.06)', tone: null, vignette: false },
  sepia: { css: 'sepia(0.85) saturate(1.1) contrast(0.98)', tone: null, vignette: false },
  vintage: { css: 'sepia(0.38) saturate(0.8) contrast(0.92) brightness(1.06)', tone: 'rgba(255, 196, 120, 0.22)', vignette: true },
  warm: { css: 'saturate(1.18) brightness(1.03)', tone: 'rgba(255, 150, 60, 0.30)', vignette: false },
  cool: { css: 'saturate(1.08) brightness(1.02)', tone: 'rgba(60, 140, 255, 0.30)', vignette: false },
  noir: { css: 'grayscale(1) contrast(1.38) brightness(0.92)', tone: null, vignette: true },
  fade: { css: 'contrast(0.82) brightness(1.1) saturate(0.74)', tone: 'rgba(255, 255, 255, 0.10)', vignette: false },
  vivid: { css: 'saturate(1.5) contrast(1.12)', tone: null, vignette: false },
};

export const fontFamilies: Record<string, string> = {
  plain: '"Segoe UI", Arial, Helvetica, sans-serif',
  serif: 'Georgia, "Times New Roman", serif',
  script: '"Segoe Script", "Brush Script MT", "Lucida Handwriting", cursive',
  marker: 'Impact, "Arial Black", "Segoe UI Black", sans-serif',
  type: '"Courier New", Consolas, monospace',
  hand: '"Segoe Print", "Comic Sans MS", cursive',
};

export const fontWeights: Record<string, number> = {
  plain: 600,
  type: 700,
};

export const textShadow = '0 0 0.14em rgba(0,0,0,0.78), 0 0.05em 0.1em rgba(0,0,0,0.62)';

export function coverFactor(imageAspect: number, boxAspect: number): number {
  if (!imageAspect || !boxAspect) {
    return 1;
  }
  return Math.max(imageAspect / boxAspect, boxAspect / imageAspect);
}

export function clamp(value: number, min: number, max: number): number {
  return Math.min(max, Math.max(min, value));
}

export function photoTransform(transform: Transform, imageAspect: number, boxAspect: number): string {
  const scale = transform.scale * (transform.fit === 'contain' ? 1 : coverFactor(imageAspect, boxAspect));
  return `translate(-50%, -50%) translate(${transform.ox * 50}%, ${transform.oy * 50}%) rotate(${transform.rot}deg) scale(${scale})`;
}

export function textAnchor(layer: Layer): string {
  if (layer.k !== 'text' || layer.align === 'center') {
    return '-50%';
  }
  return layer.align === 'left' ? '0' : '-100%';
}

export function cloneTransform(transform: Transform): Transform {
  return JSON.parse(JSON.stringify(transform)) as Transform;
}
