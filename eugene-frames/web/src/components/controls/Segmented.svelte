<script lang="ts" generics="T extends string">
  import Icon from './Icon.svelte';
  import type { IconName } from '../../lib/icons';

  let {
    options,
    value,
    onselect,
  }: {
    options: { value: T; label?: string; icon?: IconName; title?: string }[];
    value: T;
    onselect: (value: T) => void;
  } = $props();
</script>

<div class="segmented">
  {#each options as option (option.value)}
    <button
      type="button"
      class={{ active: option.value === value }}
      title={option.title ?? option.label}
      onclick={() => onselect(option.value)}
    >
      {#if option.icon}
        <Icon name={option.icon} size="0.875rem" />
      {/if}
      {#if option.label}
        <span>{option.label}</span>
      {/if}
    </button>
  {/each}
</div>

<style>
  .segmented {
    display: flex;
    gap: 0.125rem;
    padding: 0.1875rem;
    background: var(--sunk);
    box-shadow: inset 0 0 0 0.0625rem var(--line);
    border-radius: var(--radius-small);
  }

  button {
    flex: 1;
    display: inline-flex;
    align-items: center;
    justify-content: center;
    gap: 0.375rem;
    height: 2rem;
    padding: 0 0.625rem;
    border-radius: 0.1875rem;
    color: var(--muted);
    font-size: 0.8125rem;
    font-weight: 650;
    white-space: nowrap;
    transition: background-color 120ms ease, color 120ms ease;
  }

  button:hover {
    color: var(--text);
  }

  button.active {
    background: #fff;
    color: #0b0c0c;
  }
</style>
