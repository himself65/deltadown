// Finite implementation check. The universal model statements live in proofs/.
import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { createIncrementalLexer } from 'deltadown';
import { marked } from 'marked';
import './checkpoint-model.ts';
import './link-run-model.ts';
import './task-model.ts';
import './loose-model.ts';
import './nested-model.ts';
import './phrase-model.ts';
import './pipe-model.ts';
import './table-exit-model.ts';
import './label-model.ts';
import './closing-model.ts';
import './cell-model.ts';
import './code-label-model.ts';
import './retry-model.ts';
import './rewind-model.ts';
import './list-edit-model.ts';
import './anchor-model.ts';
import './tag-cursor-model.ts';
import './tag-edit-model.ts';
import './tag-mask-model.ts';
import './flat-tags-model.ts';
import './tag-pipes-model.ts';
import './dialect-model.ts';
import './tag-model.ts';
import './text-head-model.ts';
import './inline-replay-model.ts';
import './tilde-model.ts';
import './interrupt-model.ts';
import './shortcut-model.ts';
import './log-marker-model.ts';
import './cjk-model.ts';
import './adjacent-model.ts';
import './item-body-model.ts';
import './quote-lines-model.ts';
import './read-budget-model.ts';
import './definition-run-model.ts';
import './prose-break-model.ts';
import './adopt-model.ts';
import './marker-prefix-model.ts';
import './html-gap-model.ts';
import './continuation-model.ts';
import './affected-model.ts';
import './block-cut-model.ts';
import './label-end-model.ts';
import './marker-model.ts';
import './sibling-model.ts';
import './item-tail-model.ts';
import './item-reopen-model.ts';
import './tight-sibling-model.ts';
import './whole-model.ts';
import './cut-model.ts';
import './edit-model.ts';
import './block-model.ts';
import './list-model.ts';
import './quick-model.ts';
import './settle-model.ts';
import './marked-model.ts';
import './stream-model.ts';
import { tokenAt } from './tokens.ts';

interface Step {
  chunk: number[];
  raw: number[];
  rows: number[][];
  code: number[];
}
const tableHeader = '| value |\n| --- |\n';
const fenceHeader = '~~~text\n';
const decode = (units: number[]) => String.fromCharCode(...units);
const stdout = execFileSync(
  'lake',
  ['env', 'lean', '-DwarningAsError=true', '--run', 'Vectors.lean'],
  {
    cwd: new URL('../proofs/', import.meta.url),
    encoding: 'utf8',
    maxBuffer: 8 * 1024 * 1024,
  },
);
interface ListStep {
  chunk: number[];
  raw: number[];
  spacer: number[];
}

function checkList(steps: ListStep[]) {
  const list = createIncrementalLexer();
  const heading = createIncrementalLexer();
  heading.write('## A');
  let src = '- A';
  list.write(src);
  for (const step of steps) {
    const chunk = decode(step.chunk);
    src += chunk;
    const snapshot = list.write(chunk);
    assert.deepStrictEqual(snapshot, marked.lexer(src));
    assert.equal(tokenAt(snapshot, 0, 'list').raw, decode(step.raw));
    assert.equal(snapshot[1]?.raw ?? '', decode(step.spacer));
    assert.equal(list.stats.lexCalls, 1);
    const title = heading.write(chunk);
    const raw = `## ${src.slice(2)}`;
    assert.deepStrictEqual(title, marked.lexer(raw));
    const block = tokenAt(title, 0, 'heading');
    assert.equal(block.raw, raw);
    assert.equal(block.text, decode(step.raw).slice(2).trimEnd());
  }
}

interface InlineStep {
  chunk: number[];
  spans: number[][];
}

interface ParagraphStep extends InlineStep {
  before: InlineStep[];
  raw: number[];
  rest: number[];
}

function checkParagraph(step: ParagraphStep) {
  const stream = createIncrementalLexer();
  let src = '';
  for (const prefix of step.before) {
    const chunk = decode(prefix.chunk);
    src += chunk;
    const snapshot = stream.write(chunk);
    assert.deepStrictEqual(snapshot, marked.lexer(src));
    assert.deepStrictEqual(
      tokenAt(snapshot, 0, 'paragraph').tokens.map((token) => token.raw),
      prefix.spans.map(decode),
    );
  }
  const previous = stream.end();
  const open = tokenAt(previous, 0, 'paragraph');
  const prior = stream.stats;
  const chunk = decode(step.chunk);
  const snapshot = stream.write(chunk);
  assert.deepStrictEqual(snapshot, marked.lexer(src + chunk));
  assert.deepStrictEqual(previous, marked.lexer(src));
  const closed = tokenAt(snapshot, 0, 'paragraph');
  const spans = step.spans.map(decode);
  const rest = decode(step.rest);
  assert.equal(closed.raw, decode(step.raw));
  assert.deepStrictEqual(
    closed.tokens.map((token) => token.raw),
    spans,
  );
  assert.equal(tokenAt(snapshot, 1, 'space').raw, '\n\n');
  assert.equal(
    snapshot
      .slice(2)
      .map((token) => token.raw)
      .join(''),
    rest,
  );

  // Only the last span is live. Either lexer may skip literal input entirely.
  for (const [index, span] of open.tokens.slice(0, -1).entries()) {
    assert.equal(closed.tokens[index], span);
  }
  const live = spans.at(-1);
  assert.ok(live);
  assert.ok(stream.stats.inlineUnits - prior.inlineUnits <= live.length);
  assert.ok(stream.stats.lexUnits - prior.lexUnits <= rest.length);
}

interface RichStep {
  chunk: number[];
  spans: { type: string; raw: number[] }[] | null;
}

function checkRich(steps: RichStep[]) {
  const stream = createIncrementalLexer();
  let source = '';
  let accepted = 0;
  for (const { chunk, spans } of steps) {
    source += decode(chunk);
    const snapshot = stream.write(decode(chunk));
    const reference = marked.lexer(source);
    assert.deepStrictEqual(snapshot, reference);
    // Replay every accepted and rejected example inside Marked's inline
    // queue. Neighboring cells alternate literal text and nontrivial syntax.
    const queued = createIncrementalLexer();
    const table = `a | b | c\n--- | --- | ---\n**start** | ${source} | end`;
    assert.deepStrictEqual(queued.write(table), marked.lexer(table));
    // Three headers and the last cell are always literal.
    assert.ok(queued.stats.plainJobs >= 4);
    assert.ok(queued.stats.spanJobs >= 1);
    if (!spans) continue;
    if (!source.includes('[') && spans.some(({ type }) => type !== 'text')) {
      // The fixture's fixed first cell contributes just one formatted job.
      assert.equal(queued.stats.spanJobs, 2);
    }
    const expected = spans.map(({ type, raw }) => ({ type, raw: decode(raw) }));
    assert.equal(expected.map(({ raw }) => raw).join(''), source);
    assert.deepStrictEqual(
      tokenAt(snapshot, 0, 'paragraph').tokens.map(({ type, raw }) => ({ type, raw })),
      expected,
    );
    // Check that the candidate actually recognized the modeled subset
    // without relying on stock Marked to supply the same result.
    const direct = createIncrementalLexer();
    assert.deepStrictEqual(direct.write(source), reference);
    assert.equal(direct.stats.lexCalls + direct.stats.inlineCalls, 0);
    accepted++;
  }
  return accepted;
}

interface RebindStep {
  chunk: number[];
  href: string | null;
  quote: boolean;
  plain: number[];
}

function checkRebind(steps: RebindStep[]) {
  const stream = createIncrementalLexer();
  let source = '';
  const history = steps.map(({ chunk, href, quote, plain }) => {
    source += decode(chunk);
    const snapshot = stream.write(decode(chunk));
    const reference = marked.lexer(source);
    assert.deepStrictEqual(snapshot, reference);
    assert.equal(snapshot[0]?.raw, decode(plain));
    assert.equal(snapshot.links.x?.href ?? null, href);
    const paragraph = quote
      ? tokenAt(tokenAt(snapshot, 2, 'blockquote').tokens, 0, 'paragraph')
      : tokenAt(snapshot, 2, 'paragraph');
    if (href) assert.equal(tokenAt(paragraph.tokens, 1, 'link').href, href);
    else assert.equal(tokenAt(paragraph.tokens, 0, 'text').text, 'See [x]');
    return { snapshot, reference };
  });
  assert.ok(stream.stats.rebindings > 0);
  for (const { snapshot, reference } of history) {
    assert.deepStrictEqual(snapshot, reference);
    assert.equal(snapshot[0], history[0]?.snapshot[0]);
  }
}

interface ClosingStep {
  first: number[];
  visible: number[];
  chunk: number[];
  raw: number[];
  text: number[];
  rest: number[];
}

function checkClosing(step: ClosingStep) {
  for (const intro of ['', '## Intro\r\n\r\n']) {
    const stream = createIncrementalLexer();
    const index = intro ? 2 : 0;
    const source = intro + decode(step.first);
    const chunk = decode(step.chunk);
    const before = stream.write(source);
    const reference = marked.lexer(source);
    assert.deepStrictEqual(before, reference);
    assert.equal(tokenAt(before, index, 'code').text, decode(step.visible));
    assert.equal(stream.stats.lexCalls, 0);
    const after = stream.write(chunk);
    assert.deepStrictEqual(after, marked.lexer(source + chunk));
    assert.deepStrictEqual(before, reference);
    const code = tokenAt(after, index, 'code');
    assert.equal(code.raw, decode(step.raw));
    assert.equal(code.text, decode(step.text));
    assert.equal(tokenAt(after, index + 1, 'space').raw, '\n\n');
    assert.equal(tokenAt(after, index + 2, 'paragraph').raw, decode(step.rest));
    assert.equal(stream.stats.lexCalls, 0);
    if (intro) assert.equal(before[0], after[0]);
  }
}

interface GuardStep {
  direct: boolean;
  chunk: number[];
  width: number;
  accepted: boolean;
  run: number | null;
  code: number[] | null;
}

function checkGuard(steps: GuardStep[]) {
  const stream = createIncrementalLexer();
  const first = steps[0];
  assert.ok(first);
  const header = `${'~'.repeat(first.width)}text\n`;
  stream.write(header);
  const indexed = createIncrementalLexer();
  const intro = first.width === 4 ? '[Types](/api)' : '# Type';
  const start = `${intro}\r\n\r\n${header}type Row = { [name: string]: number };\n`;
  indexed.write(start);
  const calls = indexed.stats.lexCalls;
  let body = '';
  for (const { chunk, accepted, run, code, direct } of steps) {
    const prior = stream.stats;
    body += decode(chunk);
    const actual = stream.write(decode(chunk));
    assert.deepStrictEqual(actual, marked.lexer(header + body));
    assert.deepStrictEqual(indexed.write(decode(chunk)), marked.lexer(start + body));
    // A full run leaves the open-body scanner. Lean separately checks
    // whether this write supplies an unambiguous provisional closing line.
    assert.ok(!direct || !accepted);
    const delegated = Number(!accepted && !direct);
    assert.equal(indexed.stats.lexCalls, calls + delegated);
    assert.equal(stream.stats.literals - prior.literals, Number(accepted));
    assert.equal(stream.stats.lexCalls - prior.lexCalls, delegated);
    if (accepted) {
      assert.ok(code);
      assert.equal(tokenAt(actual, 0, 'code').text, decode(code));
      assert.equal(run, /~*$/.exec(body)?.[0].length);
    }
  }
}

let closingVectors = 0;
let guardStreams = 0;
let guardPrefixes = 0;
let reboundStreams = 0;
let reboundPrefixes = 0;
let richStreams = 0;
let richPrefixes = 0;
let richAccepted = 0;
let prefixes = 0;
let listStreams = 0;
let listPrefixes = 0;
let paragraphStreams = 0;
let paragraphPrefixes = 0;
const vectors = stdout.trim().split('\n');
for (const line of vectors) {
  const steps = JSON.parse(line) as
    | Step[]
    | { closing: ClosingStep }
    | { guard: GuardStep[] }
    | { rebind: RebindStep[] }
    | { list: ListStep[] }
    | { paragraph: ParagraphStep }
    | { rich: RichStep[] };
  if (!Array.isArray(steps)) {
    if ('closing' in steps) {
      checkClosing(steps.closing);
      closingVectors++;
    } else if ('guard' in steps) {
      checkGuard(steps.guard);
      guardStreams++;
      guardPrefixes += steps.guard.length;
    } else if ('rebind' in steps) {
      checkRebind(steps.rebind);
      reboundStreams++;
      reboundPrefixes += steps.rebind.length;
    } else if ('rich' in steps) {
      richStreams++;
      richPrefixes += steps.rich.length;
      richAccepted += checkRich(steps.rich);
    } else if ('paragraph' in steps) {
      checkParagraph(steps.paragraph);
      paragraphStreams++;
      paragraphPrefixes += steps.paragraph.before.length + 1;
    } else {
      checkList(steps.list);
      listStreams++;
      listPrefixes += steps.list.length;
    }
    continue;
  }
  const table = createIncrementalLexer();
  const fence = createIncrementalLexer();
  table.write(tableHeader);
  fence.write(fenceHeader);
  let body = '';
  let changes = 0;
  let previous = '';
  for (const step of steps) {
    const chunk = decode(step.chunk);
    body += chunk;
    const t = table.write(chunk);
    const f = fence.write(chunk);
    assert.deepStrictEqual(t, marked.lexer(tableHeader + body));
    assert.deepStrictEqual(f, marked.lexer(fenceHeader + body));
    const token = tokenAt(t, 0, 'table');
    const code = tokenAt(f, 0, 'code');
    assert.equal(token.raw, tableHeader + decode(step.raw));
    assert.deepStrictEqual(
      token.rows.map((row) => row[0]?.text),
      step.rows.map(decode),
    );
    assert.equal(code.raw, fenceHeader + decode(step.raw));
    assert.equal(code.text, decode(step.code));
    if (previous !== decode(step.raw)) changes++;
    previous = decode(step.raw);
    assert.equal(table.stats.tables, changes);
    assert.equal(fence.stats.literals, changes);
    prefixes++;
  }
  assert.ok(changes > 0);
}
const tableStreams =
  vectors.length -
  listStreams -
  paragraphStreams -
  richStreams -
  reboundStreams -
  guardStreams -
  closingVectors;
assert.equal(closingVectors, 72);
assert.equal(guardStreams, 448);
assert.equal(guardPrefixes, 1984);
assert.equal(reboundStreams, 4);
assert.equal(reboundPrefixes, 24);
assert.equal(richStreams, 168);
assert.equal(richPrefixes, 1308);
assert.equal(richAccepted, 728);
assert.equal(listStreams, 128);
assert.equal(paragraphStreams, 64);
assert.equal(tableStreams, 256);
console.log(
  `Lean / bundled JS / Marked agree on ${String(prefixes)} prefixes of ${String(tableStreams)} table/fence streams, ` +
    `${String(closingVectors * 4)} prefixes of ${String(closingVectors * 2)} exact fence streams, ` +
    `${String(guardPrefixes)} prefixes of ${String(guardStreams)} split fence guards, ` +
    `${String(listPrefixes)} prefixes of ${String(listStreams)} list/heading streams, ` +
    `${String(paragraphPrefixes)} prefixes of ${String(paragraphStreams)} paragraph streams, ` +
    `${String(richPrefixes)} prefixes of ${String(richStreams)} rich streams (${String(richAccepted)} accepted by the model) and ` +
    `${String(reboundPrefixes)} prefixes of ${String(reboundStreams)} reference streams.`,
);
