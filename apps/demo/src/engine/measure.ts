import { createIncrementalLexer, type IncrementalLexer } from 'deltadown';
import { Marked, marked, type TokensList } from 'marked';
import type { Request, Result } from './types.ts';

const rounds = 5;
type Write = (chunk: string) => TokensList | string;

function writer(mode: Request['mode'], stream?: IncrementalLexer): Write {
  let source = '';
  if (mode === 'tokens') {
    if (stream) return (chunk) => stream.write(chunk);
    return (chunk) => {
      source += chunk;
      return marked.lexer(source);
    };
  }
  const parser = stream ? new Marked(stream.extension) : new Marked();
  return (chunk) => {
    source += chunk;
    return parser.parse(source, { async: false });
  };
}

// Token lists have enumerable properties outside their array indexes, notably
// .links. JSON serialization silently discards those and undefined fields.
function sameOutput(a: unknown, b: unknown): boolean {
  if (Object.is(a, b)) return true;
  if (!a || !b || typeof a !== 'object' || typeof b !== 'object') return false;
  if (Object.getPrototypeOf(a) !== Object.getPrototypeOf(b)) return false;
  const keys = Object.keys(a);
  return (
    keys.length === Object.keys(b).length &&
    keys.every(
      (key) => Object.hasOwn(b, key) && sameOutput(Reflect.get(a, key), Reflect.get(b, key)),
    )
  );
}

// Use a separate, untimed warmup for the oracle. Even in HTML mode, check
// the token tree produced by the hook, since unequal trees can render alike.
function verify({ chunks, mode }: Request) {
  const stream = createIncrementalLexer();
  const stock = writer(mode);
  const incremental = writer(mode, stream);
  let source = '';
  let mismatch: number | null = null;
  const units: number[] = [];
  let previous = 0;
  for (const [i, chunk] of chunks.entries()) {
    const equal = sameOutput(stock(chunk), incremental(chunk));
    const { lexUnits, inlineUnits, tableUnits } = stream.stats;
    const scanned = lexUnits + inlineUnits + tableUnits;
    units.push(scanned - previous);
    previous = scanned;
    if (mode === 'html') source += chunk;
    if (!equal || (mode === 'html' && !sameOutput(marked.lexer(source), stream.end()))) {
      mismatch ??= i + 1;
    }
  }
  return { mismatch, stats: stream.stats, units };
}

type Arm = 'stock' | 'incremental';

function time({ chunks, mode }: Request, arm: Arm, samples: number) {
  const cumulative = new Float64Array(chunks.length);
  let size = 0;
  for (let replay = 0; replay < samples; replay++) {
    const write = writer(mode, arm === 'stock' ? undefined : createIncrementalLexer());
    const start = performance.now();
    let i = 0;
    for (const chunk of chunks) {
      size += write(chunk).length;
      cumulative[i] = (cumulative[i] ?? 0) + (performance.now() - start);
      i++;
    }
  }
  const curve = Array.from(cumulative, (ms) => ms / samples);
  return { curve, total: curve.at(-1) ?? 0, size: size / samples };
}

// Calibrate once per arm. With a coarse browser timer a very fast replay
// might be shorter than a clock tick. Keep genuine zeros in the result.
function calibrate(input: Request, arm: Arm) {
  const { total, size } = time(input, arm, 1);
  const samples = Math.min(32, Math.max(1, Math.ceil(4 / total)));
  return { samples, size };
}

type Run = ReturnType<typeof time>;

function medianCurve(runs: Run[]) {
  // Selecting a whole run preserves the shape of the measured trace.
  const median = runs.sort((a, b) => a.total - b.total)[Math.floor(runs.length / 2)];
  if (!median) throw new Error('No benchmark readings');
  return median.curve;
}

export function measure(
  input: Request,
  progress?: (completed: number, total: number) => void,
): Result {
  if (!input.chunks.length) throw new Error('Supply at least one chunk');
  const total = rounds + 2;
  progress?.(0, total);
  const parity = verify(input);
  progress?.(1, total);
  const setup = { stock: calibrate(input, 'stock'), incremental: calibrate(input, 'incremental') };
  progress?.(2, total);

  const runs: Record<Arm, Run[]> = { stock: [], incremental: [] };
  for (let i = 0; i < rounds; i++) {
    const order: Arm[] = i % 2 ? ['incremental', 'stock'] : ['stock', 'incremental'];
    for (const arm of order) {
      const { samples, size } = setup[arm];
      const run = time(input, arm, samples);
      if (run.size !== size) throw new Error('Output length changed between replays');
      runs[arm].push(run);
    }
    progress?.(i + 3, total);
  }
  return {
    ...parity,
    stock: medianCurve(runs.stock),
    incremental: medianCurve(runs.incremental),
    rounds,
    samples: { stock: setup.stock.samples, incremental: setup.incremental.samples },
  };
}
