<script lang="ts">
  import { onMount, untrack } from 'svelte';
  import { fly, fade } from 'svelte/transition';
  import { cubicOut } from 'svelte/easing';
  import Icon from '../controls/Icon.svelte';
  import { call, send } from '../../lib/nui';
  import { t } from '../../lib/i18n.svelte';
  import { kindLabel, type AdminData, type AdminPage, type AdminRow, type AdminStats } from '../../lib/types';

  type Column = 'id' | 'kind' | 'bucket' | 'createdAt';

  let { data, onclose }: { data: AdminData; onclose: () => void } = $props();

  let stats = $state<AdminStats>(untrack(() => data.stats));
  let rows = $state<AdminRow[]>([]);
  let total = $state(0);
  let page = $state(1);
  let owner = $state('');
  let kind = $state('');
  let bucket = $state('');
  let photo = $state<'all' | 'with' | 'without'>('all');
  let column = $state<Column>('id');
  let direction = $state<'asc' | 'desc'>('desc');
  let armed = $state<string | null>(null);
  let notice = $state<{ text: string; error: boolean } | null>(null);
  let loading = $state(false);
  let searchTimer: ReturnType<typeof setTimeout> | undefined;

  let pages = $derived(Math.max(1, Math.ceil(total / data.perPage)));

  function styleName(style: string): string {
    return t(`style.${style}`);
  }

  async function load(): Promise<void> {
    loading = true;
    const filters: Record<string, unknown> = {};
    if (owner.trim()) filters.owner = owner.trim();
    if (kind) filters.kind = kind;
    if (bucket.trim() !== '' && !Number.isNaN(Number(bucket))) filters.bucket = Number(bucket);
    if (photo !== 'all') filters.hasPhoto = photo === 'with';

    const result = await call<AdminPage>('admin:list', { page, filters, sort: { column, direction } });
    loading = false;

    if (!result.ok || !result.data) {
      notice = { text: result.message ?? t('admin.load_failed'), error: true };
      return;
    }

    rows = result.data.rows;
    total = result.data.total;
    stats = result.data.stats;
  }

  function refilter(): void {
    page = 1;
    clearTimeout(searchTimer);
    searchTimer = setTimeout(load, 250);
  }

  function sortBy(next: Column): void {
    if (column === next) {
      direction = direction === 'asc' ? 'desc' : 'asc';
    } else {
      column = next;
      direction = 'asc';
    }
    void load();
  }

  function go(next: number): void {
    page = next;
    void load();
  }

  async function act(action: 'wipe' | 'delete', row: AdminRow): Promise<void> {
    const key = `${action}:${row.id}`;
    if (armed !== key) {
      armed = key;
      return;
    }

    armed = null;
    const result = await call(`admin:${action}`, { id: row.id });
    notice = result.ok
      ? { text: t(action === 'wipe' ? 'admin.wiped' : 'admin.deleted', row.id), error: false }
      : { text: result.message ?? t('admin.action_failed'), error: true };
    await load();
  }

  async function teleport(row: AdminRow): Promise<void> {
    const result = await call('admin:teleport', { id: row.id });
    if (result.ok) {
      onclose();
    } else {
      notice = { text: result.message ?? t('admin.action_failed'), error: true };
    }
  }

  function copy(text: string): void {
    const area = document.createElement('textarea');
    area.value = text;
    document.body.appendChild(area);
    area.select();
    document.execCommand('copy');
    area.remove();
    notice = { text: t('admin.copied'), error: false };
  }

  function close(): void {
    send('admin:close');
    onclose();
  }

  function handleKey(event: KeyboardEvent): void {
    if (event.key === 'Escape') {
      close();
    }
  }

  onMount(() => {
    void load();
    window.addEventListener('keydown', handleKey);
    return () => window.removeEventListener('keydown', handleKey);
  });
</script>

{#snippet sortHeader(label: string, key: Column)}
  <button class={['sort', { active: column === key }]} type="button" onclick={() => sortBy(key)}>
    {label}
    {#if column === key}
      {#if direction === 'asc'}<Icon name="arrow-up" size="0.6875rem" />{:else}<Icon name="arrow-down" size="0.6875rem" />{/if}
    {/if}
  </button>
{/snippet}

<div class="shade" in:fade|global={{ duration: 180 }}></div>

<section class="admin panel" in:fly|global={{ y: 18, duration: 260, easing: cubicOut }}>
  <header>
    <div class="title">
      <h1 class="display">{t('admin.title')}</h1>
      <div class="stats">
        <span><b>{stats.total}</b> {t('admin.frames')}</span>
        <span><b>{stats.withPhotos}</b> {t('admin.with_photos')}</span>
        <span><b>{stats.owners}</b> {t('admin.owners')}</span>
        <span><b>{stats.buckets}</b> {t('admin.buckets')}</span>
      </div>
    </div>
    <button class="close-block" type="button" onclick={close}>
      <b>{t('common.close')}</b>
      <span class="cap">ESC</span>
    </button>
  </header>

  <div class="filters">
    <label class="search">
      <Icon name="magnifying-glass" size="0.875rem" />
      <input class="field" type="text" placeholder={t('admin.search')} bind:value={owner} oninput={refilter} spellcheck="false" />
    </label>
    <select class="field" bind:value={kind} onchange={refilter}>
      <option value="">{t('admin.all_kinds')}</option>
      {#each data.kinds as entry (entry)}
        <option value={entry}>{kindLabel(entry, styleName)}</option>
      {/each}
    </select>
    <input class="field bucket" type="text" inputmode="numeric" placeholder={t('admin.bucket')} bind:value={bucket} oninput={refilter} />
    <select class="field" bind:value={photo} onchange={refilter}>
      <option value="all">{t('admin.any_photo')}</option>
      <option value="with">{t('admin.has_photo')}</option>
      <option value="without">{t('admin.no_photo')}</option>
    </select>
  </div>

  <div class="table">
    <div class="row head">
      {@render sortHeader(t('admin.id'), 'id')}
      <span></span>
      {@render sortHeader(t('admin.kind'), 'kind')}
      <span>{t('admin.owner')}</span>
      {@render sortHeader(t('admin.bucket'), 'bucket')}
      <span>{t('admin.coords')}</span>
      {@render sortHeader(t('admin.placed'), 'createdAt')}
      <span></span>
    </div>

    <div class={['rows', { loading }]}>
      {#if rows.length === 0 && !loading}
        <p class="muted empty">{t('admin.empty')}</p>
      {/if}
      {#each rows as row (row.id)}
        <div class="row">
          <span class="id">#{row.id}</span>
          <span class="thumb">
            {#if row.photo}<img src={row.photo} alt="" loading="lazy" />{/if}
          </span>
          <span>{kindLabel(row.kind, styleName)}{#if row.carried}<span class="muted carried">{t('admin.carried')}</span>{/if}</span>
          <span class="owner">
            <span>{row.ownerName ?? t('admin.offline')}</span>
            <button class="owner-id" type="button" title={t('admin.copy')} onclick={() => copy(row.owner)}>{row.owner}</button>
          </span>
          <span>{row.bucket}</span>
          <button class="coords" type="button" title={t('admin.copy')} onclick={() => copy(`vec3(${row.x.toFixed(2)}, ${row.y.toFixed(2)}, ${row.z.toFixed(2)})`)}>
            {row.x.toFixed(1)}, {row.y.toFixed(1)}, {row.z.toFixed(1)}
            <Icon name="copy" size="0.6875rem" />
          </button>
          <span class="muted">{row.createdAt}</span>
          <span class="actions">
            <button class="icon-button action" type="button" title={t('admin.teleport')} disabled={row.carried} onclick={() => teleport(row)}>
              <Icon name="location-dot" size="0.875rem" />
            </button>
            <button
              class={['icon-button', 'action', { armed: armed === `wipe:${row.id}` }]}
              type="button"
              title={armed === `wipe:${row.id}` ? t('common.confirm') : t('admin.wipe')}
              disabled={!row.photo}
              onclick={() => act('wipe', row)}
              onmouseleave={() => armed === `wipe:${row.id}` && (armed = null)}
            >
              <Icon name="eraser" size="0.875rem" />
            </button>
            <button
              class={['icon-button', 'action', { armed: armed === `delete:${row.id}` }]}
              type="button"
              title={armed === `delete:${row.id}` ? t('common.confirm') : t('admin.delete')}
              onclick={() => act('delete', row)}
              onmouseleave={() => armed === `delete:${row.id}` && (armed = null)}
            >
              <Icon name="trash" size="0.875rem" />
            </button>
          </span>
        </div>
      {/each}
    </div>
  </div>

  <footer>
    <span class={['notice', { error: notice?.error }]}>{notice?.text ?? ''}</span>
    <span class="muted">{total} {t('admin.results')}</span>
    <div class="pager">
      <button class="icon-button" type="button" disabled={page <= 1} onclick={() => go(page - 1)}><Icon name="chevron-left" size="0.875rem" /></button>
      <span>{page} / {pages}</span>
      <button class="icon-button" type="button" disabled={page >= pages} onclick={() => go(page + 1)}><Icon name="chevron-right" size="0.875rem" /></button>
    </div>
  </footer>
</section>

<style>
  .admin {
    position: absolute;
    top: 50%;
    left: 50%;
    width: 76rem;
    height: 46rem;
    transform: translate(-50%, -50%);
    display: flex;
    flex-direction: column;
    overflow: hidden;
  }

  .shade {
    position: absolute;
    inset: 0;
    background: rgba(0, 0, 0, 0.55);
  }

  header {
    display: flex;
    align-items: center;
    justify-content: space-between;
    padding: 1.375rem 1.5rem 1.25rem;
  }

  .title {
    display: flex;
    align-items: center;
    gap: 1.25rem;
  }

  h1 {
    font-size: 1.5rem;
  }

  .stats {
    display: flex;
    gap: 0.375rem;
  }

  .stats span {
    padding: 0.25rem 0.625rem;
    border-radius: 0.1875rem;
    background: var(--raised);
    color: var(--muted);
    font-size: 0.8125rem;
    font-weight: 600;
  }

  .stats b {
    color: var(--text);
    font-weight: 750;
    font-variant-numeric: tabular-nums;
  }

  .stats span:first-child {
    background: var(--accent-soft);
  }

  .stats span:first-child b {
    color: var(--accent);
  }

  .filters {
    display: grid;
    grid-template-columns: 1fr 14rem 8rem 11rem;
    gap: 0.5rem;
    padding: 0 1.5rem 1rem;
  }

  .search {
    position: relative;
    display: flex;
    align-items: center;
    color: var(--faint);
  }

  .search :global(svg) {
    position: absolute;
    left: 0.75rem;
  }

  .search .field {
    padding-left: 2.25rem;
  }

  select.field {
    cursor: pointer;
  }

  select option {
    background: var(--raised);
  }

  .table {
    flex: 1;
    min-height: 0;
    display: flex;
    flex-direction: column;
    border-top: 0.0625rem solid var(--line);
  }

  .row {
    display: grid;
    grid-template-columns: 4.5rem 2.75rem 12rem 1fr 4.5rem 12rem 10rem 7rem;
    align-items: center;
    gap: 0.75rem;
    min-height: 3.25rem;
    padding: 0 1.5rem;
  }

  .row.head {
    min-height: 2.5rem;
    color: var(--muted);
    font-size: 0.8125rem;
    font-weight: 650;
    background: var(--sunk);
    border-bottom: 0.0625rem solid var(--line);
  }

  .rows {
    flex: 1;
    overflow-y: auto;
    transition: opacity 120ms ease;
  }

  .rows.loading {
    opacity: 0.6;
  }

  .rows .row:hover {
    background: var(--raised);
  }

  .sort {
    display: inline-flex;
    align-items: center;
    gap: 0.25rem;
    color: inherit;
    font-size: inherit;
    justify-self: start;
  }

  .sort:hover,
  .sort.active {
    color: var(--text);
  }

  .id {
    font-variant-numeric: tabular-nums;
    color: var(--muted);
  }

  .thumb {
    width: 2.25rem;
    height: 2.25rem;
    border-radius: 0.25rem;
    overflow: hidden;
    background: var(--raised);
  }

  .thumb img {
    width: 100%;
    height: 100%;
    object-fit: cover;
  }

  .carried {
    margin-left: 0.5rem;
  }

  .owner {
    display: flex;
    flex-direction: column;
    min-width: 0;
  }

  .owner-id {
    text-align: left;
    color: var(--faint);
    font-size: 0.75rem;
    overflow: hidden;
    text-overflow: ellipsis;
    white-space: nowrap;
  }

  .owner-id:hover {
    color: var(--muted);
  }

  .coords {
    display: inline-flex;
    align-items: center;
    gap: 0.375rem;
    justify-self: start;
    font-variant-numeric: tabular-nums;
    color: var(--muted);
  }

  .coords:hover {
    color: var(--text);
  }

  .actions {
    display: flex;
    justify-content: flex-end;
    gap: 0.25rem;
  }

  .action {
    width: 2rem;
    height: 2rem;
  }

  .action:not(:disabled):hover {
    background: var(--hover);
  }

  .action.armed {
    color: var(--danger);
    background: rgba(239, 91, 79, 0.14);
  }

  .empty {
    padding: 3rem 0;
    text-align: center;
  }

  footer {
    display: flex;
    align-items: center;
    gap: 1.25rem;
    padding: 0.875rem 1.5rem;
    border-top: 0.0625rem solid var(--line);
  }

  .notice {
    flex: 1;
    color: var(--muted);
    font-size: 0.8125rem;
  }

  .notice.error {
    color: var(--danger);
  }

  .pager {
    display: flex;
    align-items: center;
    gap: 0.5rem;
    font-variant-numeric: tabular-nums;
  }

  .pager .icon-button {
    width: 1.75rem;
    height: 1.75rem;
  }
</style>
