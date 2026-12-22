<script lang="ts">
  import { fly } from 'svelte/transition';
  import { cubicOut } from 'svelte/easing';
  import type { LegendData } from '../lib/types';

  let { data }: { data: NonNullable<LegendData> } = $props();
</script>

<div class="legend panel" in:fly|global={{ y: 16, duration: 220, easing: cubicOut }}>
  <span class="title">{data.title}</span>
  {#each data.keys as entry (entry.key + entry.label)}
    <span class="entry">
      <span class="cap">{entry.key}</span>
      <span>{entry.label}</span>
    </span>
  {/each}
</div>

<style>
  .legend {
    position: absolute;
    left: 50%;
    bottom: 2.5rem;
    transform: translateX(-50%);
    display: flex;
    align-items: center;
    gap: 1.125rem;
    padding: 0.625rem 1rem;
    white-space: nowrap;
  }

  .title {
    padding-right: 1.125rem;
    border-right: 0.0625rem solid var(--line-strong);
    font-weight: 650;
  }

  .entry {
    display: inline-flex;
    align-items: center;
    gap: 0.5rem;
    color: var(--muted);
    font-weight: 600;
  }
</style>
