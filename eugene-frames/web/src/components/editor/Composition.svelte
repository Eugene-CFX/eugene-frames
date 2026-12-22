<script lang="ts">
  import type { Layer, Transform } from '../../lib/types';
  import { clamp, filterLooks, fontFamilies, fontWeights, photoTransform, textAnchor, textShadow } from '../../lib/composition';

  type Mode = 'photo' | 'layers' | 'none';

  let {
    url,
    transform,
    mode,
    selected = null,
    onchange,
    oncommit,
    onselect,
  }: {
    url?: string;
    transform: Transform;
    mode: Mode;
    selected?: number | null;
    onchange: (next: Transform) => void;
    oncommit: () => void;
    onselect?: (index: number | null) => void;
  } = $props();

  let width = $state(0);
  let height = $state(0);
  let imageAspect = $state(0);
  let drag: { x: number; y: number; ox: number; oy: number; index: number | null } | null = null;

  let look = $derived(transform.filter ? filterLooks[transform.filter] : undefined);
  let layers = $derived(transform.layers ?? []);

  function measure(event: Event): void {
    const image = event.currentTarget as HTMLImageElement;
    imageAspect = image.naturalHeight > 0 ? image.naturalWidth / image.naturalHeight : 0;
  }

  function startDrag(event: PointerEvent, index: number | null): void {
    if (event.button !== 0 || !url) {
      return;
    }

    if (index !== null) {
      if (mode !== 'layers') {
        return;
      }
      event.stopPropagation();
      onselect?.(index);
      const layer = layers[index];
      drag = { x: event.clientX, y: event.clientY, ox: layer.x, oy: layer.y, index };
    } else if (mode === 'photo') {
      drag = { x: event.clientX, y: event.clientY, ox: transform.ox, oy: transform.oy, index: null };
    } else {
      onselect?.(null);
      return;
    }

    (event.currentTarget as HTMLElement).setPointerCapture(event.pointerId);
  }

  function moveDrag(event: PointerEvent): void {
    if (!drag || width === 0 || height === 0) {
      return;
    }

    const dx = (event.clientX - drag.x) / (width * 0.5);
    const dy = (event.clientY - drag.y) / (height * 0.5);

    if (drag.index === null) {
      onchange({ ...transform, ox: clamp(drag.ox + dx, -1, 1), oy: clamp(drag.oy + dy, -1, 1) });
      return;
    }

    const index = drag.index;
    const nextLayers = layers.map((layer, position) =>
      position === index ? { ...layer, x: clamp(drag!.ox + dx, -1, 1), y: clamp(drag!.oy + dy, -1, 1) } : layer,
    );
    onchange({ ...transform, layers: nextLayers });
  }

  function endDrag(): void {
    if (drag) {
      drag = null;
      oncommit();
    }
  }

  function zoom(event: WheelEvent): void {
    if (mode !== 'photo' || !url) {
      return;
    }
    event.preventDefault();
    const factor = event.deltaY < 0 ? 1.05 : 1 / 1.05;
    onchange({ ...transform, scale: clamp(transform.scale * factor, 0.1, 5) });
    oncommit();
  }

  function centre(): void {
    if (mode === 'photo' && url) {
      onchange({ ...transform, ox: 0, oy: 0 });
      oncommit();
    }
  }

  function layerStyle(layer: Layer): string {
    const left = 50 + layer.x * 50;
    const top = 50 + layer.y * 50;
    if (layer.k === 'img') {
      return `left:${left}%;top:${top}%;width:${layer.w * width}px;opacity:${layer.opacity};transform:translate(-50%,-50%) rotate(${layer.rot}deg)`;
    }

    const origin = layer.align === 'left' ? 'left center' : layer.align === 'right' ? 'right center' : 'center';
    return [
      `left:${left}%`,
      `top:${top}%`,
      `font-size:${(layer.size / 100) * height}px`,
      `font-family:${fontFamilies[layer.font] ?? fontFamilies.plain}`,
      `font-weight:${fontWeights[layer.font] ?? 400}`,
      `color:${layer.color}`,
      `text-align:${layer.align}`,
      `text-shadow:${layer.shadow ? textShadow : 'none'}`,
      `transform:translate(${textAnchor(layer)},-50%) rotate(${layer.rot}deg)`,
      `transform-origin:${origin}`,
    ].join(';');
  }
</script>

<div
  class={['stage', { movable: mode === 'photo' && url }]}
  bind:clientWidth={width}
  bind:clientHeight={height}
  onpointerdown={(event) => startDrag(event, null)}
  onpointermove={moveDrag}
  onpointerup={endDrag}
  onpointercancel={endDrag}
  onwheel={zoom}
  ondblclick={centre}
  role="presentation"
>
  {#if url}
    <img
      class="photo"
      src={url}
      alt=""
      draggable="false"
      onload={measure}
      style:filter={look?.css ?? 'none'}
      style:transform={photoTransform(transform, imageAspect, width / Math.max(height, 1))}
    />
    {#if look?.tone}
      <div class="tone" style:background={look.tone}></div>
    {/if}
    {#if look?.vignette}
      <div class="vignette"></div>
    {/if}
    {#each layers as layer, index (index)}
      {#if layer.k === 'img'}
        <img
          class={['layer', { selected: mode === 'layers' && selected === index, interactive: mode === 'layers' }]}
          src={layer.url}
          alt=""
          draggable="false"
          style={layerStyle(layer)}
          onpointerdown={(event) => startDrag(event, index)}
        />
      {:else}
        <div
          class={['layer', 'text', { selected: mode === 'layers' && selected === index, interactive: mode === 'layers' }]}
          style={layerStyle(layer)}
          onpointerdown={(event) => startDrag(event, index)}
          role="presentation"
        >{layer.text}</div>
      {/if}
    {/each}
  {/if}
</div>

<style>
  .stage {
    position: relative;
    width: 100%;
    height: 100%;
    overflow: hidden;
    background: #000;
    border-radius: 0.25rem;
    touch-action: none;
  }

  .stage.movable {
    cursor: grab;
  }

  .stage.movable:active {
    cursor: grabbing;
  }

  .photo {
    position: absolute;
    top: 50%;
    left: 50%;
    width: 100%;
    height: 100%;
    object-fit: contain;
    pointer-events: none;
  }

  .tone,
  .vignette {
    position: absolute;
    inset: 0;
    pointer-events: none;
  }

  .tone {
    mix-blend-mode: soft-light;
  }

  .vignette {
    background: radial-gradient(ellipse at center, rgba(0, 0, 0, 0) 52%, rgba(0, 0, 0, 0.55) 100%);
  }

  .layer {
    position: absolute;
    pointer-events: none;
    outline: 0.0625rem dashed transparent;
    outline-offset: 0.25rem;
  }

  .layer.interactive {
    pointer-events: auto;
    cursor: move;
  }

  .layer.selected {
    outline-color: rgba(255, 255, 255, 0.7);
  }

  .text {
    white-space: pre;
    line-height: 1.1;
  }
</style>
