export type Result<T = unknown> = {
  ok: boolean;
  data?: T;
  message?: string;
};

type Handler = (data: any) => void;

const host = window as unknown as { GetParentResourceName?: () => string };

export const inGame = typeof host.GetParentResourceName === 'function';

const resource = inGame ? host.GetParentResourceName!() : 'eugene-frames';
const handlers = new Map<string, Handler>();

export async function call<T = unknown>(name: string, data: unknown = {}): Promise<Result<T>> {
  if (!inGame) {
    return { ok: true };
  }

  try {
    const response = await fetch(`https://${resource}/${name}`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json; charset=UTF-8' },
      body: JSON.stringify(data),
    });
    return (await response.json()) as Result<T>;
  } catch {
    return { ok: false };
  }
}

export function send(name: string, data: unknown = {}): void {
  if (inGame) {
    void fetch(`https://${resource}/${name}`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json; charset=UTF-8' },
      body: JSON.stringify(data),
    }).catch(() => undefined);
  }
}

export function on(action: string, handler: Handler): void {
  handlers.set(action, handler);
}

function dispatch(event: MessageEvent): void {
  const message = event.data as { action?: string; data?: unknown } | null;
  if (!message || typeof message.action !== 'string') {
    return;
  }
  handlers.get(message.action)?.(message.data);
}

window.addEventListener('message', dispatch);

export function throttle<T extends unknown[]>(run: (...args: T) => void, waitMs: number): (...args: T) => void {
  let last = 0;
  let timer: ReturnType<typeof setTimeout> | undefined;
  let pending: T | undefined;

  function flush(): void {
    timer = undefined;
    last = performance.now();
    if (pending) {
      const args = pending;
      pending = undefined;
      run(...args);
    }
  }

  return (...args: T) => {
    pending = args;
    const elapsed = performance.now() - last;
    if (elapsed >= waitMs) {
      flush();
    } else if (!timer) {
      timer = setTimeout(flush, waitMs - elapsed);
    }
  };
}
