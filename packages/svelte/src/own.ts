/** Names such as `constructor` are on every object, so only its own entries count. */
export const own = <T>(object: Record<string, T>, key: string): T | undefined =>
  Object.hasOwn(object, key) ? object[key] : undefined;

/** Returns the object from before while the entries are the same. */
export function stable<T extends object>(read: () => T): () => T {
  let last: T | undefined;
  return () => {
    const now = read();
    if (!last || !isSame(last, now)) last = now;
    return last;
  };
}

function isSame(a: object, b: object): boolean {
  if (a === b) return true;
  const [before, now] = [new Map<string, unknown>(Object.entries(a)), Object.entries(b)];
  return (
    before.size === now.length &&
    now.every(([key, value]) => before.has(key) && before.get(key) === value)
  );
}
