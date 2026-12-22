import english from '../../../locales/en.json';

type Tree = { [key: string]: string | Tree };

function flatten(tree: Tree, prefix: string, into: Record<string, string>): Record<string, string> {
  for (const [key, value] of Object.entries(tree)) {
    const path = prefix ? `${prefix}.${key}` : key;
    if (typeof value === 'string') {
      into[path] = value;
    } else {
      flatten(value, path, into);
    }
  }
  return into;
}

const fallback = flatten(english as Tree, '', {});

let strings = $state<Record<string, string>>(fallback);

export function setStrings(incoming: Record<string, string> | undefined): void {
  if (incoming) {
    strings = { ...fallback, ...incoming };
  }
}

export function t(key: string, ...args: (string | number)[]): string {
  const text = strings[`ui.${key}`] ?? strings[key] ?? key;
  if (args.length === 0) {
    return text;
  }
  let position = 0;
  return text.replace(/%[sd]/g, () => String(args[position++] ?? ''));
}
