import { lexFull, lexAppend } from './.vecto-hawk/vecto/incrementalLex.ts';

export function create() {
  return vectoStream(lexFull, lexAppend);
}

export function vectoStream(start, append) {
  let cache;
  return {
    write(chunk) {
      const result = cache ? append(cache, chunk) : start(chunk);
      cache = result.cache;
      return result.tokens;
    },
    end() {
      return cache?.tokens ?? start('').tokens;
    },
    get degradedReason() {
      return cache?.degradedReason ?? null;
    },
  };
}
