<script lang="ts">
  import { onMount } from 'svelte';
  import { call, on } from './lib/nui';
  import { setStrings } from './lib/i18n.svelte';
  import type { AdminData, EditorData, LegendData, ShopData, Transform } from './lib/types';
  import Legend from './components/Legend.svelte';
  import Editor from './components/editor/Editor.svelte';
  import Shop from './components/shop/Shop.svelte';
  import Admin from './components/admin/Admin.svelte';

  let legend = $state<LegendData>(null);
  let editor = $state<EditorData | null>(null);
  let shop = $state<ShopData | null>(null);
  let admin = $state<AdminData | null>(null);
  let editorRef = $state<ReturnType<typeof Editor>>();

  function photoUpdated(data: { url?: string; transform?: Transform }): void {
    editorRef?.photoUpdated(data.url, data.transform);
  }

  function styleUpdated(data: { color?: string; glow?: string }): void {
    editorRef?.styleUpdated(data.color, data.glow);
  }

  on('locale', setStrings);
  on('legend', (data: LegendData) => (legend = data));
  on('editor:open', (data: EditorData) => (editor = data));
  on('editor:close', () => (editor = null));
  on('editor:photo', photoUpdated);
  on('editor:style', styleUpdated);
  on('shop:open', (data: ShopData) => (shop = data));
  on('shop:close', () => (shop = null));
  on('admin:open', (data: AdminData) => (admin = data));
  on('admin:close', () => (admin = null));

  onMount(async () => {
    const result = (await call('ui:ready')) as { strings?: Record<string, string> };
    setStrings(result.strings);
  });
</script>

{#if legend}
  <Legend data={legend} />
{/if}

{#if editor}
  {#key editor.frameId}
    <Editor bind:this={editorRef} data={editor} onclose={() => (editor = null)} />
  {/key}
{/if}

{#if shop}
  <Shop data={shop} onclose={() => (shop = null)} />
{/if}

{#if admin}
  <Admin data={admin} onclose={() => (admin = null)} />
{/if}
