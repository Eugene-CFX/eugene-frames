<script lang="ts">
  import { onMount, untrack } from 'svelte';
  import { fly, fade } from 'svelte/transition';
  import { cubicOut } from 'svelte/easing';
  import Icon from '../controls/Icon.svelte';
  import Composition from './Composition.svelte';
  import PhotoTab from './PhotoTab.svelte';
  import ComposeTab from './ComposeTab.svelte';
  import TextTab from './TextTab.svelte';
  import ImagesTab from './ImagesTab.svelte';
  import ColorTab from './ColorTab.svelte';
  import { call, send, throttle } from '../../lib/nui';
  import { t } from '../../lib/i18n.svelte';
  import { cloneTransform } from '../../lib/composition';
  import { defaultTransform, kindLabel, type EditorData, type GalleryPage, type Glow, type Transform } from '../../lib/types';

  type Tab = 'photo' | 'compose' | 'text' | 'images' | 'color';

  let { data, onclose }: { data: EditorData; onclose: () => void } = $props();

  const initial = untrack(() => ({
    url: data.url,
    transform: data.transform ?? defaultTransform(),
    style: { color: data.color ?? data.colors?.default ?? '#ecece8', glow: (data.glow ?? 'off') as Glow },
    gallery: data.gallery,
  }));

  let url = $state<string | undefined>(initial.url);
  let saved = $state<Transform>(cloneTransform(initial.transform));
  let working = $state<Transform>(cloneTransform(initial.transform));
  let savedStyle = $state({ ...initial.style });
  let style = $state({ ...initial.style });
  let gallery = $state<GalleryPage>(initial.gallery);
  let tab = $state<Tab>(initial.url ? 'compose' : 'photo');
  let selected = $state<number | null>(null);
  let busy = $state(false);
  let notice = $state<{ text: string; error: boolean } | null>(null);
  let past = $state<Transform[]>([]);
  let future = $state<Transform[]>([]);
  let committed = cloneTransform(initial.transform);
  let stageWidth = $state(0);
  let stageHeight = $state(0);

  let workingJson = $derived(JSON.stringify(working));
  let transformDirty = $derived(!!url && workingJson !== JSON.stringify(saved));
  let styleDirty = $derived(!!data.colors && (style.color !== savedStyle.color || style.glow !== savedStyle.glow));
  let dirty = $derived(transformDirty || styleDirty);
  let confirmClose = $state(false);
  let hints = $derived.by(() => {
    if (!url) {
      return [];
    }
    if (tab === 'compose') {
      return [
        { key: t('legend.drag'), label: t('legend.move') },
        { key: t('legend.scroll'), label: t('view.zoom') },
        { key: t('editor.hint_double'), label: t('editor.hint_center') },
      ];
    }
    if (tab === 'text' || tab === 'images') {
      return [
        { key: t('legend.drag'), label: t('legend.move') },
        { key: t('editor.key_delete'), label: t('editor.delete_layer') },
        { key: t('editor.key_undo'), label: t('editor.undo_short') },
      ];
    }
    return [];
  });

  $effect(() => {
    if (!dirty) {
      confirmClose = false;
    }
  });
  let layerMode = $derived(tab === 'text' || tab === 'images');
  let fitted = $derived.by(() => {
    const width = Math.min(stageWidth, stageHeight * data.aspect);
    return { width, height: width / data.aspect };
  });

  let tabs = $derived(
    [
      { id: 'photo' as Tab, enabled: true, visible: true },
      { id: 'compose' as Tab, enabled: !!url, visible: true },
      { id: 'text' as Tab, enabled: !!url, visible: data.features.text },
      { id: 'images' as Tab, enabled: !!url, visible: data.features.stickers },
      { id: 'color' as Tab, enabled: true, visible: !!data.colors },
    ].filter((entry) => entry.visible),
  );

  const previewTransform = throttle((transform: Transform) => send('editor:preview', { transform }), 33);
  const previewStyle = throttle((color: string, glow: Glow) => send('editor:previewStyle', { color, glow }), 50);

  $effect(() => {
    if (url) {
      previewTransform(JSON.parse(workingJson) as Transform);
    }
  });

  $effect(() => {
    if (data.colors) {
      previewStyle(style.color, style.glow);
    }
  });

  function say(text: string, error = false): void {
    notice = { text, error };
  }

  function commit(): void {
    const snapshot = cloneTransform($state.snapshot(working) as Transform);
    if (JSON.stringify(snapshot) === JSON.stringify(committed)) {
      return;
    }
    past = [...past.slice(-49), committed];
    future = [];
    committed = snapshot;
  }

  function undo(): void {
    const previous = past.at(-1);
    if (!previous) {
      return;
    }
    past = past.slice(0, -1);
    future = [...future, committed];
    working = cloneTransform(previous);
    committed = cloneTransform(previous);
    selected = null;
  }

  function redo(): void {
    const next = future.at(-1);
    if (!next) {
      return;
    }
    future = future.slice(0, -1);
    past = [...past, committed];
    working = cloneTransform(next);
    committed = cloneTransform(next);
    selected = null;
  }

  function adoptTransform(transform: Transform | undefined): void {
    saved = cloneTransform(transform ?? defaultTransform());
    working = cloneTransform(saved);
    committed = cloneTransform(saved);
    past = [];
    future = [];
    selected = null;
  }

  export function photoUpdated(nextUrl: string | undefined, transform: Transform | undefined): void {
    url = nextUrl;
    adoptTransform(transform);
    if (!nextUrl && tab !== 'color') {
      tab = 'photo';
    }
  }

  export function styleUpdated(color: string | undefined, glow: string | undefined): void {
    savedStyle = { color: color ?? data.colors?.default ?? '#ecece8', glow: (glow ?? 'off') as Glow };
    style = { ...savedStyle };
  }

  async function refreshGallery(page: number): Promise<void> {
    const result = await call<GalleryPage>('gallery:list', { page });
    if (result.ok && result.data) {
      gallery = result.data;
    }
  }

  async function setPhoto(link: string): Promise<void> {
    busy = true;
    notice = null;
    const result = await call<{ url: string; transform: Transform }>('editor:setPhoto', { url: link });
    busy = false;

    if (!result.ok || !result.data) {
      say(result.message ?? t('editor.photo_failed'), true);
      return;
    }

    photoUpdated(result.data.url, result.data.transform);
    tab = 'compose';
    say(t('editor.photo_set'));
    void refreshGallery(1);
  }

  async function clearPhoto(): Promise<void> {
    busy = true;
    const result = await call('editor:clearPhoto');
    busy = false;

    if (!result.ok) {
      say(result.message ?? t('editor.clear_failed'), true);
      return;
    }

    photoUpdated(undefined, undefined);
    say(t('editor.photo_cleared'));
  }

  async function deleteFromGallery(id: number): Promise<void> {
    const result = await call<{ cleared: number }>('gallery:delete', { id });
    if (!result.ok) {
      say(result.message ?? t('editor.delete_failed'), true);
      return;
    }
    say(t('editor.collection_removed'));
    await refreshGallery(gallery.page);
  }

  async function save(): Promise<void> {
    busy = true;
    notice = null;

    if (transformDirty) {
      const result = await call<{ transform: Transform }>('editor:saveTransform', { transform: $state.snapshot(working) });
      if (!result.ok || !result.data) {
        busy = false;
        say(result.message ?? t('editor.save_failed'), true);
        return;
      }
      adoptTransform(result.data.transform);
    }

    if (styleDirty) {
      const result = await call<{ color?: string; glow?: string }>('editor:saveStyle', { color: style.color, glow: style.glow });
      if (!result.ok || !result.data) {
        busy = false;
        say(result.message ?? t('editor.save_failed'), true);
        return;
      }
      styleUpdated(result.data.color, result.data.glow);
    }

    busy = false;
    say(t('editor.saved'));
  }

  function revert(): void {
    working = cloneTransform(saved);
    committed = cloneTransform(saved);
    style = { ...savedStyle };
    selected = null;
    send('editor:revert');
  }

  function close(): void {
    send('editor:close');
    onclose();
  }

  function requestClose(): void {
    if (dirty && !confirmClose) {
      confirmClose = true;
      return;
    }
    close();
  }

  function discard(): void {
    revert();
    close();
  }

  function keepEditing(): void {
    confirmClose = false;
  }

  function isTyping(target: EventTarget | null): boolean {
    return target instanceof HTMLInputElement || target instanceof HTMLTextAreaElement;
  }

  function handleKey(event: KeyboardEvent): void {
    if (event.key === 'Escape') {
      requestClose();
      return;
    }

    if (isTyping(event.target)) {
      return;
    }

    if (event.ctrlKey && event.key.toLowerCase() === 'z') {
      event.preventDefault();
      undo();
    } else if (event.ctrlKey && event.key.toLowerCase() === 'y') {
      event.preventDefault();
      redo();
    } else if (event.key === 'Delete' && selected !== null && layerMode) {
      const index = selected;
      working.layers = (working.layers ?? []).filter((_, position) => position !== index);
      selected = null;
      commit();
    }
  }

  function styleName(style: string): string {
    return t(`style.${style}`);
  }

  onMount(() => {
    window.addEventListener('keydown', handleKey);
    return () => window.removeEventListener('keydown', handleKey);
  });
</script>

<section class="editor panel" in:fly|global={{ x: 28, duration: 280, easing: cubicOut }}>
  <header>
    <div class="title">
      <h1 class="display">{t('editor.title')}</h1>
      <span class="kind">{kindLabel(data.kind, styleName)}</span>
    </div>
    <div class="tools">
      <button class="icon-button tool" type="button" title={t('editor.undo')} disabled={past.length === 0} onclick={undo}>
        <Icon name="rotate-left" size="0.875rem" />
      </button>
      <button class="icon-button tool" type="button" title={t('editor.redo')} disabled={future.length === 0} onclick={redo}>
        <Icon name="rotate-right" size="0.875rem" />
      </button>
      <span class="divider"></span>
      <button class="close-block" type="button" onclick={requestClose}>
        <b>{t('common.close')}</b>
        <span class="cap">ESC</span>
      </button>
    </div>
  </header>

  <div class="stage" bind:clientWidth={stageWidth} bind:clientHeight={stageHeight}>
    {#if url}
      <div class="fitted" style:width="{fitted.width}px" style:height="{fitted.height}px">
        <Composition
          {url}
          transform={working}
          mode={tab === 'compose' ? 'photo' : layerMode ? 'layers' : 'none'}
          {selected}
          onchange={(next) => (working = next)}
          oncommit={commit}
          onselect={(index) => (selected = index)}
        />
      </div>
    {:else}
      <div class="fitted empty" style:width="{fitted.width}px" style:height="{fitted.height}px">
        <span class="muted">{t('editor.no_photo')}</span>
      </div>
    {/if}
  </div>

  <div class="hints">
    {#each hints as hint (hint.key)}
      <span><span class="cap">{hint.key}</span>{hint.label}</span>
    {/each}
  </div>

  <nav class="tabs">
    {#each tabs as entry (entry.id)}
      <button
        type="button"
        class={{ active: tab === entry.id }}
        disabled={!entry.enabled}
        title={entry.enabled ? '' : t('editor.needs_photo')}
        onclick={() => ((tab = entry.id), (selected = null))}
      >
        {t(`editor.tab_${entry.id}`)}
      </button>
    {/each}
  </nav>
  {#if !url && tab !== 'color'}
    <p class="locked">{t('editor.needs_photo')}</p>
  {/if}

  <div class="body">
    {#if tab === 'photo'}
      <PhotoTab {url} {gallery} {busy} onset={setPhoto} onclear={clearPhoto} onpage={refreshGallery} ondelete={deleteFromGallery} />
    {:else if tab === 'compose' && url}
      <ComposeTab bind:transform={working} {url} filters={data.filters} oncommit={commit} />
    {:else if tab === 'text' && url}
      <TextTab
        bind:transform={working}
        bind:selected
        maxLayers={data.limits.max}
        textLength={data.limits.textLength}
        signature={data.signature}
        place={data.place}
        oncommit={commit}
      />
    {:else if tab === 'images' && url}
      <ImagesTab bind:transform={working} bind:selected maxLayers={data.limits.max} maxImages={data.limits.maxImage} oncommit={commit} />
    {:else if tab === 'color' && data.colors}
      <ColorTab bind:style colors={data.colors} />
    {/if}
  </div>

  <footer>
    {#if confirmClose}
      <span class="notice warn" in:fade={{ duration: 120 }}>{t('editor.discard_prompt')}</span>
      <button class="button" type="button" onclick={keepEditing}>{t('editor.keep')}</button>
      <button class="button danger" type="button" onclick={discard}>{t('editor.discard')}</button>
      <button class="button primary" type="button" disabled={busy} onclick={save}>{t('editor.save')}</button>
    {:else}
      <span class={['notice', { error: notice?.error, dirty: !notice && dirty }]}>
        {notice?.text ?? (dirty ? t('editor.unsaved') : '')}
      </span>
      <button class="button" type="button" disabled={!dirty || busy} onclick={revert}>{t('editor.revert')}</button>
      <button class="button primary" type="button" disabled={!dirty || busy} onclick={save}>{t('editor.save')}</button>
    {/if}
  </footer>
</section>

<style>
  .editor {
    position: absolute;
    top: 2.5rem;
    right: 2.5rem;
    bottom: 2.5rem;
    width: 32rem;
    display: flex;
    flex-direction: column;
    overflow: hidden;
  }

  header {
    display: flex;
    align-items: center;
    justify-content: space-between;
    gap: 1rem;
    padding: 1.125rem 1.25rem 1rem;
  }

  .title {
    display: flex;
    flex-direction: column;
    align-items: flex-start;
    gap: 0.5rem;
    min-width: 0;
  }

  h1 {
    font-size: 1.5rem;
  }

  .kind {
    padding: 0.1875rem 0.5rem;
    border-radius: 0.1875rem;
    background: var(--raised);
    color: var(--muted);
    font-size: 0.75rem;
    font-weight: 650;
  }

  .tools {
    display: flex;
    align-items: center;
    gap: 0.25rem;
  }

  .tool {
    width: 2rem;
    height: 2rem;
  }

  .tool:not(:disabled):hover {
    background: var(--hover);
  }

  .divider {
    width: 0.0625rem;
    height: 1.25rem;
    margin: 0 0.5rem;
    background: var(--line-strong);
  }

  .close-block b {
    font-size: 0.875rem;
  }

  .stage {
    flex: 0 0 17rem;
    display: flex;
    align-items: center;
    justify-content: center;
    margin: 0 1.25rem;
    padding: 0.75rem;
    border-radius: var(--radius);
    background: var(--sunk);
    box-shadow: inset 0 0 0 0.0625rem var(--line);
    overflow: hidden;
  }

  .fitted.empty {
    display: flex;
    align-items: center;
    justify-content: center;
    border-radius: 0.25rem;
    box-shadow: inset 0 0 0 0.0625rem var(--line-strong);
    color: var(--faint);
    font-weight: 600;
  }

  .hints {
    display: flex;
    gap: 1rem;
    min-height: 1.5rem;
    margin: 0.625rem 1.25rem 0;
    color: var(--muted);
    font-size: 0.75rem;
    font-weight: 600;
  }

  .hints > span {
    display: inline-flex;
    align-items: center;
    gap: 0.4375rem;
  }

  .tabs {
    display: flex;
    gap: 0.125rem;
    margin: 0.75rem 1.25rem 0;
    padding: 0.1875rem;
    border-radius: var(--radius-small);
    background: var(--sunk);
    box-shadow: inset 0 0 0 0.0625rem var(--line);
  }

  .tabs button {
    flex: 1;
    height: 2.125rem;
    border-radius: 0.1875rem;
    color: var(--muted);
    font-size: 0.8125rem;
    font-weight: 650;
    transition: background-color 120ms ease, color 120ms ease;
  }

  .tabs button:not(:disabled):hover {
    color: var(--text);
  }

  .tabs button.active {
    background: #fff;
    color: #0b0c0c;
  }

  .locked {
    margin: 0.5rem 1.25rem 0;
    color: var(--faint);
    font-size: 0.75rem;
    font-weight: 600;
  }

  .body {
    flex: 1;
    min-height: 0;
    overflow-y: auto;
    padding: 1.25rem;
    display: flex;
    flex-direction: column;
    gap: 1.125rem;
  }

  footer {
    display: flex;
    align-items: center;
    gap: 0.5rem;
    padding: 0.875rem 1.25rem;
    border-top: 0.0625rem solid var(--line);
  }

  .notice {
    flex: 1;
    min-width: 0;
    color: var(--success);
    font-size: 0.8125rem;
    font-weight: 600;
    overflow: hidden;
    text-overflow: ellipsis;
    white-space: nowrap;
  }

  .notice.dirty {
    color: var(--muted);
  }

  .notice.error,
  .notice.warn {
    color: var(--danger);
  }
</style>
