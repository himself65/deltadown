import { createCompleteStream } from './complete.js';
import type { CreateEngine, Engine } from './engine.js';
import type { Grammar } from './grammar.js';
import { extensionFor } from './hook.js';
import { createSmallStream } from './small.js';
import type { IncrementalLexer } from './types.js';
import { supportsMarked } from './versions.js';
import { warnAboutMarked } from './warn.js';

let fast: CreateEngine | undefined;
let loading: Promise<void> | undefined;

/** From now on every stream has the fast paths. */
export function setFastPaths(create: CreateEngine): void {
  fast = create;
}

/** Gets the fast paths in the background. If that fails, the next stream tries again. */
function load(): void {
  loading ??= import('./fast.js').then(
    (module) => {
      setFastPaths(module.createFastStream);
    },
    () => {
      loading = undefined;
    },
  );
}

export function createStream(grammar?: Grammar): IncrementalLexer {
  if (!supportsMarked()) {
    warnAboutMarked();
    return createCompleteStream(grammar?.extension);
  }
  let small = fast ? undefined : createSmallStream(grammar);
  let engine: Engine = small ?? createFast();
  if (small) load();

  function createFast(): Engine {
    if (!fast) throw new Error('The fast paths are not loaded');
    return fast(grammar, small?.state());
  }

  /** The engine for the next change. The fast one takes over between two of them. */
  function next(): Engine {
    if (small && fast) {
      engine = createFast();
      small = undefined;
    }
    return engine;
  }

  const update = (source: string) => next().update(source);
  return {
    incremental: true,
    write: (chunk) => next().write(chunk),
    update,
    reset() {
      next().reset();
    },
    end: () => engine.end(),
    get stats() {
      return { ...engine.stats() };
    },
    extension: extensionFor(update, () => engine.open(), grammar && (() => engine.options())),
  };
}
