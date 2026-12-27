import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { createIncrementalLexer } from 'deltadown';
import { Marked, marked, type Tokens, type TokensList } from 'marked';
import { tokenAt } from './tokens.ts';

interface Tag {
  raw: number[];
  inLink: boolean;
  inRawBlock: boolean;
}

interface Example {
  kind: 'paragraph' | 'heading' | 'blockquote' | 'list' | 'table' | 'code' | 'html';
  raw: string;
  tags: Tag[] | null;
  inLink: boolean;
  old: boolean;
  accept: boolean;
  rebind: boolean;
}

const vectors = execFileSync(
  'lake',
  ['env', 'lean', '-DwarningAsError=true', '--run', 'AnchorVectors.lean'],
  { cwd: new URL('../proofs/', import.meta.url), encoding: 'utf8' },
);

let streams = 0;
let prefixes = 0;
function replay() {
  streams++;
  const stream = createIncrementalLexer();
  const html = createIncrementalLexer();
  const parser = new Marked(html.extension);
  const history: { actual: TokensList; rendered: TokensList; expected: TokensList }[] = [];
  let source = '';
  function write(chunk: string) {
    prefixes++;
    source += chunk;
    const actual = stream.write(chunk);
    const expected = marked.lexer(source);
    assert.equal(parser.parse(source), marked.parse(source), source);
    history.push({ actual, rendered: html.end(), expected });
    for (const snapshot of history) {
      assert.deepStrictEqual(snapshot.actual, snapshot.expected, source);
      assert.deepStrictEqual(snapshot.rendered, snapshot.expected, source);
    }
    return actual;
  }
  return { stream, write };
}

function check(example: Example, split: boolean) {
  const { stream, write } = replay();
  const { raw, kind, tags, accept, inLink, rebind } = example;
  if (split) {
    const closing = raw.lastIndexOf('</');
    const at = closing < 0 ? raw.indexOf('<') + 1 : closing + 2;
    write(raw.slice(0, at).replaceAll('\n', '\r\n'));
    write(`${raw.slice(at).replaceAll('\n', '\r\n')}\r`);
    write('\n\r');
  }
  const before = write(split ? '\nNext' : `${raw}\n\nNext`);
  const first = tokenAt(before, 0, kind);
  if (tags) {
    const observed: Tag[] = [];
    void marked.walkTokens([first], (token) => {
      if (token.type !== 'html' || token.block || !('inLink' in token)) return;
      const { raw, inLink, inRawBlock } = token as Tokens.Tag;
      observed.push({ raw: Array.from(raw, (unit) => unit.charCodeAt(0)), inLink, inRawBlock });
    });
    assert.deepStrictEqual(observed, tags, raw);
  }

  // Force a block lex. Identity alone cannot distinguish an actual cut
  // from restoring token references after lexing the entire document.
  const prior = stream.stats;
  const delta = ' www.example.com & <b>';
  const after = write(delta);
  const stats = stream.stats;
  assert.equal(stats.lexCalls - prior.lexCalls, 1, raw);
  assert.equal(stats.full - prior.full, Number(!accept), raw);
  const tail = accept ? 'Next' : `${raw}\n\nNext`;
  assert.equal(stats.lexUnits - prior.lexUnits, tail.length + delta.length, raw);
  if (accept) assert.strictEqual(first, after[0]);
  const next = tokenAt(after, -1, 'paragraph');
  assert.equal(
    next.tokens.some((token) => token.type === 'link'),
    !inLink,
    raw,
  );

  // A definition after the cut changes the dictionary. A bracketed
  // anchor may need every job, even if its previous final state was closed.
  const last = write(split ? '\r\n\r\n[r]: /late' : '\n\n[r]: /late');
  assert.equal(last.links.r?.href, '/late', raw);
  assert.equal(stream.stats.fallback - stats.fallback, 1, raw);
  assert.equal(stream.stats.rebindings - stats.rebindings, Number(accept && rebind), raw);
  assert.equal(stream.stats.full - stats.full, Number(!accept || !rebind), raw);
  if (accept && rebind) assert.strictEqual(first, last[0]);
}

const rows = vectors.trim().split('\n');
let additional = 0;
for (const row of rows) {
  const example = JSON.parse(row) as Example;
  if (example.old) assert.ok(example.accept);
  else if (example.accept) additional++;
  check(example, false);
  check(example, true);
}
assert.equal(rows.length, 52);
assert.equal(additional, 33);

const closed = 'Text <a href="/x">x</a>';
{
  // A later open anchor must stop the scan at the prior, now legal cut.
  const { stream, write } = replay();
  const tail = 'Open <a href="/">\n\nNext';
  const prior = write(`${closed}\n\n${tail}`);
  const units = stream.stats.lexUnits;
  const delta = ' www.example.com & <b>';
  const after = write(delta);
  assert.equal(stream.stats.lexUnits - units, tail.length + delta.length);
  assert.strictEqual(after[0], prior[0]);
}
{
  // A late local definition updates an earlier reference. The closed
  // anchor between the two must survive rebinding by identity.
  const { stream, write } = replay();
  const prior = write(`[ref]\n\n${closed}\n\n[ref]`);
  const after = write(': /here');
  assert.equal(stream.stats.rebindings, 1);
  assert.equal(after.links.ref?.href, '/here');
  assert.notStrictEqual(after[0], prior[0]);
  assert.strictEqual(after[2], prior[2]);
}
{
  // A reference label from before the cut can consume the whole block.
  const { stream, write } = replay();
  write(`[unclosed\n\n${closed}\n\nNext`);
  write(']');
  const prior = stream.stats;
  const after = write(': /late');
  assert.equal(stream.stats.fallback - prior.fallback, 1);
  assert.equal(stream.stats.full - prior.full, 1);
  assert.equal(tokenAt(after, 0, 'def').href, '/late');
  write(' invalid');
}
{
  // A pending title spanning an apparent blank line also requires recovery.
  const { stream, write } = replay();
  write('[x]: /url\n "title\n\nText <a>ok</a>\n\nNext');
  const prior = stream.stats;
  const after = write(' end"');
  assert.equal(stream.stats.fallback - prior.fallback, 1);
  assert.equal(stream.stats.full - prior.full, 1);
  assert.equal(after.links.x?.title, 'title\n\nText <a>ok</a>\n\nNext end');
}
console.log(
  `Lean / bundled JS / Marked agree on ${String(rows.length)} anchor cases (${String(additional)} new cuts). Including recovery, ${String(prefixes)} prefixes of ${String(streams)} streams checked.`,
);
