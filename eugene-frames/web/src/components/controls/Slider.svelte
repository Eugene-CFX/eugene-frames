<script lang="ts">
  let {
    label,
    value,
    min,
    max,
    step = 0.01,
    display,
    oninput,
    onchange,
  }: {
    label: string;
    value: number;
    min: number;
    max: number;
    step?: number;
    display: string;
    oninput: (value: number) => void;
    onchange: () => void;
  } = $props();

  let fill = $derived(((value - min) / (max - min)) * 100);
</script>

<label class="slider">
  <span class="head">
    <span class="label">{label}</span>
    <span class="value">{display}</span>
  </span>
  <input
    type="range"
    {min}
    {max}
    {step}
    {value}
    style:--fill="{fill}%"
    oninput={(event) => oninput(Number((event.currentTarget as HTMLInputElement).value))}
    onchange={onchange}
  />
</label>

<style>
  .slider {
    display: flex;
    flex-direction: column;
    gap: 0.625rem;
  }

  .head {
    display: flex;
    align-items: center;
    justify-content: space-between;
  }

  .value {
    padding: 0.125rem 0.4375rem;
    border-radius: 0.1875rem;
    background: var(--raised);
    font-size: 0.75rem;
    font-weight: 700;
    font-variant-numeric: tabular-nums;
  }

  input {
    appearance: none;
    width: 100%;
    height: 0.25rem;
    border-radius: 1rem;
    background: linear-gradient(to right, var(--accent) var(--fill), var(--line-strong) var(--fill));
    outline: none;
    cursor: pointer;
  }

  input::-webkit-slider-thumb {
    appearance: none;
    width: 0.375rem;
    height: 1rem;
    border-radius: 0.125rem;
    background: #fff;
  }
</style>
