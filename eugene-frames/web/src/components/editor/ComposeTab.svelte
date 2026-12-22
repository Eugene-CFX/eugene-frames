<script lang="ts">
  import Icon from '../controls/Icon.svelte';
  import Slider from '../controls/Slider.svelte';
  import Segmented from '../controls/Segmented.svelte';
  import { t } from '../../lib/i18n.svelte';
  import { filterLooks } from '../../lib/composition';
  import type { Transform } from '../../lib/types';

  let {
    transform = $bindable(),
    url,
    filters,
    oncommit,
  }: {
    transform: Transform;
    url: string;
    filters: string[];
    oncommit: () => void;
  } = $props();

  function setFit(fit: 'cover' | 'contain'): void {
    transform.fit = fit;
    oncommit();
  }

  function setFilter(filter: string | undefined): void {
    transform.filter = filter;
    oncommit();
  }

  function reset(): void {
    transform.ox = 0;
    transform.oy = 0;
    transform.scale = 1;
    transform.rot = 0;
    transform.fit = 'cover';
    oncommit();
  }
</script>

<div class="row">
  <Segmented
    options={[
      { value: 'cover', label: t('editor.fill') },
      { value: 'contain', label: t('editor.fit') },
    ]}
    value={transform.fit}
    onselect={setFit}
  />
  <button class="button" type="button" onclick={reset}>
    <Icon name="arrow-rotate-left" size="0.875rem" />
    {t('editor.reset')}
  </button>
</div>

<Slider
  label={t('editor.scale')}
  value={transform.scale}
  min={0.1}
  max={5}
  display={`${Math.round(transform.scale * 100)}%`}
  oninput={(value) => (transform.scale = value)}
  onchange={oncommit}
/>

<Slider
  label={t('editor.rotation')}
  value={transform.rot}
  min={-180}
  max={180}
  step={1}
  display={`${Math.round(transform.rot)}°`}
  oninput={(value) => (transform.rot = value)}
  onchange={oncommit}
/>

<div class="label filters-label">{t('editor.filter')}</div>
<div class="filters">
  <button class={['filter', { active: !transform.filter }]} type="button" onclick={() => setFilter(undefined)}>
    <img src={url} alt="" />
    <span>{t('filter.none')}</span>
  </button>
  {#each filters as filter (filter)}
    <button class={['filter', { active: transform.filter === filter }]} type="button" onclick={() => setFilter(filter)}>
      <img src={url} alt="" style:filter={filterLooks[filter]?.css} />
      <span>{t(`filter.${filter}`)}</span>
    </button>
  {/each}
</div>

<style>
  .row {
    display: flex;
    gap: 0.5rem;
  }

  .row :global(.segmented) {
    flex: 1;
  }

  .filters-label {
    margin-bottom: -0.25rem;
  }

  .filters {
    display: grid;
    grid-template-columns: repeat(5, 1fr);
    gap: 0.5rem;
  }

  .filter {
    display: flex;
    flex-direction: column;
    gap: 0.375rem;
    color: var(--muted);
    font-size: 0.75rem;
  }

  .filter img {
    width: 100%;
    aspect-ratio: 1;
    object-fit: cover;
    border-radius: var(--radius-small);
    outline: 0.125rem solid transparent;
    outline-offset: -0.125rem;
    transition: outline-color 120ms ease;
  }

  .filter:hover {
    color: var(--text);
  }

  .filter.active {
    color: var(--text);
  }

  .filter.active img {
    outline-color: var(--accent);
  }
</style>
