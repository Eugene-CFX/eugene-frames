<script lang="ts">
  import { icons, type IconName } from '../../lib/icons';

  let { name, size = '1rem' }: { name: IconName; size?: string } = $props();

  let icon = $derived(icons[name]);
</script>

<svg viewBox="0 0 {icon.width} 512" style:width={size} style:height={size} aria-hidden="true">
  <path d={icon.path} />
</svg>

<style>
  svg {
    flex-shrink: 0;
    fill: currentColor;
  }
</style>
