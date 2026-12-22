<script lang="ts">
  import Segmented from '../controls/Segmented.svelte';
  import { t } from '../../lib/i18n.svelte';
  import type { EditorData, Glow } from '../../lib/types';

  let {
    style = $bindable(),
    colors,
  }: {
    style: { color: string; glow: Glow };
    colors: NonNullable<EditorData['colors']>;
  } = $props();

  let glowOptions = $derived(
    (['off', 'on', 'pulse', 'rainbow'] as Glow[]).map((value) => ({ value, label: t(`glow.${value}`) })),
  );
</script>

<div class="label">{t('editor.frame_color')}</div>
<div class="swatches">
  {#each colors.presets as preset (preset)}
    <button class={['swatch', { active: style.color === preset }]} type="button" style:background={preset} aria-label={preset} onclick={() => (style.color = preset)}></button>
  {/each}
</div>

{#if colors.allowCustom}
  <div class="custom">
    <input class="picker" type="color" bind:value={style.color} />
    <input class="field hex" type="text" maxlength="7" spellcheck="false" bind:value={style.color} />
  </div>
{/if}

{#if colors.allowGlow}
  <div class="label">{t('editor.glow')}</div>
  <Segmented options={glowOptions} value={style.glow} onselect={(glow) => (style.glow = glow)} />
{/if}

<style>
  .swatches {
    display: grid;
    grid-template-columns: repeat(7, 1fr);
    gap: 0.5rem;
  }

  .swatch {
    aspect-ratio: 1;
    border-radius: var(--radius-small);
    border: 0.0625rem solid rgba(255, 255, 255, 0.14);
    outline: 0.125rem solid transparent;
    outline-offset: 0.1875rem;
  }

  .swatch.active {
    outline-color: var(--text);
  }

  .custom {
    display: flex;
    gap: 0.5rem;
  }

  .picker {
    width: 2.25rem;
    height: 2.25rem;
    padding: 0;
    border: none;
    background: none;
    cursor: pointer;
  }

  .picker::-webkit-color-swatch-wrapper {
    padding: 0;
  }

  .picker::-webkit-color-swatch {
    border: none;
    border-radius: var(--radius-small);
  }

  .hex {
    width: 7rem;
  }
</style>
