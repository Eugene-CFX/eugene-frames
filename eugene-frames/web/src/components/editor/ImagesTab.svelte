<script lang="ts">
  import Icon from '../controls/Icon.svelte';
  import Slider from '../controls/Slider.svelte';
  import { t } from '../../lib/i18n.svelte';
  import type { ImageLayer, Transform } from '../../lib/types';

  let {
    transform = $bindable(),
    selected = $bindable(),
    maxLayers,
    maxImages,
    oncommit,
  }: {
    transform: Transform;
    selected: number | null;
    maxLayers: number;
    maxImages: number;
    oncommit: () => void;
  } = $props();

  let link = $state('');
  let problem = $state('');
  let layers = $derived(transform.layers ?? []);
  let imageIndexes = $derived(layers.flatMap((layer, index) => (layer.k === 'img' ? [index] : [])));
  let full = $derived(layers.length >= maxLayers || imageIndexes.length >= maxImages);
  let current = $derived(selected !== null && layers[selected]?.k === 'img' ? (layers[selected] as ImageLayer) : null);

  function add(event: SubmitEvent): void {
    event.preventDefault();
    const url = link.trim();
    if (!url || full) {
      return;
    }
    if (!url.toLowerCase().startsWith('https://')) {
      problem = t('editor.https_only');
      return;
    }

    problem = '';
    link = '';
    transform.layers = [...layers, { k: 'img', url, x: 0, y: 0, w: 0.3, rot: 0, opacity: 1 }];
    selected = transform.layers.length - 1;
    oncommit();
  }

  function update(changes: Partial<ImageLayer>, commit = true): void {
    if (selected === null || !current) {
      return;
    }
    const index = selected;
    transform.layers = layers.map((layer, position) => (position === index ? { ...layer, ...changes } as ImageLayer : layer));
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

<form class="link" onsubmit={add}>
  <input class="field" type="text" placeholder={t('editor.image_placeholder')} bind:value={link} maxlength="512" spellcheck="false" disabled={full} />
  <button class="button primary" type="submit" disabled={full || !link.trim()}>{t('editor.add_image')}</button>
</form>
{#if problem}
  <p class="error-text">{problem}</p>
{/if}

{#if imageIndexes.length > 0}
  <div class="thumbs">
    {#each imageIndexes as index (index)}
      <button class={['thumb', { active: selected === index }]} type="button" onclick={() => (selected = index)}>
        <img src={(layers[index] as ImageLayer).url} alt="" />
      </button>
    {/each}
    <span class="muted count">{imageIndexes.length} / {maxImages}</span>
  </div>
{/if}

{#if current}
  <div class="editor">
    <Slider
      label={t('editor.size')}
      value={current.w}
      min={0.03}
      max={2}
      display={`${Math.round(current.w * 100)}%`}
      oninput={(w) => update({ w }, false)}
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
    <Slider
      label={t('editor.opacity')}
      value={current.opacity}
      min={0.1}
      max={1}
      display={`${Math.round(current.opacity * 100)}%`}
      oninput={(opacity) => update({ opacity }, false)}
      onchange={oncommit}
    />
    <button class="button danger" type="button" onclick={remove}>
      <Icon name="trash" size="0.875rem" />
      {t('editor.delete_layer')}
    </button>
  </div>
{/if}

<style>
  .link {
    display: flex;
    gap: 0.5rem;
  }

  .thumbs {
    display: flex;
    align-items: center;
    gap: 0.5rem;
  }

  .thumb {
    width: 3rem;
    height: 3rem;
    border-radius: var(--radius-small);
    overflow: hidden;
    background: var(--raised);
    outline: 0.125rem solid transparent;
    outline-offset: -0.125rem;
  }

  .thumb.active {
    outline-color: var(--accent);
  }

  .thumb img {
    width: 100%;
    height: 100%;
    object-fit: contain;
  }

  .count {
    margin-left: auto;
    font-size: 0.8125rem;
  }

  .editor {
    display: flex;
    flex-direction: column;
    gap: 1rem;
  }

  .editor .button {
    align-self: flex-start;
  }
</style>
