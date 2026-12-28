// One script for every engine: times each write of a long answer, and Marked reading all text again.
import { createIncrementalLexer } from 'deltadown/eager';
import { marked } from 'marked';
import { answer } from '../texts.mjs';

const send = globalThis.postMessage ?? globalThis.print ?? console.log;
const now = globalThis.__now ?? (globalThis.preciseTime ? () => preciseTime() * 1000 : () => performance.now());
// Firefox has a clock with steps of 20 µs. There, many equal streams take each write together.
const lanes = globalThis.lanes ?? 1;

const text = answer.repeat(20).trimEnd();
const step = 24;
const ends = [];
for (let end = step; end < text.length + step; end += step) ends.push(Math.min(end, text.length));
const median = (list) => list.sort((a, b) => a - b)[list.length >> 1];
let used = 0;

function stream(times) {
  const streams = Array.from({ length: lanes }, () => createIncrementalLexer());
  let from = 0;
  for (const [i, end] of ends.entries()) {
    const chunk = text.slice(from, end);
    from = end;
    const before = now();
    for (const lane of streams) used += lane.write(chunk).length;
    times?.[i].push((now() - before) / lanes);
  }
  return streams[0];
}

function again(times) {
  for (let i = 9; i < ends.length; i += 10) {
    const all = text.slice(0, ends[i]);
    const before = now();
    used += marked.lexer(all).length;
    times?.[(i - 9) / 10].push(now() - before);
  }
}

function equal(a, b) {
  if (a === b) return true;
  if (!a || !b || typeof a !== 'object' || typeof b !== 'object') return false;
  const keys = Object.keys(a);
  return keys.length === Object.keys(b).length && keys.every((key) => equal(a[key], b[key]));
}

const start = now();
while (now() - start < 1500) stream();
const writes = ends.map(() => []);
for (let i = 0; i < 25; i++) stream(writes);
again();
const parses = Array.from({ length: Math.floor(ends.length / 10) }, () => []);
for (let i = 0; i < 5; i++) again(parses);

const last = stream().end();
const full = marked.lexer(text);
send(
  JSON.stringify({
    characters: text.length,
    writes: writes.map(median),
    again: parses.map(median),
    same: used > 0 && equal(last, full) && equal(last.links, full.links),
  }),
);
