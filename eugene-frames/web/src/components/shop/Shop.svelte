<script lang="ts">
  import { onMount, untrack } from 'svelte';
  import { fly, fade } from 'svelte/transition';
  import { cubicOut } from 'svelte/easing';
  import Icon from '../controls/Icon.svelte';
  import { call, send } from '../../lib/nui';
  import { t } from '../../lib/i18n.svelte';
  import { frameIcon, sizeLabel } from '../../lib/frames';
  import { kindStyle, type ShopData } from '../../lib/types';

  type Method = 'cash' | 'card';

  let { data, onclose }: { data: ShopData; onclose: () => void } = $props();

  const money = new Intl.NumberFormat('en-US', { style: 'currency', currency: 'USD', maximumFractionDigits: 0 });

  const initial = untrack(() => ({
    selected: data.selected,
    method: (data.methods.cash ? 'cash' : 'card') as Method,
    balance: { ...data.balance },
    wait: data.wait,
  }));

  let selected = $state(initial.selected);
  let activeStyle = $state(kindStyle(initial.selected));
  let quantity = $state(1);
  let cart = $state<Record<string, number>>({});
  let method = $state<Method>(initial.method);
  let balance = $state(initial.balance);
  let wait = $state(initial.wait);
  let busy = $state(false);
  let notice = $state<{ text: string; error: boolean } | null>(null);
  let drag: { x: number; y: number } | null = null;
  let orbitDelta = { dx: 0, dy: 0 };
  let orbitQueued = false;

  let prices = $derived(Object.fromEntries(data.items.map((item) => [item.key, item.price])) as Record<string, number>);
  let groups = $derived.by(() => {
    const grouped: { style: string; items: typeof data.items }[] = [];
    for (const item of data.items) {
      const style = kindStyle(item.key);
      const group = grouped.find((entry) => entry.style === style);
      if (group) {
        group.items.push(item);
      } else {
        grouped.push({ style, items: [item] });
      }
    }
    return grouped;
  });
  let shown = $derived(groups.find((group) => group.style === activeStyle) ?? groups[0]);
  let lines = $derived(Object.entries(cart).filter(([, qty]) => qty > 0));
  let count = $derived(lines.reduce((sum, [, qty]) => sum + qty, 0));
  let total = $derived(lines.reduce((sum, [key, qty]) => sum + (prices[key] ?? 0) * qty, 0));
  let room = $derived(data.maxItems - count);
  let affordable = $derived(balance[method] >= total);
  let methods = $derived((['cash', 'card'] as Method[]).filter((entry) => data.methods[entry]));

  function itemName(key: string): string {
    return `${t(`style.${kindStyle(key)}`)} ${sizeLabel(key)}`;
  }

  function choose(key: string): void {
    if (key !== selected) {
      selected = key;
      quantity = 1;
      send('shop:select', { key });
    }
  }

  function showStyle(style: string): void {
    activeStyle = style;
    const first = groups.find((group) => group.style === style)?.items[0];
    if (first) {
      choose(first.key);
    }
  }

  function addToCart(): void {
    const amount = Math.min(quantity, room);
    if (amount > 0) {
      cart[selected] = (cart[selected] ?? 0) + amount;
      quantity = 1;
      notice = null;
    }
  }

  function changeLine(key: string, delta: number): void {
    const next = (cart[key] ?? 0) + delta;
    if (delta > 0 && room <= 0) {
      return;
    }
    if (next <= 0) {
      delete cart[key];
    } else {
      cart[key] = next;
    }
  }

  async function checkout(): Promise<void> {
    busy = true;
    notice = null;
    const result = await call<{ delivered: number; ordered: number; balance: { cash: number; card: number }; cooldown: number }>('shop:checkout', {
      method,
      items: lines.map(([key, qty]) => ({ key, qty })),
    });
    busy = false;

    if (!result.ok || !result.data) {
      notice = { text: result.message ?? t('shop.failed'), error: true };
      return;
    }

    balance = result.data.balance;
    wait = result.data.cooldown;
    cart = {};
    notice = {
      text: result.data.delivered < result.data.ordered ? t('shop.partial', result.data.delivered, result.data.ordered) : t('shop.bought', result.data.delivered),
      error: false,
    };
  }

  function close(): void {
    send('shop:close');
    onclose();
  }

  function flushOrbit(): void {
    orbitQueued = false;
    if (orbitDelta.dx !== 0 || orbitDelta.dy !== 0) {
      send('shop:orbit', orbitDelta);
      orbitDelta = { dx: 0, dy: 0 };
    }
  }

  function startOrbit(event: PointerEvent): void {
    if (event.button === 0) {
      drag = { x: event.clientX, y: event.clientY };
      (event.currentTarget as HTMLElement).setPointerCapture(event.pointerId);
    }
  }

  function moveOrbit(event: PointerEvent): void {
    if (!drag) {
      return;
    }
    orbitDelta.dx += event.clientX - drag.x;
    orbitDelta.dy += event.clientY - drag.y;
    drag = { x: event.clientX, y: event.clientY };
    if (!orbitQueued) {
      orbitQueued = true;
      requestAnimationFrame(flushOrbit);
    }
  }

  function stopOrbit(): void {
    drag = null;
  }

  function zoom(event: WheelEvent): void {
    send('shop:zoom', { delta: event.deltaY > 0 ? 1 : -1 });
  }

  function handleKey(event: KeyboardEvent): void {
    if (event.key === 'Escape') {
      close();
    }
  }

  function tickWait(): void {
    if (wait > 0) {
      wait -= 1;
    }
  }

  onMount(() => {
    window.addEventListener('keydown', handleKey);
    const timer = setInterval(tickWait, 1000);
    return () => {
      window.removeEventListener('keydown', handleKey);
      clearInterval(timer);
    };
  });
</script>

<div
  class="orbit"
  onpointerdown={startOrbit}
  onpointermove={moveOrbit}
  onpointerup={stopOrbit}
  onpointercancel={stopOrbit}
  onwheel={zoom}
  role="presentation"
></div>

<div class="shade" in:fade|global={{ duration: 200 }}></div>

<header class="top" in:fly|global={{ y: -16, duration: 260, easing: cubicOut }}>
  <h1 class="display">{data.name}</h1>
  <button class="close-block" type="button" onclick={close}>
    <span class="names">
      <b>{t('common.close')}</b>
      <small>{data.name}</small>
    </span>
    <span class="cap">ESC</span>
  </button>
</header>

<aside class="catalog panel" in:fly|global={{ x: -24, duration: 280, easing: cubicOut }}>
  <div class="styles">
    {#each groups as group (group.style)}
      <button class={['chip', { active: group.style === shown?.style }]} type="button" onclick={() => showStyle(group.style)}>
        {t(`style.${group.style}`)}
      </button>
    {/each}
  </div>

  <div class="grid">
    {#each shown?.items ?? [] as item (item.key)}
      <button class={['card', { active: item.key === selected }]} type="button" onclick={() => choose(item.key)}>
        <span class="well">
          {#if frameIcon(item.key)}
            <img src={frameIcon(item.key)} alt="" />
          {/if}
        </span>
        <span class="size">{sizeLabel(item.key)}</span>
        <span class="price">{money.format(item.price)}</span>
      </button>
    {/each}
  </div>
</aside>

<div class="dock" in:fly|global={{ y: 20, duration: 280, easing: cubicOut }}>
  <div class="hints">
    <span><span class="cap">{t('legend.drag')}</span>{t('legend.rotate')}</span>
    <span><span class="cap">{t('legend.scroll')}</span>{t('view.zoom')}</span>
  </div>
  <div class="picker panel">
    <div class="picked">
      <span class="picked-name display">{itemName(selected)}</span>
      <span class="picked-price">{money.format(prices[selected] ?? 0)}</span>
    </div>
    <div class="stepper">
      <button class="icon-button" type="button" disabled={quantity <= 1} onclick={() => (quantity -= 1)}><Icon name="minus" size="0.875rem" /></button>
      <span class="qty">{quantity}</span>
      <button class="icon-button" type="button" disabled={quantity >= room} onclick={() => (quantity += 1)}><Icon name="plus" size="0.875rem" /></button>
    </div>
    <button class="button primary add" type="button" disabled={room <= 0} onclick={addToCart}>
      <Icon name="bag-shopping" size="0.9375rem" />
      {t('shop.add')}
    </button>
  </div>
</div>

<aside class="cart panel" in:fly|global={{ x: 24, duration: 280, easing: cubicOut }}>
  <header>
    <h2>{t('shop.cart')}</h2>
    <span class={['count', { full: room <= 0 }]}>{count} / {data.maxItems}</span>
  </header>

  <div class="lines">
    {#if lines.length === 0}
      <p class="empty">{t('shop.cart_empty')}</p>
    {/if}
    {#each lines as [key, qty] (key)}
      <div class="line" in:fly={{ x: 12, duration: 180 }}>
        <span class="thumb">
          {#if frameIcon(key)}<img src={frameIcon(key)} alt="" />{/if}
        </span>
        <div class="line-name">
          <span>{itemName(key)}</span>
          <small>{money.format((prices[key] ?? 0) * qty)}</small>
        </div>
        <div class="stepper small">
          <button class="icon-button" type="button" onclick={() => changeLine(key, -1)}>
            {#if qty === 1}<Icon name="trash" size="0.75rem" />{:else}<Icon name="minus" size="0.75rem" />{/if}
          </button>
          <span class="qty">{qty}</span>
          <button class="icon-button" type="button" disabled={room <= 0} onclick={() => changeLine(key, 1)}><Icon name="plus" size="0.75rem" /></button>
        </div>
      </div>
    {/each}
  </div>

  <footer>
    {#if methods.length > 0}
      <div class="methods">
        {#each methods as entry (entry)}
          <button class={['method', { active: method === entry }]} type="button" disabled={methods.length === 1} onclick={() => (method = entry)}>
            <span>{t(`shop.${entry}`)}</span>
            <b>{money.format(balance[entry])}</b>
          </button>
        {/each}
      </div>
    {/if}
    <div class="total">
      <span>{t('shop.total')}</span>
      <b>{money.format(total)}</b>
    </div>
    {#if notice}
      <p class={['notice', { error: notice.error }]} in:fade={{ duration: 150 }}>{notice.text}</p>
    {/if}
    <button class="button primary pay" type="button" disabled={busy || count === 0 || !affordable || wait > 0} onclick={checkout}>
      {#if wait > 0}
        {t('shop.wait', wait)}
      {:else if count > 0 && !affordable}
        {t('shop.short')}
      {:else}
        {t('shop.pay', money.format(total))}
      {/if}
    </button>
  </footer>
</aside>

<style>
  .orbit {
    position: absolute;
    inset: 0;
    cursor: grab;
  }

  .orbit:active {
    cursor: grabbing;
  }

  .shade {
    position: absolute;
    inset: 0;
    pointer-events: none;
    background:
      linear-gradient(90deg, rgba(0, 0, 0, 0.7) 0%, rgba(0, 0, 0, 0) 32%),
      linear-gradient(270deg, rgba(0, 0, 0, 0.7) 0%, rgba(0, 0, 0, 0) 30%),
      linear-gradient(180deg, rgba(0, 0, 0, 0.5) 0%, rgba(0, 0, 0, 0) 18%);
  }

  .top {
    position: absolute;
    top: 2.5rem;
    left: 2.5rem;
    right: 2.5rem;
    display: flex;
    align-items: center;
    justify-content: space-between;
    pointer-events: none;
  }

  .top > * {
    pointer-events: auto;
  }

  h1 {
    font-size: 2.25rem;
  }

  aside {
    position: absolute;
    top: 7.25rem;
    max-height: calc(100% - 9.75rem);
    display: flex;
    flex-direction: column;
    overflow: hidden;
  }

  .catalog {
    left: 2.5rem;
    width: 25rem;
    padding: 1rem;
    gap: 1rem;
  }

  .styles {
    display: flex;
    flex-wrap: wrap;
    gap: 0.375rem;
  }

  .chip {
    height: 1.875rem;
    padding: 0 0.625rem;
    border-radius: 0.1875rem;
    background: var(--raised);
    color: var(--muted);
    font-size: 0.8125rem;
    font-weight: 650;
    transition: background-color 120ms ease, color 120ms ease;
  }

  .chip:hover {
    color: var(--text);
  }

  .chip.active {
    background: #fff;
    color: #0d0c0b;
  }

  .grid {
    flex: 1;
    min-height: 0;
    overflow-y: auto;
    display: grid;
    grid-template-columns: 1fr 1fr;
    align-content: start;
    gap: 0.625rem;
    padding: 0.25rem;
  }

  .card {
    display: grid;
    grid-template-columns: 1fr auto;
    align-items: center;
    gap: 0.5rem 0.25rem;
    padding: 0.5rem 0.625rem 0.625rem;
    border-radius: var(--radius);
    background: var(--raised);
    text-align: left;
    transition: background-color 120ms ease;
  }

  .card:hover {
    background: var(--hover);
  }

  .card.active {
    background: var(--accent-soft);
    box-shadow: inset 0 0 0 0.0625rem var(--accent);
  }

  .well {
    grid-column: 1 / -1;
    display: grid;
    place-items: center;
    height: 8rem;
    border-radius: var(--radius-small);
    background: radial-gradient(ellipse at 50% 45%, rgba(255, 255, 255, 0.09) 0%, rgba(255, 255, 255, 0) 70%), var(--sunk);
  }

  .well img {
    width: 7rem;
    height: 7rem;
    object-fit: contain;
    transition: transform 160ms ease;
  }

  .card.active .well img {
    transform: scale(1.06);
  }

  .size {
    font-size: 0.9375rem;
    font-weight: 750;
    font-variant-numeric: tabular-nums;
  }

  .price {
    padding: 0.1875rem 0.4375rem;
    border-radius: 0.1875rem;
    background: var(--accent-soft);
    color: var(--accent);
    font-size: 0.75rem;
    font-weight: 750;
    font-variant-numeric: tabular-nums;
  }

  .dock {
    position: absolute;
    left: 50%;
    bottom: 2.5rem;
    transform: translateX(-50%);
    display: flex;
    flex-direction: column;
    align-items: center;
    gap: 0.875rem;
  }

  .hints {
    display: flex;
    gap: 1.25rem;
    font-size: 0.8125rem;
    font-weight: 600;
    color: var(--muted);
    text-shadow: 0 0 0.5rem rgba(0, 0, 0, 0.8);
  }

  .hints > span {
    display: inline-flex;
    align-items: center;
    gap: 0.5rem;
  }

  .picker {
    display: flex;
    align-items: center;
    gap: 1.25rem;
    padding: 0.75rem 0.75rem 0.75rem 1.25rem;
  }

  .picked {
    display: flex;
    flex-direction: column;
    gap: 0.25rem;
    min-width: 13rem;
  }

  .picked-name {
    font-size: 1.375rem;
    white-space: nowrap;
  }

  .picked-price {
    color: var(--accent);
    font-weight: 750;
    font-variant-numeric: tabular-nums;
  }

  .stepper {
    display: flex;
    align-items: center;
    gap: 0.125rem;
    padding: 0.1875rem;
    background: var(--sunk);
    box-shadow: inset 0 0 0 0.0625rem var(--line);
    border-radius: var(--radius-small);
  }

  .stepper .icon-button {
    width: 2rem;
    height: 2rem;
  }

  .stepper .icon-button:not(:disabled):hover {
    background: var(--hover);
  }

  .stepper.small .icon-button {
    width: 1.625rem;
    height: 1.625rem;
  }

  .qty {
    min-width: 1.5rem;
    text-align: center;
    font-weight: 750;
    font-variant-numeric: tabular-nums;
  }

  .add {
    height: 2.625rem;
    padding: 0 1.25rem;
  }

  .cart {
    right: 2.5rem;
    width: 23rem;
  }

  .cart header {
    display: flex;
    align-items: center;
    justify-content: space-between;
    padding: 1rem 1.25rem;
    border-bottom: 0.0625rem solid var(--line);
  }

  h2 {
    font-size: 1.0625rem;
    font-weight: 750;
  }

  .count {
    padding: 0.1875rem 0.5rem;
    border-radius: 0.1875rem;
    background: var(--raised);
    color: var(--muted);
    font-size: 0.75rem;
    font-weight: 700;
    font-variant-numeric: tabular-nums;
  }

  .count.full {
    background: var(--accent-soft);
    color: var(--accent);
  }

  .lines {
    flex: 1;
    min-height: 0;
    overflow-y: auto;
    padding: 0.75rem;
    display: flex;
    flex-direction: column;
    gap: 0.375rem;
  }

  .empty {
    padding: 3rem 0;
    text-align: center;
    color: var(--faint);
    font-weight: 600;
  }

  .line {
    display: flex;
    align-items: center;
    gap: 0.75rem;
    padding: 0.375rem 0.5rem 0.375rem 0.375rem;
    border-radius: var(--radius);
    background: var(--raised);
  }

  .thumb {
    display: grid;
    place-items: center;
    flex-shrink: 0;
    width: 3rem;
    height: 3rem;
    border-radius: var(--radius-small);
    background: var(--sunk);
  }

  .thumb img {
    width: 2.625rem;
    height: 2.625rem;
    object-fit: contain;
  }

  .line-name {
    flex: 1;
    min-width: 0;
    display: flex;
    flex-direction: column;
    font-weight: 650;
  }

  .line-name span {
    white-space: nowrap;
    overflow: hidden;
    text-overflow: ellipsis;
  }

  .line-name small {
    color: var(--muted);
    font-size: 0.8125rem;
    font-variant-numeric: tabular-nums;
  }

  footer {
    display: flex;
    flex-direction: column;
    gap: 0.75rem;
    padding: 1rem 1.25rem 1.25rem;
    border-top: 0.0625rem solid var(--line);
  }

  .methods {
    display: grid;
    grid-auto-flow: column;
    grid-auto-columns: 1fr;
    gap: 0.5rem;
  }

  .method {
    display: flex;
    flex-direction: column;
    align-items: flex-start;
    gap: 0.125rem;
    padding: 0.5rem 0.75rem;
    border-radius: var(--radius-small);
    background: var(--raised);
    text-align: left;
    transition: background-color 120ms ease;
  }

  .method:disabled {
    opacity: 1;
  }

  .method span {
    color: var(--muted);
    font-size: 0.75rem;
    font-weight: 650;
  }

  .method b {
    font-weight: 750;
    font-variant-numeric: tabular-nums;
  }

  .method.active {
    background: var(--accent-soft);
    box-shadow: inset 0 0 0 0.0625rem var(--accent);
  }

  .total {
    display: flex;
    align-items: baseline;
    justify-content: space-between;
    padding-top: 0.25rem;
  }

  .total span {
    color: var(--muted);
    font-weight: 650;
  }

  .total b {
    font-size: 1.5rem;
    font-weight: 800;
    font-variant-numeric: tabular-nums;
  }

  .notice {
    color: var(--success);
    font-size: 0.8125rem;
    font-weight: 600;
  }

  .notice.error {
    color: var(--danger);
  }

  .pay {
    height: 3rem;
    font-size: 0.9375rem;
  }
</style>
