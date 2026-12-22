<script lang="ts">
  import Icon from '../controls/Icon.svelte';
  import { t } from '../../lib/i18n.svelte';
  import type { GalleryPage } from '../../lib/types';

  let {
    url,
    gallery,
    busy,
    onset,
    onclear,
    onpage,
    ondelete,
  }: {
    url?: string;
    gallery: GalleryPage;
    busy: boolean;
    onset: (url: string) => void;
    onclear: () => void;
    onpage: (page: number) => void;
    ondelete: (id: number) => void;
  } = $props();

  let link = $state('');
  let confirmDelete = $state<number | null>(null);
  let confirmClear = $state(false);
  let pages = $derived(Math.max(1, Math.ceil(gallery.total / gallery.perPage)));

  function submit(event: SubmitEvent): void {
    event.preventDefault();
    const value = link.trim();
    if (value) {
      onset(value);
      link = '';
    }
  }

  function remove(id: number): void {
    if (confirmDelete === id) {
      confirmDelete = null;
      ondelete(id);
    } else {
      confirmDelete = id;
    }
  }

  function clear(): void {
    if (confirmClear) {
      confirmClear = false;
      onclear();
    } else {
      confirmClear = true;
    }
  }
</script>

<form class="link" onsubmit={submit}>
  <input class="field" type="text" placeholder={t('editor.link_placeholder')} bind:value={link} maxlength="512" spellcheck="false" />
  <button class="button primary" type="submit" disabled={busy || !link.trim()}>{t('editor.set_photo')}</button>
</form>

{#if url}
  <div class="current">
    <img src={url} alt="" />
    <span class="current-url">{url}</span>
    <button class="button danger" type="button" disabled={busy} onclick={clear} onmouseleave={() => (confirmClear = false)}>
      {confirmClear ? t('common.confirm') : t('editor.take_down')}
    </button>
  </div>
{/if}

<div class="section-head">
  <span>{t('editor.collection')}</span>
  <span class="muted">{gallery.total} / {gallery.cap}</span>
</div>

{#if gallery.items.length === 0}
  <p class="muted empty">{t('editor.collection_empty')}</p>
{:else}
  <div class="grid">
    {#each gallery.items as item (item.id)}
      <div class={['tile', { current: item.url === url }]}>
        <button class="thumb" type="button" disabled={busy || item.url === url} onclick={() => onset(item.url)} title={item.url}>
          <img src={item.url} alt="" loading="lazy" />
        </button>
        <button
          class={['delete', { armed: confirmDelete === item.id }]}
          type="button"
          title={t('editor.remove_from_collection')}
          onclick={() => remove(item.id)}
          onmouseleave={() => confirmDelete === item.id && (confirmDelete = null)}
        >
          <Icon name="trash" size="0.75rem" />
        </button>
      </div>
    {/each}
  </div>

  {#if pages > 1}
    <div class="pager">
      <button class="icon-button" type="button" disabled={gallery.page <= 1} onclick={() => onpage(gallery.page - 1)}>
        <Icon name="chevron-left" size="0.875rem" />
      </button>
      <span class="muted">{gallery.page} / {pages}</span>
      <button class="icon-button" type="button" disabled={gallery.page >= pages} onclick={() => onpage(gallery.page + 1)}>
        <Icon name="chevron-right" size="0.875rem" />
      </button>
    </div>
  {/if}
{/if}

<style>
  .link {
    display: flex;
    gap: 0.5rem;
  }

  .current {
    display: flex;
    align-items: center;
    gap: 0.75rem;
    margin-top: 0.75rem;
    padding: 0.5rem;
    background: var(--raised);
    border-radius: var(--radius-small);
  }

  .current img {
    width: 2.75rem;
    height: 2.75rem;
    object-fit: cover;
    border-radius: 0.25rem;
  }

  .current-url {
    flex: 1;
    min-width: 0;
    overflow: hidden;
    text-overflow: ellipsis;
    white-space: nowrap;
    color: var(--muted);
    font-size: 0.8125rem;
  }

  .section-head {
    display: flex;
    justify-content: space-between;
    margin: 1.25rem 0 0.625rem;
    font-weight: 600;
  }

  .empty {
    padding: 1.5rem 0;
    text-align: center;
  }

  .grid {
    display: grid;
    grid-template-columns: repeat(4, 1fr);
    gap: 0.5rem;
  }

  .tile {
    position: relative;
    aspect-ratio: 1;
    border-radius: var(--radius-small);
    overflow: hidden;
    background: var(--raised);
  }

  .tile.current {
    outline: 0.125rem solid var(--accent);
    outline-offset: -0.125rem;
  }

  .thumb {
    width: 100%;
    height: 100%;
  }

  .thumb:disabled {
    opacity: 1;
  }

  .thumb img {
    width: 100%;
    height: 100%;
    object-fit: cover;
  }

  .delete {
    position: absolute;
    top: 0.25rem;
    right: 0.25rem;
    width: 1.5rem;
    height: 1.5rem;
    display: inline-flex;
    align-items: center;
    justify-content: center;
    border-radius: 0.25rem;
    background: rgba(12, 12, 13, 0.85);
    color: var(--muted);
    opacity: 0;
    transition: opacity 120ms ease, color 120ms ease;
  }

  .tile:hover .delete,
  .delete.armed {
    opacity: 1;
  }

  .delete:hover,
  .delete.armed {
    color: var(--danger);
  }

  .pager {
    display: flex;
    align-items: center;
    justify-content: center;
    gap: 0.75rem;
    margin-top: 0.75rem;
  }
</style>
