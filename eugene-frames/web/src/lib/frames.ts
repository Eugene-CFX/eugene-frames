const icons = import.meta.glob('../assets/frames/*.webp', { eager: true, import: 'default' }) as Record<string, string>;

export function frameIcon(key: string): string | undefined {
  return icons[`../assets/frames/${key}.webp`];
}

export function sizeLabel(key: string): string {
  const match = /(\d+)x(\d+)$/.exec(key);
  return match ? `${match[1]} × ${match[2]}` : key;
}
