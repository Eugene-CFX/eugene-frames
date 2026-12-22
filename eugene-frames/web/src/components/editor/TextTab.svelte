<script lang="ts">
  import Icon from '../controls/Icon.svelte';
  import Slider from '../controls/Slider.svelte';
  import Segmented from '../controls/Segmented.svelte';
  import { t } from '../../lib/i18n.svelte';
  import { fontFamilies } from '../../lib/composition';
  import type { Align, TextLayer, Transform } from '../../lib/types';

  let {
    transform = $bindable(),
    selected = $bindable(),
    maxLayers,
    textLength,
    signature,
    place,
    oncommit,
  }: {
    transform: Transform;
    selected: number | null;
    maxLayers: number;
    textLength: number;
    signature: string;
    place: string;
    oncommit: () => void;
  } = $props();

  const fonts = ['plain', 'serif', 'script', 'marker', 'type', 'hand'];
  const swatches = ['#ffffff', '#111111', '#e2ad55', '#e5534b', '#ff7ab6', '#4c8dff', '#30d158'];

  let layers = $derived(transform.layers ?? []);
  let full = $derived(layers.length >= maxLayers);
  let current = $derived(selected !== null && layers[selected]?.k === 'text' ? (layers[selected] as TextLayer) : null);
  let textIndexes = $derived(layers.flatMap((layer, index) => (layer.k === 'text' ? [index] : [])));

  function add(overrides: Partial<TextLayer>): void {
    if (full) {
      return;
    }
    const layer: TextLayer = {
      k: 'text',
      text: t('editor.default_text'),
      x: 0,
      y: 0.6,
      size: 8,
      rot: 0,
      font: 'plain',
      color: '#ffffff',
      align: 'center',
      shadow: true,
      ...overrides,
    };
    transform.layers = [...layers, layer];
    selected = transform.layers.length - 1;
    oncommit();
  }

  function today(): string {
    return new Date().toLocaleDateString(undefined, { day: 'numeric', month: 'long', year: 'numeric' });
  }

  function update(changes: Partial<TextLayer>, commit = true): void {
    if (selected === null || !current) {
      return;
    }
    const index = selected;
    transform.layers = layers.map((layer, position) => (position === index ? { ...layer, ...changes } as TextLayer : layer));
    if (commit) {
      oncommit();
    }
  }

  function remove(): void {
    if (selected === null) {
      return;
    }
    const index = selected;
    transform.layers = layers.filter((_, position) => position !== index);
    selected = null;
    oncommit();
  }
</script>

<div class="adders">
  <button class="button" type="button" disabled={full} onclick={() => add({})}>
    <Icon name="plus" size="0.8125rem" />
    {t('editor.add_text')}
  </button>
  {#if signature}
    <button class="button" type="button" disabled={full} onclick={() => add({ text: signature, font: 'script', size: 6, x: 0.9, y: 0.82, align: 'right' })}>
      {t('editor.signature')}
    </button>
  {/if}
  <button class="button" type="button" disabled={full} onclick={() => add({ text: today(), size: 4.5, x: -0.9, y: 0.86, align: 'left' })}>
    {t('editor.date')}
  </button>
  {#if place}
    <button class="button" type="button" disabled={full} onclick={() => add({ text: place, size: 4.5, x: 0, y: -0.86 })}>
      {t('editor.place')}
    </button>
  {/if}
</div>

{#if textIndexes.length > 0}
  <div class="chips">
    {#each textIndexes as index (index)}
      <button class={['chip', { active: selected === index }]} type="button" onclick={() => (selected = index)}>
        {(layers[index] as TextLayer).text || '…'}
      </button>
    {/each}
  </div>
{/if}

{#if current}
  <div class="editor">
    <div class="text-row">
      <textarea
        class="field area"
        rows="2"
        maxlength={textLength}
        value={current.text}
        oninput={(event) => update({ text: (event.currentTarget as HTMLTextAreaElement).value }, false)}
        onchange={oncommit}
        spellcheck="false"
      ></textarea>
      <button class="icon-button remove" type="button" title={t('editor.delete_layer')} onclick={remove}>
        <Icon name="trash" size="0.875rem" />
      </button>
    </div>

    <div class="fonts">
      {#each fonts as font (font)}
        <button class={['font', { active: current.font === font }]} type="button" style:font-family={fontFamilies[font]} onclick={() => update({ font })}>
          {t(`font.${font}`)}
        </button>
      {/each}
    </div>

    <div class="pair">
      <Segmented
        options={[
          { value: 'left', icon: 'align-left', title: t('editor.align_left') },
          { value: 'center', icon: 'align-center', title: t('editor.align_center') },
          { value: 'right', icon: 'align-right', title: t('editor.align_right') },
        ]}
        value={current.align}
        onselect={(align: Align) => update({ align })}
      />
      <Segmented
        options={[
          { value: 'on', label: t('editor.shadow') },
          { value: 'off', label: t('editor.no_shadow') },
        ]}
        value={current.shadow ? 'on' : 'off'}
        onselect={(value) => update({ shadow: value === 'on' })}
      />
    </div>

    <div class="colors">
      {#each swatches as swatch (swatch)}
        <button class={['swatch', { active: current.color === swatch }]} type="button" style:background={swatch} aria-label={swatch} onclick={() => update({ color: swatch })}></button>
      {/each}
      <input class="picker" type="color" value={current.color} oninput={(event) => update({ color: (event.currentTarget as HTMLInputElement).value }, false)} onchange={oncommit} />
    </div>

    <Slider
      label={t('editor.size')}
      value={current.size}
      min={1}
      max={40}
      step={0.5}
      display={current.size.toFixed(1)}
      oninput={(size) => update({ size }, false)}
      onchange={oncommit}
    />
    <Slider
      label={t('editor.rotation')}
      value={current.rot}
      min={-180}
      max={180}
      step={1}
      display={`${Math.round(current.rot)}°`}
      oninput={(rot) => update({ rot }, false)}
      onchange={oncommit}
    />
  </div>
{/if}

<style>
  .adders {
    display: flex;
    flex-wrap: wrap;
    gap: 0.5rem;
  }

  .chips {
    display: flex;
    flex-wrap: wrap;
    gap: 0.375rem;
  }

  .chip {
    max-width: 100%;
    height: 1.875rem;
    padding: 0 0.75rem;
    border-radius: 0.1875rem;
    background: var(--raised);
    color: var(--muted);
    font-size: 0.8125rem;
    font-weight: 650;
    overflow: hidden;
    text-overflow: ellipsis;
    white-space: nowrap;
  }

  .chip:hover {
    color: var(--text);
  }

  .chip.active {
    background: #fff;
    color: #0b0c0c;
  }

  .editor {
    display: flex;
    flex-direction: column;
    gap: 1rem;
  }

  .text-row {
    display: flex;
    gap: 0.5rem;
    align-items: flex-start;
  }

  .area {
    height: auto;
    padding: 0.5rem 0.75rem;
    resize: none;
  }

  .remove {
    width: 2.25rem;
    height: 2.25rem;
  }

  .remove:hover {
    color: var(--danger) !important;
  }

  .fonts {
    display: grid;
    grid-template-columns: repeat(3, 1fr);
    gap: 0.375rem;
  }

  .font {
    height: 2.25rem;
    border-radius: var(--radius-small);
    background: var(--raised);
    color: var(--muted);
    font-size: 1rem;
  }

  .font:hover {
    color: var(--text);
  }

  .font.active {
    color: var(--text);
    background: var(--accent-soft);
    box-shadow: inset 0 0 0 0.0625rem var(--accent);
  }

  .pair {
    display: grid;
    grid-template-columns: 1fr 1fr;
    gap: 0.5rem;
  }

  .colors {
    display: flex;
    align-items: center;
    gap: 0.5rem;
  }

  .swatch {
    width: 1.75rem;
    height: 1.75rem;
    border-radius: 50%;
    border: 0.0625rem solid rgba(255, 255, 255, 0.14);
    outline: 0.125rem solid transparent;
    outline-offset: 0.125rem;
  }

  .swatch.active {
    outline-color: var(--text);
  }

  .picker {
    width: 1.75rem;
    height: 1.75rem;
    padding: 0.1875rem;
    border: none;
    border-radius: 50%;
    background: conic-gradient(#ff4d4d, #ffd84d, #4dff88, #4dd8ff, #6a4dff, #ff4dd8, #ff4d4d);
    cursor: pointer;
  }

  .picker::-webkit-color-swatch-wrapper {
    padding: 0;
  }

  .picker::-webkit-color-swatch {
    border: 0.125rem solid #0b0c0c;
    border-radius: 50%;
  }
</style>
